//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Whether the Witly (Supabase) account behind this session still exists.
nonisolated enum WitlyAccountPresence: Equatable, Sendable {
    case present
    /// Supabase says that the user doesn't exist.
    case deleted
    /// The sign-in was rejected and removed. The account is most likely deleted, but that isn't certain.
    case gone
    /// Offline or a server error: nothing is concluded from it.
    case unknown
}

nonisolated protocol WitlyAccountPresenceChecking: Sendable {
    func accountPresence() async -> WitlyAccountPresence
}

extension WitlySession: WitlyAccountPresenceChecking {
    /// Anything but `present` and `unknown` signs the user out.
    func accountPresence() async -> WitlyAccountPresence {
        guard isAuthenticated else { return .gone }
        do {
            _ = try await authenticatedUser()
            return .present
        } catch let error as SupabaseAuthError {
            if error.errorCode == "user_not_found" {
                clear()
                return .deleted
            }
            return isAuthenticated ? .unknown : .gone
        } catch {
            return .unknown
        }
    }
}

/// A deleted account takes its homeserver with it, so the app only ever shows "Server unreachable". While the
/// homeserver is unreachable this asks Supabase whether the account still exists and, if it doesn't, signs out.
@MainActor
final class WitlyDeletedAccountWatcher {
    private let checker: any WitlyAccountPresenceChecking
    private let delays: [Duration]
    private let sleep: @Sendable (Duration) async throws -> Void
    private let onAccountGone: @MainActor (WitlyLogoutIntent) -> Void
    private var task: Task<Void, Never>?
    
    init(checker: any WitlyAccountPresenceChecking = WitlySession(),
         delays: [Duration] = [.seconds(3), .seconds(15), .seconds(60)],
         sleep: @escaping @Sendable (Duration) async throws -> Void = {
             try await Task.sleep(for: $0)
         },
         onAccountGone: @escaping @MainActor (WitlyLogoutIntent) -> Void) {
        self.checker = checker
        self.delays = delays
        self.sleep = sleep
        self.onAccountGone = onAccountGone
    }
    
    /// Checks once per outage, then at growing gaps (the last one repeating) until the account is found gone or the
    /// homeserver comes back.
    func homeserverBecameUnreachable() {
        guard task == nil, !delays.isEmpty else { return }
        task = Task { [checker, delays, sleep] in
            var attempt = 0
            while !Task.isCancelled {
                do {
                    try await sleep(delays[min(attempt, delays.count - 1)])
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                let presence = await checker.accountPresence()
                if [.deleted, .gone].contains(presence) {
                    guard !Task.isCancelled else { return }
                    WitlyLog.warning("The Witly account no longer exists; signing out")
                    task = nil
                    onAccountGone(presence == .deleted ? .accountDeleted : .system)
                    return
                }
                attempt += 1
            }
        }
    }
    
    func homeserverRecovered() {
        task?.cancel()
        task = nil
    }
}
