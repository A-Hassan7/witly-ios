//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Security

/// Device-local (never synchronized) staging for one `(WitlyCanonicalAccount, Matrix device ID)`
/// pair's P1 recovery-code bootstrap attempt: a CSPRNG passphrase staged *before* this installation
/// ever calls a mutating SDK recovery-setup API, and a separate "attempted" marker recorded
/// *immediately before* that mutating call. See `WitlyRecoveryCodeBootstrapCoordinator` for how the
/// two are used together.
///
/// **Keyed by account *and* Matrix device ID.** A pending secret/marker staged for one device must
/// never be read, reused, or interpreted as applying to a different device ID on the same account —
/// each physical device/session attempting bootstrap gets its own fully independent staged
/// passphrase and marker, even if `WitlyCryptoIdentityStore` later causes the same device ID to be
/// reused across onboarding runs (in which case this store's own idempotent insert-only semantics
/// are exactly what make that reuse safe, rather than relying on account-only scoping which could
/// otherwise let a second genuine device on the same account observe/reuse the first device's
/// in-flight secret).
///
/// **Why two separate items, written in that order:**
/// 1. The passphrase is staged first, via an atomic claim (see `WitlyRecoveryPassphraseStageResult`)
///    — re-staging after a concurrent/prior call already staged one never overwrites it; the caller
///    instead reads back the value that was actually stored, so the *same* passphrase is reusable
///    across a crash-and-retry of this same install/device, never rotated underneath it.
/// 2. The attempted marker is claimed only after the passphrase is durably staged, and only
///    immediately before the coordinator calls the mutating SDK API. If the process dies after the
///    marker is written but before the SDK call's result is durably handled, the *next* launch sees
///    "marker present, passphrase present". Only the same verified first device may go on, and only
///    with its own staged passphrase: it opens the recovery that the server has, or repeats the setup if the
///    server has no default key and still uses the identity and backup of this device.
///
/// After a logout the pair stays while the passphrase may be the only key (`WitlySignOutCleanup`). The next sign-in of the
/// same account then tries it to confirm its new device (`WitlySavedRecoveryCode`), and only that.
///
/// Both items are `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and explicitly
/// non-synchronizable — this bookkeeping is specific to *this* installation's own in-flight
/// attempt and must never follow the account to another device via iCloud Keychain (unlike
/// `WitlyRecoveryCodeStore`, which is deliberately synchronizable).
nonisolated protocol WitlyRecoveryPassphraseStaging: Sendable {
    /// The passphrase already staged for `(account, deviceID)`, if any.
    func stagedPassphrase(for account: WitlyCanonicalAccount, deviceID: String) throws -> String?
    
    /// Returns the passphrase this installation should use for its initial SDK setup
    /// call: the already-staged value if one exists (reusing it — never rotating mid-attempt), or
    /// `passphrase` freshly staged if nothing was staged yet.
    ///
    /// **Atomic claim, not read-then-write.** This always attempts the insert first; a concurrent
    /// caller that lost the race never reads back a value written out from under it — it reads
    /// back the one value the Keychain itself actually accepted. See `WitlyRecoveryPassphraseStageResult`.
    func stagePassphraseIfNeeded(_ passphrase: String, for account: WitlyCanonicalAccount, deviceID: String) throws -> WitlyRecoveryPassphraseStageResult
    
    /// Whether an "attempted" marker is already recorded for `(account, deviceID)` — i.e. whether a
    /// prior call on this install reached the point of invoking the mutating SDK API with no known
    /// outcome.
    func hasAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws -> Bool
    
    /// Atomically claims the "attempted" marker for `(account, deviceID)` — a single insertion
    /// attempt, never a read-then-write. Only the caller that observes `.acquired` may go on to
    /// call the mutating SDK API; a caller that observes `.duplicate` must never call it (another
    /// in-flight/prior attempt already owns it) — see `WitlyRecoveryPassphraseMarkerClaim`.
    func claimAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws -> WitlyRecoveryPassphraseMarkerClaim
    
    /// Takes back the marker of an attempt that the SDK refused before it wrote anything. Only for the call that claimed it.
    func releaseAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws
    
    /// Clears both the staged passphrase and the attempted marker for `(account, deviceID)` — only
    /// ever called by the coordinator once bootstrap has been confirmed fully complete (verified
    /// device, healthy backup, code durably saved and read back identical). Never called
    /// speculatively, and never followed by staging/claiming again for the same device — see the
    /// coordinator's own doc comment for why a prior success is never regenerated/rotated.
    func clear(for account: WitlyCanonicalAccount, deviceID: String) throws
}

