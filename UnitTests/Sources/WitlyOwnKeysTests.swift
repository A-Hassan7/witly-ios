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
            homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
}

private nonisolated func identity(_ masterKey: String) -> (Int, String) {
    (200, #"{"device_keys":{},"master_keys":{"\#(user)":{"keys":{"ed25519:\#(masterKey)":"\#(masterKey)"},"usage":["master"]}}}"#)
}

private nonisolated func backup(signedBy keys: [String], version: String = "7", count: String = "0") -> (Int, String) {
    let signatures = keys.map { #""ed25519:\#($0)":"x""# }.joined(separator: ",")
    return (200, #"{"version":"\#(version)","count":\#(count),"auth_data":{"public_key":"x","signatures":{"\#(user)":{\#(signatures)}}}}"#)
}

/// - Parameter devices: With the keys that have signed each.
private nonisolated func accountKeys(devices: [String: [String]], identitySigners: [String] = []) -> (Int, String) {
    func signatures(_ signers: [String]) -> String {
        #""signatures":{"\#(user)":{\#(signers.map { #""ed25519:\#($0)":"x""# }.joined(separator: ","))}}"#
    }
    let devices = devices.map { #""\#($0)":{\#(signatures($1))}"# }.joined(separator: ",")
    let identity = #"{"keys":{"ed25519:mine":"mine"},\#(signatures(identitySigners))}"#
    return (200, #"{"device_keys":{"\#(user)":{\#(devices)}},"master_keys":{"\#(user)":\#(identity)},"self_signing_keys":{"\#(user)":{"keys":{"ed25519:signing":"signing"}}}}"#)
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
    
    @Test(arguments: [(200, #"{"device_keys":{"\#(user)":{"FIRST":{}}}}"#), (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}},"master_keys":{}}"#)])
    func anAccountWithoutAnIdentityIsNoticed(answer: (Int, String)) async {
        #expect(await ownKeys(identity: answer, backup: mine).isIdentityMissing(for: session))
    }
    
    /// Also an answer without this device, as the homeserver leaves out what it can't look up.
    @Test(arguments: [(0, ""), (200, ""), (200, "{}"), (200, #"{"device_keys":{}}"#), (200, #"{"device_keys":{"\#(user)":{"SECOND":{}}}}"#), (404, notFound.1), (502, notFound.1),
                      (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}},"master_keys":{"\#(user)":{}}}"#),
                      (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}},"self_signing_keys":{"\#(user)":{}}}"#),
                      (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}},"user_signing_keys":{"\#(user)":{}}}"#), identity("mine"), identity("other")])
    func anIdentityOrAnUnclearAnswerIsNotAMissingOne(answer: (Int, String)) async {
        #expect(await !ownKeys(identity: answer, backup: mine).isIdentityMissing(for: session))
    }
    
    @Test(arguments: [("mine", "FIRST", "signing", #""ed25519:FIRST":"x""#, true),
                      ("mine", "FIRST", "signing", #""ed25519:FIRST":"x","ed25519:older":"x""#, true),
                      ("mine", "FIRST", "signing", #""ed25519:FIRST":"x","ed25519:signing":"x""#, false),
                      ("mine", "FIRST", "signing", "", false),
                      ("mine", "FIRST", nil, #""ed25519:FIRST":"x""#, false),
                      ("mine", "SECOND", "signing", #""ed25519:SECOND":"x""#, false),
                      ("other", "FIRST", "signing", #""ed25519:FIRST":"x""#, false)])
    func aDeviceThatItsIdentityHasNotSignedIsNoticed(master: String, device: String, signingKey: String?, signatures: String, isMissing: Bool) async {
        let signing = signingKey.map { #","self_signing_keys":{"\#(user)":{"keys":{"ed25519:\#($0)":"\#($0)"}}}"# } ?? ""
        let answer = (200, #"{"device_keys":{"\#(user)":{"\#(device)":{"signatures":{"\#(user)":{\#(signatures)}}}}},"master_keys":{"\#(user)":{"keys":{"ed25519:x":"\#(master)"}}}\#(signing)}"#)
        #expect(await ownKeys(identity: answer, backup: mine).isSignatureMissing(for: session, masterKey: "mine") == isMissing)
    }
    
    @Test(arguments: [(0, ""), (200, ""), (200, "{}"), (404, notFound.1), (502, notFound.1), identity("mine")])
    func anUnclearAnswerIsNotAMissingSignature(answer: (Int, String)) async {
        #expect(await !ownKeys(identity: answer, backup: mine).isSignatureMissing(for: session, masterKey: "mine"))
    }
    
    // MARK: Another device to confirm with
    
    /// The devices beside this one, with the keys that have signed each.
    @Test(arguments: [([:], WitlyOwnKeys.OtherDevices.noneConfirmed),
                      (["SECOND": ["SECOND"]], .noneConfirmed),
                      (["SECOND": ["SECOND", "older"]], .noneConfirmed),
                      (["WITLYAIAB12CD34EF": ["WITLYAIAB12CD34EF", "signing"]], .noneConfirmed),
                      (["SECOND": ["SECOND", "signing"]], .oneConfirmed),
                      (["SECOND": ["SECOND"], "THIRD": ["THIRD", "signing"]], .oneConfirmed)] as [([String: [String]], WitlyOwnKeys.OtherDevices)])
    func onlyAnotherDeviceThatTheIdentityHasSignedCounts(others: [String: [String]], outcome: WitlyOwnKeys.OtherDevices) async {
        let answer = accountKeys(devices: others.merging(["FIRST": ["FIRST"]]) { $1 })
        #expect(await ownKeys(identity: answer, backup: mine).otherDevices(for: session) == outcome)
    }
    
    /// Its own confirmation got lost at the sign-up, but it has the identity's keys.
    @Test
    func anotherDeviceThatMadeTheIdentityCounts() async {
        let devices = ["FIRST": ["FIRST"], "SECOND": ["SECOND"]]
        for (signers, outcome) in [(["SECOND"], WitlyOwnKeys.OtherDevices.oneConfirmed), (["GONE"], .noneConfirmed), (["mine"], .noneConfirmed)] {
            let answer = accountKeys(devices: devices, identitySigners: signers)
            #expect(await ownKeys(identity: answer, backup: mine).otherDevices(for: session) == outcome)
        }
    }
    
    /// The SDK may say so only later.
    @Test
    func aDeviceThatIsConfirmedItselfNeedsNoOther() async {
        let answer = accountKeys(devices: ["FIRST": ["FIRST", "signing"]], identitySigners: ["FIRST"])
        #expect(await ownKeys(identity: answer, backup: mine).otherDevices(for: session) == .notNeeded)
    }
    
    /// It may still finish, unless it has lost the identity's keys. Another device is better.
    @Test
    func aDeviceThatMadeTheIdentityWithoutBeingConfirmedIsTold() async {
        let alone = accountKeys(devices: ["FIRST": ["FIRST"], "SECOND": ["SECOND"]], identitySigners: ["FIRST"])
        #expect(await ownKeys(identity: alone, backup: mine).otherDevices(for: session) == .onlyThisOne)
        let withAnother = accountKeys(devices: ["FIRST": ["FIRST"], "SECOND": ["SECOND", "signing"]], identitySigners: ["FIRST"])
        #expect(await ownKeys(identity: withAnother, backup: mine).otherDevices(for: session) == .oneConfirmed)
    }
    
    @Test
    func whatTheHomeserverDoesNotSayAboutTheDevicesIsNoAnswer() async {
        for answer in [(0, ""), (200, ""), (200, "{}"), (404, notFound.1), (502, notFound.1)] {
            #expect(await ownKeys(identity: answer, backup: mine).otherDevices(for: session) == nil)
        }
        // It leaves out what it can't look up.
        for answer in [(200, #"{"device_keys":{}}"#), (200, #"{"device_keys":{"\#(user)":{"FIRST":{}}}}"#), identity("mine")] {
            #expect(await ownKeys(identity: answer, backup: mine).otherDevices(for: session) == .unclear)
        }
    }
    
    @Test
    func theOriginOfTheBackupIsTold() async {
        // Without a number it may hold some.
        for (count, isEmpty) in [(#""count":0,"#, true), (#""count":1,"#, false), ("", false)] {
            let backup = (200, #"{"version":"7",\#(count)"auth_data":{"signatures":{"\#(user)":{"ed25519:FIRST":"x"}}}}"#)
            #expect(await ownKeys(backup: backup).backupOrigin(for: session) == .thisDevice(version: "7", isEmpty: isEmpty))
        }
        #expect(await ownKeys(backup: backup(signedBy: ["SECOND"])).backupOrigin(for: session) == .elsewhere)
        #expect(await ownKeys(backup: notFound).backupOrigin(for: session) == .noBackup)
        #expect(await ownKeys(backup: (200, "{}")).backupOrigin(for: session) == nil)
        #expect(await ownKeys(backup: backup(signedBy: ["FIRST"], version: "7/../8")).backupOrigin(for: session) == nil)
        #expect(await ownKeys(backup: (502, "")).backupOrigin(for: session) == nil)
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
        #expect(await server.deleteLockedEmptyBackup() == .deleted)
        #expect(server.deleted == ["7"])
    }
    
    @Test(arguments: BackupServer.Obstacle.allCases)
    func oneFailedCheckKeepsTheBackup(obstacle: BackupServer.Obstacle) async {
        let server = BackupServer(obstacle)
        #expect(await server.deleteLockedEmptyBackup() == .notTried)
        #expect(server.deleted.isEmpty)
    }
    
    @Test(arguments: [500, 0])
    func aDeletionWithoutAClearAnswerIsUnconfirmed(status: Int) async {
        let server = BackupServer(deletionStatus: status)
        #expect(await server.deleteLockedEmptyBackup() == .unconfirmed)
        #expect(server.deleted == ["7"])
    }
    
    final class BackupServer: Sendable {
        enum Obstacle: CaseIterable {
            case hasKeys, saysNoCount, countIsUnclear, madeByAnotherDevice, madeWithoutTheIdentity, unsigned
            case noAnswerAboutTheBackup, brokenAnswerAboutTheBackup, noBackup, noVersion, unusableVersion
            case anotherIdentity, noAnswerAboutTheIdentity
            case defaultKeyOrNoAnswerAboutIt
            case phoneHasTheKey, phoneHasNoIdentity
            /// Not yet at the first look, only right before the deletion.
            case hasKeysByNow, replacedByNow, noAnswerByNow, unsignedByNow, phoneHasTheKeyByNow
            case anotherIdentityByNow, noAnswerAboutTheIdentityByNow, defaultKeyOrNoAnswerAboutItByNow
        }
        
        private struct State {
            var deleted = [String]()
            var looks = 0
            var phoneLooks = 0
            var identityLooks = 0
            var defaultKeyLooks = 0
        }
        
        let obstacle: Obstacle?
        /// Status 0 stands for a connection that broke off.
        let deletionStatus: Int
        private let state = Mutex(State())
        
        init(_ obstacle: Obstacle? = nil, deletionStatus: Int = 200) {
            self.obstacle = obstacle
            self.deletionStatus = deletionStatus
        }
        
        var deleted: [String] {
            state.withLock { $0.deleted }
        }
        
        func deleteLockedEmptyBackup() async -> WitlyOwnKeys.Deletion {
            await WitlyOwnKeys(send: answer).deleteLockedEmptyBackup(for: session, masterKey: obstacle == .phoneHasNoIdentity ? nil : "mine") {
                // Asked before and after each look.
                let isLast = self.count(\.phoneLooks) == 4
                return self.obstacle != .phoneHasTheKey && !(isLast && self.obstacle == .phoneHasTheKeyByNow)
            } hasNoDefaultKey: {
                let isLater = self.count(\.defaultKeyLooks) > 1
                return self.obstacle != .defaultKeyOrNoAnswerAboutIt && !(isLater && self.obstacle == .defaultKeyOrNoAnswerAboutItByNow)
            }
        }
        
        private func count(_ looks: WritableKeyPath<State, Int> & Sendable) -> Int {
            state.withLock {
                $0[keyPath: looks] += 1
                return $0[keyPath: looks]
            }
        }
        
        private func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
            let url = try #require(request.url)
            let (status, body): (Int, String)
            if request.httpMethod == "DELETE" {
                state.withLock { $0.deleted.append(url.lastPathComponent) }
                (status, body) = (deletionStatus, "{}")
            } else if url.lastPathComponent == "query" {
                (status, body) = answerAboutTheIdentity(isLater: count(\.identityLooks) > 1)
            } else {
                (status, body) = answerAboutTheBackup(isLater: count(\.looks) > 1)
            }
            guard status != 0 else { throw URLError(.networkConnectionLost) }
            return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
        }
        
        private func answerAboutTheIdentity(isLater: Bool) -> (Int, String) {
            switch obstacle {
            case .anotherIdentity: identity("other")
            case .noAnswerAboutTheIdentity: (502, "")
            case .anotherIdentityByNow where isLater: identity("other")
            case .noAnswerAboutTheIdentityByNow where isLater: (502, "")
            default: identity("mine")
            }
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
            case .noVersion: (200, backup(signedBy: ["FIRST", "mine"]).1.replacing(#""version":"7","#, with: ""))
            case .unusableVersion: backup(signedBy: ["FIRST", "mine"], version: "7/keys")
            case .hasKeysByNow where isLater: backup(signedBy: ["FIRST", "mine"], count: "1")
            case .replacedByNow where isLater: backup(signedBy: ["FIRST", "mine"], version: "8")
            case .noAnswerByNow where isLater: (502, "")
            case .unsignedByNow where isLater: backup(signedBy: ["FIRST"])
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
