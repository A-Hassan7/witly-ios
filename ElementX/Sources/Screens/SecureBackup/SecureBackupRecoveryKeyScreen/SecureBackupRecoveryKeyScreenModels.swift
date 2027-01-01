//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

enum SecureBackupRecoveryKeyScreenViewModelAction {
    case complete
    case witlyBackupIsGone // WITLY SEAM (log-out question)
}

/// Where the screen is being shown, which decides what its final button says.
enum SecureBackupRecoveryKeyScreenPresentationContext {
    case standard
    /// The screen is part of removing the device, after which the removal carries on.
    case deviceRemoval
}

enum SecureBackupRecoveryKeyScreenViewMode {
    case setupRecovery
    case changeRecovery
    case fixRecovery
    /// The user already has a recovery key and wants to make sure that it is correct.
    case checkRecovery
    case unknown
}

/// What is known about the recovery key the user has entered to check it.
nonisolated enum SecureBackupRecoveryKeyValidity: Equatable {
    case unchecked
    case checking
    case invalid
    case witlyNotChecked // WITLY SEAM (new-code): without a connection.
}

/// WITLY SEAM (new-code): why there is no new key to show.
nonisolated enum WitlyNoNewCode {
    /// The server didn't answer, and nothing was changed.
    case notConnected
    /// The server may have taken it.
    case answerLost
}

struct SecureBackupRecoveryKeyScreenViewState: BindableState {
    /// Whether the screen is presented modally or within a navigation stack.
    var isModallyPresented: Bool
    
    let mode: SecureBackupRecoveryKeyScreenViewMode
    let presentationContext: SecureBackupRecoveryKeyScreenPresentationContext
    /// Whether the new recovery key is saved and the screen is showing that it is now active.
    var isCompleted = false
    var keyValidity = SecureBackupRecoveryKeyValidity.unchecked
    var witlyIsRedesigned = WitlyRedesign.showsBoard // WITLY SEAM (backup-off)
    
    /// WITLY SEAM (new-code): only once the server has taken it.
    var recoveryKey: String?
    var witlyNoNewCode: WitlyNoNewCode?
    /// Whether there was one before that opens what it should. Otherwise nothing is said about it.
    var witlyHadWorkingCode = false
    var doneButtonEnabled = false
    
    var bindings: SecureBackupRecoveryKeyScreenViewBindings
    
    /// Setting up or changing the key goes straight to generating it, so the introduction is never seen.
    private var hasKey: Bool {
        recoveryKey != nil || witlyNoNewCode == nil // WITLY SEAM (new-code): the page stays as it is when the key comes.
    }
    
    /// The title of the button that closes the screen once the new recovery key is active.
    var completionButtonTitle: String {
        switch presentationContext {
        case .standard:
            L10n.actionDone
        case .deviceRemoval:
            UntranslatedL10n.screenWitlyAccountLogoutTitle // WITLY SEAM (log-out question)
        }
    }
    
    /// WITLY SEAM (log-out question): Element always hides it once the key is active, which leaves removing the device as the only way on.
    var hidesBackButton: Bool {
        isCompleted ? presentationContext != .deviceRemoval : !witlyCanLeave
    }
    
    /// WITLY SEAM (new-code): the new key counts already, so nobody leaves without it by mistake. Without one the page has its own "Cancel".
    var witlyCanLeave: Bool {
        recoveryKey == nil && witlyNoNewCode == nil
    }
    
    var icon: KeyPath<CompoundIcons, Image> {
        isCompleted ? \.checkCircleSolid : \.keySolid
    }
    
    var iconStyle: BigIcon.Style {
        isCompleted ? .successSolid : .defaultSolid
    }
    
