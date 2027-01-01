//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks

nonisolated extension EncryptionSDKMock {
    struct Configuration {
        var verificationState: VerificationState = .unknown
        var witlyRecoveryState: RecoveryState = .unknown // WITLY SEAM (log-out question)
    }
    
    convenience init(_ configuration: Configuration) {
        self.init()
        
        verificationStateReturnValue = configuration.verificationState
        recoveryStateReturnValue = configuration.witlyRecoveryState // WITLY SEAM (log-out question)
        restoreMissingBackupRecoveryKeyReturnValue = .backupExists // WITLY SEAM (kept-code)
        backupStateListenerListenerReturnValue = TaskHandleSDKMock()
        recoveryStateListenerListenerReturnValue = TaskHandleSDKMock()
        verificationStateListenerListenerReturnValue = TaskHandleSDKMock()
    }
}
