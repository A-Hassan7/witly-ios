//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Connecting an app, at the page that `WITLY_CONNECT` says: `whatsAppReady` (without it as well), or what the user is told
/// before Instagram's check, `instagramSignIn`, `instagramCaptcha` or `instagramOther`. `instagramRefused` and `instagramServerAway`
/// go through a login whose approval ends like that, and `whatsAppCode` and `whatsAppServerAway` through one with a code.
/// `choose` is the page before them, `connected` the one after them, with the arrow back, `connectedFirst` the same in onboarding, without it, and `slackEmail` and `slackWorkspace` are two of Slack's.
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
                                                        loginWaitTiming: .init(firstPause: 0.01, longestPause: 0.01),
                                                        isFirstApp: page == "connectedFirst")
        switch page {
        case "instagramSignIn":
            viewModel.show(.madeUp("fi.mau.meta.instagram.web_challenge", field: "sessionid", isCookie: true))
        case "instagramCaptcha":
            viewModel.show(.madeUp("fi.mau.meta.instagram.web_captcha", field: "captcha_token", isCookie: false))
        case "instagramOther":
            viewModel.show(.madeUp("example", field: "example", isCookie: true))
        case "choose":
            viewModel.state.isSlackOffered = true
            viewModel.state.phase = .picker
        case "connected", "connectedFirst":
            viewModel.state.phase = .connected
        case "slackEmail":
            viewModel.state.platform = .slack
            viewModel.state.phase = .slackEmail
        case "slackWorkspace":
            viewModel.state.platform = .slack
            viewModel.state.phase = .slackWorkspace(["Acme", "Globex"])
        case "instagramCode":
            let field = WitlyLoginPromptField(id: "example", label: "Code", kind: .code)
            viewModel.state.platform = .instagram
            viewModel.state.phase = .instagramVerification(.init(loginId: "example", stepId: "example", fields: [field], instructions: nil))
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
        if ["connected", "connectedFirst"].contains(page) {
            return AnyView(WitlyMadeUpPushed { WitlyOnboardingConnectScreen(context: viewModel.context) })
        }
        return AnyView(ElementNavigationStack { WitlyOnboardingConnectScreen(context: viewModel.context) })
    }
}

/// "Connect your first app" with Welcome below it, as onboarding opens it. Each app takes an hour to get ready.
final class WitlyMadeUpFirstAppScreen: WitlyMadeUpScreen {
    private static var kept: WitlyFirstAppFlow?
    
    override static var name: String {
        "firstApp"
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let stack = NavigationStackCoordinator()
        stack.setRootCoordinator(WitlyOnboardingIntroCoordinator())
        let prepare: @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(3600)) }
        let flow = WitlyFirstAppFlow(navigationStackCoordinator: stack,
                                     parameters: .init(witlySession: WitlySession(keychainService: "witly.madeup.session"), prepareBridge: prepare,
                                                       prepareInstagramBridge: prepare, prepareSlackBridge: prepare, isSlackLoginEnabled: true)) { }
        flow.start()
        Self.kept = flow
        return stack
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
