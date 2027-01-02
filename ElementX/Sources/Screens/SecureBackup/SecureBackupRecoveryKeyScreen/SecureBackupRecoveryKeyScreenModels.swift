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
    case witlyClosedWithoutCode // WITLY SEAM (new-code): only while removing the device, which must not go on then.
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
    // WITLY SEAM (new-code)
    case witlyNotChecked // Without a connection.
    case witlyUnclear // It didn't work, and may be right.
    case witlyBackupClosed // WITLY SEAM (kept-code): it is right, and doesn't open the backup.
}

/// WITLY SEAM (new-code): what the screen may do about a new key by itself.
nonisolated enum WitlyNewCodeEntrance {
    /// Somebody has asked for it, and has answered the question about the one from before.
    case askedFor
    /// "Set up recovery" in Chats. By now there can be a key, and then it is only entered.
    case onlyFirst
    /// "Enter recovery code" on the page that confirms a device.
    case never
}

/// WITLY SEAM (new-code): why there is no new key to show.
nonisolated enum WitlyNoNewCode {
    /// The server didn't answer, and nothing was changed.
    case notConnected
    /// The server may have taken it, and can't be asked yet.
    case stillChecking
    /// The server has said since that it hasn't taken it.
    case notTaken
    /// It had taken it. Nobody has seen the key yet.
    case unseen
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
    /// The key is one that turned up by itself, so its button is the one of the page Recovery code.
    var witlyIsCodeFound = false
    var doneButtonEnabled = false
    /// The typed one was the account's, and the server has another one now. It stays so, whatever is typed next.
    var witlyIsCodeReplaced = false
    
    var bindings: SecureBackupRecoveryKeyScreenViewBindings
    
    /// WITLY SEAM (new-code): the field and the text under it.
    var witlyIsKeyProblemRed: Bool {
        [.invalid, .witlyBackupClosed].contains(keyValidity)
    }
    
    /// WITLY SEAM (new-code): under the field, in place of what stands there. The typed key stays.
    var witlyKeyProblem: String? {
        switch keyValidity {
        case .invalid: L10n.screenRecoveryKeyConfirmErrorTitle
        case .witlyNotChecked: UntranslatedL10n.screenWitlyCodeNotChecked
        case .witlyUnclear: UntranslatedL10n.screenWitlyCodeUnclear
        case .witlyBackupClosed: UntranslatedL10n.screenWitlyCodeBackupClosed
        case .unchecked, .checking: nil
        }
    }
    
    /// WITLY SEAM (new-code): while the server hasn't taken the key yet, the introduction shows. Nobody can save one that isn't there.
    private var hasKey: Bool {
        recoveryKey != nil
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
        // WITLY SEAM (new-code)
        switch witlyNoNewCode {
        case .notConnected, .notTaken: return UntranslatedL10n.screenWitlyNoNewCodeTitle
        case .stillChecking: return UntranslatedL10n.screenWitlyNewCodeUnclearTitle
        case .unseen: return witlyHadWorkingCode ? UntranslatedL10n.screenWitlySecurityUnseenCode : UntranslatedL10n.screenWitlySecurityKeepCode
        case nil: break
        }
        guard !witlyIsCodeReplaced else { return UntranslatedL10n.screenWitlyCodeChangedTitle } // WITLY SEAM (new-code)
        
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
        case .notTaken:
            return witlyHadWorkingCode ? UntranslatedL10n.screenWitlyNoNewCodeLostMessage : UntranslatedL10n.screenWitlyNoNewCodeLostFirstMessage
        case .stillChecking:
            return (witlyHadWorkingCode ? WitlyUnclearCode.replacesOld : .first).stillCheckingMessage
        case .unseen:
            return witlyHadWorkingCode ? UntranslatedL10n.screenWitlySecurityUnseenCodeMessage : UntranslatedL10n.screenWitlySecurityKeepCodeMessage
        case nil:
            break
        }
        guard !witlyIsCodeReplaced else { return UntranslatedL10n.screenWitlyCodeChangedTyped } // WITLY SEAM (new-code)
        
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
    // WITLY SEAM (new-code)
    case witlyTryAgain
    case witlyShowCode
    /// "I've saved it", for the key that turned up by itself.
    case witlyCodeWasSaved
}
