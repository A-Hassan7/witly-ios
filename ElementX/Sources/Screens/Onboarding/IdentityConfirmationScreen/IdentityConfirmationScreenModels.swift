//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Foundation

enum IdentityConfirmationScreenViewModelAction: Equatable {
    case otherDevice
    case recoveryKey
    /// Only possible in debug builds.
    case skip
    case reset(hasConfirmationOptions: Bool)
    case logoutWithoutConfirmation
    /// WITLY SEAM (account-deletion)
    case witlyDeleteAccount
    /// WITLY SEAM (start-fresh)
    case witlyStartFresh
    /// WITLY SEAM (account-deletion): they don't have what the page offers.
    case witlyLostCode(WitlyLostCode)
}

struct IdentityConfirmationScreenViewState: BindableState {
    enum AvailableActions {
        case recovery
        case interactiveVerification
    }
    
    /// WITLY SEAM (saved-code): whether the recovery code saved on this phone confirmed the device.
    enum WitlySavedCodeState {
        case untried
        case trying
        case notSaved
        case failed
    }
    
    var availableActions: [AvailableActions]?
    var witlySavedCode = WitlySavedCodeState.untried
    /// WITLY SEAM (saved-code): the homeserver showed that it can't confirm this device any more. Otherwise it may still work.
    var witlyIsSavedCodeOutdated = false
    /// WITLY SEAM (saved-code): that one was the account's, and it has another one by now, so the page can say that the code has changed.
    var witlyIsSavedCodeReplaced = false
    
    var witlySaysCodeHasChanged: Bool {
        witlySavedCode == .failed && witlyIsSavedCodeReplaced && availableActions?.contains(.recovery) == true
    }
    
    /// WITLY SEAM (saved-code): it didn't work, and nobody knows that it has changed. Only if a typed one can help.
    var witlyAsksForCode: Bool {
        witlySavedCode == .failed && !witlyIsSavedCodeReplaced && availableActions?.contains(.recovery) == true
    }
    
    /// Until then only a loading indicator is shown, so the screen doesn't flash for sessions that turn out to be verified.
    var isUnverified: Bool
    let learnMoreURL: URL
    
    var userProfile: UserProfile
    
    /// WITLY SEAM (identity-reset): "Can't confirm?"
    var witlyOffersReset = WitlyIdentityReset.isOffered
    
    /// WITLY SEAM (identity-reset): there is no other way on, besides signing out.
    var witlyOffersCheckAgain: Bool {
        !witlyOffersReset && availableActions?.isEmpty == true && ![.trying, .failed].contains(witlySavedCode)
    }
    
    /// WITLY SEAM (identity-reset): what "Try again" found when the page stays.
    enum WitlyCheckedAgain {
        case unchanged
        case noAnswer
    }
    
    var witlyCheckedAgain: WitlyCheckedAgain?
    
    /// WITLY SEAM (account-deletion): the homeserver said that nothing is left that could confirm this device, and the account can be deleted
    /// in this app. The page says so, and offers that.
    var witlyIsLocked = false
    
    /// WITLY SEAM (account-deletion): the quiet button for somebody who doesn't have what the page offers. Not where the next page
    /// couldn't offer anything else, and not while the code saved on this phone may still open everything.
    var witlyCanDeleteAccount = false
    var witlyLostCode: WitlyLostCode? {
        guard witlyCanDeleteAccount, !witlyOffersReset, witlySavedCode != .failed || witlyIsSavedCodeOutdated else { return nil }
        return availableActions.flatMap(WitlyLostCode.init)
    }
    
    /// WITLY SEAM (log-out question)
    var bindings = IdentityConfirmationScreenBindings()
}

struct IdentityConfirmationScreenBindings {
    var alertInfo: AlertInfo<IdentityConfirmationScreenAlertType>?
}

enum IdentityConfirmationScreenAlertType {
    case logout
}

enum IdentityConfirmationScreenViewAction {
    case otherDevice
    case recoveryKey
    /// WITLY SEAM (saved-code)
    case witlyRetrySavedCode
    /// WITLY SEAM (identity-reset)
    case witlyCheckAgain
    /// WITLY SEAM (account-deletion)
    case witlyDeleteAccount
    /// WITLY SEAM (start-fresh)
    case witlyStartFresh
    /// WITLY SEAM (account-deletion)
    case witlyLostCode
    /// Only possible in debug builds.
    case skip
    case reset
    case logout
}
