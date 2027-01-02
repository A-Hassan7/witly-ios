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
/// that isn't available. Every email has an account, and no password is right. With `WITLY_SIGN_UP=confirm` a new account has to confirm its
/// email, with `weak` every new password is too weak, and with `offline` nothing answers on any form.
final class WitlyMadeUpSignInScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingAuthViewModel?
    
    override class var name: String {
        "signIn"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let signUp: WitlyMadeUpAnswer = switch ProcessInfo.witlySetting("WITLY_SIGN_UP") {
        case "confirm": #"{"id": "made-up"}"#
        case "weak": .init(#"{"error_code": "weak_password"}"#, status: 422)
        default: .init(#"{"error_code": "user_already_exists"}"#, status: 422)
        }
        var answers = ["POST /auth/v1/signup": signUp, "POST /auth/v1/token": .init(#"{"error_code": "invalid_credentials"}"#, status: 400)]
        if ProcessInfo.witlySetting("WITLY_SIGN_UP") == "offline" {
            var nothing = WitlyMadeUpAnswer("")
            nothing.isOffline = true
            answers = ["signup", "token", "otp", "verify"].reduce(into: [:]) { $0["POST /auth/v1/\($1)"] = nothing }
        }
        return super.answers.merging(answers) { $1 }
    }
    
    override var view: AnyView {
        let page = ProcessInfo.witlySetting("WITLY_SIGN_IN")
        let viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(keychainService: "witly.madeup.session"),
                                                     presentationAnchor: UIWindow(), intent: page == "back" ? .signIn : .signUp)
        let isAgain = page == "again" || page == "other"
        switch page {
        case "email": viewModel.state.mode = .emailPassword
        case "phone": viewModel.state.mode = .mobileNumber
        case "code": viewModel.state.mode = .phoneCode(phone: "+15550100")
        case "confirm": viewModel.state.mode = .emailPasswordConfirmationSent(email: "nina@example.com")
        case "again": (viewModel.state.intent, viewModel.state.words) = (.signIn, .signInAgain())
        case "other": (viewModel.state.intent, viewModel.state.words) = (.signIn, .otherAccount())
        case "apple": viewModel.state.mode = .unsupportedProvider(.apple)
        default: break
        }
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingAuthScreen(context: viewModel.context, onNotNow: isAgain ? { } : nil) })
    }
}

/// The wait while Witly is being set up, which never ends here. Another page is below it, as in the app. `WITLY_SETUP` shows it after two
/// minutes (`long`, and `paused` without an answer of the server), after it failed (`failed`), or while the account is being deleted (`deleting`).
final class WitlyMadeUpSettingUpScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingAccountSetupViewModel?
    
    override class var name: String {
        "settingUp"
    }
    
    override var view: AnyView {
        let phase: WitlyAccountSetupPhase = switch ProcessInfo.witlySetting("WITLY_SETUP") {
        case "long": .takingLong
        case "failed": .failed(.other)
        case "paused": .paused(isTakingLong: true)
        case "deleting": .failed(.accountDeletion)
        default: .working
        }
        let viewModel = WitlyOnboardingAccountSetupViewModel.endless(phase)
        Self.kept = viewModel
        return AnyView(WitlyMadeUpPushed { WitlyOnboardingAccountSetupScreen(context: viewModel.context) })
    }
}

/// The app after it was closed in the middle of the set-up, which never gets ready here. With `WITLY_SERVER=away`
/// nothing answers, and with `WITLY_SETUP=long` it takes longer than usual after five seconds already.
final class WitlyMadeUpSetupGoesOnScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingFlowCoordinator?
    
    override class var name: String {
        "setupGoesOn"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let isSettingUp: WitlyMadeUpAnswer = #"{"homeserver_id": "made-up", "status": "PROVISIONING", "doublepuppet_registered": false}"#
        guard ProcessInfo.witlySetting("WITLY_SERVER") != "away" else {
            var nothing = WitlyMadeUpAnswer("")
            nothing.isOffline = true
            // The path of AGChat's own address is empty.
            return super.answers.merging(["POST /provision": nothing, "GET ": nothing, "GET /": nothing]) { $1 }
        }
        return super.answers.merging(["POST /provision": isSettingUp, "GET /provision/status": isSettingUp]) { $1 }
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let setup = WitlyUnfinishedSetup(defaults: UserDefaults(suiteName: "witly-made-up-setup") ?? .standard)
        setup.begin(userID: WitlyMadeUp.account.userId)
        let flow = WitlyOnboardingFlowCoordinator(parameters: .init(navigationRootCoordinator: context.navigationRootCoordinator,
                                                                    presentationAnchor: UIWindow(),
                                                                    userSessionManager: UserSessionManagerMock(),
                                                                    appSettings: context.appSettings,
                                                                    appHooks: AppHooks(),
                                                                    userIndicatorController: context.userIndicatorController,
                                                                    unfinishedSetup: setup,
                                                                    usualSetupTime: .seconds(ProcessInfo.witlySetting("WITLY_SETUP") == "long" ? 5 : 120)))
        Self.kept = flow
        flow.start(animated: false)
        return nil
    }
}

/// The wait while Witly is being set up. `WITLY_SERVER` is `comesBack` for one that answers only after 25 seconds, and `away` for one that
/// never does, which the page says after a second here.
final class WitlyMadeUpSetupScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingAccountSetupViewModel?
    
    override class var name: String {
        "setup"
    }
    
    override var view: AnyView {
        let start = Date.now
        let connection: WitlySetupConnection = switch ProcessInfo.witlySetting("WITLY_SERVER") {
        case "comesBack": .init { Date.now.timeIntervalSince(start) > 25 }
        case "away": .init(patience: .seconds(1)) { false }
        default: .init { true }
        }
        let viewModel = WitlyOnboardingAccountSetupViewModel.endless(connection: connection)
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingAccountSetupScreen(context: viewModel.context) })
    }
}
#endif
