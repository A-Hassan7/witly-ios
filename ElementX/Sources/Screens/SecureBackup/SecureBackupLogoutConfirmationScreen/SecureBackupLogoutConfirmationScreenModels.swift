//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

/// Receives a value once the user has generated and saved a new recovery key.
typealias SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation = AsyncStream<Void>.Continuation

enum SecureBackupLogoutConfirmationScreenViewModelAction {
    case cancel
    case checkRecoveryKey(SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation)
    case generateRecoveryKey(SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation)
    /// WITLY SEAM (log-out question): a new recovery key that starts the backup. The screen of the key ends once it is saved.
    case witlyStartBackup(SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation)
    /// WITLY SEAM (new-code): the page with the new recovery key comes in place of this one.
    case witlyShowCode
    case logout
}

nonisolated enum SecureBackupLogoutConfirmationScreenViewMode: Equatable {
    /// The user has other devices, show a friendly confirmation prompt.
    case confirmationOnly
    /// The user has a recovery key but this is their only verified device.
    case saveRecoveryKey
    /// The user has no recovery key and this is their only verified device.
    case noRecovery
    case waitingToStart(hasStalled: Bool)
    case backupOngoing(progress: Double)
    case offline
    /// WITLY SEAM (log-out question): connected, but nothing of the backup gets through.
    case witlySlowBackup
    /// WITLY SEAM (log-out question): no backup runs on this device, and a new recovery key starts one.
    case witlyNoBackup
    
    /// Whether the user is still being asked about removing the device, as opposed to the removal being underway.
    var isInitial: Bool {
        switch self {
        case .confirmationOnly, .saveRecoveryKey, .noRecovery, .witlyNoBackup: true
        default: false
        }
    }
    
    /// WITLY SEAM (new-code): only the usual question can speak of a new recovery key. Where the page says what is lost, that is the stronger
    /// warning, and it stays.
    var witlySpeaksOfNewCode: Bool {
        self == .saveRecoveryKey
    }
    
    /// WITLY SEAM (log-out question): whether the page waits for the backup.
    var witlyIsWaiting: Bool {
        switch self {
        case .waitingToStart, .backupOngoing: true
        default: false
        }
    }
    
    /// Whether the toolbar shows a button to close the screen.
    var showsCloseButton: Bool {
        switch self {
        case .confirmationOnly: false
        default: true
        }
    }
    
    /// Returns the initial mode the screen should use, based on the user's recovery options after the device has been removed.
    init(hasOtherVerifiedDevice: Bool, recoveryState: SecureBackupRecoveryState) {
        self = if hasOtherVerifiedDevice {
            .confirmationOnly
        } else if recoveryState == .enabled {
            .saveRecoveryKey // Note: We no longer check the key backup state, it shouldn't be possible to disable on its own.
        } else {
            .noRecovery
        }
    }
}

struct SecureBackupLogoutConfirmationScreenViewState: BindableState {
    let learnMoreURL: URL
    var mode: SecureBackupLogoutConfirmationScreenViewMode
    var userProfile: UserProfile
    /// WITLY SEAM (own-devices): there is another device, or the homeserver didn't say, so the page doesn't say that this is the only one.
    var witlyMayHaveOtherDevice = false
    /// WITLY SEAM (log-out question): "Log out" was tapped without a connection, and it isn't clear yet whether anything is left to back up.
    var witlyIsCheckingBackup = false
    /// WITLY SEAM (log-out question): how often a question took the place of another page by itself. Its buttons take no tap for a moment then.
    var witlyQuestionReturns = 0
    /// WITLY SEAM (log-out question): "Check my recovery code" and "Get a new code" only show while they can work.
    var witlyOffersCodeCheck = true
    var witlyOffersNewCode = true
    /// WITLY SEAM (log-out question): the pages that say what a log-out costs also say how a new code helps, which needs the server.
    var witlyIsConnected = true
    /// WITLY SEAM (log-out question): there is surely no recovery code and no other device, so a log-out costs the whole account.
    var witlyLosesAccount = false
    /// WITLY SEAM (log-out question): a new code has started the backup. The page only offers to log out once that is finished.
    var witlyWaitsForNewBackup = false
    /// WITLY SEAM (new-code): a new recovery key that the user hasn't seen. Only the usual question says so, see `witlySaysNewCode`.
    var witlyNewCode: WitlyLogoutCheck.NewCode?
    
    /// WITLY SEAM (new-code): what the page says in place of its usual text. The others keep their own.
    var witlySaysNewCode: WitlyLogoutCheck.NewCode? {
        mode.witlySpeaksOfNewCode ? witlyNewCode : nil
    }
    
