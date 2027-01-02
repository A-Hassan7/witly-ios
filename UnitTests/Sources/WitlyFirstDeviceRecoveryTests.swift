//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Synchronization
import Testing

/// The homeserver and the SDK are stand-ins, the keychain is real, and every name and code is invented.
@MainActor
final class WitlyFirstDeviceRecoveryTests {
    private let server = WitlyFirstDeviceServer()
    private let id = UUID().uuidString
    private let codes: WitlyRecoveryCodeStore
    private var stores: WitlyFirstDeviceRecovery.Stores
    private let session: Session
    private let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
    private let reachability = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
    
    init() {
        codes = WitlyRecoveryCodeStore(service: "tests.\(id)")
        let letGo = WitlyBackupLetGo(defaults: UserDefaults(suiteName: "tests.\(id)") ?? .standard)
        stores = .init(passphrases: .init(service: "tests.\(id).staged"), pending: .init(service: "tests.\(id).pending"),
                       codes: codes, probe: server, ownKeys: .init(send: server.answer), makeKey: { PassphraseKey($0) }, letGo: letGo)
        session = Session(accessToken: "invented-token", refreshToken: nil, userId: "@\(id.lowercased()):one.example.com", deviceId: "FIRST",
                          homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
        server.state.withLock { [userID = session.userId] in $0.userID = userID }
    }
    
    deinit {
        let account = WitlyCanonicalAccount(userID: session.userId, homeserverURL: session.homeserverUrl)
        UserDefaults.standard.removePersistentDomain(forName: "tests.\(id)")
        codes.removeCode(for: account)
        try? stores.passphrases.clear(for: account, deviceID: session.deviceId)
        stores.pending.clearStoragePending(for: session.userId, deviceID: session.deviceId)
    }
    
    // MARK: A slow sign-up
    
    @Test
    func aDeviceThatIsVerifiedLateGetsItsCodeWithoutARestart() async throws {
        await signUp()
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished)
        
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.enableCalls == 0)
        
