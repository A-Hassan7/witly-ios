//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

struct WitlyRecoveryCodeEligibilityGateTests {
    @Test
    func alreadyStoredLocallyAlwaysWinsRegardlessOfRecoveryState() {
        for state: SecureBackupRecoveryState in [.disabled, .enabled, .incomplete, .unknown, .settingUp] {
            for claimed in [true, false] {
                for remoteState: WitlyMatrix4SDefaultKeyRemoteState in [.absent, .present, .removed, .indeterminate] {
                    let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: true,
                                                                                recoveryState: state,
                                                                                isFirstInstallClaimed: claimed,
                                                                                remote4SDefaultKeyState: remoteState)
                    #expect(eligibility == .alreadyStored)
                }
            }
        }
    }
    
    @Test
    func disabledRecoveryStateWithNoLocalCodeFirstInstallClaimAndConfirmedAbsentRemoteKeyIsEligible() {
        let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                    recoveryState: .disabled,
                                                                    isFirstInstallClaimed: true,
                                                                    remote4SDefaultKeyState: .absent)
        #expect(eligibility == .eligible)
    }
    
    @Test
    func disabledRecoveryStateWithNoLocalCodeButNoFirstInstallClaimRequiresProofRegardlessOfRemoteState() {
        // Two genuine devices of the same account can both observe this exact local state at the
        // same time — it must never be upgraded to `.eligible` without the backend's claim, and the
        // remote probe must never even need to be consulted to reach that conclusion.
        for remoteState: WitlyMatrix4SDefaultKeyRemoteState in [.absent, .present, .removed, .indeterminate] {
            let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                        recoveryState: .disabled,
                                                                        isFirstInstallClaimed: false,
                                                                        remote4SDefaultKeyState: remoteState)
            #expect(eligibility == .requiresFirstInstallProof)
        }
    }
    
    @Test
    func disabledRecoveryStateWithFirstInstallClaimButRemoteKeyPresentIsNeverEligible() {
        // The local SDK state and the backend claim both look fresh, but a live remote probe found
        // an existing 4S default key anyway — never overwrite blindly.
        let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                    recoveryState: .disabled,
                                                                    isFirstInstallClaimed: true,
                                                                    remote4SDefaultKeyState: .present)
        #expect(eligibility == .recoveryAlreadyConfigured)
    }
    
    @Test
    func disabledRecoveryStateWithFirstInstallClaimButIndeterminateRemoteProbeIsNeverEligible() {
        // Offline/network failure/unparseable response is never proof of absence — fail closed.
        let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                    recoveryState: .disabled,
                                                                    isFirstInstallClaimed: true,
                                                                    remote4SDefaultKeyState: .indeterminate)
        #expect(eligibility == .indeterminate)
    }
    
    @Test
    func enabledOrIncompleteRecoveryStateIsNeverEligibleRegardlessOfRemoteState() {
        for state: SecureBackupRecoveryState in [.enabled, .incomplete] {
            for claimed in [true, false] {
                for remoteState: WitlyMatrix4SDefaultKeyRemoteState in [.absent, .present, .removed, .indeterminate] {
                    let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                                recoveryState: state,
                                                                                isFirstInstallClaimed: claimed,
                                                                                remote4SDefaultKeyState: remoteState)
                    #expect(eligibility == .recoveryAlreadyConfigured)
                }
            }
        }
    }
    
    @Test
    func indeterminateRecoveryStateIsNeverEligibleRegardlessOfRemoteState() {
        for state: SecureBackupRecoveryState in [.unknown, .settingUp] {
            for claimed in [true, false] {
                for remoteState: WitlyMatrix4SDefaultKeyRemoteState in [.absent, .present, .removed, .indeterminate] {
                    let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                                recoveryState: state,
                                                                                isFirstInstallClaimed: claimed,
                                                                                remote4SDefaultKeyState: remoteState)
                    #expect(eligibility == .indeterminate)
                }
            }
        }
    }
}
