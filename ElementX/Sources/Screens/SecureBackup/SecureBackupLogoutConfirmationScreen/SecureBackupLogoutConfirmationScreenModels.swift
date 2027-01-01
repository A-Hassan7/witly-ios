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
    
    /// Whether the user is still being asked about removing the device, as opposed to the removal being underway.
    var isInitial: Bool {
        switch self {
        case .confirmationOnly, .saveRecoveryKey, .noRecovery: true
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
    
    var bindings = SecureBackupLogoutConfirmationScreenBindings()
    
    var icon: (keyPath: KeyPath<CompoundIcons, Image>, style: BigIcon.Style) {
        switch mode {
        case .confirmationOnly, .saveRecoveryKey:
            (\.info, .defaultSolid)
        case .noRecovery:
            (\.errorSolid, .alertSolid)
        case .waitingToStart, .backupOngoing, .offline:
            (\.keyOffSolid, .defaultSolid)
        }
    }
    
    var title: String {
        switch mode {
        case .confirmationOnly:
            L10n.screenSignoutOtherVerifiedDeviceDialogTitle
        case .saveRecoveryKey:
            L10n.screenSignoutSaveRecoveryKeyTitle
        case .noRecovery:
            L10n.screenSignoutRecoveryDisabledTitle
        case .waitingToStart, .backupOngoing:
            L10n.screenSignoutKeyBackupOngoingTitle
        case .offline:
            UntranslatedL10n.screenWitlyLogoutOfflineTitle // WITLY SEAM (log-out question)
        }
    }
    
    var subtitle: String {
        switch mode {
        case .confirmationOnly:
            L10n.screenSignoutOtherVerifiedDeviceDialogContent
        case .saveRecoveryKey:
            witlyMayHaveOtherDevice ? L10n.screenSignoutOtherVerifiedDeviceDialogContent : L10n.screenSignoutSaveRecoveryKeySubtitle
        case .noRecovery:
            UntranslatedL10n.screenWitlyLogOutNoCode // WITLY SEAM (own-devices)
        case .waitingToStart, .backupOngoing:
            L10n.screenSignoutKeyBackupOngoingSubtitle
        case .offline:
            UntranslatedL10n.screenWitlyLogoutOfflineMessage // WITLY SEAM (log-out question)
        }
    }
}

struct SecureBackupLogoutConfirmationScreenBindings {
    var alertInfo: AlertInfo<SecureBackupLogoutConfirmationScreenAlertType>?
}

enum SecureBackupLogoutConfirmationScreenAlertType {
    case backupUploadFailed
    case witlyUnsentMessages // WITLY SEAM (unsent-messages)
}

enum SecureBackupLogoutConfirmationScreenViewAction {
    case cancel
    case checkRecoveryKey
    case generateRecoveryKey
    case logout
}