        becomeVerified()
        try await waitUntil { try self.savedCode() != nil }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aDeviceThatIsVerifiedAfterTheAppWasClosedGetsItsCode() async throws {
        await signUp()
        // Closed before anything was verified, and once more after the next start.
        _ = openApp()
        
        becomeVerified()
        let setup = openApp()
        try await waitUntil { try self.savedCode() != nil }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
        
        // The next starts have nothing to do.
        let next = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.enableCalls == 1)
        #expect(server.recoverCalls == 0)
        withExtendedLifetime(next) { }
    }
    
    /// Nobody waits for the code on "Setting up". The app may also be closed right after it.
    @Test(arguments: [true, false])
    func aDeviceThatIsVerifiedInTimeIsSetUpRightAfterTheSignUp(isClosed: Bool) async throws {
        becomeVerified()
        await signUp()
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished, "The mark is there for the next start")
        if isClosed {
            await signUp(isFirstInstall: false)
            #expect(server.enableCalls == 0)
        }
        
        let setup = openApp()
        #expect(await setup.finish())
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        #expect(!recovery().isUnfinished)
    }
    
    /// After a set-up that is finished, and one that was cut off before anything was written. At the next start the SDK reports
    /// the deleted backup as enabled, until its first upload is refused.
    @Test(arguments: [true, false], [BackupState.enabled, .unknown])
    func aBackupThatTheUserSwitchedOffIsNotMadeAgain(isFinished: Bool, reported: BackupState) async throws {
        becomeVerified()
        server.state.withLock { $0.isBackupLocked = !isFinished }
        await signUpAndTryOnce()
        #expect(recovery().isUnfinished == !isFinished)
        server.state.withLock {
            // What the SDK's switch leaves on the homeserver.
            ($0.backup, $0.isBackupLocked, $0.isBackupKept, $0.isBackupDeleted) = (reported, false, false, true)
            ($0.remote, $0.recovery, $0.isSwitchedOff) = (.absent, .disabled, true)
        }
        let calls = server.enableCalls
        
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.enableCalls == calls)
        server.state.withLock { #expect($0.isSwitchedOff && !$0.isShown) }
        withExtendedLifetime(setup) { }
    }
    
    // MARK: Who may set it up
    
    @Test(arguments: [RecoveryState.disabled, .incomplete, .enabled])
    func existingRecoveryStaysAsItIs(state: RecoveryState) async throws {
        server.state.withLock {
            $0.remote = .present
            $0.recovery = state
        }
        await signUp()
        #expect(recovery().isUnfinished)
        
        becomeVerified()
        let setup = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(server.enableCalls == 0)
        #expect(server.recoverCalls == 0)
        #expect(try savedCode() == nil)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aLaterDeviceNeverSetsRecoveryUp() async throws {
        becomeVerified()
        await signUp(isFirstInstall: false)
        #expect(!recovery().isUnfinished)
        
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await !recovery().attempt())
        #expect(server.enableCalls == 0)
        withExtendedLifetime(setup) { }
    }
    
    // MARK: The SDK's own message backup
    
    @Test
    func theSetUpWaitsForTheBackupThatTheSDKMakes() async throws {
        server.state.withLock { $0.isBackupHeld = true }
        await signUp()
        becomeVerified()
        await signUp()
        #expect(server.enableCalls == 0, "The sign-up doesn't wait for it longer than for the device.")
        
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.enableCalls == 0)
        
        server.state.withLock { $0.backup = .enabled }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aRefusalBeforeAnythingWasMadeLeavesNothingBehind() async throws {
        server.state.withLock {
            $0.isBackupHeld = true
            $0.isWaitCutShort = true
        }
        await signUp()
        becomeVerified()
        
        let recovery = recovery()
        #expect(await !recovery.attempt())
        #expect(server.enableCalls == 1)
        #expect(try !stores.passphrases.hasAttemptedMarker(for: recovery.account, deviceID: session.deviceId))
        #expect(!stores.pending.isStoragePending(for: session.userId, deviceID: session.deviceId))
        #expect(recovery.isUnfinished)
        
        server.state.withLock { $0.backup = .enabled }
        #expect(await self.recovery().attempt())
        #expect(!recovery.isUnfinished)
        #expect(try savedCode() == server.passphrase)
        #expect(Set(server.triedPassphrases).count == 1)
    }
    
    // MARK: Closed before the SDK had stored the key of its backup
    
    @Test(arguments: [true, false])
    func anEmptyBackupThatThisPhoneCannotOpenIsReplaced(isVerifiedAtSignUp: Bool) async throws {
        if isVerifiedAtSignUp {
            becomeVerified(isBackupLocked: true)
        }
        await signUp()
        #expect(server.deleteCalls == 0)
        #expect(recovery().isUnfinished)
        
        becomeVerified(isBackupLocked: true)
        let setup = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(server.deleteCalls == 1)
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == server.passphrase)
        withExtendedLifetime(setup) { }
    }
    
    @Test(arguments: [WitlyMatrix4SDefaultKeyRemoteState.present, .indeterminate])
    func itStaysWhenThereMayBeADefaultKey(remote: WitlyMatrix4SDefaultKeyRemoteState) async {
        await signUp()
        becomeVerified(isBackupLocked: true)
        server.state.withLock { $0.remote = remote }
        #expect(await recovery().attempt() == (remote == .present))
        #expect(server.deleteCalls == 0)
        #expect(server.enableCalls == 0)
    }
    
    @Test
    func aLaterDeviceNeverDeletesIt() async {
        becomeVerified(isBackupLocked: true)
        await signUp(isFirstInstall: false)
        #expect(await !recovery().attempt())
        #expect(server.deleteCalls == 0)
    }
    
    @Test
    func aDeviceThatIsNotVerifiedNeverDeletesIt() async {
        await signUp()
        becomeVerified(isBackupLocked: true)
        server.state.withLock { $0.isVerified = false }
        #expect(await !recovery().attempt())
        #expect(server.deleteCalls == 0)
    }
    
    @Test
    func aFinishedSetUpNeverDeletesIt() async {
        becomeVerified()
        await signUpAndTryOnce()
        #expect(!recovery().isUnfinished)
        server.state.withLock {
            $0.remote = .absent
            $0.recovery = .disabled
            $0.passphrase = nil
        }
        becomeVerified(isBackupLocked: true)
        _ = await recovery().attempt()
        #expect(server.deleteCalls == 0)
        #expect(server.enableCalls == 1)
    }
    
    @Test
    func aBackupThatTheSDKIsStillMakingIsNeverDeleted() async {
        await signUp()
        becomeVerified(isBackupLocked: true)
        server.state.withLock {
            $0.backup = .creating
            $0.isWaitCutShort = true
        }
        #expect(await !recovery().attempt())
        #expect(server.deleteCalls == 0)
    }
    
    /// The answer is lost, and the app is closed or goes on. Either way the SDK makes a new backup.
    @Test(arguments: [true, false])
    func aDeletionWhoseAnswerIsLostIsNotRepeated(isAppClosed: Bool) async throws {
        await signUp()
        becomeVerified(isBackupLocked: true)
        server.state.withLock {
            $0.afterDeletion = .answerIsLost
            $0.isOfflineAfterDeletion = isAppClosed
        }
        #expect(await recovery().attempt() == !isAppClosed)
        
        server.state.withLock { $0.isOfflineAfterDeletion = false }
        #expect(await recovery().attempt())
        #expect(server.deleteCalls == 1)
        #expect(try savedCode() == server.passphrase)
    }
    
    nonisolated enum AfterDeletion {
        case answerIsLost, anotherPhoneMadeABackup, olderBackupWithKeys
    }
    
    /// Another phone made one right after the deletion, or an older one with keys shows up behind the deleted one.
    @Test(arguments: [AfterDeletion.anotherPhoneMadeABackup, .olderBackupWithKeys])
    func aBackupThatShowsUpAfterTheDeletionStays(afterDeletion: AfterDeletion) async throws {
        await signUp()
        becomeVerified(isBackupLocked: true)
        server.state.withLock { $0.afterDeletion = afterDeletion }
        for _ in 1...2 {
            #expect(await !recovery().attempt())
        }
        #expect(server.deleteCalls == 1)
        #expect(server.passphrase == nil)
        #expect(server.state.withLock { $0.backup } == .unknown, "The SDK isn't asked to make another one")
        #expect(try savedCode() == nil)
    }
    
    // MARK: Going on
    
    @Test
    func aSetUpThatWasCutOffBeforeItsLastRequestGoesOnWithTheSameCode() async throws {
        becomeVerified()
        server.state.withLock { $0.isCutOff = true }
        await signUpAndTryOnce()
        #expect(server.enableCalls == 1)
        #expect(recovery().isUnfinished)
        
        // Every later start fails until the homeserver answers again.
        #expect(await !recovery().attempt())
        #expect(server.enableCalls == 2)
        
        server.state.withLock { $0.isCutOff = false }
        let setup = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.triedPassphrases.count == 3)
        #expect(Set(server.triedPassphrases).count == 1)
        #expect(server.recoverCalls == 0)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aCutOffSetUpNeverReplacesRecoveryThatWasMadeMeanwhile() async throws {
        becomeVerified()
        server.state.withLock { $0.isCutOff = true }
        await signUpAndTryOnce()
        
        server.state.withLock {
            $0.isCutOff = false
            $0.remote = .present
            $0.recovery = .incomplete
            $0.passphrase = "made-elsewhere"
        }
        #expect(await !recovery().attempt())
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == nil)
    }
    
    /// The homeserver says the same about the default key as before: there is none.
    @Test(arguments: [true, false], [true, false])
    func anotherPhoneThatResetOrSwitchedRecoveryOffMeanwhileStopsIt(isReset: Bool, isStarted: Bool) async throws {
        if isStarted {
            becomeVerified()
            server.state.withLock { $0.isCutOff = true }
        }
        await signUpAndTryOnce()
        #expect(recovery().isUnfinished)
        let enableCalls = server.enableCalls
        
        // This phone was closed, so it still believes that it is verified and has a backup.
        becomeVerified()
        server.state.withLock {
            $0.isCutOff = false
            if isReset {
                $0.masterKey = "made-elsewhere"
            }
            $0.backupDevice = isReset ? "SECOND" : nil
        }
        #expect(await !recovery().attempt())
        #expect(server.enableCalls == enableCalls)
        #expect(server.passphrase == nil)
        #expect(try savedCode() == nil)
    }
    
    /// It has deleted the backup and thrown the identity's keys away, but the homeserver still has the old identity.
    @Test
    func aResetThatWasNotFinishedOnThisPhoneStopsIt() async throws {
        await signUp()
        becomeVerified()
        server.state.withLock { $0.isBackupSignedByIdentity = false }
        #expect(await !recovery().attempt())
        #expect(server.enableCalls == 0)
        #expect(try savedCode() == nil)
    }
    
    @Test
    func aBackupThatTheSDKCouldNotMakeIsMadeFirst() async throws {
        await signUp()
        server.state.withLock { $0.isVerified = true }
        #expect(await recovery().attempt())
        #expect(server.state.withLock { $0.backup } == .enabled)
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == server.passphrase)
    }
    
    // MARK: An identity that never reached the homeserver
    
    @Test(arguments: [BackupState.enabled, .unknown])
    func aMissingIdentityIsMadeAgainAndTheSetUpGoesOn(backup: BackupState) async throws {
        await signUp()
        becomeVerified()
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = backup
        }
        #expect(await recovery().attempt())
        #expect(server.resetCalls == 1)
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == server.passphrase)
    }
    
    @Test
    func aMissingIdentityOfADeviceThatIsNotConfirmedIsMadeAgain() async {
        server.state.withLock { $0.hasIdentity = false }
        #expect(await recovery().missingIdentity.run() == .replaced)
        #expect(await recovery().missingIdentity.run() == .notMissing, "It has one now.")
        #expect(server.resetCalls == 1)
    }
    
    /// Also what a repair leaves that was cut off while it deleted the backup.
    @Test
    func anEmptyBackupOfThisPhoneCanGoWithoutItsKey() async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.isBackupLocked = true
        }
        #expect(await recovery().missingIdentity.run() == .replaced)
    }
    
    @Test
    func theKeysInTheOwnBackupComeIntoTheNewOne() async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.keysOnThisPhone = 3
            $0.backupCount = 3
        }
        #expect(await recovery().missingIdentity.run() == .replaced)
        #expect(server.deletedVersions == ["7"])
        server.state.withLock {
            #expect($0.backupVersion == 8)
            #expect($0.backupCount == 3)
        }
    }
    
    /// The homeserver shows them only once the newer one is gone.
    @Test(arguments: [(OlderBackup(device: "SECOND", count: 1), WitlyMissingIdentity.needsReset),
                      (OlderBackup(device: "SECOND", count: 0), .needsReset),
                      (OlderBackup(device: "FIRST", count: 1), .needsReset),
                      (OlderBackup(device: "FIRST", count: 0), .replaced)])
    func anOlderBackupOnlyGoesIfItIsThisPhonesAndEmpty(older: OlderBackup, outcome: WitlyMissingIdentity) async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.keysOnThisPhone = 3
            $0.backupCount = 3
            $0.olderBackup = older
        }
        #expect(await recovery().missingIdentity.run() == outcome)
        #expect(server.deletedVersions == (outcome == .replaced ? ["7", "6"] : ["7"]))
        #expect(server.resetCalls == (outcome == .replaced ? 1 : 0))
    }
    
    // MARK: An account that nothing can open any more
    
    @Test
    func anAccountIsLockedOnlyIfTheHomeserverSaysSo() async {
        #expect(await recovery().wayIn() == .possible, "The identity has signed this phone. The SDK only hasn't said so yet.")
        server.state.withLock { $0.isDeviceSigned = false }
        #expect(await recovery().wayIn() == .nothing)
        
        for remote in [WitlyMatrix4SDefaultKeyRemoteState.present, .indeterminate] {
            server.state.withLock { $0.remote = remote }
            #expect(await recovery().wayIn() == (remote == .present ? .possible : .noAnswer))
        }
        server.state.withLock {
            $0.remote = .absent
            $0.hasIdentity = false
        }
        #expect(await recovery().wayIn() == .possible, "It can still get a new identity.")
        server.state.withLock { $0.isOffline = true }
        #expect(await recovery().wayIn() == .noAnswer)
    }
    
    /// This phone has the only keys of the identity, and the next try may confirm it.
    @Test
    func anUnfinishedSignUpIsNotLocked() async {
        await signUpWithoutASignature()
        #expect(recovery().isUnfinished)
        #expect(server.state.withLock { !$0.isDeviceSigned })
        #expect(await recovery().wayIn() == .onlyThisPhone)
        
        server.state.withLock { $0.isOffline = true }
        #expect(await recovery().wayIn() == .noAnswer)
    }
    
    // MARK: An identity whose signature of this device never reached the homeserver
    
    @Test(arguments: [BackupState.enabled, .unknown])
    func aSignUpThatWasCutOffIsFinished(backup: BackupState) async throws {
        await signUpWithoutASignature()
        server.state.withLock { $0.backup = backup }
        #expect(await recovery().finishSignUp())
        server.state.withLock {
            #expect($0.isDeviceSigned)
            #expect($0.backup == .enabled)
            #expect($0.letGoCalls == 0)
        }
        #expect(server.enableCalls == 1)
        #expect(server.recoverCalls == 1)
        #expect(server.resetCalls == 0)
        #expect(server.deleteCalls == 0)
        #expect(try savedCode() == server.passphrase)
        #expect(!recovery().isUnfinished)
        
        #expect(await !recovery().finishSignUp(), "Nothing is left to do.")
        #expect(server.enableCalls == 1)
    }
    
    /// Only `finishSignUp()` may do it, after its checks.
    @Test
    func theUsualSetUpStillWaitsForAConfirmedDevice() async {
        await signUpWithoutASignature()
        let setup = openApp()
        #expect(await !recovery().attempt())
        #expect(await !recovery().attempt(isFirstDevice: true))
        #expect(server.enableCalls == 0)
        #expect(server.recoverCalls == 0)
        #expect(recovery().isUnfinished)
        withExtendedLifetime(setup) { }
    }
    
    enum NoFinish: CaseIterable {
        case laterDevice, keysNotOnThisPhone, identityOfAnotherPhone, noIdentity, identityUnclear, signatureThere, signaturesUnclear, deviceNotListed
        case confirmed, defaultKeyThere, defaultKeyUnclear, recoveryUnclear, offline
        case backupMadeElsewhere, backupUnclear, backupWithoutTheIdentity
    }
    
    @Test(arguments: NoFinish.allCases)
    func anUnclearOrOtherSignUpIsLeftAlone(why: NoFinish) async throws {
        await signUpWithoutASignature(isFirstInstall: why != .laterDevice)
        server.state.withLock {
            $0.holdsIdentity = why != .keysNotOnThisPhone
            $0.masterKey = why == .identityOfAnotherPhone ? "made-elsewhere" : "mine"
            $0.isIdentityUnclear = why == .identityUnclear
            $0.isDeviceSigned = why == .signatureThere
            $0.areSignaturesUnclear = why == .signaturesUnclear
            $0.isDeviceListed = why != .deviceNotListed
            $0.isVerified = why == .confirmed
            $0.remote = why == .defaultKeyThere ? .present : why == .defaultKeyUnclear ? .indeterminate : .absent
            $0.recovery = why == .recoveryUnclear ? .unknown : .disabled
            $0.isOffline = why == .offline
            $0.backupDevice = why == .backupMadeElsewhere ? "SECOND" : "FIRST"
            $0.isBackupUnclear = why == .backupUnclear
            $0.isBackupSignedByIdentity = why != .backupWithoutTheIdentity
            $0.hasIdentity = why != .noIdentity
        }
        #expect(await !recovery().finishSignUp())
        #expect(server.enableCalls == 0)
        #expect(server.recoverCalls == 0)
        #expect(server.resetCalls == 0)
        #expect(server.deleteCalls == 0)
        #expect(try savedCode() == nil)
    }
    
    /// The homeserver has no default key yet, so the next "Try again" goes on with the same code.
    @Test
    func aSignUpThatStopsBeforeRecoveryIsThereGoesOn() async throws {
        await signUpWithoutASignature()
        server.state.withLock { $0.isCutOff = true }
        #expect(await !recovery().finishSignUp())
        #expect(server.recoverCalls == 0)
        #expect(try savedCode() == nil)
        
        server.state.withLock { $0.isCutOff = false }
        #expect(await recovery().finishSignUp())
        #expect(server.state.withLock { $0.isDeviceSigned })
        #expect(Set(server.triedPassphrases).count == 1)
        #expect(try savedCode() == server.passphrase)
    }
    
    /// Recovery is there and the device isn't signed. The page then finds the staged code by itself, also after a restart.
    @Test
    func aSignUpThatStopsBeforeTheSignatureIsFinishedByTheSavedCode() async throws {
        await signUpWithoutASignature()
        server.state.withLock { $0.isRecoverCutOff = true }
        #expect(await !recovery().finishSignUp())
        #expect(try savedCode() == nil)
        #expect(recovery().isUnfinished)
        
        server.state.withLock { $0.isRecoverCutOff = false }
        #expect(await !recovery().finishSignUp(), "Recovery is there now, so another code never takes its place.")
        #expect(server.enableCalls == 1)
        
        let encryption = server.encryption()
        let savedCode = WitlySavedRecoveryCode(account: recovery().account, recoveryCodes: codes, stagedPassphrases: stores.passphrases) {
            await (try? encryption.recover(recoveryKey: $0.rawValue)) != nil
        }
        #expect(await savedCode.confirmDevice() == .confirmed)
        server.state.withLock {
            #expect($0.isDeviceSigned)
            $0.isVerified = true
        }
        #expect(await recovery().goOn())
        #expect(try self.savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        #expect(!recovery().isUnfinished)
    }
    
    @Test
    func aCodeForAnIdentityThatIsReplacedMeanwhileIsNotSaved() async throws {
        await signUpWithoutASignature()
        server.state.withLock { $0.isIdentityReplacedMeanwhile = true }
        #expect(await !recovery().finishSignUp())
        #expect(server.state.withLock { !$0.isDeviceSigned })
        #expect(try savedCode() == nil)
    }
    
    /// iCloud Keychain can bring the code of an earlier account with the same name. Nothing is signed then, so nothing is done.
    @Test
    func aCodeThatIsSavedAlreadyIsNoFinishedSignUp() async throws {
        await signUpWithoutASignature()
        try codes.saveCode(.init(rawValue: "invented-code"), for: recovery().account)
        #expect(await !recovery().finishSignUp())
        #expect(server.state.withLock { !$0.isDeviceSigned })
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished)
        #expect(try savedCode() == "invented-code")
        
        codes.removeCode(for: recovery().account)
        #expect(await recovery().finishSignUp(), "The way out is still there.")
        
        // A confirmed device needs nothing more.
        try stores.passphrases.markSetupNeeded(for: recovery().account, deviceID: session.deviceId)
        server.state.withLock { $0.isVerified = true }
        #expect(await recovery().attempt())
        #expect(!recovery().isUnfinished)
    }
    
    nonisolated enum Blocked: CaseIterable {
        case backupMadeElsewhere, backupWithoutItsKey, codeSavedAlready
        case cutOff, offline, backupUnclear, anotherSetUpRunning
    }
    
    /// The page offers to delete the account after this.
    @Test("Only what can never be finished counts as that, not a try that failed for now or was none", arguments: Blocked.allCases)
    func signUpThatIsNotFinished(why: Blocked) async throws {
        await signUpWithoutASignature()
        if why == .codeSavedAlready {
            try codes.saveCode(.init(rawValue: "invented-code"), for: recovery().account)
        }
        server.state.withLock {
            $0.backupDevice = [.backupMadeElsewhere, .anotherSetUpRunning].contains(why) ? "SECOND" : "FIRST"
            $0.isBackupLocked = why == .backupWithoutItsKey
            $0.backup = why == .backupWithoutItsKey ? .unknown : .enabled
            $0.isCutOff = why == .cutOff
            $0.isOffline = why == .offline
            $0.isBackupUnclear = why == .backupUnclear
        }
        let controller = SecureBackupController(encryption: server.encryption())
        var outcome: WitlyMissingIdentity?
        if why == .anotherSetUpRunning {
            _ = await controller.witlySetUpRecovery(isFirstTry: false) {
                outcome = await WitlyMissingIdentity.replace(with: recovery(), controller: controller)
                return true
            }
        } else {
            outcome = await WitlyMissingIdentity.replace(with: recovery(), controller: controller)
        }
        let isForGood = [.backupMadeElsewhere, .backupWithoutItsKey, .codeSavedAlready].contains(why)
        #expect(outcome == (isForGood ? .cannotFinish : .notMissing))
        #expect(server.state.withLock { !$0.isDeviceSigned })
    }
    
    /// Also if the homeserver contradicts itself and has no identity a moment later.
    @Test
    func finishingNeverResetsOrDeletesAnything() async {
        await signUpWithoutASignature()
        server.state.withLock { $0.isIdentityGoneAfterLook = true }
        #expect(await !recovery().finishSignUp())
        #expect(server.state.withLock { !$0.hasIdentity })
        #expect(server.resetCalls == 0)
        #expect(server.deleteCalls == 0)
        #expect(server.state.withLock { $0.letGoCalls } == 0)
    }
    
    /// Closed after the signature and before the code was saved.
    @Test
    func aSignedDeviceStillGetsItsCodeAtTheNextStart() async throws {
        await signUpWithoutASignature()
        server.state.withLock { $0.isBackupSlow = true }
        #expect(await !recovery().finishSignUp())
        #expect(server.state.withLock { $0.isDeviceSigned })
        #expect(try savedCode() == nil)
        
        server.state.withLock { ($0.isBackupSlow, $0.isVerified) = (false, true) }
        #expect(await recovery().goOn())
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
    }
    
    /// A backup whose key this phone never got stays, as it only goes on a confirmed device.
    @Test
    func aLockedBackupIsNotDeletedToFinishTheSignUp() async {
        await signUpWithoutASignature()
        server.state.withLock {
            $0.backup = .unknown
            $0.isBackupLocked = true
        }
        #expect(await !recovery().finishSignUp())
        #expect(server.deleteCalls == 0)
        #expect(server.passphrase == nil)
    }
    
    private func signUpWithoutASignature(isFirstInstall: Bool = true) async {
        await signUp(isFirstInstall: isFirstInstall)
        server.state.withLock {
            $0.isDeviceSigned = false
            $0.backup = .enabled
        }
    }
    
    // MARK: A repair that ends halfway
    
    /// After its own backup is deleted, or while it is.
    nonisolated enum Stop: CaseIterable {
        case offlineBefore, answerIsLost, closedMeanwhile, backupsStayOff, connectionIsLostAfterwards
        case identityByAnotherPhone, olderBackupByAnotherPhone, olderOwnBackupWithKeys, resetIsCutOff, resetWantsPassword
    }
    
    /// What it believes decides whether recovery can be set up by hand, and whether a log-out warns.
    @Test(arguments: Stop.allCases, [true, false])
    func thePhoneNeverBelievesInADeletedBackup(stop: Stop, isIdentityThereNext: Bool) async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.keysOnThisPhone = 3
            $0.backupCount = 3
            $0.stop = stop
            $0.olderBackup = switch stop {
            case .olderBackupByAnotherPhone: OlderBackup(device: "SECOND", count: 1)
            case .olderOwnBackupWithKeys: OlderBackup(device: "FIRST", count: 1)
            default: nil
            }
            $0.isResetCutOff = stop == .resetIsCutOff
            $0.isResetWantingPassword = stop == .resetWantsPassword
        }
        #expect(await recovery().missingIdentity.run() != .replaced)
        
        server.state.withLock {
            $0.stop = nil
            $0.isOffline = false
            $0.isResetCutOff = false
            $0.isResetWantingPassword = false
            $0.hasIdentity = $0.hasIdentity || isIdentityThereNext
        }
        restart()
        if recovery().missingIdentity.isUnfinished {
            _ = await recovery().goOn()
        }
        #expect(!recovery().missingIdentity.isUnfinished)
        #expect(!stores.letGo.isBackupUncertain(userID: session.userId, deviceID: session.deviceId))
        
        restart()
        server.state.withLock {
            #expect(!$0.isSwitchedOff)
            let hasOlderOne = [.olderBackupByAnotherPhone, .olderOwnBackupWithKeys].contains(stop)
            #expect($0.backup == (hasOlderOne ? .unknown : .enabled))
            guard !hasOlderOne else { return }
            #expect($0.isShown)
            #expect($0.storedVersion == $0.backupVersion)
            #expect($0.backupCount == 3)
        }
    }
    
    /// "The phone can open it" is only true for the version that the SDK uses, also after a restart.
    @Test
    func anOlderOwnBackupWithKeysStaysAtTheNextTryToo() async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.keysOnThisPhone = 3
            $0.backupCount = 3
            $0.olderBackup = OlderBackup(device: "FIRST", count: 1)
        }
        for _ in 0..<2 {
            // Without a key to upload the SDK doesn't notice.
            server.state.withLock { $0.keysOnThisPhone = 0 }
            #expect(await recovery().missingIdentity.run() == .needsReset)
            #expect(await recovery().missingIdentity.run() == .needsReset)
            restart()
        }
        #expect(server.deletedVersions == ["7"])
        #expect(server.resetCalls == 0)
    }
    
    /// The call that makes the SDK forget its backup also empties recovery, and the other phone may have set that up.
    @Test(arguments: [true, false])
    func theNextStartOnlyLetsGoWhileNobodyElseHasRecovery(isIdentityThere: Bool) async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.backupCount = 3
            $0.olderBackup = OlderBackup(device: "SECOND", count: 1)
            $0.stop = .closedMeanwhile
        }
        _ = await recovery().missingIdentity.run()
        server.state.withLock {
            $0.stop = nil
            $0.isOffline = false
            $0.hasIdentity = isIdentityThere
            $0.remote = isIdentityThere ? .present : .absent
        }
        restart()
        #expect(await recovery().missingIdentity.run() == (isIdentityThere ? .notMissing : .needsReset))
        server.state.withLock {
            #expect($0.letGoCalls == (isIdentityThere ? 1 : 2))
            #expect($0.areKeysBackedUp == isIdentityThere, "The gap that stays: see the docs.")
            #expect($0.isShown && $0.backupDevice == "SECOND")
        }
        #expect(stores.letGo.isBackupUncertain(userID: session.userId, deviceID: session.deviceId) == isIdentityThere, "A log-out warns.")
    }
    
    /// Another phone deleted the one that the SDK still believes in.
    @Test
    func anOwnBackupThatTheSDKDoesNotUseStays() async {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.backupCount = 3
            $0.storedVersion = 9
        }
        #expect(await recovery().missingIdentity.run() == .needsReset)
        #expect(server.resetCalls == 0)
        server.state.withLock { #expect($0.isShown && $0.backupVersion == 7) }
    }
    
    @Test
    func theAppStartFinishesARepairOfADeviceThatIsNotConfirmed() async throws {
        server.state.withLock {
            $0.hasIdentity = false
            $0.backup = .enabled
            $0.keysOnThisPhone = 3
            $0.stop = .closedMeanwhile
        }
        _ = await recovery().missingIdentity.run()
        server.state.withLock {
            $0.stop = nil
            $0.isOffline = false
            $0.hasIdentity = true
        }
        restart()
        let setup = openApp()
        try await waitUntil { !self.recovery().missingIdentity.isUnfinished }
        server.state.withLock { #expect($0.backupCount == 3 && $0.storedVersion == 8) }
        withExtendedLifetime(setup) { }
    }
    
    /// The same as when the app is opened again: the SDK reads what it has stored, and makes a backup only if that is nothing.
    private func restart() {
        stores.letGo = WitlyBackupLetGo(defaults: UserDefaults(suiteName: "tests.\(id)") ?? .standard)
        server.state.withLock {
            $0.backup = $0.storedVersion == nil ? .unknown : .enabled
            if $0.backup == .unknown, !$0.isShown, !$0.isSwitchedOff {
                $0.makeBackup()
            }
            guard $0.keysOnThisPhone > 0, !$0.areKeysBackedUp else { return }
            // The first upload shows whether the homeserver still has that version.
            if $0.isShown, $0.backupVersion == $0.storedVersion {
                ($0.backupCount, $0.areKeysBackedUp) = ($0.keysOnThisPhone, true)
            } else {
                $0.backup = .unknown
            }
        }
    }
    
    enum NoRepair: CaseIterable {
        case identityThere, identityUnclear, identityThereByNow, firstUploadStillRunning, defaultKeyUnclear, backupUnclear
        case defaultKeyThere, backupMadeElsewhere, ownBackupWithKeysThatIsLocked
    }
    
    @Test(arguments: NoRepair.allCases)
    func nothingIsResetUnlessItIsSafe(why: NoRepair) async {
        server.state.withLock {
            $0.hasIdentity = why == .identityThere
            $0.isIdentityUnclear = why == .identityUnclear
            $0.isIdentityThereByNow = why == .identityThereByNow
            $0.recovery = why == .firstUploadStillRunning ? .unknown : .disabled
            $0.remote = why == .defaultKeyUnclear ? .indeterminate : why == .defaultKeyThere ? .present : .absent
            $0.isBackupUnclear = why == .backupUnclear
            $0.backup = why == .backupMadeElsewhere ? .enabled : .unknown
            $0.backupDevice = why == .backupMadeElsewhere ? "SECOND" : "FIRST"
            $0.isBackupLocked = why == .ownBackupWithKeysThatIsLocked
            $0.backupCount = 1
        }
        let needsReset = [.defaultKeyThere, .backupMadeElsewhere, .ownBackupWithKeysThatIsLocked].contains(why)
        #expect(await recovery().missingIdentity.run() == (needsReset ? .needsReset : .notMissing))
        #expect(server.resetCalls == 0)
        #expect(server.deleteCalls == 0)
    }
    
    @Test(arguments: [true, false])
    func aRepairThatFailsLeavesTheSetUpForLater(wantsPassword: Bool) async throws {
        await signUp()
        becomeVerified()
        server.state.withLock {
            $0.hasIdentity = false
            $0.isResetCutOff = !wantsPassword
            $0.isResetWantingPassword = wantsPassword
        }
        #expect(await !recovery().attempt())
        #expect(server.resetCalls == 1)
        #expect(server.resetCancelCalls == (wantsPassword ? 1 : 0))
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished)
        
        server.state.withLock {
            $0.isResetCutOff = false
            $0.isResetWantingPassword = false
        }
        #expect(await recovery().attempt())
        #expect(try savedCode() == server.passphrase)
    }
    
    @Test
    func aFinishedSetUpNeverLooksForAMissingIdentity() async {
        becomeVerified()
        await signUpAndTryOnce()
        server.state.withLock { $0.hasIdentity = false }
        _ = await recovery().attempt()
        #expect(server.resetCalls == 0)
    }
    
    @Test(arguments: [(RecoveryError.BackupExistsOnServer, "a message backup exists already"),
                      (.SecretStorage(errorMessage: "invented-secret"), "secret storage"),
                      (.Client(source: .MatrixApi(kind: .unknown, code: "M_UNKNOWN", msg: "invented-secret", details: "invented-secret")),
                       "the homeserver answered M_UNKNOWN"),
                      (.Client(source: .Generic(msg: "invented-secret", details: nil)), "no usable answer from the homeserver")])
    func theLogOnlyGetsTheKindOfAnError(error: RecoveryError, kind: String) {
        #expect(WitlyFirstDeviceRecovery.kind(of: error) == kind)
    }
    
    @Test
    func aSetUpThatWasCutOffIsFinishedWithTheSameCode() async throws {
        becomeVerified()
        server.state.withLock { $0.isBackupSlow = true }
        await signUpAndTryOnce()
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == nil)
        #expect(recovery().isUnfinished)
        
        server.state.withLock { $0.isBackupSlow = false }
        let setup = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        #expect(server.recoverCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aHomeserverThatDoesNotAnswerIsAskedAgain() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        await signUp()
        becomeVerified()
        reachability.send(.unreachable)
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.probeCalls == 0)
        
        reachability.send(.reachable)
        try await waitUntil { self.server.probeCalls >= 1 }
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished)
        
        server.state.withLock { $0.remote = .absent }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func itStopsAfterFiveTriesUntilTheNextStart() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        await signUp()
        becomeVerified()
        let setup = openApp(delay: .milliseconds(1))
        try await waitUntil { self.server.probeCalls == 5 }
        security.send(security.value)
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.probeCalls == 5)
        #expect(recovery().isUnfinished)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aSignOutForgetsIt() async throws {
        await signUp()
        try stores.passphrases.clear(for: recovery().account, deviceID: session.deviceId)
        #expect(!recovery().isUnfinished)
    }
    
    // MARK: Two at a time
    
    @Test
    func theUserCannotMakeAKeyMeanwhile() async {
        let controller = SecureBackupController(encryption: server.encryption())
        var states = [SecureBackupRecoveryState]()
        let cancellable = controller.recoveryState.sink { states.append($0) }
        
        let isDone = await controller.witlySetUpRecovery(isFirstTry: true) {
            guard case .failure = await controller.generateRecoveryKey(withPassphrase: nil) else {
                Issue.record("A second key was made")
                return false
            }
            return await !controller.witlySetUpRecovery(isFirstTry: true) { true }
        }
        #expect(isDone)
        #expect(server.enableCalls == 0)
        #expect(states.last == .disabled, "The banner is told to look again.")
        
        guard case .success = await controller.generateRecoveryKey(withPassphrase: nil) else {
            Issue.record("It has to work again afterwards")
            return
        }
        cancellable.cancel()
    }
    
    @Test
    func theCodeIsOnlyInDoubtOnceTheFirstTryIsOver() async {
        let controller = SecureBackupController(encryption: server.encryption())
        let clientProxy = ClientProxyMock(.init(userID: session.userId, deviceID: session.deviceId))
        clientProxy.secureBackupController = controller
        let check = WitlyRecoverySaveCheck(clientProxy: clientProxy, storage: stores.pending)
        #expect(check.state == .settled)
        
        // The first try, which leaves its mark.
        _ = await controller.witlySetUpRecovery(isFirstTry: true) {
            #expect(check.state == .settingUp)
            try? stores.pending.markStoragePending(for: session.userId, deviceID: session.deviceId)
            #expect(check.state == .settingUp)
            return false
        }
        #expect(check.state == .notConfirmed)
        
        // Later ones don't hide it, until one works.
        _ = await controller.witlySetUpRecovery(isFirstTry: false) {
            #expect(check.state == .notConfirmed)
            stores.pending.clearStoragePending(for: session.userId, deviceID: session.deviceId)
            return true
        }
        #expect(check.state == .settled)
    }
    
    /// Finishing a sign-up makes a code, so nobody may hear yet that it isn't saved. An identity alone makes none, and an earlier try
    /// may have left a code in doubt.
    @Test(arguments: [true, false], [true, false])
    func onlyASignUpThatIsFinishedWithoutAnEarlierTryIsAFirstTry(isIdentityMissing: Bool, isPending: Bool) async throws {
        await signUpWithoutASignature()
        server.state.withLock { $0.hasIdentity = !isIdentityMissing }
        if isPending {
            try stores.pending.markStoragePending(for: session.userId, deviceID: session.deviceId)
        }
        let controller = SecureBackupController(encryption: server.encryption())
        var isOnFirstTry = [Bool]()
        let cancellable = controller.recoveryState.sink { _ in isOnFirstTry.append(controller.witlyIsOnFirstTry) }
        isOnFirstTry = []
        
        _ = await WitlyMissingIdentity.replace(with: recovery(), controller: controller)
        
        #expect(isOnFirstTry.first == (!isIdentityMissing && !isPending))
        #expect(isOnFirstTry.last == false)
        #expect(server.resetCalls == (isIdentityMissing ? 1 : 0))
        cancellable.cancel()
    }
    
    @Test
    func theSavedCodeIsNotTriedMeanwhile() async throws {
        try codes.saveCode(.init(rawValue: "invented-code"), for: recovery().account)
        var isSettingUp = true
        var tries = 0
        let savedCode = WitlySavedRecoveryCode(account: recovery().account, recoveryCodes: codes, stagedPassphrases: stores.passphrases) { _ in
            tries += 1
            return true
        }
        let unfinished = WitlyUnfinishedRecovery(savedCode: savedCode, isSettingUp: { isSettingUp },
                                                 securityState: security.asCurrentValuePublisher(),
                                                 reachability: reachability.asCurrentValuePublisher(), delay: .milliseconds(1))
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await Task.sleep(for: .milliseconds(50))
        #expect(tries == 0)
        
        isSettingUp = false
        security.send(security.value)
        try await waitUntil { tries == 1 }
        withExtendedLifetime(unfinished) { }
    }
    
    // MARK: - Private
    
    nonisolated struct OlderBackup {
        let device: String
        let count: Int
    }
    
    /// Stands for the session that was saved in the keychain.
    private final nonisolated class SavedSession: ClientSessionDelegate {
        let session: Session
        
        init(session: Session) {
            self.session = session
        }
        
        func retrieveSessionFromKeychain(userId: String) throws -> Session {
            session
        }
        
        func saveSessionInKeychain(session: Session) { }
    }
    
    /// A sign-up that waits only 20 milliseconds for the device to be verified.
    private func signUp(isFirstInstall: Bool = true) async {
        let client = ClientSDKMock(.init(userID: session.userId, session: session))
        client.encryptionReturnValue = server.encryption()
        let clientFactory = ClientFactoryMock()
        clientFactory.makeAppClientCredentialsClientSessionDelegateAppSettingsAppHooksReturnValue = client
        let userSessionManager = UserSessionManagerMock(.init())
        userSessionManager.clientSessionDelegate = SavedSession(session: session)
        let restorer = WitlySessionRestorer(userSessionManager: userSessionManager, appSettings: .volatile(), appHooks: AppHooks(),
                                            clientFactory: clientFactory,
                                            cryptoIdentityStore: .init(keychainService: "tests.\(id).crypto"),
                                            recoveryStores: stores,
                                            recoveryBootstrapVerificationTimeout: .milliseconds(20),
                                            recoveryBootstrapVerificationPollInterval: .milliseconds(5))
        let result = await restorer.restore(credentials: .init(userID: session.userId, accessToken: session.accessToken,
                                                               homeserverURL: session.homeserverUrl, deviceID: session.deviceId,
                                                               isFirstInstall: isFirstInstall))
        guard case .success = result else {
            Issue.record("The sign-up itself has to work")
            return
        }
    }
    
    /// With the first try, which comes behind "Connect your first app".
    private func signUpAndTryOnce() async {
        await signUp()
        _ = await recovery().goOn()
    }
    
    /// Everything that a new start of the app reads again.
    private func recovery() -> WitlyFirstDeviceRecovery {
        WitlyFirstDeviceRecovery(encryption: server.encryption(), session: session, stores: stores)
    }
    
    private func openApp(delay: Duration = .milliseconds(20)) -> WitlyRecoverySetup {
        let recovery = recovery()
        return WitlyRecoverySetup(isUnfinished: { recovery.isUnfinished }, isRepairUnfinished: { recovery.missingIdentity.isUnfinished },
                                  attempt: { await recovery.goOn() },
                                  securityState: security.asCurrentValuePublisher(),
                                  reachability: reachability.asCurrentValuePublisher(),
                                  notificationCenter: NotificationCenter(), delay: delay)
    }
    
    private func becomeVerified(isBackupLocked: Bool = false) {
        server.state.withLock {
            $0.isVerified = true
            $0.isBackupLocked = isBackupLocked
            $0.backup = isBackupLocked ? .unknown : $0.isBackupHeld ? .creating : .enabled
        }
        security.send(.init(verificationState: .verified, recoveryState: .disabled))
    }
    
    private func savedCode() throws -> String? {
        try codes.loadCode(for: recovery().account)?.rawValue
    }
    
    private func waitUntil(_ condition: () throws -> Bool) async throws {
        for _ in 0..<500 {
            if try condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("It never happened")
    }
}

