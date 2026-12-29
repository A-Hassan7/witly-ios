//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import Synchronization
import Testing

/// Every name and key is invented.
nonisolated struct WitlyOwnKeysTests {
    private static let user = "@ada:one.example.com"
    private static let notFound = (404, #"{"errcode":"M_NOT_FOUND","error":"Data not found."}"#)
    private static let mine = backup(by: "FIRST")
    
    @Test(arguments: [true, false])
    func theOwnIdentityWithABackupMadeByThisDeviceIsCurrent(isBackupEnabled: Bool) async {
        #expect(await areCurrent(isBackupEnabled: isBackupEnabled, identity: Self.identity("mine"), backup: Self.mine))
    }
    
    enum Change: CaseIterable {
        case reset, resetWithoutABackupYet, resetAndThisPhoneMadeTheBackupAfterwards, anotherBackup, recoverySwitchedOff
    }
    
    @Test(arguments: Change.allCases, [true, false])
    func whatAnotherPhoneChangedIsNoticed(change: Change, isBackupEnabled: Bool) async {
        let backup = switch change {
        case .reset, .anotherBackup: Self.backup(by: "SECOND")
        case .resetAndThisPhoneMadeTheBackupAfterwards: Self.mine
        case .resetWithoutABackupYet, .recoverySwitchedOff: Self.notFound
        }
        let isIdentityMine = change == .anotherBackup || change == .recoverySwitchedOff
        #expect(await !areCurrent(isBackupEnabled: isBackupEnabled, identity: Self.identity(isIdentityMine ? "mine" : "other"), backup: backup,
                                  setting: (200, #"{"enabled":\#(change != .recoverySwitchedOff)}"#)))
    }
    
    @Test(arguments: [notFound, (200, #"{"enabled":true}"#)])
    func aBackupThatWasNeverMadeIsNoObstacle(setting: (Int, String)) async {
        #expect(await areCurrent(isBackupEnabled: false, identity: Self.identity("mine"), backup: Self.notFound, setting: setting))
        #expect(await !areCurrent(isBackupEnabled: true, identity: Self.identity("mine"), backup: Self.notFound, setting: setting),
                "Somebody deleted the one that the phone remembers.")
    }
    
    @Test(arguments: [(0, ""), (200, ""), (200, "{}"), (404, "{}"), (404, #"{"errcode":"M_UNRECOGNIZED"}"#), (502, notFound.1)])
    func anUnclearAnswerCountsAsNotCurrent(answer: (Int, String)) async {
        #expect(await !areCurrent(isBackupEnabled: true, identity: answer, backup: Self.mine))
        #expect(await !areCurrent(isBackupEnabled: true, identity: Self.identity("mine"), backup: answer))
        #expect(await !areCurrent(isBackupEnabled: false, identity: Self.identity("mine"), backup: Self.notFound, setting: answer))
    }
    
    @Test
    func aPhoneWithoutAnIdentityAsksNothing() async {
        #expect(await !areCurrent(masterKey: nil, isBackupEnabled: true, identity: Self.identity("mine"), backup: Self.mine))
    }
    
    // MARK: - Private
    
    private static func identity(_ masterKey: String) -> (Int, String) {
        (200, #"{"device_keys":{},"master_keys":{"\#(user)":{"keys":{"ed25519:\#(masterKey)":"\#(masterKey)"},"usage":["master"]}}}"#)
    }
    
    private static func backup(by deviceID: String) -> (Int, String) {
        (200, #"{"version":"1","count":0,"auth_data":{"public_key":"x","signatures":{"\#(user)":{"ed25519:\#(deviceID)":"x","ed25519:mine":"x"}}}}"#)
    }
    
    /// Status 0 stands for a connection that broke off.
    private func areCurrent(masterKey: String? = "mine", isBackupEnabled: Bool, identity: (Int, String), backup: (Int, String),
                            setting: (Int, String) = (200, #"{"enabled":true}"#)) async -> Bool {
        let ownKeys = WitlyOwnKeys { request in
            let url = try #require(request.url)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
            #expect(masterKey != nil)
            let (status, body) = switch url.path(percentEncoded: false) {
            case "/_matrix/client/v3/keys/query": identity
            case "/_matrix/client/v3/room_keys/version": backup
            case "/_matrix/client/v3/user/\(Self.user)/account_data/m.key_backup": setting
            default: (500, "")
            }
            guard status != 0 else { throw URLError(.networkConnectionLost) }
            return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
        }
        let session = Session(accessToken: "invented-token", refreshToken: nil, userId: Self.user, deviceId: "FIRST",
                              homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .native)
        return await ownKeys.areCurrent(for: session, phone: .init(masterKey: masterKey, isBackupEnabled: isBackupEnabled))
    }
}
