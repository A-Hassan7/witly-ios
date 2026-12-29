//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import Synchronization
import Testing

private nonisolated let user = "@ada:one.example.com"
private nonisolated let notFound = (404, #"{"errcode":"M_NOT_FOUND","error":"Data not found."}"#)

private nonisolated var session: Session {
    Session(accessToken: "invented-token", refreshToken: nil, userId: user, deviceId: "FIRST",
            homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .native)
}

private nonisolated func identity(_ masterKey: String) -> (Int, String) {
    (200, #"{"device_keys":{},"master_keys":{"\#(user)":{"keys":{"ed25519:\#(masterKey)":"\#(masterKey)"},"usage":["master"]}}}"#)
}

private nonisolated func backup(signedBy keys: [String], version: String = "7", count: String = "0") -> (Int, String) {
    let signatures = keys.map { #""ed25519:\#($0)":"x""# }.joined(separator: ",")
    return (200, #"{"version":"\#(version)","count":\#(count),"auth_data":{"public_key":"x","signatures":{"\#(user)":{\#(signatures)}}}}"#)
}

private nonisolated let mine = backup(signedBy: ["FIRST", "mine"])

/// Every name and key is invented.
nonisolated struct WitlyOwnKeysTests {
    @Test
    func theOwnIdentityWithABackupMadeByThisDeviceIsCurrent() async {
        #expect(await ownKeys(backup: mine).areCurrent(for: session, masterKey: "mine"))
        #expect(await !ownKeys(backup: mine).isBackupToBeMade(for: session, masterKey: "mine"))
    }
    
    enum Change: CaseIterable {
        case reset, resetWithoutABackupYet, resetAndThisPhoneMadeTheBackupAfterwards, anotherBackup, recoverySwitchedOff
        /// The homeserver still has the old identity, and this phone made a backup without its keys, or with those of the new one.
        case unfinishedResetOnThisPhone, unfinishedResetOnThisPhoneWithNewKeys
    }
    
    @Test(arguments: Change.allCases)
    func whatChangedMeanwhileIsNoticed(change: Change) async {
        let backup = switch change {
        case .reset: backup(signedBy: ["SECOND", "other"])
        case .anotherBackup: backup(signedBy: ["SECOND", "mine"])
        case .resetAndThisPhoneMadeTheBackupAfterwards: mine
        case .unfinishedResetOnThisPhone: backup(signedBy: ["FIRST"])
        case .unfinishedResetOnThisPhoneWithNewKeys: backup(signedBy: ["FIRST", "new"])
        case .resetWithoutABackupYet, .recoverySwitchedOff: notFound
        }
        let isReset = [.reset, .resetWithoutABackupYet, .resetAndThisPhoneMadeTheBackupAfterwards].contains(change)
        let ownKeys = ownKeys(identity: identity(isReset ? "other" : "mine"), backup: backup,
                              setting: (200, #"{"enabled":\#(change != .recoverySwitchedOff)}"#))
        #expect(await !ownKeys.areCurrent(for: session, masterKey: "mine"))
        #expect(await !ownKeys.isBackupToBeMade(for: session, masterKey: "mine"))
    }
    
    @Test(arguments: [notFound, (200, #"{"enabled":true}"#)])
    func aBackupThatWasNeverMadeHasToBeMadeFirst(setting: (Int, String)) async {
        #expect(await ownKeys(backup: notFound, setting: setting).isBackupToBeMade(for: session, masterKey: "mine"))
        #expect(await !ownKeys(backup: notFound, setting: setting).areCurrent(for: session, masterKey: "mine"))
    }
    
    @Test(arguments: [(0, ""), (200, ""), (200, "{}"), (404, "{}"), (404, #"{"errcode":"M_UNRECOGNIZED"}"#), (502, notFound.1)])
    func anUnclearAnswerChangesNothing(answer: (Int, String)) async {
        #expect(await !ownKeys(identity: answer, backup: mine).areCurrent(for: session, masterKey: "mine"))
        #expect(await !ownKeys(backup: answer).areCurrent(for: session, masterKey: "mine"))
        #expect(await !ownKeys(identity: answer, backup: notFound).isBackupToBeMade(for: session, masterKey: "mine"))
        #expect(await !ownKeys(backup: answer).isBackupToBeMade(for: session, masterKey: "mine"))
        #expect(await !ownKeys(backup: notFound, setting: answer).isBackupToBeMade(for: session, masterKey: "mine"))
    }
    
    @Test
    func aPhoneWithoutAnIdentityAsksNothing() async {
        let ownKeys = WitlyOwnKeys { _ in
            Issue.record("Nothing has to be asked")
            throw URLError(.unknown)
        }
        #expect(await !ownKeys.areCurrent(for: session, masterKey: nil))
        #expect(await !ownKeys.isBackupToBeMade(for: session, masterKey: nil))
    }
    
    // MARK: An empty backup that nobody can open
    
    @Test
    func aLockedEmptyBackupIsDeleted() async {
        let server = BackupServer()
        #expect(await server.deleteLockedEmptyBackup())
        #expect(server.deleted == ["7"])
    }
    
    @Test(arguments: BackupServer.Obstacle.allCases)
    func oneFailedCheckKeepsTheBackup(obstacle: BackupServer.Obstacle) async {
        let server = BackupServer(obstacle)
        #expect(await !server.deleteLockedEmptyBackup())
        #expect(server.deleted.isEmpty)
    }
    
    @Test
    func aDeletionThatTheHomeserverRefusesIsNoDeletion() async {
        #expect(await !BackupServer(isRefusing: true).deleteLockedEmptyBackup())
    }
    
    final class BackupServer: Sendable {
        enum Obstacle: CaseIterable {
            case hasKeys, saysNoCount, countIsUnclear, madeByAnotherDevice, madeWithoutTheIdentity, unsigned
            case noAnswerAboutTheBackup, brokenAnswerAboutTheBackup, noBackup
            case anotherIdentity, noAnswerAboutTheIdentity
            case defaultKeyOrNoAnswerAboutIt
            case phoneHasTheKey, phoneHasNoIdentity
            /// Not yet at the first look, only right before the deletion.
            case hasKeysByNow, replacedByNow, noAnswerByNow, phoneHasTheKeyByNow
        }
        
        private struct State {
            var deleted = [String]()
            var looks = 0
            var phoneLooks = 0
        }
        
        let obstacle: Obstacle?
        let isRefusing: Bool
        private let state = Mutex(State())
        
        init(_ obstacle: Obstacle? = nil, isRefusing: Bool = false) {
            self.obstacle = obstacle
            self.isRefusing = isRefusing
        }
        
        var deleted: [String] {
            state.withLock { $0.deleted }
        }
        
        func deleteLockedEmptyBackup() async -> Bool {
            await WitlyOwnKeys(send: answer).deleteLockedEmptyBackup(for: session, masterKey: obstacle == .phoneHasNoIdentity ? nil : "mine",
                                                                     isBackupMissing: {
                                                                         let isLater = self.state.withLock {
                                                                             $0.phoneLooks += 1
                                                                             return $0.phoneLooks > 1
                                                                         }
                                                                         return self.obstacle != .phoneHasTheKey
                                                                             && !(isLater && self.obstacle == .phoneHasTheKeyByNow)
                                                                     }, hasNoDefaultKey: { self.obstacle != .defaultKeyOrNoAnswerAboutIt })
        }
        
        private func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
            let url = try #require(request.url)
            let (status, body): (Int, String)
            if request.httpMethod == "DELETE" {
                state.withLock { $0.deleted.append(url.lastPathComponent) }
                (status, body) = isRefusing ? (500, "{}") : (200, "{}")
            } else if url.lastPathComponent == "query" {
                (status, body) = obstacle == .noAnswerAboutTheIdentity ? (502, "") : identity(obstacle == .anotherIdentity ? "other" : "mine")
            } else {
                let isLater = state.withLock {
                    $0.looks += 1
                    return $0.looks > 1
                }
                (status, body) = answerAboutTheBackup(isLater: isLater)
            }
            return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
        }
        
        private func answerAboutTheBackup(isLater: Bool) -> (Int, String) {
            switch obstacle {
            case .hasKeys: backup(signedBy: ["FIRST", "mine"], count: "1")
            case .saysNoCount: backup(signedBy: ["FIRST", "mine"], count: "null")
            case .countIsUnclear: backup(signedBy: ["FIRST", "mine"], count: #""0""#)
            case .madeByAnotherDevice: backup(signedBy: ["SECOND", "mine"])
            case .madeWithoutTheIdentity: backup(signedBy: ["FIRST"])
            case .unsigned: backup(signedBy: [])
            case .noAnswerAboutTheBackup: (502, "")
            case .brokenAnswerAboutTheBackup: (200, "{")
            case .noBackup: notFound
            case .hasKeysByNow where isLater: backup(signedBy: ["FIRST", "mine"], count: "1")
            case .replacedByNow where isLater: backup(signedBy: ["FIRST", "mine"], version: "8")
            case .noAnswerByNow where isLater: (502, "")
            default: backup(signedBy: ["FIRST", "mine"])
            }
        }
    }
    
    // MARK: - Private
    
    /// Status 0 stands for a connection that broke off.
    private func ownKeys(identity: (Int, String) = identity("mine"), backup: (Int, String),
                         setting: (Int, String) = (200, #"{"enabled":true}"#)) -> WitlyOwnKeys {
        WitlyOwnKeys { request in
            let url = try #require(request.url)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
            let (status, body) = switch url.path(percentEncoded: false) {
            case "/_matrix/client/v3/keys/query": identity
            case "/_matrix/client/v3/room_keys/version": backup
            case "/_matrix/client/v3/user/\(user)/account_data/m.key_backup": setting
            default: (500, "")
            }
            guard status != 0 else { throw URLError(.networkConnectionLost) }
            return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
        }
    }
}
