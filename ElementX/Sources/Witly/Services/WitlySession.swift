//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
@preconcurrency import KeychainAccess
import os

/// The persisted Witly (Supabase) session — the single holder of the user's backend auth tokens.
nonisolated struct WitlySessionData: Sendable, Codable {
    var supabaseToken: String
    var supabaseRefreshToken: String
    /// Epoch seconds when the access token expires.
    var supabaseTokenExpiresAt: TimeInterval
    var userId: String
    var email: String?
}

/// Where the Witly session is persisted. Injectable so tests never touch the real Keychain.
nonisolated protocol WitlySessionPersisting: Sendable {
    /// Identifies the storage location; instances sharing an identifier share one session epoch.
    var identifier: String { get }
    func load() -> WitlySessionData?
    func save(_ data: WitlySessionData) throws
    func remove() throws
}

nonisolated struct KeychainWitlySessionPersistence: WitlySessionPersisting {
    private static let storageKey = "session"
    private let keychain: Keychain
    let identifier: String
    
    init(service: String) {
        keychain = Keychain(service: service)
        identifier = service
    }
    
    func load() -> WitlySessionData? {
        guard let raw = (try? keychain.getData(Self.storageKey)) ?? nil else { return nil }
        return try? JSONDecoder().decode(WitlySessionData.self, from: raw)
    }
    
    func save(_ data: WitlySessionData) throws {
        try keychain.set(JSONEncoder().encode(data), key: Self.storageKey)
    }
    
    func remove() throws {
        try keychain.remove(Self.storageKey)
    }
}

/// What happened when the current device's Witly session was signed out.
nonisolated struct WitlySignOutOutcome: Sendable, Equatable {
    enum ServerRevocation: Sendable, Equatable {
        /// There was no local session, so nothing was sent.
        case noSession
        /// Supabase confirmed the current session was revoked.
        case revoked
        /// Supabase no longer recognised the session (already revoked or expired).
        case alreadyInvalid
        /// Offline, timed out or server error: the server-side session may still be alive until it expires.
        case unconfirmed
    }
    
    let serverRevocation: ServerRevocation
    /// Whether the local tokens were removed from persistent storage.
    let localCleared: Bool
    
    /// `true` when the customer can be told the Witly session is fully closed.
    var isFullyConfirmed: Bool {
        localCleared && serverRevocation != .unconfirmed
    }
}

