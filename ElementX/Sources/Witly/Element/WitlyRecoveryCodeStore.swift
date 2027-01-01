//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Security

/// Reads/writes the single `WitlyRecoveryCode` for a `WitlyCanonicalAccount`.
///
/// Abstracted behind a protocol (rather than exposing `WitlyRecoveryCodeStore` directly) purely so
/// callers can be unit tested with an in-memory fake — there is no production alternative
/// implementation.
nonisolated protocol WitlyRecoveryCodeStoring: Sendable {
    /// Throws `.readFailed` on a genuine Keychain error — never collapses a real failure into "no
    /// code stored", which a caller could otherwise mistake for "safe to persist a new one".
    func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode?
    /// Throws `.conflict` without writing anything if a *different* code is already persisted for
    /// `account`. Persisting the same value again is idempotent (returns normally) — see the type
    /// doc for why this is insert-only rather than overwrite-on-write.
    func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws
}

nonisolated enum WitlyRecoveryCodeStoreError: Error, Sendable, Equatable {
    /// Reading the item itself failed (a genuine Keychain error, not "no entry").
    case readFailed
    case writeFailed
    /// A different code is already stored for this account; `saveCode` never overwrites it.
    case conflict
}

/// Persists the single SDK-provided Matrix account recovery code for a canonical (account,
/// homeserver) pair, directly via `Security.framework` — no third-party Keychain wrapper, no
/// `Codable` (see `WitlyRecoveryCode`'s own doc comment for why), never logs `code.rawValue`.
///
/// **Insert-only, race-safe by construction.** `saveCode` issues a single `SecItemAdd` rather than
/// a read-then-write pair (e.g. KeychainAccess's `contains` + `set`): two round-trips leave a window
/// where a concurrent writer can land in between, a classic Keychain TOCTOU bug. A returned
/// `errSecDuplicateItem` is handled explicitly instead: if the already-stored value is
/// byte-for-byte identical to `code`, the call is idempotent (returns normally — safe to retry
/// after an ambiguous prior attempt); if it differs, `.conflict` is thrown and the existing entry
/// is left untouched. Only `replaceCode` overwrites, for a code that the user's recovery just accepted.
///
/// **Synchronizable + `.whenUnlocked`** (`kSecAttrSynchronizable = true`,
/// `kSecAttrAccessible = kSecAttrAccessibleWhenUnlocked`) — this secret is meant to follow the
/// *account* across the user's own iOS devices via iCloud Keychain (unlike
/// `WitlyInstallationCredentialStore`, which is device-local on purpose — see its own doc comment).
/// Apple's Keychain refuses to sync a `...ThisDeviceOnly` accessibility item regardless of
/// `kSecAttrSynchronizable`, so this pairing is required, not incidental.
///
/// **Account-scoped**: every query is keyed by `account.canonicalKey` (`kSecAttrAccount`), so two
/// accounts sharing a device/iCloud Keychain never see or overwrite each other's code.
final class WitlyRecoveryCodeStore: WitlyRecoveryCodeStoring, @unchecked Sendable {
    private let service: String
    
    init(service: String = "\(InfoPlistReader.main.baseBundleIdentifier).witly.recoveryCode") {
        self.service = service
    }
    
    func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
        try loadStoredCode(for: account)
    }
    
    func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws {
        var query = query(for: account)
        query[kSecAttrSynchronizable as String] = true
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        query[kSecValueData as String] = Data(code.rawValue.utf8)
        
        let status = SecItemAdd(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return
        case errSecDuplicateItem:
            // Never assume success without reading back what's actually stored — a duplicate could
            // be this exact value (a safe retry) or a genuinely different one (never overwritten).
            guard let existing = try loadStoredCode(for: account) else {
                throw WitlyRecoveryCodeStoreError.readFailed
            }
            guard existing == code else {
                throw WitlyRecoveryCodeStoreError.conflict
            }
            return
        default:
            throw WitlyRecoveryCodeStoreError.writeFailed
        }
    }
    
    /// Only for a code that just opened the account's recovery (`WitlyRecoveryCodeKeeper`): the one stored before is
    /// outdated then, on the user's other devices too, where this one syncs to.
    func replaceCode(with code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws {
        var query = query(for: account)
        query[kSecAttrSynchronizable as String] = true
        switch SecItemUpdate(query as CFDictionary, [kSecValueData as String: Data(code.rawValue.utf8)] as CFDictionary) {
        case errSecSuccess:
            break
        case errSecItemNotFound:
            try saveCode(code, for: account)
        default:
            throw WitlyRecoveryCodeStoreError.writeFailed
        }
        guard try loadStoredCode(for: account) == code else { throw WitlyRecoveryCodeStoreError.readFailed }
    }
    
    /// Only for an account that was deleted or started fresh: the code opens nothing then. It syncs, so this removes it from the user's
    /// other devices too, and at a logout it is still needed to read the messages again.
    func removeCode(for account: WitlyCanonicalAccount) {
        var query = query(for: account)
        query[kSecAttrSynchronizable as String] = true
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess, status != errSecItemNotFound {
            WitlyLog.error("Failed removing the recovery code of an account that is deleted or started fresh")
        }
    }
    
    // MARK: - Private
    
    private func loadStoredCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
        var query = query(for: account)
        // Matched explicitly against `true` — the exact value `saveCode` writes with — rather than
        // `kSecAttrSynchronizableAny`. Matching "any" would also return a *non*-synchronizable item
        // sharing this account/service pair (impossible via this store's own `saveCode`, but not
        // provably impossible given any future code path or OS-level Keychain quirk); matching the
        // precise attribute this store always writes is the conservative, provably-correct choice.
        query[kSecAttrSynchronizable as String] = true
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
                throw WitlyRecoveryCodeStoreError.readFailed
            }
            return WitlyRecoveryCode(rawValue: value)
        case errSecItemNotFound:
            return nil
        default:
            throw WitlyRecoveryCodeStoreError.readFailed
        }
    }
    
    private func query(for account: WitlyCanonicalAccount) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.canonicalKey
        ]
    }
}
