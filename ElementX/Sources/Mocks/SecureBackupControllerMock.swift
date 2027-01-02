//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation

extension SecureBackupControllerMock {
    struct Configuration {
        var recoveryState: SecureBackupRecoveryState = .enabled
        var keyBackupState: SecureBackupKeyBackupState = .enabled
        var witlyIsBackupSwitchedOff: Bool? // WITLY SEAM (backup-off)
        // WITLY SEAM (log-out question)
        var witlyHasCodeOnPhone: Bool?
        var witlyIsBackedUp = true
        var witlyIsBackupOnServer: Bool? = true
        var witlyNewCodeStartsBackup: Bool? = false
        var witlyIsBackupLost: Bool?
    }
    
    convenience init(_ configuration: Configuration) {
        self.init()
        
        let recoveryStateSubject = CurrentValueSubject<SecureBackupRecoveryState, Never>(configuration.recoveryState)
        recoveryState = .init(recoveryStateSubject)
        
        let keyBackupStateSubject = CurrentValueSubject<SecureBackupKeyBackupState, Never>(configuration.keyBackupState)
        keyBackupState = .init(keyBackupStateSubject)
        // WITLY SEAM (own-devices, log-out question)
        waitForKeyBackupUploadUploadStateSubjectReturnValue = configuration.witlyIsBackedUp ? .success(()) : .failure(.failedUploadingForBackup)
        witlyHasCodeOnPhoneReturnValue = configuration.witlyHasCodeOnPhone
        witlyIsBackupOnServerClosure = { [weak self] in
            if let isOnServer = configuration.witlyIsBackupOnServer {
                self?.witlyHasBackupOnServer = isOnServer // WITLY SEAM (lost-backup)
            }
            if configuration.witlyIsBackupOnServer == false {
                keyBackupStateSubject.send(.unknown) // As `SecureBackupController` does.
            }
            return configuration.witlyIsBackupOnServer
        }
        witlyNewCodeStartsBackupAsksServerReturnValue = configuration.witlyNewCodeStartsBackup
        witlyIsBackupSwitchedOff = configuration.witlyIsBackupSwitchedOff // WITLY SEAM (backup-off)
        witlyIsBackupLost = configuration.witlyIsBackupLost // WITLY SEAM (log-out question)
        
        disableClosure = { [weak self] in
            self?.witlyIsBackupSwitchedOff = true // WITLY SEAM (backup-off)
            recoveryStateSubject.send(.disabled)
            keyBackupStateSubject.send(.unknown)
            return .success(())
        }
        
        enableClosure = { [weak self] in
            self?.witlyIsBackupSwitchedOff = false // WITLY SEAM (backup-off)
            recoveryStateSubject.send(.disabled)
            keyBackupStateSubject.send(.enabled)
            return .success(())
        }
        
        generateRecoveryKeyWithPassphraseClosure = { _ in
            recoveryStateSubject.send(.enabled)
            return .success("a1B2 C3d4 E5F6 g7H8 i9J0 K1l2 M3n4 O5p6 Q7R8 s9T0 U1v2 W3X4")
        }
        
        generateRecoveryKeyReturnValue = "a1B2 C3d4 E5F6 g7H8 i9J0 K1l2 M3n4 O5p6 Q7R8 s9T0 U1v2 W3X4"
        
        activateRecoveryKeyClosure = { [weak self] in
            self?.witlyIsBackupLost = false // WITLY SEAM (log-out question)
            keyBackupStateSubject.send(.enabled) // WITLY SEAM (log-out question): as `SecureBackupController` does.
            recoveryStateSubject.send(.enabled)
            return .success(())
        }
        
        confirmRecoveryKeyClosure = { [weak self] _ in
            // WITLY SEAM (lost-backup): as `SecureBackupController` does.
            if self?.witlyIsBackupLost == true {
                self?.witlyIsBackupLost = false
                keyBackupStateSubject.send(.enabled)
            }
            recoveryStateSubject.send(.enabled)
            return .success(())
        }
    }
}