/// Holds the Supabase auth tokens and hands out a valid access token, refreshing proactively near
/// expiry. Ported from the web fork's `session.ts`.
///
/// Crucially this lives in its **own** keychain service, independent of Element's Matrix
/// `RestorationToken`, so a Matrix re-auth/logout never drops the Witly (backend) identity — the app
/// can then silently re-provision Matrix (plan §5 durability). Does **not** hold the Matrix session.
///
/// Several instances (onboarding, per-room API clients, `AppCoordinator`) share one persisted session,
/// so the persisted copy is the source of truth and every instance is guarded by a per-storage epoch:
/// signing out or establishing a new session bumps it, and an in-flight refresh that started under an
/// older epoch is discarded instead of writing its tokens back (no resurrection after logout).
actor WitlySession {
    private let authService: SupabaseAuthService
    private let persistence: any WitlySessionPersisting
    private static let epochs = OSAllocatedUnfairLock<[String: UInt64]>(initialState: [:])
    
    private var cached: WitlySessionData?
    private var cachedEpoch: UInt64
    /// Refresh when fewer than this many seconds remain on the access token.
    private let refreshThreshold: TimeInterval = 60
    
    init(authService: SupabaseAuthService = SupabaseAuthService(),
         keychainService: String = "\(InfoPlistReader.main.baseBundleIdentifier).witly.session") {
        self.init(authService: authService, persistence: Self.persistence(service: keychainService))
    }
    
    /// Where a session is kept. In the UI test mode that is never the keychain: pictures of the made-up app are public, and
    /// the simulator may be signed in for real.
    static func persistence(service: String, isRunningUITests: Bool = ProcessInfo.isRunningUITests) -> any WitlySessionPersisting {
        #if DEBUG
        if isRunningUITests {
            return WitlyMemorySessionPersistence(identifier: service, initial: WitlyMadeUp.isShown ? WitlyMadeUp.account : nil)
        }
        #endif
        return KeychainWitlySessionPersistence(service: service)
    }
    
    init(authService: SupabaseAuthService, persistence: any WitlySessionPersisting) {
        self.authService = authService
        self.persistence = persistence
        cached = persistence.load()
        cachedEpoch = Self.epochs.withLock { $0[persistence.identifier, default: 0] }
    }
    
    var isAuthenticated: Bool {
        current() != nil
    }
    
    var userID: String? {
        current()?.userId
    }
    
    /// Populate the session from a completed Supabase authentication and persist it.
    func establish(from session: SupabaseSession) {
        commit(Self.sessionData(from: session), expectedEpoch: nil)
    }
    
    /// The authoritative Supabase user for the current session (`GET /auth/v1/user`).
    func authenticatedUser() async throws -> SupabaseUser {
        try await authService.currentUser(accessToken: validToken())
    }
    
    /// A valid access token, refreshing first if it's within the refresh threshold of expiry.
    func validToken() async throws -> String {
        guard let current = current() else {
            throw SupabaseAuthError(message: "Not authenticated", status: 401)
        }
        if Date().timeIntervalSince1970 >= current.supabaseTokenExpiresAt - refreshThreshold {
            return try await forceRefresh()
        }
        return current.supabaseToken
    }
    
    /// Refresh the access token now. Clears the session only on a **definitive** rejection (a used or
    /// invalid refresh token — 400/401); a transient failure preserves the session so a network blip
    /// doesn't sign the user out. Neither path can overwrite or remove a session that was signed out
    /// or replaced while the request was in flight.
    @discardableResult
    func forceRefresh() async throws -> String {
        guard let current = current() else {
            throw SupabaseAuthError(message: "Not authenticated", status: 401)
        }
        let startEpoch = currentEpoch
        do {
            let refreshed = try await authService.refreshSession(refreshToken: current.supabaseRefreshToken)
            guard commit(Self.sessionData(from: refreshed), expectedEpoch: startEpoch) else {
                WitlyLog.info("Discarded a token refresh that completed after the session changed")
                throw SupabaseAuthError(message: "Signed out", status: 401)
            }
            return refreshed.accessToken
        } catch let error as SupabaseAuthError where error.status == 400 || error.status == 401 {
            // Transient token invalidation: local-only, never contacts the server and never
            // touches a session that has since been replaced.
            if removeLocal(ifEpoch: startEpoch) {
                WitlyLog.warning("Supabase refresh definitively rejected (\(error.status)); cleared local session")
            }
            throw error
        } catch {
            WitlyLog.warning("Supabase refresh failed transiently; keeping session: \(error)")
            throw error
        }
    }
    
    /// Removes the local tokens only. For transient/system invalidation; never revokes server-side.
    @discardableResult
    func clear() -> Bool {
        removeLocal(ifEpoch: nil)
    }
    
    /// Explicit customer sign-out of **this device's** Witly session only.
    ///
    /// Local tokens are removed first (which also invalidates any in-flight refresh), then the
    /// session is revoked with Supabase `scope=local`. Offline or failed revocation still leaves the
    /// device signed out locally and is reported through the outcome rather than hidden. The
    /// installation secret and Matrix device identity are not touched.
    func signOutCurrentSession() async -> WitlySignOutOutcome {
        guard let snapshot = current() else {
            return WitlySignOutOutcome(serverRevocation: .noSession, localCleared: true)
        }
        let localCleared = removeLocal(ifEpoch: nil)
        let revocation = await revoke(snapshot)
        return WitlySignOutOutcome(serverRevocation: revocation, localCleared: localCleared)
    }
    
    // MARK: - Private
    
    private var currentEpoch: UInt64 {
        Self.epochs.withLock { $0[persistence.identifier, default: 0] }
    }
    
    private static func sessionData(from session: SupabaseSession) -> WitlySessionData {
        WitlySessionData(supabaseToken: session.accessToken,
                         supabaseRefreshToken: session.refreshToken,
                         supabaseTokenExpiresAt: Date().timeIntervalSince1970 + TimeInterval(session.expiresIn),
                         userId: session.user.id,
                         email: session.user.email)
    }
    
    /// The session as currently persisted, falling back to this instance's copy only if nothing has
    /// signed out or replaced it since (e.g. a Keychain write that failed).
    private func current() -> WitlySessionData? {
        let epoch = currentEpoch
        if let stored = persistence.load() {
            cached = stored
            cachedEpoch = epoch
            return stored
        }
        if cachedEpoch != epoch {
            cached = nil
            cachedEpoch = epoch
        }
        return cached
    }
    
    /// Atomically persists `data`. A `nil` expected epoch is a fresh sign-in, which starts a new epoch;
    /// otherwise the write only happens if no sign-out or sign-in happened since the epoch was read.
    @discardableResult
    private func commit(_ data: WitlySessionData, expectedEpoch: UInt64?) -> Bool {
        let identifier = persistence.identifier
        let (committed, epoch) = Self.epochs.withLock { table -> (Bool, UInt64) in
            var epoch = table[identifier, default: 0]
            if let expectedEpoch {
                guard expectedEpoch == epoch else { return (false, epoch) }
            } else {
                epoch += 1
                table[identifier] = epoch
            }
            do {
                try persistence.save(data)
            } catch {
                WitlyLog.error("Failed persisting Witly session: \(error)")
            }
            return (true, epoch)
        }
        if committed {
            cached = data
            cachedEpoch = epoch
        }
        return committed
    }
    
    /// Removes the persisted session and starts a new epoch. With an expected epoch it is a no-op
    /// (returning `false`) if the session changed since. Returns whether the tokens are gone.
    private func removeLocal(ifEpoch expectedEpoch: UInt64?) -> Bool {
        let identifier = persistence.identifier
        let (removed, epoch) = Self.epochs.withLock { table -> (Bool?, UInt64) in
            var epoch = table[identifier, default: 0]
            if let expectedEpoch, expectedEpoch != epoch {
                return (nil, epoch)
            }
            epoch += 1
            table[identifier] = epoch
            do {
                try persistence.remove()
                return (true, epoch)
            } catch {
                WitlyLog.error("Failed removing Witly session from storage: \(error)")
                return (false, epoch)
            }
        }
        guard let removed else { return false }
        cached = nil
        cachedEpoch = epoch
        return removed
    }
    
    private func revoke(_ snapshot: WitlySessionData) async -> WitlySignOutOutcome.ServerRevocation {
        var accessToken = snapshot.supabaseToken
        // An expired access token can't authenticate the logout call, so exchange it first.
        if Date().timeIntervalSince1970 >= snapshot.supabaseTokenExpiresAt - refreshThreshold {
            do {
                accessToken = try await authService.refreshSession(refreshToken: snapshot.supabaseRefreshToken).accessToken
            } catch let error as SupabaseAuthError where error.provesSessionIsGone {
                return .alreadyInvalid
            } catch {
                WitlyLog.warning("Supabase revocation unconfirmed: token refresh failed")
                return .unconfirmed
            }
        }
        switch await authService.revokeCurrentSession(accessToken: accessToken) {
        case .revoked:
            return .revoked
        case .alreadyInvalid:
            return .alreadyInvalid
        case .failed:
            WitlyLog.warning("Supabase revocation unconfirmed: request failed")
            return .unconfirmed
        }
    }
}
