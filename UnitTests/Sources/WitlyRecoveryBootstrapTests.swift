//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Synchronization
import Testing

struct WitlyRecoveryBootstrapTests {
    @Test
    func resumesAnInterruptedAttemptWithoutEnablingAgain() async {
        let fixture = RecoveryFixture()
        let coordinator = fixture.coordinator()
        let outcome = await fixture.run(coordinator)
        #expect(outcome == .completed)
        #expect(fixture.state.withLock { $0.enableCalls } == 0)
        #expect(fixture.state.withLock { $0.recoverCalls } == 1)
        #expect(fixture.state.withLock { $0.saved?.rawValue } == "staged-test-code")
        #expect(!fixture.state.withLock { $0.pending })
    }
    
    @Test
    func rejectsUnknownRemoteStateAndMismatchedStoredCode() async {
        let fixture = RecoveryFixture()
        fixture.state.withLock { $0.remote = .indeterminate }
        let coordinator = fixture.coordinator()
        #expect(await fixture.run(coordinator) == .blockedByAmbiguousPriorAttempt)
        
        fixture.state.withLock {
            $0.remote = .present
            $0.saved = WitlyRecoveryCode(rawValue: "existing-test-code")
        }
        #expect(await fixture.run(coordinator) == .blockedByAmbiguousPriorAttempt)
        #expect(fixture.state.withLock { $0.saved?.rawValue } == "existing-test-code")
        #expect(fixture.state.withLock { $0.recoverCalls } == 0)
        #expect(fixture.state.withLock { $0.enableCalls } == 0)
        #expect(fixture.state.withLock { $0.pending })
    }
    
    @Test
    func unverifiedOrNonFirstDeviceCannotResume() async {
        let fixture = RecoveryFixture()
        let coordinator = fixture.coordinator()
        #expect(await fixture.run(coordinator, first: false) == .notEligible(.requiresFirstInstallProof))
        #expect(await fixture.run(coordinator, verified: false) == .deviceNotVerified)
        #expect(fixture.state.withLock { $0.recoverCalls } == 0)
        #expect(fixture.state.withLock { $0.pending })
    }
    
    @Test
    func unhealthyBackupKeepsPendingAndDoesNotSaveCode() async {
        let fixture = RecoveryFixture()
        let coordinator = fixture.coordinator()
        #expect(await fixture.run(coordinator, healthy: false) == .completedPendingVerification)
        #expect(fixture.state.withLock { $0.recoverCalls } == 1)
        #expect(fixture.state.withLock { $0.saved } == nil)
        #expect(fixture.state.withLock { $0.pending })
    }
    
    @Test
    func relaunchCanResumeButCannotStartFreshRecovery() async {
        let pending = RecoveryFixture()
        let pendingCoordinator = pending.coordinator()
        #expect(await pending.run(pendingCoordinator, first: false, resumeOnly: true) == .completed)
        #expect(pending.state.withLock { $0.enableCalls } == 0)
        #expect(pending.state.withLock { $0.recoverCalls } == 1)
        
        let fresh = RecoveryFixture()
        fresh.state.withLock {
            $0.attempted = false
            $0.pending = false
            $0.remote = .absent
            $0.recovery = .disabled
        }
        let freshCoordinator = fresh.coordinator()
        #expect(await fresh.run(freshCoordinator, first: false, resumeOnly: true) == .notEligible(.requiresFirstInstallProof))
        #expect(fresh.state.withLock { $0.enableCalls } == 0)
        #expect(fresh.state.withLock { $0.recoverCalls } == 0)
    }
    
    @Test
    func freshSetupSavesTheSamePassphraseThatInterruptedSetupUses() async {
        let fixture = RecoveryFixture()
        fixture.state.withLock {
            $0.attempted = false
            $0.pending = false
            $0.remote = .absent
            $0.recovery = .disabled
        }
        let coordinator = fixture.coordinator()
        #expect(await fixture.run(coordinator) == .completed)
        #expect(fixture.state.withLock { $0.enableCalls } == 1)
        #expect(fixture.state.withLock { $0.recoverCalls } == 0)
        #expect(fixture.state.withLock { $0.saved?.rawValue } == "staged-test-code")
    }
}

