//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Security

/// A narrow, Witly-specific signal for exactly one danger window: the live Matrix SDK has already
/// *genuinely* mutated this account's recovery state (a real, successful `enableRecovery` call —
/// not something this type ever fakes or second-guesses), but this installation's own durable
/// Keychain copy of the resulting recovery code is **not** confirmed to exist and match.
///
/// **Why this exists at all.** `WitlyRecoveryCodeBootstrapCoordinator` calls the raw SDK
/// `Encryption.enableRecovery` directly (see its own doc comment for why). If that call succeeds
/// but the subsequent local Keychain write then fails (or reads back a different value), the
/// account's *real*, server-side recovery state is genuinely `.enabled` — so the stock Element
/// "set up recovery" banner (driven purely by `SecureBackupRecoveryState`, see
/// `HomeScreenViewModel`) would correctly, but unhelpfully, disappear even though the user was
/// never actually shown/given a recovery code they can use to restore their message history on a
/// new device. This type lets `HomeScreenViewModel` keep that banner visible for exactly that
/// session/account until genuine storage is confirmed, without ever touching or faking the real SDK
/// `SecureBackupRecoveryState` itself — only this narrow pending indicator is involved.
///
/// Scoped to the current Matrix user and device, device-only and never synchronized. Set before
/// the first SDK mutation so a process crash or subsequent Keychain failure cannot clear the warning.
nonisolated protocol WitlyRecoveryStoragePendingIndicating: Sendable {
    /// Whether this installation's own recovery-code storage for `userID` is known to be
    /// unconfirmed after a genuine SDK-side recovery mutation. Fails closed: a genuine read error is
    /// reported as pending (never silently treated as "no gap").
    func isStoragePending(for userID: String, deviceID: String) -> Bool
    
    /// Records that `userID`'s recovery code may not be durably/correctly stored despite the SDK's
    /// own recovery state already having been genuinely mutated. Idempotent.
    func markStoragePending(for userID: String, deviceID: String) throws
    
    /// Clears the pending indicator for `userID` — only ever called once this installation has
    /// positively confirmed (read back, byte-for-byte) that its own recovery code is durably stored.
    func clearStoragePending(for userID: String, deviceID: String)
}

/// Keychain-backed `WitlyRecoveryStoragePendingIndicating`.
final class WitlyRecoveryStoragePendingIndicatorStore: WitlyRecoveryStoragePendingIndicating, @unchecked Sendable {
    private let service: String
    
    init(service: String = "\(InfoPlistReader.main.baseBundleIdentifier).witly.recoveryStoragePending") {
        self.service = service
    }
    
    func isStoragePending(for userID: String, deviceID: String) -> Bool {
        var query = query(for: userID, deviceID: deviceID)
        query[kSecReturnData as String] = false
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return true
        case errSecItemNotFound:
            return false
        default:
            // A genuine Keychain read error must never be silently treated as "no gap" — fail
            // closed, exactly like every other safety check in this feature.
            return true
        }
    }
    
    func markStoragePending(for userID: String, deviceID: String) throws {
        var query = query(for: userID, deviceID: deviceID)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        query[kSecValueData as String] = Data("1".utf8)
        
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecDuplicateItem else {
            throw WitlyRecoveryPassphraseStagingError.writeFailed
        }
    }
    
    func clearStoragePending(for userID: String, deviceID: String) {
        let status = SecItemDelete(query(for: userID, deviceID: deviceID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            WitlyLog.error("Failed clearing Witly recovery storage pending indicator")
            return
        }
    }
    
    private func query(for userID: String, deviceID: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(userID.utf8.count):\(userID):\(deviceID)"
        ]
    }
}
