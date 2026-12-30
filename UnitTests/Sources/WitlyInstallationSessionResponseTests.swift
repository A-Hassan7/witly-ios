//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// `is_first_install` is an additive field on `POST /provision/installation-sessions`'s response —
/// these tests pin the decode contract so the P0 fields (and any response that simply omits the
/// new field, e.g. an older/mocked backend) never fail to decode, and so the new field defaults to
/// the conservative `false` rather than ever being silently treated as `true`.
struct WitlyInstallationSessionResponseTests {
    private func decode(_ json: String) throws -> InstallationSessionResponse {
        try JSONDecoder().decode(InstallationSessionResponse.self, from: Data(json.utf8))
    }
    
    @Test
    func missingIsFirstInstallDecodesAsFalse() throws {
        let response = try decode("""
        {
            "homeserver_url": "https://example.com",
            "matrix_user_id": "@user:example.com",
            "matrix_access_token": "token",
            "matrix_device_id": "device"
        }
        """)
        
        #expect(response.isFirstInstall == false)
    }
    
    @Test
    func explicitFalseIsFirstInstallDecodesAsFalse() throws {
        let response = try decode("""
        {
            "homeserver_url": "https://example.com",
            "matrix_user_id": "@user:example.com",
            "matrix_access_token": "token",
            "matrix_device_id": "device",
            "is_first_install": false
        }
        """)
        
        #expect(response.isFirstInstall == false)
    }
    
    @Test
    func explicitTrueIsFirstInstallDecodesAsTrue() throws {
        let response = try decode("""
        {
            "homeserver_url": "https://example.com",
            "matrix_user_id": "@user:example.com",
            "matrix_access_token": "token",
            "matrix_device_id": "device",
            "is_first_install": true
        }
        """)
        
        #expect(response.isFirstInstall == true)
    }
}

/// Bridges reject new encryption keys under a device ID they already know, so a sign-in that has to
/// create new keys must also get a new device ID.
struct WitlyInstallationSessionProvisioningTests {
    private let supabaseUserID = UUID().uuidString
    private let credentialStore = WitlyInstallationCredentialStore(keychainService: "tests.\(UUID().uuidString)")
    private let cryptoIdentityStore = WitlyCryptoIdentityStore(keychainService: "tests.\(UUID().uuidString)")
    
    @Test
    func signingInAgainAfterTheCryptoStoreWasDeletedGetsANewDevice() async throws {
        var endedDeviceIDs = [String]()
        let provisioning = makeProvisioning(endSession: { endedDeviceIDs.append($0.deviceID) })
        let first = try await provisioning.provisionInstallationSession(supabaseUserID: supabaseUserID)
        let directories = try createCryptoStore(deviceID: first.deviceID)
        
        // Logging out deletes the files and leaves the Keychain items.
        try directories.delete()
        
        let second = try await provisioning.provisionInstallationSession(supabaseUserID: supabaseUserID)
        #expect(second.deviceID != first.deviceID)
        #expect(endedDeviceIDs == [first.deviceID])
        #expect(!cryptoIdentityStore.hasLostIdentity(deviceID: first.deviceID), "nothing is left of the old device")
        
        // The new device is then kept.
        let secondDirectories = try createCryptoStore(deviceID: second.deviceID)
        defer { try? secondDirectories.delete() }
        let third = try await provisioning.provisionInstallationSession(supabaseUserID: supabaseUserID)
        #expect(third.deviceID == second.deviceID)
        #expect(endedDeviceIDs == [first.deviceID])
    }
    
    @Test
    func aRetryBeforeAnyKeysExistKeepsTheDevice() async throws {
        let provisioning = makeProvisioning()
        let first = try await provisioning.provisionInstallationSession(supabaseUserID: supabaseUserID)
        let retry = try await provisioning.provisionInstallationSession(supabaseUserID: supabaseUserID)
        #expect(retry.deviceID == first.deviceID)
    }
    
    @Test
    func aDeviceIDThatDoesNotChangeFailsInsteadOfReusingTheDevice() async throws {
        let provisioning = makeProvisioning(deviceID: { _ in "fixed" })
        try createCryptoStore(deviceID: "fixed").delete()
        
        await #expect(throws: WitlyInstallationSessionError.self) {
            _ = try await provisioning.provisionInstallationSession(supabaseUserID: supabaseUserID)
        }
    }
    
    /// Until Element X 26.12 the key was a Base64 `String`. Reading it wrongly would lock users out of their messages.
    @Test
    func aKeyThatAnEarlierVersionStoredIsReadUnchanged() throws {
        struct EarlierIdentity: Codable {
            let sessionDirectories: SessionDirectories
            let passphrase: String
        }
        let key = EncryptionKeyProvider().generateKey()
        let earlier = EarlierIdentity(sessionDirectories: SessionDirectories(), passphrase: key.base64EncodedString())
        
        let identity = try JSONDecoder().decode(WitlyCryptoIdentity.self, from: JSONEncoder().encode(earlier))
        #expect(identity.passphrase == key)
        // An earlier version can read what this one writes too.
        #expect(try JSONDecoder().decode(EarlierIdentity.self, from: JSONEncoder().encode(identity)).passphrase == earlier.passphrase)
    }
    
    // MARK: - Helpers
    
    /// Like the backend, derives the device ID from the secret.
    private func makeProvisioning(deviceID: @escaping (WitlyInstallationSecret) -> String = { "inst\($0.base64URLEncoded)" },
                                  endSession: @escaping WitlyInstallationSessionProvisioning.SessionEnd = { _ in }) -> WitlyInstallationSessionProvisioning {
        WitlyInstallationSessionProvisioning(requestSession: { secret in
            InstallationSessionResponse(homeserverUrl: "https://example.com",
                                        matrixUserId: "@user:example.com",
                                        matrixAccessToken: "token",
                                        matrixDeviceId: deviceID(secret))
        }, endSession: endSession, credentialStore: credentialStore, cryptoIdentityStore: cryptoIdentityStore)
    }
    
    /// What `WitlySessionRestorer` and the SDK leave behind after a successful sign-in.
    private func createCryptoStore(deviceID: String) throws -> SessionDirectories {
        let directories = SessionDirectories()
        try FileManager.default.createDirectory(at: directories.dataDirectory, withIntermediateDirectories: true)
        try Data().write(to: directories.dataDirectory.appending(component: "matrix-sdk-crypto.sqlite3"))
        cryptoIdentityStore.save(WitlyCryptoIdentity(sessionDirectories: directories, passphrase: Data("test".utf8)), deviceID: deviceID)
        return directories
    }
}
