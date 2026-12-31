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

/// Connecting an app, at the page that `WITLY_CONNECT` says: `whatsAppReady` (without it as well), or what the user is told
/// before Instagram's check, `instagramSignIn`, `instagramCaptcha` or `instagramOther`.
final class WitlyMadeUpConnectScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingConnectViewModel?
    
    override class var name: String {
        "connect"
    }
    
    override var view: AnyView {
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession(keychainService: "witly.madeup.session"))
        switch ProcessInfo.witlySetting("WITLY_CONNECT") {
        case "instagramSignIn":
            viewModel.show(.madeUp("fi.mau.meta.instagram.web_challenge", field: "sessionid", isCookie: true))
        case "instagramCaptcha":
            viewModel.show(.madeUp("fi.mau.meta.instagram.web_captcha", field: "captcha_token", isCookie: false))
        case "instagramOther":
            viewModel.show(.madeUp("example", field: "example", isCookie: true))
        case "instagramLogin":
            viewModel.state.platform = .instagram
            viewModel.state.phase = .instagramLogin
        case "instagramWaiting":
            viewModel.state.platform = .instagram
            viewModel.state.phase = .instagramWaiting(.init(loginId: "example", stepId: "example", instructions: nil, displayCode: nil, txnId: nil))
        case "whatsAppNumber":
            viewModel.state.phase = .phone
        default:
            viewModel.state.phase = .ready
        }
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingConnectScreen(context: viewModel.context) })
    }
}

private extension WitlyOnboardingConnectViewModel {
    /// Without opening the window, which would load Instagram.
    func show(_ challenge: WitlyWebChallenge) {
        state.platform = .instagram
        state.phase = .instagramWebChallenge(challenge)
    }
}

private extension WitlyWebChallenge {
    static func madeUp(_ stepId: String, field: String, isCookie: Bool) -> WitlyWebChallenge {
        .init(loginId: "example", stepId: stepId, url: "https://www.instagram.com/", userAgent: nil, doneURLPattern: nil,
              fields: [.init(id: field, isRequired: true, cookieName: isCookie ? field : nil, cookieDomain: nil, fromScript: !isCookie)],
              extractJS: nil, initJS: nil, initialCookies: [])
    }
}
#endif