/// The result of `WitlyRecoveryPassphraseStaging.stagePassphraseIfNeeded`.
nonisolated enum WitlyRecoveryPassphraseStageResult: Sendable, Equatable {
    /// `passphrase` was freshly, atomically staged — this caller is the only one that has ever
    /// seen it for this `(account, deviceID)`.
    case staged(String)
    /// A passphrase was already staged for this `(account, deviceID)` (by a concurrent or prior
    /// call) — `String` is the actual value read back from storage, never the caller's own
    /// `passphrase` argument. Callers must use this value, never assume their own was accepted.
    case alreadyStaged(String)
}

/// The result of `WitlyRecoveryPassphraseStaging.claimAttemptedMarker`.
nonisolated enum WitlyRecoveryPassphraseMarkerClaim: Sendable, Equatable {
    /// This call is the one that atomically created the marker — it alone may proceed to call the
    /// mutating SDK API.
    case acquired
    /// The marker already existed (another call — concurrent or from a prior, ambiguous-outcome
    /// run — already claimed it). The mutating SDK API must never be called in this case.
    case duplicate
}

nonisolated enum WitlyRecoveryPassphraseStagingError: Error, Sendable {
    case readFailed
    case writeFailed
}

final class WitlyRecoveryPassphraseStagingStore: WitlyRecoveryPassphraseStaging, @unchecked Sendable {
    private let service: String
    
    init(service: String = "\(InfoPlistReader.main.baseBundleIdentifier).witly.recoveryPassphraseStaging") {
        self.service = service
    }
    
    private enum ItemKind: String {
        case passphrase
        case attemptedMarker
        /// This is the account's first device, and it hasn't started to set recovery up.
        case setupNeeded
    }
    
    func markSetupNeeded(for account: WitlyCanonicalAccount, deviceID: String) throws {
        _ = try insert(.setupNeeded, value: "1", for: account, deviceID: deviceID)
    }
    
    func isSetupNeeded(for account: WitlyCanonicalAccount, deviceID: String) throws -> Bool {
        try load(.setupNeeded, for: account, deviceID: deviceID) != nil
    }
    
    func clearSetupNeeded(for account: WitlyCanonicalAccount, deviceID: String) throws {
        try delete(.setupNeeded, for: account, deviceID: deviceID)
    }
    
    func stagedPassphrase(for account: WitlyCanonicalAccount, deviceID: String) throws -> String? {
        try load(.passphrase, for: account, deviceID: deviceID)
    }
    
    func stagePassphraseIfNeeded(_ passphrase: String, for account: WitlyCanonicalAccount, deviceID: String) throws -> WitlyRecoveryPassphraseStageResult {
        // Atomic claim: attempt the insert first. A concurrent/retried caller that loses this race
        // never has to separately read-then-write — `errSecDuplicateItem` itself tells it to go
        // read back whatever value actually won.
        switch try insert(.passphrase, value: passphrase, for: account, deviceID: deviceID) {
        case .inserted:
            return .staged(passphrase)
        case .duplicate:
            guard let existing = try load(.passphrase, for: account, deviceID: deviceID) else {
                // The duplicate-item status implies something is there; a failed read-back of it is
                // a genuine Keychain error, not "nothing staged".
                throw WitlyRecoveryPassphraseStagingError.readFailed
            }
            return .alreadyStaged(existing)
        }
    }
    
