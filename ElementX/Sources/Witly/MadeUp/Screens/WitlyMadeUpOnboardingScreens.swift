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

/// The ways to sign in. Nothing is sent before a form is filled in, or Google or Apple is chosen. Every email has an account, and no
/// password is right. With `WITLY_SIGN_UP=confirm` a new account has to confirm its email, and with `weak` every new password is too weak.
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
        return super.answers.merging(["POST /auth/v1/signup": signUp,
                                      "POST /auth/v1/token": .init(#"{"error_code": "invalid_credentials"}"#, status: 400)]) { $1 }
    }
    
    override var view: AnyView {
        let viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(keychainService: "witly.madeup.session"),
                                                     presentationAnchor: UIWindow(), intent: .signUp)
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingAuthScreen(context: viewModel.context) })
    }
}

/// The app after it was closed in the middle of the set-up, which never gets ready here. With `WITLY_SERVER=away`
/// nothing answers.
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
                                                                    unfinishedSetup: setup))
        Self.kept = flow
        flow.start(animated: false)
        return nil
    }
}

/// The wait while Witly is being set up. `WITLY_SERVER` is `comesBack` for one that answers only after 25 seconds, and `away` for one that
/// never does, which the page says after a second here.
final class WitlyMadeUpSetupScreen: WitlyMadeUpScreen {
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
        return AnyView(ElementNavigationStack { WitlyOnboardingAccountSetupScreen(connection: connection) })
    }
}

/// Connecting an app, at the page that `WITLY_CONNECT` says: `whatsAppReady` (without it as well), or what the user is told
/// before Instagram's check, `instagramSignIn`, `instagramCaptcha` or `instagramOther`. `instagramRefused` and `instagramServerAway`
/// go through a login whose approval ends like that, and `whatsAppCode` and `whatsAppServerAway` through one with a code.
final class WitlyMadeUpConnectScreen: WitlyMadeUpScreen {
    private static var kept: WitlyOnboardingConnectViewModel?
    
    override class var name: String {
        "connect"
    }
    
    override var view: AnyView {
        let page = ProcessInfo.witlySetting("WITLY_CONNECT")
        let api = WitlyMadeUpLoginAPI(ending: .init(page: page))
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession(keychainService: "witly.madeup.session"),
                                                        prepareInstagramBridge: { }, whatsAppLogin: api, instagramLogin: .init(api: api),
                                                        loginWaitTiming: .init(firstPause: 0.01, longestPause: 0.01))
        switch page {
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
        case "instagramRefused", "instagramServerAway":
            viewModel.state.platform = .instagram
            viewModel.state.phase = .instagramLogin
            viewModel.state.bindings.instagramUsername = "example"
            viewModel.state.bindings.instagramPassword = "example"
            viewModel.process(viewAction: .submitInstagramCredentials)
        case "whatsAppCode", "whatsAppServerAway":
            viewModel.state.phase = .phone
            viewModel.state.bindings.phoneNumber = "+15550100"
            viewModel.process(viewAction: .submitPhone)
        case "whatsAppNumber":
            viewModel.state.phase = .phone
        default:
            viewModel.state.phase = .ready
        }
        Self.kept = viewModel
        return AnyView(ElementNavigationStack { WitlyOnboardingConnectScreen(context: viewModel.context) })
    }
}

/// A login that asks for an approval or shows a code, and then ends. Nothing leaves the phone.
private nonisolated struct WitlyMadeUpLoginAPI: WitlyBridgeLoginAPI {
    enum Ending {
        case none
        case refused
        case serverAway
        
        init(page: String?) {
            switch page {
            case "instagramRefused": self = .refused
            case "instagramServerAway", "whatsAppServerAway": self = .serverAway
            default: self = .none
            }
        }
    }
    
    let ending: Ending
    
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        WitlyInstagramLogin.passwordFlowIDs.map { .init(id: $0, name: nil, description: nil) }
    }
    
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        let types = service == .instagram ? ["username", "password"] : ["phone_number"]
        let fields = types.map { LoginStepField(type: $0, id: $0, name: $0, description: nil) }
        return .init(loginId: "example", stepId: "example", type: "user_input", instructions: nil,
                     displayAndWait: nil, userInput: .init(fields: fields), cookies: nil)
    }
    
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep {
        if stepType == "display_and_wait" {
            switch ending {
            case .none: try await Task.sleep(for: .seconds(3600))
            case .refused: throw AGChatAPIError(status: 400, detail: "example", code: "FI.MAU.META_UNSUPPORTED_WEB_CHECKPOINT")
            case .serverAway: throw AGChatAPIError(status: 502, detail: "example")
            }
        }
        let display = LoginStepDisplayAndWait(type: service == .instagram ? "nothing" : "code",
                                              data: service == .instagram ? nil : "ABCD-EFGH", imageUrl: nil)
        return .init(loginId: "example", stepId: "example", type: "display_and_wait", instructions: nil,
                     displayAndWait: display, userInput: nil, cookies: nil)
    }
    
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse {
        throw AGChatAPIError(status: 404, detail: "example")
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        throw AGChatAPIError(status: 502, detail: "example")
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
