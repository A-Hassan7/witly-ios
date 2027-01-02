//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Synchronization
import Testing

/// The account's homeserver, and what the SDK makes of it.
final nonisolated class WitlyFirstDeviceServer: WitlyMatrix4SDefaultKeyProbing, Sendable {
    struct State {
        var remote = WitlyMatrix4SDefaultKeyRemoteState.absent
        /// The ID of the key that opens the recovery, while `remote` is `.present`.
        var recoveryKeyID = "old-key"
        var recovery = RecoveryState.disabled
        var userID = ""
        var isVerified = false
        var masterKey = "mine"
        /// Of the identity that the phone knows.
        var phoneKey = "mine"
        /// Which device's signature the account's identity has.
        var identityMaker: String?
        var hasIdentity = true
        var isIdentityUnclear = false
        /// The phone has the private keys of the identity it made.
        var holdsIdentity = true
        var isDeviceSigned = true
        var isDeviceListed = true
        var areSignaturesUnclear = false
        var isRecoverCutOff = false
        var isIdentityReplacedMeanwhile = false
        /// The homeserver contradicts itself.
        var isIdentityGoneAfterLook = false
        /// Another phone makes one after the first look.
        var isIdentityThereByNow = false
        var isBackupUnclear = false
        var isResetCutOff = false
        var isResetWantingPassword = false
        var resetCalls = 0
        var resetCancelCalls = 0
        /// What `handle.reset()` gets, in this order. After the last one it works.
        var passAnswers = [PassAnswer]()
        /// What the SDK doesn't get to do after the homeserver took the new identity.
        var cutOffAfterNewIdentity: CutOff?
        var passes = [String]()
        var backupDevice: String? = "FIRST"
        var isBackupSignedByIdentity = true
        /// The homeserver has this device's backup, and the SDK never got its key.
        var isBackupLocked = false
        var deleteCalls = 0
        var afterDeletion: WitlyFirstDeviceRecoveryTests.AfterDeletion?
        var isOfflineAfterDeletion = false
        var backupCount = 0
        var backupVersion = 7
        var deletedVersions = [String]()
        /// Version 6.
        var olderBackup: WitlyFirstDeviceRecoveryTests.OlderBackup?
        /// The SDK hasn't noticed yet.
        var isBackupDeleted = false
        /// The SDK keeps it on the phone, also once it has deleted it.
        var storedVersion: Int?
        var areKeysBackedUp = true
        /// The homeserver has it although the SDK reports none.
        var isBackupKept = false
        var isSwitchedOff = false
        var letGoCalls = 0
        var isOffline = false
        var stop: WitlyFirstDeviceRecoveryTests.Stop?
        var keysOnThisPhone = 0
        var backup = BackupState.unknown
        /// The SDK's own backup is on the server, but the SDK doesn't have the answer yet.
        var isBackupHeld = false
        var isWaitCutShort = false
        var isBackupSlow = false
        var isCutOff = false
        /// The homeserver has the code, and the phone doesn't have that answer yet.
        var isAnswerHeld = false
        var triedPassphrases = [String]()
        var passphrase: String?
        var enableCalls = 0
        var recoverCalls = 0
        var probeCalls = 0
        /// The `Date` of its answers. Nil if it doesn't say.
        var time: String? = "Sat, 02 Jan 2027 10:00:00 GMT"
        /// What the account has under `WitlyNewStart.eventType`.
        var newStart: String?
        var newStartWrites = 0
        var isNewStartRefused = false
        
        /// Whether the homeserver has a backup.
        var isShown: Bool {
            !isBackupDeleted && (backup != .unknown || isBackupLocked || isBackupKept) && backupDevice != nil
        }
        
        /// All of the phone's keys go into it.
        mutating func makeBackup() {
            (backup, backupDevice, backupCount, olderBackup) = (.enabled, "FIRST", keysOnThisPhone, nil)
            backupVersion = max(backupVersion, 7) + 1
            (isBackupDeleted, isBackupLocked, isBackupKept) = (false, false, true)
            (storedVersion, areKeysBackedUp) = (backupVersion, true)
        }
        
        mutating func deleteBackup() {
            deletedVersions.append("\(backupVersion)")
            isBackupLocked = [.anotherPhoneMadeABackup, .olderBackupWithKeys].contains(afterDeletion)
            isBackupKept = olderBackup != nil
            isBackupDeleted = !isBackupLocked && olderBackup == nil
            if let older = olderBackup {
                (backupDevice, backupCount, backupVersion, olderBackup) = (older.device, older.count, 6, nil)
            }
        }
        
        /// As the SDK does it: first the new identity, and only then the backup and recovery go.
        mutating func resetIdentity(with pass: String) throws {
            passes.append(pass)
            let answer = passAnswers.isEmpty ? nil : passAnswers.removeFirst()
            guard answer != .refused else { throw ClientError.Generic(msg: "[403 / UK.AGCHAT.RESET_PASS_REFUSED]", details: nil) }
            guard answer != .signedOut else { throw ClientError.Generic(msg: "[401 / M_UNKNOWN_TOKEN]", details: nil) }
            guard answer != .unreachable, !isOffline else { throw ClientError.Generic(msg: "lost", details: nil) }
            (hasIdentity, masterKey, isDeviceSigned) = (true, "new-\(resetCalls)", false)
            identityMaker = "FIRST"
            guard answer != .takenButLost else { throw ClientError.Generic(msg: "lost", details: nil) }
            guard cutOffAfterNewIdentity != .privateKeys else { return }
            (holdsIdentity, phoneKey) = (true, masterKey)
            isBackupSignedByIdentity = false
            (isDeviceSigned, isVerified) = (cutOffAfterNewIdentity != .signature, cutOffAfterNewIdentity != .signature)
            guard cutOffAfterNewIdentity != .oldBackup else { return }
            (backup, areKeysBackedUp, olderBackup, isBackupKept, isBackupLocked) = (.unknown, false, nil, false, false)
            guard cutOffAfterNewIdentity != .oldRecovery else { return }
            (remote, recovery) = (.absent, .disabled)
            isBackupSignedByIdentity = true
            if !isSwitchedOff {
                makeBackup()
            }
        }
        
        /// The SDK deletes the version it uses, counts no key as backed up, and switches backups off for the account.
        mutating func disableRecovery() throws {
            letGoCalls += 1
            let lost = RecoveryError.Client(source: .Generic(msg: "lost", details: nil))
            guard let version = storedVersion ?? (backup == .enabled ? backupVersion : nil) else { throw lost }
            (storedVersion, backup, isBackupKept) = (version, .unknown, isShown)
            guard stop != .offlineBefore, !isOffline else { throw lost }
            if version == backupVersion, isShown {
                deleteBackup()
            }
            isOffline = [.closedMeanwhile, .connectionIsLostAfterwards].contains(stop)
            guard stop != .answerIsLost, stop != .closedMeanwhile else { throw lost }
            (areKeysBackedUp, isSwitchedOff) = (false, true)
            hasIdentity = hasIdentity || stop == .identityByAnotherPhone
        }
    }
    
    enum PassAnswer {
        case refused, unreachable, takenButLost, signedOut
    }
    
    enum CutOff {
        case privateKeys, signature, oldBackup, oldRecovery
    }
    
    let state = Mutex(State())
    
    var passphrase: String? {
        state.withLock { $0.passphrase }
    }
    
    var triedPassphrases: [String] {
        state.withLock { $0.triedPassphrases }
    }
    
    var enableCalls: Int {
        state.withLock { $0.enableCalls }
    }
    
    var recoverCalls: Int {
        state.withLock { $0.recoverCalls }
    }
    
    var resetCalls: Int {
        state.withLock { $0.resetCalls }
    }
    
    var resetCancelCalls: Int {
        state.withLock { $0.resetCancelCalls }
    }
    
    var deleteCalls: Int {
        state.withLock { $0.deleteCalls }
    }
    
    var deletedVersions: [String] {
        state.withLock { $0.deletedVersions }
    }
    
    var probeCalls: Int {
        state.withLock { $0.probeCalls }
    }
    
    func fetchDefaultKeyRemoteState(homeserverURL: String, userID: String, accessToken: String) async -> WitlyMatrix4SDefaultKeyRemoteState {
        state.withLock {
            $0.probeCalls += 1
            return $0.remote
        }
    }
    
    func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let (status, body): (Int, String) = try state.withLock {
            guard !$0.isOffline else { throw URLError(.notConnectedToInternet) }
            if request.httpMethod == "PUT" {
                guard $0.stop != .backupsStayOff else { return (502, "") }
                if url.lastPathComponent == WitlyNewStart.eventType {
                    guard !$0.isNewStartRefused else { return (502, "") }
                    $0.newStart = request.httpBody.flatMap { String(data: $0, encoding: .utf8) }
                    $0.newStartWrites += 1
                }
                if url.lastPathComponent == "m.key_backup" {
                    #expect(request.httpBody == Data(#"{"enabled":true}"#.utf8))
                    $0.isSwitchedOff = false
                }
                return (200, "{}")
            }
            if request.httpMethod == "DELETE" {
                $0.deleteCalls += 1
                #expect(url.lastPathComponent == "\($0.backupVersion)")
                $0.deleteBackup()
                switch $0.afterDeletion {
                case .answerIsLost: throw URLError(.networkConnectionLost)
                case .anotherPhoneMadeABackup: $0.backupDevice = "SECOND"
                case .olderBackupWithKeys: $0.backupCount = 1
                case nil: break
                }
                return (200, "{}")
            }
            guard $0.deleteCalls == 0 || !$0.isOfflineAfterDeletion else { throw URLError(.notConnectedToInternet) }
            switch url.lastPathComponent {
            case "query" where $0.isIdentityUnclear || request.httpMethod != "POST", "version" where $0.isBackupUnclear:
                return (502, "")
            case "query":
                let maker = $0.identityMaker.map { #""ed25519:\#($0)":"x""# } ?? ""
                let identity = $0.hasIdentity ? #""\#($0.userID)":{"keys":{"ed25519:x":"\#($0.masterKey)"},"signatures":{"\#($0.userID)":{\#(maker)}}}"# : ""
                let signingKey = $0.hasIdentity ? #""\#($0.userID)":{"keys":{"ed25519:signing":"signing"}}"# : ""
                let signatures = #""ed25519:FIRST":"x""# + ($0.isDeviceSigned ? #","ed25519:signing":"x""# : "")
                let device = $0.areSignaturesUnclear ? "{}" : #"{"signatures":{"\#($0.userID)":{\#(signatures)}}}"#
                $0.hasIdentity = ($0.hasIdentity || $0.isIdentityThereByNow) && !$0.isIdentityGoneAfterLook
                return (200, #"{"device_keys":{"\#($0.userID)":{"\#($0.isDeviceListed ? "FIRST" : "SECOND")":\#(device)}},"master_keys":{\#(identity)},"self_signing_keys":{\#(signingKey)}}"#)
            case "version" where $0.isShown:
                let identity = $0.isBackupSignedByIdentity ? #","ed25519:\#($0.phoneKey)":"x""# : ""
                let signatures = #""ed25519:\#($0.backupDevice ?? "")":"x"\#(identity)"#
                return (200, #"{"version":"\#($0.backupVersion)","count":\#($0.backupCount),"auth_data":{"signatures":{"\#($0.userID)":{\#(signatures)}}}}"#)
            case "m.secret_storage.default_key" where $0.remote == .present:
                return (200, #"{"key":"\#($0.recoveryKeyID)"}"#)
            case "whoami":
                return (200, "{}")
            case WitlyNewStart.eventType where $0.newStart != nil:
                return (200, $0.newStart ?? "")
            case "m.key_backup" where $0.isSwitchedOff:
                return (200, #"{"enabled":false}"#)
            default:
                return (404, #"{"errcode":"M_NOT_FOUND"}"#)
            }
        }
        let headers = state.withLock { $0.time }.map { ["Date": $0] }
        return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)))
    }
    
    func encryption() -> EncryptionSDKMock {
        let encryption = EncryptionSDKMock(.init())
        let identity = UserIdentitySDKMock()
        identity.masterKeyClosure = { self.state.withLock { $0.phoneKey } }
        identity.isVerifiedClosure = { self.state.withLock { $0.holdsIdentity } }
        encryption.userIdentityUserIdFallbackToServerReturnValue = identity
        encryption.verificationStateClosure = { self.state.withLock { $0.isVerified ? .verified : .unverified } }
        encryption.recoveryStateClosure = { self.state.withLock { $0.recovery } }
        encryption.backupStateClosure = { self.state.withLock { $0.passphrase != nil && $0.isBackupSlow ? .unknown : $0.backup } }
        encryption.waitForE2eeInitializationTasksClosure = {
            while self.state.withLock({ $0.backup == .creating && !$0.isWaitCutShort }) {
                // Like the SDK's, this wait goes on if whoever waits is cancelled.
                await Task { try? await Task.sleep(for: .milliseconds(5)) }.value
            }
        }
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, key, _ in
            let passphrase = (key as? PassphraseKey)?.passphrase
            try self.state.withLock {
                $0.enableCalls += 1
                $0.triedPassphrases.append(passphrase ?? "")
                guard $0.backup != .creating, !$0.isBackupLocked else { throw RecoveryError.BackupExistsOnServer }
                guard !$0.isCutOff else { throw RecoveryError.Client(source: .Generic(msg: "cut off", details: nil)) }
                $0.passphrase = passphrase
                $0.remote = .present
                $0.recoveryKeyID = "new-key-\($0.enableCalls)"
                $0.recovery = .enabled
                if $0.isIdentityReplacedMeanwhile {
                    ($0.masterKey, $0.holdsIdentity) = ("made-elsewhere", false)
                }
            }
            while self.state.withLock({ $0.isAnswerHeld }) {
                await Task { try? await Task.sleep(for: .milliseconds(5)) }.value
            }
            return "export-key"
        }
        encryption.resetIdentityClosure = {
            try self.state.withLock {
                $0.resetCalls += 1
                guard !$0.isResetCutOff else { throw ClientError.Generic(msg: "cut off", details: nil) }
                guard !$0.isOffline else { throw ClientError.Generic(msg: "offline", details: nil) }
                guard !$0.isResetWantingPassword else { return }
                // Only then the SDK deletes every version.
                ($0.backup, $0.areKeysBackedUp, $0.olderBackup, $0.isBackupKept, $0.isBackupLocked) = (.unknown, false, nil, false, false)
                $0.hasIdentity = true
                if !$0.isSwitchedOff {
                    $0.makeBackup()
                }
            }
            guard self.state.withLock({ $0.isResetWantingPassword }) else { return nil }
            let handle = IdentityResetHandleSDKMock(.init())
            handle.cancelClosure = { self.state.withLock { $0.resetCancelCalls += 1 } }
            handle.authTypeReturnValue = .uiaa(info: .init(session: "invented-session"))
            handle.resetAuthClosure = { auth in
                guard case .password(let details) = auth else { return }
                try self.state.withLock { try $0.resetIdentity(with: details.password) }
            }
            return handle
        }
        encryption.disableRecoveryClosure = { try self.state.withLock { try $0.disableRecovery() } }
        encryption.enableBackupsClosure = {
            try self.state.withLock {
                guard !$0.isOffline else { throw RecoveryError.Client(source: .Generic(msg: "offline", details: nil)) }
                guard !$0.isShown else { throw RecoveryError.BackupExistsOnServer }
                $0.isSwitchedOff = false
                $0.makeBackup()
            }
        }
        encryption.recoverRecoveryKeyClosure = { key in
            try self.state.withLock {
                $0.recoverCalls += 1
                guard key == $0.passphrase else { throw WitlyRecoveryCodeStoreError.conflict }
                guard !$0.isRecoverCutOff else { throw RecoveryError.Client(source: .Generic(msg: "cut off", details: nil)) }
                $0.isDeviceSigned = $0.isDeviceSigned || $0.holdsIdentity
            }
        }
        return encryption
    }
}

/// Remembers its passphrase, which a real key doesn't tell.
final nonisolated class PassphraseKey: SecretStorageKey, @unchecked Sendable {
    let passphrase: String
    
    init(_ passphrase: String) {
        self.passphrase = passphrase
        super.init(noHandle: .init())
    }
    
    required init(unsafeFromHandle handle: UInt64) {
        fatalError("Only made from a passphrase")
    }
}
