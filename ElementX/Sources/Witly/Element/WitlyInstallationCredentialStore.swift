//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
@preconcurrency import KeychainAccess

/// A single device-local installation secret: `WitlyInstallationCredentialStore.byteCount`
/// cryptographically random bytes, sent to the backend as proof of *this specific installation*
/// when requesting a per-device Matrix session (`POST /provision/installation-sessions`).
///
/// `description`/`debugDescription` are redacted so an accidental `print`/string-interpolation into
/// a log line can never leak the raw bytes — mirrors the `CustomStringConvertible` convention this
/// repo requires for secret-carrying types.
nonisolated struct WitlyInstallationSecret: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    let rawValue: Data
    
    /// Base64url (RFC 4648 §5), no padding — the exact wire format `installation_secret` expects.
    var base64URLEncoded: String {
        rawValue.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    
    var description: String {
        "WitlyInstallationSecret(redacted)"
    }
    
    var debugDescription: String {
        description
    }
}

/// Thrown by `WitlyInstallationCredentialStore` on a genuine Keychain read/write failure — never
/// carries the underlying `Error`/secret bytes, so a caller can only ever log "persistence failed",
/// not any detail that could leak the secret.
nonisolated enum WitlyInstallationCredentialStoreError: Error, Sendable {
    case readFailed
    case writeFailed
}

/// Persists a `WitlyInstallationSecret` per Supabase account, scoped to this device install only.
///
/// **Device-local and non-synchronizable by construction** (`.synchronizable(false)`, which is also
/// this Keychain library's own default — set explicitly here so the intent can never silently regress):
/// this secret identifies *this specific installation*. Letting it sync via iCloud Keychain would
/// let two of a user's devices end up sharing the same installation identity, which defeats the
/// entire point of per-device Matrix sessions. It is never written anywhere else (no `UserDefaults`,
/// no file outside the Keychain, no iCloud key-value store).
///
/// Keyed by Supabase user ID so the secret is **stable across relaunches/re-onboarding for the same
/// account on this install**, while a different Supabase account signing in on the same device gets
/// its own independent secret — accounts on a shared device never see or reuse each other's secret.
///
/// There is no legacy/shared fallback: a secret is generated and persisted the first time it's
/// needed for a given account, and `installation_secret` is never anything but a freshly- or
/// previously-generated per-install value. Never logged — see `WitlyInstallationSecret`.
struct WitlyInstallationCredentialStore {
    /// `POST /provision/installation-sessions`'s agreed `installation_secret` length: 32 random
    /// bytes (256 bits) before base64url encoding.
    static let byteCount = 32
    
    private let keychain: Keychain
    /// Injectable so tests can supply deterministic bytes without touching Security.framework.
    /// Reuses the same injectable randomness abstraction as `WitlySessionRestorer`'s crypto
    /// passphrase generation (`EncryptionKeyProviderProtocol`/`SymmetricKey(size: .bits256)`),
    /// which already yields exactly 32 bytes of `SecRandomCopyBytes`-backed randomness.
    private let randomBytesProvider: EncryptionKeyProviderProtocol
    
    init(keychainService: String = "\(InfoPlistReader.main.baseBundleIdentifier).witly.installationCredential",
         randomBytesProvider: EncryptionKeyProviderProtocol = EncryptionKeyProvider()) {
        keychain = Keychain(service: keychainService)
            .accessibility(.afterFirstUnlockThisDeviceOnly)
            .synchronizable(false)
        self.randomBytesProvider = randomBytesProvider
    }
    
    /// The persisted secret for `supabaseUserID`, generating and persisting a new cryptographically
    /// random one on first use for this (install, account) pair. Stable thereafter.
    ///
    /// Throws on a genuine Keychain read/write failure rather than silently generating and
    /// returning a fresh, unpersisted secret — a caller must never send the backend a secret this
    /// install can't reliably read back next time.
    func secret(forSupabaseUserID supabaseUserID: String) throws -> WitlyInstallationSecret {
        if let data = try keychain.getData(supabaseUserID) {
            guard data.count == Self.byteCount else { throw WitlyInstallationCredentialStoreError.readFailed }
            return WitlyInstallationSecret(rawValue: data)
        }
        
        let generated = WitlyInstallationSecret(rawValue: randomBytesProvider.generateKey())
        guard generated.rawValue.count == Self.byteCount else { throw WitlyInstallationCredentialStoreError.writeFailed }
        try keychain.set(generated.rawValue, key: supabaseUserID)
        return generated
    }
    
    /// The persisted secret for `supabaseUserID`, or nil if there is none. It never makes one: a new one would be of another device.
    func savedSecret(forSupabaseUserID supabaseUserID: String) throws -> WitlyInstallationSecret? {
        guard let data = try keychain.getData(supabaseUserID), data.count == Self.byteCount else { return nil }
        return WitlyInstallationSecret(rawValue: data)
    }
    
    /// Removes the persisted secret for `supabaseUserID` on this install only — e.g. signing that
    /// account out of this device. Never touches any other account's secret.
    func clear(forSupabaseUserID supabaseUserID: String) {
        try? keychain.remove(supabaseUserID)
    }
}
