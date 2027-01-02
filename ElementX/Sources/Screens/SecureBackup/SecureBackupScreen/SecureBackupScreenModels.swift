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
    case witlyEnterRecoveryKey, witlyLostCode // WITLY SEAM (lost-backup)
    case disableKeyBackup
}

struct SecureBackupScreenViewState: BindableState {
    let chatBackupDetailsURL: URL
    var recoveryState = SecureBackupRecoveryState.unknown
    var keyBackupState = SecureBackupKeyBackupState.unknown
    var witlyLostBackup: WitlyLostBackup? // WITLY SEAM (lost-backup)
    var witlyUnclearCode: WitlyUnclearCode? // WITLY SEAM (new-code): nobody knows which one counts, so none is shown.
    
    /// WITLY SEAM (lost-backup): the page has just opened, and the server hasn't said yet whether it has a backup.
    var witlyIsAskingServer = false
    /// WITLY SEAM (lost-backup): it hasn't said whether it has one, or nobody knows yet why not.
    var witlyHasNoAnswer = false
    /// WITLY SEAM (lost-backup): whether no other device is signed in, for where to look for the code. Nil until that was asked.
    var witlyIsOnlyDevice: Bool?
    var witlyCanDeleteAccount = false
    /// WITLY SEAM (lost-backup): after "Try again".
    var witlyIsTryingAgain = false
    
    /// WITLY SEAM (new-code): with an incomplete recovery only a code that somebody has helps, so that goes first, unless the backup is lost.
    /// The recovery is unknown after a start without a connection.
    var witlyIsStillChecking: Bool {
        guard witlyUnclearCode != nil else { return false }
        return [.enabled, .disabled, .unknown].contains(recoveryState) || (recoveryState == .incomplete && witlyLostBackup != nil)
    }
    
    /// WITLY SEAM (lost-backup): no backup runs, and nobody can say that it is lost. The code from before may start it again all the same.
    var witlyOffersBothCodes: Bool {
        witlyHasUnclearBackup && !witlyCanNotCheckBackup
    }
    
    /// WITLY SEAM (lost-backup): the server was asked and didn't answer, so the page only says that.
    var witlyCanNotCheckBackup: Bool {
        witlyHasUnclearBackup && witlyHasNoAnswer && !witlyIsAskingServer
    }
    
    private var witlyHasUnclearBackup: Bool {
        recoveryState == .enabled && keyBackupState == .unknown && witlyLostBackup == nil && !witlyIsStillChecking
    }
    
    /// WITLY SEAM (lost-backup): another phone has the code, or can get a new one.
    var witlyFindsCodeElsewhere: Bool {
        witlyLostBackup == .unused && !witlyIsStillChecking && witlyIsOnlyDevice == false
    }
    
    /// WITLY SEAM (lost-backup): the page behind it offers to delete the account, and nothing else without the code.
    var witlyOffersLostCode: Bool {
        witlyLostBackup == .unused && !witlyIsStillChecking && witlyIsOnlyDevice == true && witlyCanDeleteAccount
    }
    
    /// WITLY SEAM (lost-backup): until the server has answered the page says that it is looking, and not that the backup is off.
    var witlyIsLookingForBackup: Bool {
        witlyOffersBothCodes && witlyIsAskingServer
    }
    
    /// WITLY SEAM (lost-backup): nobody switches off a backup that is lost, or that this phone doesn't use. It comes back with a code.
    var witlyShowsBackupSwitch: Bool {
        recoveryState != .incomplete && witlyLostBackup == nil && !(witlyIsStillChecking && recoveryState == .unknown)
            && !witlyIsLookingForBackup && !witlyCanNotCheckBackup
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
    case witlyEnterCode, witlyCheckBackup, witlyLostCode // WITLY SEAM (lost-backup)
}