    var bindings = SecureBackupLogoutConfirmationScreenBindings()
    
    var icon: (keyPath: KeyPath<CompoundIcons, Image>, style: BigIcon.Style) {
        switch mode {
        case .confirmationOnly, .saveRecoveryKey:
            (\.info, .defaultSolid)
        case .noRecovery:
            (\.errorSolid, .alertSolid)
        case .waitingToStart, .backupOngoing, .offline, .witlySlowBackup, .witlyNoBackup:
            (\.keyOffSolid, .defaultSolid)
        }
    }
    
    var title: String {
        switch mode {
        case _ where witlySaysNewCode != nil: // WITLY SEAM (new-code)
            UntranslatedL10n.screenWitlyLogoutConfirmTitle
        case _ where witlySaysLostAccount: // WITLY SEAM (log-out question)
            UntranslatedL10n.screenWitlyLogoutLostAccountTitle
        case .confirmationOnly:
            L10n.screenSignoutOtherVerifiedDeviceDialogTitle
        case .saveRecoveryKey:
            L10n.screenSignoutSaveRecoveryKeyTitle
        case .noRecovery:
            L10n.screenSignoutRecoveryDisabledTitle
        case .waitingToStart, .backupOngoing:
            L10n.screenSignoutKeyBackupOngoingTitle
        // WITLY SEAM (log-out question)
        case .offline, .witlySlowBackup:
            UntranslatedL10n.screenWitlyLogoutOfflineTitle
        case .witlyNoBackup:
            UntranslatedL10n.screenWitlyLogoutNoBackupTitle
        }
    }
    
    var subtitle: String {
        switch mode {
        case _ where witlySaysNewCode != nil: // WITLY SEAM (new-code)
            witlySaysNewCode?.sentence ?? ""
        case _ where witlySaysLostAccount: // WITLY SEAM (log-out question)
            witlyLostAccountMessage
        case .confirmationOnly:
            L10n.screenSignoutOtherVerifiedDeviceDialogContent
        case .saveRecoveryKey:
            witlyMayHaveOtherDevice ? L10n.screenSignoutOtherVerifiedDeviceDialogContent : L10n.screenSignoutSaveRecoveryKeySubtitle
        case .noRecovery:
            UntranslatedL10n.screenWitlyLogOutNoCode // WITLY SEAM (own-devices)
        case .waitingToStart, .backupOngoing:
            L10n.screenSignoutKeyBackupOngoingSubtitle
        // WITLY SEAM (log-out question)
        case .offline:
            UntranslatedL10n.screenWitlyLogoutOfflineMessage
        case .witlySlowBackup:
            UntranslatedL10n.screenWitlyLogoutSlowMessage
        case .witlyNoBackup:
            if !witlyIsConnected {
                UntranslatedL10n.screenWitlyLogoutNoBackupOfflineMessage
            } else if witlyOffersNewCode {
                UntranslatedL10n.screenWitlyLogoutNoBackupMessage
            } else {
                UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage
            }
        }
    }
}

private extension SecureBackupLogoutConfirmationScreenViewState {
    /// WITLY SEAM (log-out question): with a connection the text speaks of a code, so it needs the button.
    var witlySaysLostAccount: Bool {
        switch mode {
        case .noRecovery, .witlyNoBackup: witlyLosesAccount && (!witlyIsConnected || witlyOffersNewCode)
        case .offline: witlyLosesAccount && !witlyWaitsForNewBackup
        default: false
        }
    }
    
    var witlyLostAccountMessage: String {
        if mode == .offline || !witlyIsConnected {
            UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage
        } else if mode == .noRecovery {
            UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage
        } else {
            UntranslatedL10n.screenWitlyLogoutLostAccountMessage
        }
    }
}

struct SecureBackupLogoutConfirmationScreenBindings {
    var alertInfo: AlertInfo<SecureBackupLogoutConfirmationScreenAlertType>?
}

enum SecureBackupLogoutConfirmationScreenAlertType {
    case backupUploadFailed
    case witlyUnsentMessages // WITLY SEAM (unsent-messages)
    case witlyNoBackup // WITLY SEAM (log-out question)
    case witlyNewCode // WITLY SEAM (new-code)
}

enum SecureBackupLogoutConfirmationScreenViewAction {
    case cancel
    case checkRecoveryKey
    case generateRecoveryKey
    case witlyShowCode // WITLY SEAM (new-code)
    case logout
}