/// The set-up from the sign-up to the chats.
extension WitlyFirstDeviceRecoveryTests {
    /// The app is closed or the user logs out while the set-up waits for a backup that comes after the sign-up's limit.
    @Test(arguments: [true, false])
    func leavingWhileItWaitsForTheBackupWritesNothingAndTheNextStartGoesOn(isLogOut: Bool) async throws {
        server.state.withLock { $0.isBackupHeld = true }
        await signUp()
        becomeVerified()
        let setup = openApp()
        try await waitUntil { setup.isRunning }
        
        let running = setup.stop()
        server.state.withLock { $0.backup = .enabled }
        await running?.value
        #expect(!setup.isRunning)
        security.send(security.value)
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.enableCalls == 0)
        #expect(server.deleteCalls == 0)
        #expect(try savedCode() == nil)
        #expect(recovery().isUnfinished)
        
        if isLogOut {
            // The same account signs in again. It isn't the first time any more.
            await signUp(isFirstInstall: false)
            #expect(server.enableCalls == 0)
        }
        let next = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == server.passphrase)
        withExtendedLifetime(next) { }
    }
    
    @Test
    func theChatsGetTheSetUpOfTheSignUpWithAllItsTries() async throws {
        var tries = 0
        let verified = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: .disabled))
        let setup = WitlyRecoverySetup(isUnfinished: { true }, attempt: {
            tries += 1
            return false
        }, securityState: verified.asCurrentValuePublisher(), reachability: reachability.asCurrentValuePublisher(),
        notificationCenter: NotificationCenter(), delay: .zero)
        try await waitUntil { tries == 5 }
        
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: session.userId))))
        setup.handOver(with: userSession)
        let another = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@another:one.example.com"))))
        #expect(WitlyRecoverySetup.forChats(of: another) !== setup)
        #expect(WitlyRecoverySetup.forChats(of: userSession) === setup)
        try await waitUntil { tries == 10 && !setup.isRunning }
        
        #expect(WitlyRecoverySetup.waitInConnectedApps(of: another) == nil)
        let waitInConnectedApps = try #require(WitlyRecoverySetup.waitInConnectedApps(of: userSession))
        #expect(await waitInConnectedApps(), "It goes on after one more try")
        #expect(tries == 11)
        #expect(WitlyRecoverySetup.forChats(of: userSession) !== setup, "Only once")
    }
    
    // MARK: Before the sign-in to an app
    
    /// By a log-out, or by signing in again. What has begun to be written is waited for anyway.
    @Test
    func leavingWhileTheCodeIsWrittenStillSavesIt() async throws {
        becomeVerified()
        await signUp()
        server.state.withLock { $0.isAnswerHeld = true }
        let setup = openApp()
        try await waitUntil { self.server.enableCalls == 1 }
        
        let running = setup.stop()
        #expect(try savedCode() == nil)
        server.state.withLock { $0.isAnswerHeld = false }
        await running?.value
        #expect(try savedCode() == server.passphrase)
        #expect(!recovery().isUnfinished)
        #expect(server.enableCalls == 1)
        #expect(server.recoverCalls == 0)
    }
    
    @Test
    func anAppWaitsUntilTheCodeIsSaved() async throws {
        becomeVerified()
        await signUp()
        server.state.withLock { $0.isAnswerHeld = true }
        let setup = openApp()
        #expect(await !setup.finish(within: .milliseconds(200)))
        #expect(try savedCode() == nil)
        #expect(server.enableCalls == 1, "The try that runs goes on")
        
        server.state.withLock { $0.isAnswerHeld = false }
        #expect(await setup.finish())
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
    }
    
    /// The pause between two tries is a minute here, and nobody waits for it.
    @Test
    func aConnectionThatIsLostMeanwhileGoesOnWithTheSameCodeAtTheNextTap() async throws {
        becomeVerified()
        await signUp()
        server.state.withLock { $0.isCutOff = true }
        let setup = openApp(delay: .seconds(60))
        try await waitUntil { self.server.enableCalls == 1 && !setup.isRunning }
        reachability.send(.unreachable)
        #expect(await !setup.finish(within: .milliseconds(100)))
        #expect(server.enableCalls == 1, "Nothing is tried without a connection")
        
        server.state.withLock { $0.isCutOff = false }
        reachability.send(.reachable)
        #expect(await setup.finish())
        #expect(try savedCode() == server.passphrase)
        #expect(Set(server.triedPassphrases).count == 1)
        #expect(server.enableCalls == 2)
    }
    
    @Test
    func afterTheLastTryATapBeginsAgain() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        becomeVerified()
        await signUp()
        let setup = openApp(delay: .milliseconds(1))
        try await waitUntil { self.server.probeCalls == 5 && !setup.isRunning }
        
        server.state.withLock { $0.remote = .absent }
        #expect(await setup.finish())
        #expect(try savedCode() == server.passphrase)
    }
    
    @Test
    func aSetUpThatIsStoppedIsNotBegunAgainByAnApp() async {
        await signUp()
        let setup = openApp()
        _ = setup.stop()
        becomeVerified()
        #expect(await !setup.finish())
        #expect(server.enableCalls == 0)
    }
    
    @Test
    func anAccountWithNothingToDoDoesNotWait() async {
        reachability.send(.unreachable)
        await signUp(isFirstInstall: false)
        let setup = openApp()
        #expect(await setup.finish(within: .zero))
        #expect(await setup.wait(within: .zero))
    }
    
    /// `waitInConnectedApps` gives a try back before.
    @Test
    func connectedAppsWaitOnlyWhileATryIsLeft() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        becomeVerified()
        await signUp()
        let setup = openApp(delay: .seconds(60))
        try await waitUntil { self.server.probeCalls == 1 && !setup.isRunning }
        for tries in 2...5 {
            #expect(await !setup.wait(within: .milliseconds(200)))
            #expect(server.probeCalls == tries)
        }
        
        let start = ContinuousClock.now
        #expect(await !setup.wait(within: .seconds(30)))
        #expect(ContinuousClock.now - start < .seconds(10))
        #expect(server.probeCalls == 5)
        #expect(try savedCode() == nil)
    }
    
    @Test
    func aTapInConnectedAppsGetsATryWhenNoneIsLeft() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        becomeVerified()
        await signUp()
        let setup = openApp(delay: .milliseconds(1))
        try await waitUntil { self.server.probeCalls == 5 && !setup.isRunning }
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: session.userId))))
        setup.handOver(with: userSession)
        #expect(WitlyRecoverySetup.forChats(of: userSession) === setup)
        try await waitUntil { self.server.probeCalls == 10 && !setup.isRunning }
        
        server.state.withLock { $0.remote = .absent }
        try await Task.sleep(for: .milliseconds(100))
        #expect(try savedCode() == nil, "No try is left")
        
        let waitInConnectedApps = try #require(WitlyRecoverySetup.waitInConnectedApps(of: userSession))
        #expect(await waitInConnectedApps())
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
    }
    
    @Test
    func aTapInConnectedAppsBeginsNothingOnceItIsStopped() async throws {
        await signUp()
        let setup = openApp()
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: session.userId))))
        setup.handOver(with: userSession)
        #expect(WitlyRecoverySetup.forChats(of: userSession) === setup)
        let waitInConnectedApps = try #require(WitlyRecoverySetup.waitInConnectedApps(of: userSession))
        _ = setup.stop()
        becomeVerified()
        
        #expect(await waitInConnectedApps())
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.enableCalls == 0)
        #expect(try savedCode() == nil)
    }
    
    /// The second one takes the place of a try that hasn't begun yet.
    @Test
    func twoThatBeginAtOnceMakeOneTry() async throws {
        var tries = 0
        var isDone = false
        let verified = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: .disabled))
        let setup = WitlyRecoverySetup(isUnfinished: { !isDone }, attempt: {
            tries += 1
            guard tries > 5 else { return false }
            try? await Task.sleep(for: .milliseconds(50))
            isDone = true
            return true
        }, securityState: verified.asCurrentValuePublisher(), reachability: reachability.asCurrentValuePublisher(),
        notificationCenter: NotificationCenter(), delay: .zero)
        try await waitUntil { tries == 5 && !setup.isRunning }
        
        let first = Task { await setup.finish() }
        let second = Task { await setup.finish() }
        #expect(await first.value)
        #expect(await second.value)
        #expect(tries == 6)
    }
}
