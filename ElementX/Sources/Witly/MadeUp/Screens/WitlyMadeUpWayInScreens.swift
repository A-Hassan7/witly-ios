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
        AnyView(WitlyOnboardingIntroScreen(onGetStarted: { }, onSignIn: { }))
    }
}

/// The ways to sign in. Nothing is sent before a form is filled in, or Google or Apple is chosen.
final class WitlyMadeUpSignInScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingAuthViewModel?
    
    override class var name: String {
        "signIn"
    }
    
    override var view: AnyView {
        let viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(keychainService: "witly.madeup.session"),
                                                     presentationAnchor: UIWindow(), intent: .signUp)
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingAuthScreen(context: viewModel.context) })
    }
}
#endif
