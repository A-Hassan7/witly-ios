//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

enum SessionVerificationScreenViewModelAction {
    case finished
}

enum SessionVerificationScreenViewAction {
    case acceptVerificationRequest
    case ignoreVerificationRequest
    case requestVerification
    case restart
    /// WITLY SEAM (emoji check)
    case witlyTryAgain
    /// WITLY SEAM (emoji check)
    case witlyAskAgain
    case accept
    case decline
    case cancel
    case done
}

struct SessionVerificationScreenViewState: BindableState {
    var flow: SessionVerificationScreenFlow // WITLY SEAM (emoji check): a page whose check failed can show the next request.
    let learnMoreURL: URL
    var ownProfile: UserProfile
    
    var verificationState: SessionVerificationScreenStateMachine.State
    
    /// WITLY SEAM (emoji check): whether somebody tapped on this device that the emojis don't match. What happened on the other one isn't known.
    var witlyEmojisDiffer = false
    /// WITLY SEAM (emoji check): whether the request is this device's own. It goes to all the others, so a device that asked before isn't named.
    var witlyAsksItself = false
    /// WITLY SEAM (emoji check): whether nobody has answered for a while, so that the page offers to ask again.
    var witlyOffersToAskAgain = false
    /// WITLY SEAM (emoji check): the name of the person in `.userInitiator`, once it is known.
    var witlyPersonName: String?
    
    var headerIcon: (keyPath: KeyPath<CompoundIcons, Image>, style: BigIcon.Style) {
        switch verificationState {
        case .initial, .acceptingVerificationRequest, .requestingVerification,
             .verificationRequestAccepted, .startingSasVerification, .sasVerificationStarted,
             .cancelling:
            switch flow {
            case .deviceInitiator, .deviceResponder:
                return (\.devices, .defaultSolid)
            case .userInitiator, .userResponder:
                return (\.userProfileSolid, .defaultSolid)
            }
        case .showingChallenge, .acceptingChallenge, .decliningChallenge:
            return (\.reactionSolid, .defaultSolid)
        case .verified:
            return (\.checkCircleSolid, .successSolid)
        case .cancelled:
            return (\.infoSolid, .alertSolid)
        }
    }
    
    var titleAccessibilityIdentifier: String {
        verificationState == .verified ? A11yIdentifiers.sessionVerificationScreen.verificationComplete : ""
    }
    
    /// WITLY SEAM (emoji check): whether this device has asked and waits for the other one, until the emojis come. Also while a check that
    /// couldn't start is being ended, or the words of the first page would flash up.
    var witlyWaitsForTheOther: Bool {
        switch verificationState {
        case .requestingVerification, .verificationRequestAccepted, .startingSasVerification, .sasVerificationStarted, .cancelling: !flow.isResponder || witlyAsksItself
        default: false
        }
    }
    
    /// WITLY SEAM (emoji check): with the ID for somebody on Matrix without a name.
    private func witlyWaitingTitle(name: String?, userID: String) -> String {
        UntranslatedL10n.screenWitlyEmojiCheckWaitingPersonTitle(WitlyPersonName.inChat(name, of: userID, isLoaded: true, platform: .unknown))
    }
    
    /// WITLY SEAM (emoji check): the sentence over "Ask again".
    var witlyAskAgainMessage: String {
        let name: String?
        switch flow {
        case .deviceInitiator, .deviceResponder: return UntranslatedL10n.screenWitlyEmojiCheckNoAnswerDeviceMessage
        case .userInitiator(let userID): name = WitlyPersonName.known(witlyPersonName, of: userID)
        case .userResponder(let details): name = WitlyPersonName.known(details.senderProfile.displayName, of: details.senderProfile.id)
        }
        
        guard let name else { return UntranslatedL10n.screenWitlyEmojiCheckNoAnswerPersonUnknownMessage }
        return UntranslatedL10n.screenWitlyEmojiCheckNoAnswerPersonMessage(name)
    }
    