    func hasAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws -> Bool {
        try load(.attemptedMarker, for: account, deviceID: deviceID) != nil
    }
    
    func claimAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws -> WitlyRecoveryPassphraseMarkerClaim {
        // Atomic claim, exactly like the passphrase above: a single insertion attempt, no
        // preceding read. Whichever caller's `SecItemAdd` the Keychain actually accepts is the only
        // one that may proceed to the mutating SDK call.
        switch try insert(.attemptedMarker, value: "1", for: account, deviceID: deviceID) {
        case .inserted:
            return .acquired
        case .duplicate:
            return .duplicate
        }
    }
    
    func releaseAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws {
        try delete(.attemptedMarker, for: account, deviceID: deviceID)
    }
    
    /// The devices of `account` that staged a passphrase on this phone, the newest first. A new sign-in has a new device ID,
    /// so what an earlier one left can only be found this way.
    func deviceIDs(for account: WitlyCanonicalAccount) throws -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status != errSecItemNotFound else { return [] }
        guard status == errSecSuccess, let items = result as? [[String: Any]] else {
            throw WitlyRecoveryPassphraseStagingError.readFailed
        }
        
        // The whole account is in the prefix: its key never contains the separator that follows it.
        let prefix = itemName(.passphrase, for: account, deviceID: "")
        return items
            .compactMap { item -> (deviceID: String, date: Date)? in
                guard let name = item[kSecAttrAccount as String] as? String, name.hasPrefix(prefix) else { return nil }
                return (String(name.dropFirst(prefix.count)), item[kSecAttrCreationDate as String] as? Date ?? .distantPast)
            }
            .sorted { $0.date > $1.date }
            .map(\.deviceID)
    }
    
    func clear(for account: WitlyCanonicalAccount, deviceID: String) throws {
        try delete(.passphrase, for: account, deviceID: deviceID)
        try delete(.attemptedMarker, for: account, deviceID: deviceID)
        try clearSetupNeeded(for: account, deviceID: deviceID)
    }
    
    // MARK: - Private
    
    private enum InsertResult {
        case inserted
        case duplicate
    }
    
    private func insert(_ kind: ItemKind, value: String, for account: WitlyCanonicalAccount, deviceID: String) throws -> InsertResult {
        var query = query(kind, for: account, deviceID: deviceID)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        query[kSecValueData as String] = Data(value.utf8)
        
        let status = SecItemAdd(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return .inserted
        case errSecDuplicateItem:
            return .duplicate
        default:
            throw WitlyRecoveryPassphraseStagingError.writeFailed
        }
    }
    
    private func load(_ kind: ItemKind, for account: WitlyCanonicalAccount, deviceID: String) throws -> String? {
        var query = query(kind, for: account, deviceID: deviceID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
                throw WitlyRecoveryPassphraseStagingError.readFailed
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw WitlyRecoveryPassphraseStagingError.readFailed
        }
    }
    
    private func delete(_ kind: ItemKind, for account: WitlyCanonicalAccount, deviceID: String) throws {
        let status = SecItemDelete(query(kind, for: account, deviceID: deviceID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw WitlyRecoveryPassphraseStagingError.writeFailed
        }
    }
    
    private func query(_ kind: ItemKind, for account: WitlyCanonicalAccount, deviceID: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemName(kind, for: account, deviceID: deviceID)
        ]
    }
    
    /// Scoped per (kind, account, deviceID) so the passphrase and the marker are entirely
    /// independent items — never readable/writable as a side effect of touching the other
    /// kind, a different account, or a different device ID on the same account.
    private func itemName(_ kind: ItemKind, for account: WitlyCanonicalAccount, deviceID: String) -> String {
        "\(kind.rawValue):\(account.canonicalKey):\(deviceID)"
    }
}
