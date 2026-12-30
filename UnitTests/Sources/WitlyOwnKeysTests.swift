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
    private static let mine = backup(signedBy: ["FIRST", "mine"])
    
    @Test
    func theOwnIdentityWithABackupMadeByThisDeviceIsCurrent() async {
        #expect(await ownKeys(backup: Self.mine).areCurrent(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys(backup: Self.mine).isBackupToBeMade(for: Self.session, masterKey: "mine"))
    }
    
    enum Change: CaseIterable {
        case reset, resetWithoutABackupYet, resetAndThisPhoneMadeTheBackupAfterwards, anotherBackup, recoverySwitchedOff
        /// The homeserver still has the old identity, and this phone made a backup without its keys, or with those of the new one.
        case unfinishedResetOnThisPhone, unfinishedResetOnThisPhoneWithNewKeys
    }
    
    @Test(arguments: Change.allCases)
    func whatChangedMeanwhileIsNoticed(change: Change) async {
        let backup = switch change {
        case .reset: Self.backup(signedBy: ["SECOND", "other"])
        case .anotherBackup: Self.backup(signedBy: ["SECOND", "mine"])
        case .resetAndThisPhoneMadeTheBackupAfterwards: Self.mine
        case .unfinishedResetOnThisPhone: Self.backup(signedBy: ["FIRST"])
        case .unfinishedResetOnThisPhoneWithNewKeys: Self.backup(signedBy: ["FIRST", "new"])
        case .resetWithoutABackupYet, .recoverySwitchedOff: Self.notFound
        }
        let isReset = [.reset, .resetWithoutABackupYet, .resetAndThisPhoneMadeTheBackupAfterwards].contains(change)
        let ownKeys = ownKeys(identity: Self.identity(isReset ? "other" : "mine"), backup: backup,
                              setting: (200, #"{"enabled":\#(change != .recoverySwitchedOff)}"#))
        #expect(await !ownKeys.areCurrent(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys.isBackupToBeMade(for: Self.session, masterKey: "mine"))
    }
    
    @Test(arguments: [notFound, (200, #"{"enabled":true}"#)])
    func aBackupThatWasNeverMadeHasToBeMadeFirst(setting: (Int, String)) async {
        #expect(await ownKeys(backup: Self.notFound, setting: setting).isBackupToBeMade(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys(backup: Self.notFound, setting: setting).areCurrent(for: Self.session, masterKey: "mine"))
    }
    
    @Test(arguments: [(0, ""), (200, ""), (200, "{}"), (404, "{}"), (404, #"{"errcode":"M_UNRECOGNIZED"}"#), (502, notFound.1)])
    func anUnclearAnswerChangesNothing(answer: (Int, String)) async {
        #expect(await !ownKeys(identity: answer, backup: Self.mine).areCurrent(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys(backup: answer).areCurrent(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys(identity: answer, backup: Self.notFound).isBackupToBeMade(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys(backup: answer).isBackupToBeMade(for: Self.session, masterKey: "mine"))
        #expect(await !ownKeys(backup: Self.notFound, setting: answer).isBackupToBeMade(for: Self.session, masterKey: "mine"))
    }
    
    @Test(arguments: [(200, #"{"device_keys":{"\#(user)":{"FIRST":{}}}}"#), (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}},"master_keys":{}}"#)])
    func anAccountWithoutAnIdentityIsNoticed(answer: (Int, String)) async {
        #expect(await ownKeys(identity: answer, backup: Self.mine).isIdentityMissing(for: Self.session))
    }
    
    /// Also an answer without this device, as the homeserver leaves out what it can't look up.
    @Test(arguments: [(0, ""), (200, ""), (200, "{}"), (200, #"{"device_keys":{}}"#), (200, #"{"device_keys":{"\#(user)":{"SECOND":{}}}}"#), (404, notFound.1), (502, notFound.1),
                      (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}},"master_keys":{"\#(user)":{}}}"#), identity("mine"), identity("other")])
    func anIdentityOrAnUnclearAnswerIsNotAMissingOne(answer: (Int, String)) async {
        #expect(await !ownKeys(identity: answer, backup: Self.mine).isIdentityMissing(for: Self.session))
    }
    
    @Test
    func theOriginOfTheBackupIsTold() async {
        // Without a number it may hold some.
        for (count, isEmpty) in [(#""count":0,"#, true), (#""count":1,"#, false), ("", false)] {
            let backup = (200, #"{\#(count)"auth_data":{"signatures":{"\#(Self.user)":{"ed25519:FIRST":"x"}}}}"#)
            #expect(await ownKeys(backup: backup).backupOrigin(for: Self.session) == .thisDevice(isEmpty: isEmpty))
        }
        #expect(await ownKeys(backup: Self.backup(signedBy: ["SECOND"])).backupOrigin(for: Self.session) == .elsewhere)
        #expect(await ownKeys(backup: Self.notFound).backupOrigin(for: Self.session) == .noBackup)
        #expect(await ownKeys(backup: (200, "{}")).backupOrigin(for: Self.session) == nil)
        #expect(await ownKeys(backup: (502, "")).backupOrigin(for: Self.session) == nil)
    }
    
    @Test
    func aPhoneWithoutAnIdentityAsksNothing() async {
        let ownKeys = WitlyOwnKeys { _ in
            Issue.record("Nothing has to be asked")
            throw URLError(.unknown)
        }
        #expect(await !ownKeys.areCurrent(for: Self.session, masterKey: nil))
        #expect(await !ownKeys.isBackupToBeMade(for: Self.session, masterKey: nil))
    }
    
    // MARK: - Private
    
    private static var session: Session {
        Session(accessToken: "invented-token", refreshToken: nil, userId: user, deviceId: "FIRST",
                homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .native)
    }
    
    private static func identity(_ masterKey: String) -> (Int, String) {
        (200, #"{"device_keys":{},"master_keys":{"\#(user)":{"keys":{"ed25519:\#(masterKey)":"\#(masterKey)"},"usage":["master"]}}}"#)
    }
    
    private static func backup(signedBy keys: [String]) -> (Int, String) {
        let signatures = keys.map { #""ed25519:\#($0)":"x""# }.joined(separator: ",")
        return (200, #"{"version":"1","count":0,"auth_data":{"public_key":"x","signatures":{"\#(user)":{\#(signatures)}}}}"#)
    }
    
    /// Status 0 stands for a connection that broke off.
    private func ownKeys(identity: (Int, String) = Self.identity("mine"), backup: (Int, String),
                         setting: (Int, String) = (200, #"{"enabled":true}"#)) -> WitlyOwnKeys {
        WitlyOwnKeys { request in
            let url = try #require(request.url)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
            let (status, body) = switch url.path(percentEncoded: false) {
            case "/_matrix/client/v3/keys/query": identity
            case "/_matrix/client/v3/room_keys/version": backup
            case "/_matrix/client/v3/user/\(Self.user)/account_data/m.key_backup": setting
            default: (500, "")
            }
            guard status != 0 else { throw URLError(.networkConnectionLost) }
            return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
        }
    }
}
