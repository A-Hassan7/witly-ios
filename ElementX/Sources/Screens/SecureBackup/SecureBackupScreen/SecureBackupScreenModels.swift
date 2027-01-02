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
    
    /// WITLY SEAM (lost-backup): the page has just opened, and the server hasn't said yet whether it has a backup.
    var witlyIsAskingServer = false
    /// WITLY SEAM (lost-backup): it hasn't said whether it has one, or nobody knows yet why not.
    var witlyHasNoAnswer = false
    /// WITLY SEAM (lost-backup): the server hasn't answered since the app started or the connection came back. The SDK goes on with a backup that is gone.
    var witlyNeedsAnswer = false
    /// WITLY SEAM (lost-backup): whether no other device is signed in, for where to look for the code. Nil until that was asked.
    var witlyIsOnlyDevice: Bool?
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
        let isUnclear = (witlyHasUnclearBackup || witlyIsRecoveryUnknown) && witlyHasNoAnswer
        return (isUnclear || (witlyIsBackupUnproven && !witlyIsStillChecking)) && !witlyIsAskingServer
    }
    
    /// WITLY SEAM (lost-backup): only the phone says that the backup runs, so nothing says that it is on or that the code is saved.
    var witlyIsBackupUnproven: Bool {
        witlyNeedsAnswer && keyBackupState == .enabled && [.enabled, .disabled, .unknown].contains(recoveryState)
    }
    
    /// WITLY SEAM (lost-backup): somebody may be writing the code down, so it stays while the page asks, and also without an answer. Only what claims
    /// something makes way, and keeps its room.
    var witlyKeepsShownCode: Bool {
        witlyIsBackupUnproven && !witlyIsStillChecking && bindings.witlyIsCodeShown
    }
    
    /// WITLY SEAM (lost-backup): the page shows only its wheel then, and a code that was on screen.
    var witlyIsProvingBackup: Bool {
        witlyIsBackupUnproven && witlyIsAskingServer && !witlyIsStillChecking
    }
    
    private var witlyHasUnclearBackup: Bool {
        recoveryState == .enabled && keyBackupState == .unknown && witlyLostBackup == nil && !witlyIsStillChecking
    }
    
    /// WITLY SEAM (lost-backup): after a start without a connection. The SDK says then that the backup runs, also if the server has lost it.
    private var witlyIsRecoveryUnknown: Bool {
        recoveryState == .unknown && !witlyIsStillChecking
    }
    
    /// WITLY SEAM (lost-backup): where to look for the code. Another phone has it, or can get a new one.
    var witlyFindCodeNote: String? {
        guard witlyLostBackup == .unused, !witlyIsStillChecking, let witlyIsOnlyDevice else { return nil }
        return witlyIsOnlyDevice ? UntranslatedL10n.screenWitlySecurityUnusedBackupFindCodeAlone : UntranslatedL10n.screenWitlySecurityUnusedBackupFindCode
    }
    
    /// WITLY SEAM (lost-backup): until the server has answered the page says that it is looking, and not that the backup is off.
    var witlyIsLookingForBackup: Bool {
        witlyOffersBothCodes && witlyIsAskingServer
    }
    
    /// WITLY SEAM (lost-backup): nobody switches off a backup that is lost, or that this phone doesn't use. It comes back with a code.
    /// While the recovery is unknown only the server's own answer says that the backup is on.
    var witlyShowsBackupSwitch: Bool {
        recoveryState != .incomplete && witlyLostBackup == nil && !(witlyIsStillChecking && recoveryState == .unknown)
            && !witlyIsLookingForBackup && !witlyCanNotCheckBackup && !witlyIsBackupUnproven
            && !(witlyIsRecoveryUnknown && (witlyHasNoAnswer || keyBackupState == .unknown))
    }
    
    var bindings: SecureBackupScreenViewStateBindings
    
    var keyStorageToggleDescription: String? {
        keyBackupState.keyStorageToggleState ? nil : L10n.screenChatBackupKeyStorageDisabledError
    }
}

struct SecureBackupScreenViewStateBindings {
    var keyStorageEnabled: Bool
    var witlyIsCodeShown = false // WITLY SEAM (lost-backup)
    var alertInfo: AlertInfo<UUID>?
}

enum SecureBackupScreenViewAction {
    case recoveryKey
    case keyStorageToggled(Bool)
    case witlyEnterCode, witlyCheckBackup // WITLY SEAM (lost-backup)
}