    var title: String? {
        if witlyWaitsForTheOther { // WITLY SEAM (emoji check)
            switch flow {
            case .deviceInitiator, .deviceResponder: return UntranslatedL10n.screenWitlyEmojiCheckWaitingDeviceTitle
            case .userInitiator(let userID): return witlyWaitingTitle(name: witlyPersonName, userID: userID)
            case .userResponder(let details): return witlyWaitingTitle(name: details.senderProfile.displayName, userID: details.senderProfile.id)
            }
        }
        
        switch verificationState {
        case .initial, .acceptingVerificationRequest, .requestingVerification,
             .verificationRequestAccepted, .startingSasVerification, .sasVerificationStarted,
             .cancelling:
            switch flow {
            case .deviceInitiator:
                return L10n.screenSessionVerificationUseAnotherDeviceTitle
            case .userInitiator:
                return L10n.screenSessionVerificationUserInitiatorTitle
            case .deviceResponder, .userResponder:
                return L10n.screenSessionVerificationRequestTitle
            }
        case .showingChallenge:
            return L10n.screenSessionVerificationCompareEmojisTitle
        case .acceptingChallenge:
            return L10n.screenSessionVerificationCompareEmojisTitle
        case .decliningChallenge:
            return L10n.screenSessionVerificationCompareEmojisTitle
        case .verified:
            switch flow {
            case .deviceInitiator, .deviceResponder:
                return L10n.screenSessionVerificationDeviceVerified
            case .userInitiator, .userResponder:
                return L10n.commonVerificationComplete
            }
        case .cancelled:
            // WITLY SEAM (emoji check)
            return witlyEmojisDiffer ? UntranslatedL10n.screenWitlyEmojiCheckDifferentTitle : UntranslatedL10n.screenWitlyEmojiCheckFailedTitle
        }
    }
    
    var message: String {
        if witlyWaitsForTheOther { // WITLY SEAM (emoji check)
            switch flow {
            case .deviceInitiator, .deviceResponder: return UntranslatedL10n.screenWitlyEmojiCheckWaitingDeviceMessage
            case .userInitiator, .userResponder: return UntranslatedL10n.screenWitlyEmojiCheckWaitingPersonMessage
            }
        }
        
        switch verificationState {
        case .initial, .acceptingVerificationRequest, .requestingVerification,
             .verificationRequestAccepted, .startingSasVerification, .sasVerificationStarted,
             .cancelling:
            switch flow {
            case .deviceInitiator:
                return L10n.screenSessionVerificationUseAnotherDeviceSubtitle
            case .userInitiator:
                return L10n.screenSessionVerificationUserInitiatorSubtitle
            case .deviceResponder:
                return L10n.screenSessionVerificationRequestSubtitle
            case .userResponder:
                return L10n.screenSessionVerificationUserResponderSubtitle
            }
        case .showingChallenge, .acceptingChallenge, .decliningChallenge:
            switch flow {
            case .deviceInitiator, .deviceResponder:
                return L10n.screenSessionVerificationCompareEmojisSubtitle
            case .userInitiator, .userResponder:
                return L10n.screenSessionVerificationCompareEmojisUserSubtitle
            }
        case .verified:
            switch flow {
            case .deviceInitiator, .deviceResponder:
                return L10n.screenSessionVerificationCompleteSubtitle
            case .userInitiator, .userResponder:
                return L10n.screenSessionVerificationCompleteUserSubtitle
            }
            
        case .cancelled:
            // WITLY SEAM (emoji check)
            switch flow {
            case .deviceInitiator, .deviceResponder:
                return witlyEmojisDiffer ? UntranslatedL10n.screenWitlyEmojiCheckDifferentMessage : UntranslatedL10n.screenWitlyEmojiCheckFailedMessage
            case .userInitiator, .userResponder:
                return UntranslatedL10n.screenWitlyEmojiCheckFailedPersonMessage
            }
        }
    }
    
    var isWaiting: Bool {
        switch verificationState {
        case .acceptingVerificationRequest, .requestingVerification, .verificationRequestAccepted,
             .startingSasVerification, .sasVerificationStarted, .acceptingChallenge, .decliningChallenge, .cancelling:
            true
        default:
            false
        }
    }
    
    /// WITLY SEAM (emoji check): whether the page waits without any buttons below. With the emojis they stay.
    var witlyShowsWheel: Bool {
        switch verificationState {
        case .showingChallenge, .acceptingChallenge, .decliningChallenge: false
        default: isWaiting
        }
    }
    
    /// WITLY SEAM (emoji check): the way out of a sheet while it waits. The page that isn't in one has the back button.
    var witlyShowsCancelButton: Bool {
        switch flow {
        case .deviceInitiator: false
        case .deviceResponder: isWaiting
        case .userInitiator, .userResponder: true
        }
    }
    
    var showIgnoreButton: Bool {
        switch flow {
        case .deviceResponder, .userResponder:
            true
        default:
            false
        }
    }
}