extension WitlyRecoveryBootstrapTests {
    @Test
    func anAttemptWithoutADefaultKeyGoesOnOnlyForThisDeviceAndItsOwnCode() async {
        let fixture = RecoveryFixture()
        fixture.state.withLock {
            $0.remote = .absent
            $0.recovery = .disabled
            $0.saved = WitlyRecoveryCode(rawValue: "existing-test-code")
        }
        let coordinator = fixture.coordinator()
        #expect(await fixture.run(coordinator, first: false, resumeOnly: true) == .blockedByAmbiguousPriorAttempt)
        fixture.state.withLock {
            $0.saved = nil
            $0.recovery = .unknown
        }
        #expect(await fixture.run(coordinator, first: false, resumeOnly: true) == .blockedByAmbiguousPriorAttempt)
        #expect(fixture.state.withLock { $0.enableCalls } == 0)
        
        fixture.state.withLock { $0.recovery = .disabled }
        #expect(await fixture.run(coordinator, first: false, resumeOnly: true) == .completed)
        #expect(fixture.state.withLock { $0.enableCalls } == 1)
        #expect(fixture.state.withLock { $0.recoverCalls } == 0)
        #expect(fixture.state.withLock { $0.saved?.rawValue } == "staged-test-code")
    }
}

extension WitlyRecoveryBootstrapTests {
    /// Both leave an event without a key, or none at all. This device still remembers its old backup, and its keys are outdated
    /// after a reset.
    @Test(arguments: [true, false], [(200, "{}"), (404, #"{"errcode":"M_NOT_FOUND"}"#)])
    func aResetOrSwitchingRecoveryOffOnAnotherDeviceStopsTheSetUp(isFirstTry: Bool, answer: (Int, String)) async {
        let fixture = RecoveryFixture()
        fixture.state.withLock {
            $0.remote = WitlyMatrix4SDefaultKeyRemoteProbe.remoteState(statusCode: answer.0, body: Data(answer.1.utf8))
            $0.recovery = .disabled
            $0.attempted = !isFirstTry
            $0.pending = !isFirstTry
            $0.canOpenRecovery = false
            $0.areKeysCurrent = false
        }
        let outcome = await fixture.run(fixture.coordinator(), first: isFirstTry, resumeOnly: !isFirstTry)
        #expect(outcome == (isFirstTry ? .notEligible(answer.0 == 200 ? .recoveryAlreadyConfigured : .indeterminate) : .blockedByAmbiguousPriorAttempt))
        #expect(fixture.state.withLock { $0.enableCalls } == 0)
        #expect(fixture.state.withLock { $0.saved } == nil)
        #expect(fixture.state.withLock { $0.pending } == !isFirstTry)
    }
    
    @Test
    func aResetOnAnotherDeviceDuringTheSetUpLeavesTheWarning() async {
        let fixture = RecoveryFixture()
        fixture.state.withLock {
            $0.attempted = false
            $0.pending = false
            $0.remote = .absent
            $0.recovery = .disabled
            $0.isResetWhileEnabling = true
        }
        #expect(await fixture.run(fixture.coordinator()) == .completedPendingVerification)
        #expect(fixture.state.withLock { $0.enableCalls } == 1)
        #expect(fixture.state.withLock { $0.saved } == nil)
        #expect(fixture.state.withLock { $0.pending })
    }
    
    @Test(arguments: [(200, #"{"key":"invented"}"#, WitlyMatrix4SDefaultKeyRemoteState.present), (200, "{}", .present), (200, "", .present), (200, "[]", .present),
                      (404, #"{"errcode":"M_NOT_FOUND"}"#, .absent), (404, "{}", .indeterminate), (502, "{}", .indeterminate)])
    func whatTheHomeserverSaysAboutTheDefaultKey(statusCode: Int, body: String, state: WitlyMatrix4SDefaultKeyRemoteState) {
        #expect(WitlyMatrix4SDefaultKeyRemoteProbe.remoteState(statusCode: statusCode, body: Data(body.utf8)) == state)
    }
}

private final nonisolated class RecoveryFixture: WitlyRecoveryPassphraseStaging, WitlyRecoveryStoragePendingIndicating,
    WitlyRecoveryCodeStoring, WitlyMatrix4SDefaultKeyProbing, Sendable {
    struct State: Sendable {
        var remote = WitlyMatrix4SDefaultKeyRemoteState.present
        var recovery = SecureBackupRecoveryState.enabled
        var attempted = true
        var pending = true
        var saved: WitlyRecoveryCode?
        var enableCalls = 0
        var recoverCalls = 0
        var canOpenRecovery = true
        var areKeysCurrent = true
        var isResetWhileEnabling = false
    }
    
    let state = Mutex(State())
    private let account = WitlyCanonicalAccount(userID: "@review-\(UUID().uuidString):example.org", homeserverURL: "https://example.org")
    
    @MainActor
    func coordinator() -> WitlyRecoveryCodeBootstrapCoordinator {
        WitlyRecoveryCodeBootstrapCoordinator(enableRecovery: { _ in
            self.state.withLock {
                $0.enableCalls += 1
                $0.recovery = .enabled
                $0.areKeysCurrent = !$0.isResetWhileEnabling
            }
        }, recoverExisting: { passphrase in
            guard passphrase == "staged-test-code", self.state.withLock({ $0.canOpenRecovery }) else { throw WitlyRecoveryCodeStoreError.conflict }
            self.state.withLock { $0.recoverCalls += 1 }
        }, areKeysCurrent: {
            self.state.withLock { $0.areKeysCurrent }
        }, remote4SDefaultKeyProbe: self, passphraseStaging: self, codeStore: self, storagePending: self)
    }
    
    @MainActor
    func run(_ coordinator: WitlyRecoveryCodeBootstrapCoordinator, first: Bool = true, verified: Bool = true,
             healthy: Bool = true, resumeOnly: Bool = false) async -> WitlyRecoveryCodeBootstrapOutcome {
        await coordinator.attemptBootstrap(for: account, deviceID: "TEST-DEVICE", accessToken: "test-token",
                                           isFirstInstallClaimed: first, resumeExistingOnly: resumeOnly,
                                           recoveryState: { self.state.withLock { $0.recovery } },
                                           isVerifiedDevice: { verified }, isBackupHealthy: { healthy })
    }
    
    func stagedPassphrase(for account: WitlyCanonicalAccount, deviceID: String) throws -> String? {
        "staged-test-code"
    }
    
    func stagePassphraseIfNeeded(_ passphrase: String, for account: WitlyCanonicalAccount, deviceID: String) throws -> WitlyRecoveryPassphraseStageResult {
        .alreadyStaged("staged-test-code")
    }
    
    func hasAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws -> Bool {
        state.withLock { $0.attempted }
    }
    
    func claimAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws -> WitlyRecoveryPassphraseMarkerClaim {
        state.withLock {
            guard !$0.attempted else { return .duplicate }
            $0.attempted = true
            return .acquired
        }
    }
    
    func releaseAttemptedMarker(for account: WitlyCanonicalAccount, deviceID: String) throws {
        Issue.record("Attempt marker must stay set")
    }
    
    func clear(for account: WitlyCanonicalAccount, deviceID: String) throws {
        Issue.record("Attempt marker must stay set")
    }
    
    func isStoragePending(for userID: String, deviceID: String) -> Bool {
        state.withLock { $0.pending }
    }
    
    func markStoragePending(for userID: String, deviceID: String) throws {
        state.withLock { $0.pending = true }
    }
    
    func clearStoragePending(for userID: String, deviceID: String) {
        state.withLock { $0.pending = false }
    }
    
    func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
        state.withLock { $0.saved }
    }
    
    func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws {
        state.withLock { $0.saved = code }
    }
    
    func fetchDefaultKeyRemoteState(homeserverURL: String, userID: String, accessToken: String) async -> WitlyMatrix4SDefaultKeyRemoteState {
        state.withLock { $0.remote }
    }
}
