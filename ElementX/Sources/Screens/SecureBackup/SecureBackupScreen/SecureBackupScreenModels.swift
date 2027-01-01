//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Foundation

enum SecureBackupScreenViewModelAction {
    case manageRecoveryKey
    case witlyEnterRecoveryKey // WITLY SEAM (lost-backup)
    case disableKeyBackup
}

struct SecureBackupScreenViewState: BindableState {
    let chatBackupDetailsURL: URL
    var recoveryState = SecureBackupRecoveryState.unknown
    var keyBackupState = SecureBackupKeyBackupState.unknown
    var witlyLostBackup: WitlyLostBackup? // WITLY SEAM (lost-backup)
    var witlyUnclearCode: WitlyUnclearCode? // WITLY SEAM (new-code): nobody knows which one counts, so none is shown.
    
    /// WITLY SEAM (new-code): with an incomplete recovery only a code that somebody has helps, so that goes first.
    var witlyIsStillChecking: Bool {
        witlyUnclearCode != nil && [.enabled, .disabled].contains(recoveryState)
    }
    
    var bindings: SecureBackupScreenViewStateBindings
    
    var keyStorageToggleDescription: String? {
        keyBackupState.keyStorageToggleState ? nil : L10n.screenChatBackupKeyStorageDisabledError
    }
}

struct SecureBackupScreenViewStateBindings {
    var keyStorageEnabled: Bool
    var alertInfo: AlertInfo<UUID>?
}

enum SecureBackupScreenViewAction {
    case recoveryKey
    case keyStorageToggled(Bool)
    case witlyEnterCode // WITLY SEAM (lost-backup)
}
