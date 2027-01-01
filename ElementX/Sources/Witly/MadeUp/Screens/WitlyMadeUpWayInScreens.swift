//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The first page of the app.
final class WitlyMadeUpWelcomeScreen: WitlyMadeUpScreen {
    override class var name: String {
        "welcome"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { WitlyOnboardingIntroScreen(onGetStarted: { }, onSignIn: { }) })
    }
}

/// The ways to sign in. Nothing is sent before a form is filled in, or Google or Apple is chosen. `WITLY_SIGN_IN` opens
/// another page of it: `back` for somebody who has an account, `email`, `phone`, `code`, `confirm` after an account was made, or `apple` where
/// that isn't available.
final class WitlyMadeUpSignInScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingAuthViewModel?
    
    override class var name: String {
        "signIn"
    }
    
    override var view: AnyView {
        let page = ProcessInfo.witlySetting("WITLY_SIGN_IN")
        let viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(keychainService: "witly.madeup.session"),
                                                     presentationAnchor: UIWindow(), intent: page == "back" ? .signIn : .signUp)
        switch page {
        case "email": viewModel.state.mode = .emailPassword
        case "phone": viewModel.state.mode = .mobileNumber
        case "code": viewModel.state.mode = .phoneCode(phone: "+15550100")
        case "confirm": viewModel.state.mode = .emailPasswordConfirmationSent(email: "nina@example.com")
        case "apple": viewModel.state.mode = .unsupportedProvider(.apple)
        default: break
        }
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingAuthScreen(context: viewModel.context) })
    }
}

/// The wait while Witly is being set up, which never ends here. Another page is below it, as in the app. `WITLY_SETUP` shows it after two
/// minutes (`long`), or after it failed (`failed`, and `offline` without internet), or while the account is being deleted (`deleting`).
final class WitlyMadeUpSettingUpScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingAccountSetupViewModel?
    
    override class var name: String {
        "settingUp"
    }
    
    override var view: AnyView {
        let phase: WitlyAccountSetupPhase = switch ProcessInfo.witlySetting("WITLY_SETUP") {
        case "long": .takingLong
        case "failed": .failed(.other)
        case "offline": .failed(.offline)
        case "deleting": .failed(.accountDeletion)
        default: .working
        }
        let viewModel = WitlyOnboardingAccountSetupViewModel.endless(phase)
        Self.kept = viewModel
        return AnyView(WitlyMadeUpPushed { WitlyOnboardingAccountSetupScreen(context: viewModel.context) })
    }
}
#endif