    var title: String {
        guard !isCompleted else { return completedTitle }
        guard witlyNoNewCode == nil else { return UntranslatedL10n.screenWitlyNoNewCodeTitle } // WITLY SEAM (new-code)
        
        switch mode {
        case .setupRecovery:
            return hasKey ? L10n.screenRecoveryKeySaveTitle : L10n.screenRecoveryKeySetupTitle
        case .changeRecovery:
            return hasKey ? L10n.screenRecoveryKeySaveTitle : L10n.screenRecoveryKeyChangeTitle
        case .fixRecovery:
            return L10n.screenRecoveryKeyConfirmTitle
        case .checkRecovery:
            return L10n.screenRecoveryKeyCheckTitle
        default:
            return L10n.errorUnknown
        }
    }
    
    private var completedTitle: String {
        // WITLY SEAM (log-out question): "active" and "new devices" say nothing about what comes next.
        guard presentationContext != .deviceRemoval else { return UntranslatedL10n.screenWitlyLogoutCodeReadyTitle }
        
        return switch mode {
        case .checkRecovery, .fixRecovery: // WITLY SEAM (log-out question): a key that was confirmed isn't new.
            L10n.screenRecoveryKeyCheckSuccessTitle
        case .setupRecovery:
            L10n.screenCustomRecoveryKeySuccessTitle
        default:
            L10n.screenRecoveryKeySuccessTitle
        }
    }
    
    var subtitle: String? {
        guard !isCompleted else {
            // WITLY SEAM (log-out question)
            return presentationContext == .deviceRemoval ? UntranslatedL10n.screenWitlyLogoutCodeReadyMessage : L10n.screenCustomRecoveryKeySuccessSubtitle
        }
        // WITLY SEAM (new-code)
        switch witlyNoNewCode {
        case .notConnected:
            return witlyHadWorkingCode ? UntranslatedL10n.screenWitlyNoNewCodeMessage : UntranslatedL10n.screenWitlyNoNewCodeFirstMessage
        case .answerLost:
            return witlyHadWorkingCode ? UntranslatedL10n.screenWitlyNoNewCodeLostMessage : UntranslatedL10n.screenWitlyNoNewCodeLostFirstMessage
        case nil:
            break
        }
        
        switch mode {
        case .setupRecovery:
            return hasKey ? L10n.screenRecoveryKeySaveDescription : L10n.screenRecoveryKeySetupDescription
        case .changeRecovery:
            return hasKey ? L10n.screenRecoveryKeySaveDescription : L10n.screenRecoveryKeyChangeDescription
        case .fixRecovery:
            return L10n.screenRecoveryKeyConfirmDescription
        case .checkRecovery:
            return L10n.screenRecoveryKeyCheckSubtitle
        default:
            return nil
        }
    }
    
    /// Where to change the recovery key later, shown when the backup has only just been set up.
    var completionNotice: String? {
        guard isCompleted, mode == .setupRecovery else { return nil }
        // WITLY SEAM (backup-off): the redesign has other pages.
        return witlyIsRedesigned ? UntranslatedL10n.screenWitlySecurityNewCodePlace : L10n.screenCustomRecoveryKeySuccessNotice
    }
    
    var recoveryKeySubtitle: String? {
        switch mode {
        case .setupRecovery:
            return hasKey ? L10n.screenRecoveryKeySaveKeyDescription : L10n.screenRecoveryKeySetupGenerateKeyDescription
        case .changeRecovery:
            return hasKey ? L10n.screenRecoveryKeySaveKeyDescription : L10n.screenRecoveryKeyChangeGenerateKeyDescription
        case .fixRecovery:
            return L10n.screenRecoveryKeyConfirmKeyDescription
        default:
            return nil
        }
    }
}

struct SecureBackupRecoveryKeyScreenViewBindings {
    var confirmationRecoveryKey = ""
    var alertInfo: AlertInfo<UUID>?
}

enum SecureBackupRecoveryKeyScreenViewAction {
    case copyKey
    case keySaved
    case confirmKey
    /// The user has saved the key and wants to continue, which asks them to confirm that.
    case confirmKeySaved
    /// The user has seen that the new key is active.
    case complete
    /// The text in the field of the key that is being checked has changed.
    case checkedKeyChanged
    /// The user wants the key they have entered to be checked.
    case submitCheckedKey
    case cancel
    case witlyTryAgain // WITLY SEAM (new-code)
}
