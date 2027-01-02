//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Synchronization
import Testing

/// Step and error shapes follow docs/mobile-integration.md (flat mautrix v3 steps; backend errors carry
/// `code`). These use a scripted fake backend: they prove the app's handling, not that Instagram
/// behaves this way for a real account.
private actor FakeLoginAPI: WitlyBridgeLoginAPI {
    var flows: [String]
    /// First step of each flow, keyed by flow id; later calls pop from `submits`.
    var starts: [String: LoginStep]
    var submits: [Result<LoginStep, Error>]
    var loginStatus = "CONNECTED"
    var statusStale = false
    
    private(set) var startedFlows: [String] = []
    private(set) var submitted: [(stepType: String, data: [String: String])] = []
    private(set) var submittedTargets: [(loginID: String, stepID: String)] = []
    private(set) var cancelled: [String] = []
    
    init(flows: [String], starts: [String: LoginStep], submits: [Result<LoginStep, Error>] = []) {
        self.flows = flows
        self.starts = starts
        self.submits = submits
    }
    
    func setLoginStatus(_ status: String) {
        loginStatus = status
    }
    
    func setStatusStale(_ stale: Bool) {
        statusStale = stale
    }
    
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        flows.map { BridgeLoginFlow(id: $0, name: nil, description: nil) }
    }
    
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        startedFlows.append(flowId)
        return starts[flowId]!
    }
    
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep {
        submitted.append((stepType, data))
        submittedTargets.append((loginId, stepId))
        return try submits.removeFirst().get()
    }
    
    /// Like a server that can't end a login yet.
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse {
        cancelled.append(loginId)
        throw AGChatAPIError(status: 404, detail: "Not Found")
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        try JSONDecoder().decode(BridgeStatusResponse.self, from: Data("""
        {"bridge_id": "b", "service": "\(service.rawValue)", "deploy_status": "READY", "registration_status": "REGISTERED",
         "login_status": "\(loginStatus)", "remote_state": "CONNECTED", "remote_state_checked_at": null, "status_stale": \(statusStale)}
        """.utf8))
    }
}

private func step(_ json: String) -> LoginStep {
    // swiftlint:disable:next force_try
    try! JSONDecoder().decode(LoginStep.self, from: Data(json.utf8))
}

private let credentialsStep = step("""
{"login_id": "l1", "type": "user_input", "step_id": "creds", "instructions": "Enter your details",
 "user_input": {"fields": [{"type": "username", "id": "username", "name": "Email or username"},
                           {"type": "password", "id": "password", "name": "Password"}]}}
""")
private let codeStep = step("""
{"login_id": "l1", "type": "user_input", "step_id": "code", "instructions": "Enter the code",
 "user_input": {"fields": [{"type": "2fa_code", "id": "code", "name": "Code"}]}}
""")
private let completeStep = step("""
{"login_id": "l1", "type": "complete", "step_id": "done"}
""")
private let cookiesStep = step("""
{"login_id": "l1", "type": "cookies", "step_id": "cookies"}
""")
private let selectStep = step("""
{"login_id": "l1", "type": "user_input", "step_id": "pick",
 "user_input": {"fields": [{"type": "select", "id": "method", "name": "Method"}]}}
""")
private let approvalStep = step("""
{"login_id": "l1", "type": "display_and_wait", "step_id": "approve", "instructions": "Approve it",
 "display_and_wait": {"type": "nothing"}}
""")

private func apiError(_ status: Int, code: String?) -> AGChatAPIError {
    AGChatAPIError(status: status, detail: "x", code: code)
}

struct WitlyInstagramLoginTests {
    // MARK: - Flow selection
    
    @Test
    func usesOnlyTheWebPasswordFlowNeverAndroidOrTheCookiesFlow() async throws {
        let api = FakeLoginAPI(flows: ["instagram", "instagram-password", "android"],
                               starts: ["android": credentialsStep, "instagram-password": credentialsStep],
                               submits: [.success(codeStep)])
        let progress = try await WitlyInstagramLogin(api: api).start(username: "ali", password: "pw")
        
        #expect(await api.startedFlows == ["instagram-password"])
        #expect(await api.submitted.first?.data == ["username": "ali", "password": "pw"])
        #expect(await api.submitted.first?.stepType == "user_input")
        guard case .input(let prompt) = progress else { Issue.record("expected a prompt"); return }
        #expect(prompt.fields.map(\.kind) == [.code])
    }
    
    @Test
    func failsClearlyWhenNoPasswordFlowIsAdvertised() async {
        let api = FakeLoginAPI(flows: ["instagram"], starts: [:])
        await #expect(throws: WitlyInstagramLoginError.passwordLoginUnavailable) {
            try await WitlyInstagramLogin(api: api).start(username: "ali", password: "pw")
        }
        #expect(await api.startedFlows.isEmpty)
    }
    
    @Test
    func aFlowWhoseFirstStepIsNotCredentialsIsNotUsed() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": cookiesStep])
        await #expect(throws: WitlyInstagramLoginError.unsupportedStep) {
            try await WitlyInstagramLogin(api: api).start(username: "ali", password: "pw")
        }
        #expect(await api.submitted.isEmpty)
    }
    
    // MARK: - Steps
    
    @Test
    func completeCountsOnlyOnceTheBackendReportsConnected() async throws {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep], submits: [.success(completeStep)])
        #expect(try await WitlyInstagramLogin(api: api).start(username: "a", password: "b") == .complete)
        
        let notConnected = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep], submits: [.success(completeStep)])
        await notConnected.setLoginStatus("LOGGED_OUT")
        await #expect(throws: WitlyInstagramLoginError.failed) {
            try await WitlyInstagramLogin(api: notConnected).start(username: "a", password: "b")
        }
    }
    
    @Test
    func approvalStepsAreWaitedOnWithAnEmptyBody() async throws {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(approvalStep), .success(completeStep)])
        let login = WitlyInstagramLogin(api: api)
        guard case .wait(let wait) = try await login.start(username: "a", password: "b") else {
            Issue.record("expected a wait"); return
        }
        #expect(try await login.wait(wait) == .complete)
        #expect(await api.submitted.last?.stepType == "display_and_wait")
        #expect(await api.submitted.last?.data == [:])
    }
    
    @Test
    func stepsThatCannotBeRenderedAreRefusedNotGuessed() {
        #expect(throws: WitlyInstagramLoginError.unsupportedStep) { try WitlyInstagramLogin.progress(from: cookiesStep) }
        #expect(throws: WitlyInstagramLoginError.unsupportedStep) { try WitlyInstagramLogin.progress(from: selectStep) }
    }
    
    // MARK: - Error classification
    
    @Test(arguments: [
        ("FI.MAU.META_CHECKPOINT_ERROR", WitlyInstagramLoginError.verificationRequiredInInstagram),
        ("FI.MAU.META_CHALLENGE_ERROR", .verificationRequiredInInstagram),
        ("FI.MAU.META_GOOGLE_RECAPTCHA", .verificationRequiredInInstagram),
        ("FI.MAU.META_RATE_LIMITED", .rateLimited),
        ("FI.MAU.META_ACCOUNT_SUSPENDED", .accountSuspended),
        ("FI.MAU.META_AFAD_STOPPED", .notApproved),
        ("FI.MAU.META_UNSUPPORTED_WEB_CHECKPOINT", .verificationRequiredInInstagram),
        ("M_NOT_FOUND", .expired),
        ("M_BAD_STATE", .expired),
        ("FI.MAU.BRIDGE.LOGIN_TIMED_OUT", .expired),
        ("FI.MAU.META_CAA_FAILED", .stepFailed),
        ("FI.MAU.META_WEB_CHECKPOINT_FAILED", .stepFailed)
    ])
    func knownBridgeCodesMapToWitlyOutcomes(code: String, expected: WitlyInstagramLoginError) {
        #expect(WitlyInstagramLoginError.classify(apiError(400, code: code)) == expected)
    }
    
    @Test
    func unknownRejectionsAreRejectedAndServerFailuresAreFailures() {
        #expect(WitlyInstagramLoginError.classify(apiError(400, code: "M_UNKNOWN")) == .rejected)
        #expect(WitlyInstagramLoginError.classify(apiError(400, code: nil)) == .rejected)
        #expect(WitlyInstagramLoginError.classify(apiError(502, code: nil)) == .failed)
        #expect(WitlyInstagramLoginError.classify(apiError(503, code: "encryption_check_failed")) == .failed)
        #expect(WitlyInstagramLoginError.classify(URLError(.notConnectedToInternet)) == .failed)
    }
}

// MARK: - View model

@MainActor
struct WitlyInstagramConnectViewModelTests {
    private func makeViewModel(_ api: FakeLoginAPI) -> WitlyOnboardingConnectViewModel {
        WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareInstagramBridge: { },
                                        instagramLogin: WitlyInstagramLogin(api: api), initialPlatform: .instagram)
    }
    
    private func waitFor(_ viewModel: WitlyOnboardingConnectViewModel, _ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
    
    private func logIn(_ viewModel: WitlyOnboardingConnectViewModel) async {
        await waitFor(viewModel) { viewModel.state.phase == .instagramLogin }
        viewModel.context.instagramUsername = "ali"
        viewModel.context.instagramPassword = "pw"
        viewModel.process(viewAction: .submitInstagramCredentials)
    }
    
    @Test
    func aFinishedLoginIsRememberedAsJustConnected() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(completeStep)])
        let recent = WitlyRecentConnections()
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareInstagramBridge: { },
                                                        instagramLogin: WitlyInstagramLogin(api: api), initialPlatform: .instagram, recentConnections: recent)
        #expect(recent.apply(to: .connected, of: .instagram) == .connected)
        
        await logIn(viewModel)
        await waitFor(viewModel) { viewModel.state.phase == .connected }
        
        #expect(viewModel.state.phase == .connected)
        #expect(recent.apply(to: .connected, of: .instagram) == .connectedImportingHistory)
    }
    
    @Test
    func selectingInstagramGoesStraightToTheLoginForm() async {
        let viewModel = makeViewModel(FakeLoginAPI(flows: [], starts: [:]))
        await waitFor(viewModel) { viewModel.state.phase == .instagramLogin }
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.platform == .instagram)
    }
    
    @Test
    func twoFactorIsPartOfTheSameFlowAndTheSecretsAreCleared() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(codeStep), .success(completeStep)])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        await waitFor(viewModel) {
            if case .instagramVerification = viewModel.state.phase {
                true
            } else {
                false
            }
        }
        
        guard case .instagramVerification = viewModel.state.phase else { Issue.record("expected verification"); return }
        #expect(viewModel.context.instagramPassword.isEmpty)
        
        viewModel.context.verificationValues["code"] = "123456"
        viewModel.process(viewAction: .submitInstagramVerification)
        await waitFor(viewModel) { viewModel.state.phase == .connected }
        
        #expect(viewModel.state.phase == .connected)
        #expect(viewModel.context.verificationValues.isEmpty)
        #expect(await api.submitted.last?.data == ["code": "123456"])
    }
    
    @Test
    func aCheckpointReturnsToTheFormWithGuidanceNotRawErrors() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.failure(apiError(400, code: "FI.MAU.META_CHECKPOINT_ERROR"))])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.errorMessage == WitlyOnboardingConnectViewModel.instagramMessage(for: .verificationRequiredInInstagram, verifying: false))
        #expect(viewModel.state.errorMessage?.contains("FI.MAU") == false)
    }
    
    @Test("The bridge answers the first step with an error of its own: the page doesn't blame the internet", arguments: ["M_UNKNOWN", "M_FORBIDDEN", "FI.MAU.TEST"])
    func bridgeFailsAtTheFirstStep(code: String) async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.failure(apiError(502, code: code))])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.errorMessage == WitlyOnboardingConnectViewModel.instagramMessage(for: .stepFailed, verifying: false))
    }
    
    @Test
    func aWrongCodeCanBeRetriedOnTheSameStep() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(codeStep), .failure(apiError(400, code: nil)), .success(completeStep)])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        await waitFor(viewModel) {
            if case .instagramVerification = viewModel.state.phase {
                true
            } else {
                false
            }
        }
        
        viewModel.context.verificationValues["code"] = "000000"
        viewModel.process(viewAction: .submitInstagramVerification)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        guard case .instagramVerification = viewModel.state.phase else { Issue.record("should stay on the step"); return }
        
        viewModel.context.verificationValues["code"] = "123456"
        viewModel.process(viewAction: .submitInstagramVerification)
        await waitFor(viewModel) { viewModel.state.phase == .connected }
        #expect(viewModel.state.phase == .connected)
    }
    
    @Test
    func cancellingClearsTheSecrets() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.failure(apiError(400, code: nil))])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        #expect(!viewModel.context.instagramPassword.isEmpty) // kept so a typo can be fixed
        
        viewModel.process(viewAction: .skip)
        #expect(viewModel.context.instagramPassword.isEmpty)
    }
    
    @Test
    func emptyCredentialsAreNotSent() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep])
        let viewModel = makeViewModel(api)
        await waitFor(viewModel) { viewModel.state.phase == .instagramLogin }
        viewModel.process(viewAction: .submitInstagramCredentials)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        #expect(await api.startedFlows.isEmpty)
    }
}

// MARK: - Web challenge (CAPTCHA / checkpoint handed to the in-app browser)

private let webChallengeStep = step("""
{"login_id": "l1", "type": "cookies", "step_id": "fi.mau.meta.instagram.web_challenge",
 "instructions": "Finish the verification in the browser",
 "cookies": {"url": "https://www.instagram.com/challenge/abc/",
  "wait_for_url_pattern": "^https://www\\\\.instagram\\\\.com/(?:direct/(?:inbox/|t/[0-9]+/)?|accounts/onetap/)?(?:\\\\?.*)?$",
  "fields": [
   {"id": "sessionid", "required": true, "sources": [{"type": "cookie", "name": "sessionid", "cookie_domain": "instagram.com"}]},
   {"id": "csrftoken", "required": true, "sources": [{"type": "cookie", "name": "csrftoken", "cookie_domain": "instagram.com"}]},
   {"id": "rur", "required": false, "sources": [{"type": "cookie", "name": "rur", "cookie_domain": "instagram.com"}]}]}}
""")

private func webStep(url: String) -> LoginStep {
    step("""
    {"login_id": "l1", "type": "cookies", "step_id": "web",
     "cookies": {"url": "\(url)", "wait_for_url_pattern": "^https://www\\\\.instagram\\\\.com/$",
      "fields": [{"id": "sessionid", "required": true, "sources": [{"type": "cookie", "name": "sessionid", "cookie_domain": "instagram.com"}]}]}}
    """)
}

private func cookie(_ name: String, _ value: String = "v", domain: String = ".instagram.com", expires: Date? = nil) -> HTTPCookie {
    var properties: [HTTPCookiePropertyKey: Any] = [.name: name, .value: value, .domain: domain, .path: "/"]
    if let expires {
        properties[.expires] = expires
    }
    return HTTPCookie(properties: properties)!
}

private func challenge() throws -> WitlyWebChallenge {
    guard case .webChallenge(let challenge) = try WitlyInstagramLogin.progress(from: webChallengeStep) else {
        throw WitlyInstagramLoginError.unsupportedStep
    }
    return challenge
}

struct WitlyInstagramWebChallengeTests {
    @Test
    func aCookiesStepBecomesABrowserChallengeFromTheBridgesOwnParameters() throws {
        let challenge = try challenge()
        #expect(challenge.url.absoluteString == "https://www.instagram.com/challenge/abc/")
        #expect(challenge.loginId == "l1" && challenge.stepId == "fi.mau.meta.instagram.web_challenge")
        #expect(challenge.fields.map(\.id) == ["sessionid", "csrftoken", "rur"])
        #expect(challenge.fields.map(\.isRequired) == [true, true, false])
    }
    
    @Test("Before the window opens, each kind of check says only what is true of it")
    func whatTheUserIsTold() throws {
        func kind(_ step: LoginStep) throws -> WitlyWebChallenge.Kind {
            try WitlyWebChallenge.make(from: step, loginId: "l1").kind
        }
        #expect(try kind(webChallengeStep) == .signIn)
        #expect(try kind(captchaStep) == .captcha)
        #expect(try kind(webStep(url: "https://www.instagram.com/")) == .unknown)
        
        #expect(WitlyWebChallenge.Kind.signIn.explanation == "Instagram wants to check it’s you. What you type in the window that opens goes straight to Instagram. From this check, Witly only gets the sign-in that connects your chats.")
        #expect(WitlyWebChallenge.Kind.captcha.explanation == "Instagram wants to check you’re a real person. Do the check in the window that opens. Witly passes the result on to Instagram.")
        #expect(WitlyWebChallenge.Kind.unknown.explanation == "Instagram wants to check it’s you. Do the check in the window that opens.")
    }
    
    @Test("A step that asks for more than its kind is known to need isn't described as that kind")
    func aStepThatChanged() {
        func kind(_ stepId: String, cookieName: String?, fromScript: Bool) -> WitlyWebChallenge.Kind {
            WitlyWebChallenge(loginId: "l1", stepId: stepId, url: "https://www.instagram.com/", userAgent: nil, doneURLPattern: nil,
                              fields: [.init(id: "field", isRequired: true, cookieName: cookieName, cookieDomain: nil, fromScript: fromScript)],
                              extractJS: nil, initJS: nil, initialCookies: []).kind
        }
        #expect(kind("fi.mau.meta.instagram.web_challenge", cookieName: "sessionid", fromScript: true) == .unknown)
        #expect(kind("fi.mau.meta.instagram.web_captcha", cookieName: "sessionid", fromScript: false) == .unknown)
    }
    
    @Test(arguments: [
        "http://www.instagram.com/challenge/",
        "https://instagram.com.evil.example/challenge/",
        "https://evil.example/instagram.com/",
        "https://user:pw@www.instagram.com/",
        "https://www.instagram.com:8443/",
        "javascript:alert(1)"
    ])
    func untrustedChallengeURLsAreNeverOpened(url: String) {
        #expect(throws: WitlyInstagramLoginError.unsupportedStep) {
            try WitlyInstagramLogin.progress(from: webStep(url: url))
        }
    }
    
    @Test
    func aBrowserStepWithoutFieldsOrHiddenOrWithABadPatternIsRefused() {
        let noFields = step("""
        {"login_id": "l1", "type": "cookies", "step_id": "w",
         "cookies": {"url": "https://www.instagram.com/", "wait_for_url_pattern": "^https://x$"}}
        """)
        let hidden = step("""
        {"login_id": "l1", "type": "cookies", "step_id": "w",
         "cookies": {"url": "https://www.instagram.com/", "hidden": true, "fields": [{"id": "sessionid", "required": true}]}}
        """)
        let badPattern = step("""
        {"login_id": "l1", "type": "cookies", "step_id": "w",
         "cookies": {"url": "https://www.instagram.com/", "wait_for_url_pattern": "([", "fields": [{"id": "sessionid", "required": true}]}}
        """)
        let scriptFieldWithoutScript = step("""
        {"login_id": "l1", "type": "cookies", "step_id": "w",
         "cookies": {"url": "https://www.instagram.com/",
          "fields": [{"id": "captcha_token", "required": true, "sources": [{"type": "special", "name": "captcha_token"}]}]}}
        """)
        for refused in [noFields, hidden, badPattern, scriptFieldWithoutScript] {
            #expect(throws: WitlyInstagramLoginError.unsupportedStep) { try WitlyInstagramLogin.progress(from: refused) }
        }
    }
    
    @Test
    func landingOnTheLoggedInPageIsRecognisedButTheChallengePageIsNot() throws {
        let challenge = try challenge()
        #expect(challenge.isAtDoneURL(URL(string: "https://www.instagram.com/")))
        #expect(challenge.isAtDoneURL(URL(string: "https://www.instagram.com/direct/inbox/")))
        #expect(!challenge.isAtDoneURL(URL(string: "https://www.instagram.com/challenge/abc/")))
        #expect(!challenge.isAtDoneURL(URL(string: "https://www.instagram.com/accounts/login/")))
        #expect(!challenge.isAtDoneURL(URL(string: "https://evil.example/")))
        #expect(!challenge.isAtDoneURL(nil))
    }
    
    @Test
    func cookiesAreOnlyReleasedOnceEveryRequiredOneExists() throws {
        let challenge = try challenge()
        #expect(challenge.values(cookies: [cookie("csrftoken")]) == nil)
        #expect(challenge.values(cookies: [cookie("sessionid"), cookie("csrftoken"), cookie("unrelated", "secret")]) == ["sessionid": "v", "csrftoken": "v"])
        #expect(challenge.values(cookies: [cookie("sessionid"), cookie("csrftoken"), cookie("rur", "r")])?["rur"] == "r")
    }
    
    @Test
    func wrongDomainEmptyAndExpiredCookiesDoNotCount() throws {
        let challenge = try challenge()
        let jar = [cookie("sessionid", domain: ".evil.example"), cookie("csrftoken", ""), cookie("sessionid", expires: Date(timeIntervalSinceNow: -60))]
        #expect(challenge.values(cookies: jar + [cookie("csrftoken")]) == nil)
        #expect(challenge.values(cookies: [cookie("sessionid", domain: "www.instagram.com"), cookie("csrftoken", domain: "instagram.com")]) != nil)
    }
    
    @Test
    func navigationIsLimitedToInstagramAndFacebook() throws {
        #expect(try WitlyWebChallenge.isTrustedPageURL(#require(URL(string: "https://www.instagram.com/accounts/login/"))))
        #expect(try WitlyWebChallenge.isTrustedPageURL(#require(URL(string: "https://www.facebook.com/login/"))))
        #expect(try !WitlyWebChallenge.isTrustedPageURL(#require(URL(string: "https://www.google.com/recaptcha/"))))
    }
    
    @Test
    func submittingCookiesResumesTheSameLogin() async throws {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(webChallengeStep), .success(completeStep)])
        let login = WitlyInstagramLogin(api: api)
        guard case .webChallenge(let challenge) = try await login.start(username: "a", password: "b") else {
            Issue.record("expected a browser challenge"); return
        }
        #expect(try await login.submitCookies(challenge, values: ["sessionid": "s", "csrftoken": "c"]) == .complete)
        #expect(await api.submitted.last?.stepType == "cookies")
        #expect(await api.submitted.last?.data == ["sessionid": "s", "csrftoken": "c"])
    }
    
    @Test
    func theCookieLoginFlowIsNeverStarted() async {
        let api = FakeLoginAPI(flows: ["instagram", "android"], starts: ["instagram": webChallengeStep, "android": credentialsStep])
        await #expect(throws: WitlyInstagramLoginError.passwordLoginUnavailable) {
            try await WitlyInstagramLogin(api: api).start(username: "a", password: "b")
        }
        #expect(await api.startedFlows.isEmpty)
    }
}

@MainActor
struct WitlyInstagramWebChallengeViewModelTests {
    private func makeViewModel(_ api: FakeLoginAPI) -> WitlyOnboardingConnectViewModel {
        WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareInstagramBridge: { },
                                        instagramLogin: WitlyInstagramLogin(api: api), initialPlatform: .instagram)
    }
    
    private func waitFor(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
    
    private func logIn(_ viewModel: WitlyOnboardingConnectViewModel) async {
        await waitFor { viewModel.state.phase == .instagramLogin }
        viewModel.context.instagramUsername = "ali"
        viewModel.context.instagramPassword = "pw"
        viewModel.process(viewAction: .submitInstagramCredentials)
        await waitFor {
            if case .instagramWebChallenge = viewModel.state.phase {
                true
            } else {
                false
            }
        }
    }
    
    @Test
    func aChallengeOpensTheBrowserSheetAndTheLoginContinuesAfterwards() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(webChallengeStep), .success(completeStep)])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        
        guard case .instagramWebChallenge = viewModel.state.phase else { Issue.record("expected the challenge phase"); return }
        #expect(viewModel.context.isShowingWebChallenge)
        #expect(viewModel.context.instagramPassword.isEmpty)
        
        viewModel.process(viewAction: .finishWebChallenge(cookies: ["sessionid": "s", "csrftoken": "c"]))
        #expect(!viewModel.context.isShowingWebChallenge)
        await waitFor { viewModel.state.phase == .connected }
        #expect(viewModel.state.phase == .connected)
        #expect(await api.submitted.last?.stepType == "cookies")
    }
    
    @Test
    func cancellingTheSheetSubmitsNothingAndCanBeReopened() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep], submits: [.success(webChallengeStep)])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        
        viewModel.process(viewAction: .cancelWebChallenge)
        #expect(!viewModel.context.isShowingWebChallenge)
        #expect(await api.submitted.count == 1)
        
        viewModel.process(viewAction: .reopenWebChallenge)
        #expect(viewModel.context.isShowingWebChallenge)
    }
    
    @Test
    func aFailureAfterTheBrowserReturnsToTheFormWithAMessage() async {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(webChallengeStep), .failure(apiError(400, code: "FI.MAU.META_CHECKPOINT_ERROR"))])
        let viewModel = makeViewModel(api)
        await logIn(viewModel)
        
        viewModel.process(viewAction: .finishWebChallenge(cookies: ["sessionid": "s", "csrftoken": "c"]))
        await waitFor { viewModel.state.errorMessage != nil }
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.errorMessage?.contains("FI.MAU") == false)
    }
}

// MARK: - Instagram reCAPTCHA (bridge step fi.mau.meta.instagram.web_captcha)

/// Shape from mautrix-meta v0.2611.0 `instagramAuthPlatformCaptchaStep`: no URL pattern, one `special`
/// field filled by `extract_js`, which resolves with `{captcha_token}` once the reCAPTCHA is solved.
private let captchaStep = step("""
{"login_id": "l1", "type": "cookies", "step_id": "fi.mau.meta.instagram.web_captcha",
 "instructions": "Complete Instagram's CAPTCHA in the embedded browser.",
 "cookies": {"url": "https://www.instagram.com/accounts/login/", "user_agent": "Mozilla/5.0 Test",
  "extract_js": "(config => Promise.resolve({captcha_token: 't'}))({})",
  "fields": [{"id": "captcha_token", "required": true, "sources": [{"type": "special", "name": "captcha_token"}]}]}}
""")

struct WitlyInstagramCaptchaTests {
    private func captcha() throws -> WitlyWebChallenge {
        guard case .webChallenge(let challenge) = try WitlyInstagramLogin.progress(from: captchaStep) else {
            throw WitlyInstagramLoginError.unsupportedStep
        }
        return challenge
    }
    
    @Test
    func theCaptchaStepBecomesABrowserChallengeThatRunsTheBridgeScript() throws {
        let challenge = try captcha()
        #expect(challenge.url.absoluteString == "https://www.instagram.com/accounts/login/")
        #expect(challenge.doneURLPattern == nil)
        #expect(challenge.extractJS?.isEmpty == false)
        #expect(challenge.userAgent == "Mozilla/5.0 Test")
        #expect(challenge.fields == [WitlyWebChallengeField(id: "captcha_token", isRequired: true, cookieName: nil,
                                                            cookieDomain: nil, fromScript: true)])
    }
    
    @Test
    func withNoPatternAnyTrustedPageCountsButOthersNever() throws {
        let challenge = try captcha()
        #expect(challenge.isAtDoneURL(URL(string: "https://www.instagram.com/accounts/login/")))
        #expect(!challenge.isAtDoneURL(URL(string: "https://evil.example/")))
        #expect(!challenge.isAtDoneURL(nil))
    }
    
    @Test
    func onlyTheSolvedTokenIsHandedBackAndNothingBeforeIt() throws {
        let challenge = try captcha()
        #expect(challenge.values(cookies: [cookie("sessionid")]) == nil)
        #expect(challenge.values(cookies: [], scriptResult: ["captcha_token": "  "]) == nil)
        #expect(challenge.values(cookies: [cookie("sessionid")], scriptResult: ["captcha_token": "tok", "extra": "x"])
            == ["captcha_token": "tok"])
    }
    
    @Test
    func submittingTheTokenResumesTheSameLogin() async throws {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(captchaStep), .success(completeStep)])
        let login = WitlyInstagramLogin(api: api)
        guard case .webChallenge(let challenge) = try await login.start(username: "a", password: "b") else {
            Issue.record("expected the CAPTCHA browser step"); return
        }
        #expect(try await login.submitCookies(challenge, values: ["captcha_token": "tok"]) == .complete)
        #expect(await api.submitted.last?.stepType == "cookies")
        #expect(await api.submitted.last?.data == ["captcha_token": "tok"])
    }
    
    @Test
    func aRejectedCaptchaComesBackAsAFreshCaptchaStep() async throws {
        let api = FakeLoginAPI(flows: ["instagram-password"], starts: ["instagram-password": credentialsStep],
                               submits: [.success(captchaStep), .success(captchaStep)])
        let login = WitlyInstagramLogin(api: api)
        guard case .webChallenge(let challenge) = try await login.start(username: "a", password: "b") else {
            Issue.record("expected the CAPTCHA browser step"); return
        }
        guard case .webChallenge = try await login.submitCookies(challenge, values: ["captcha_token": "tok"]) else {
            Issue.record("expected another CAPTCHA step"); return
        }
    }
}

// MARK: - Slack email sign-in

/// Synthetic flat steps shaped like the documented bridge contract; no live Slack is involved.
private func slackInputStep(_ stepID: String, fieldID: String, type: String = "string", options: [String]? = nil, loginID: String = "sl1") -> LoginStep {
    let optionsJSON = options.map { ", \"options\": [" + $0.map { "\"\($0)\"" }.joined(separator: ",") + "]" } ?? ""
    return step("""
    {"login_id": "\(loginID)", "type": "user_input", "step_id": "\(stepID)",
     "user_input": {"fields": [{"type": "\(type)", "id": "\(fieldID)", "name": "Label"\(optionsJSON)}]}}
    """)
}

private let slackEmailStep = slackInputStep(WitlySlackStepID.enterEmail, fieldID: "email", type: "email")
private let slackCodeStep = slackInputStep(WitlySlackStepID.enterEmailCode, fieldID: "code", type: "2fa_code")
private let slackMFAStep = slackInputStep(WitlySlackStepID.twoFactor, fieldID: "totp", type: "2fa_code")
private let slackWorkspaceStep = slackInputStep(WitlySlackStepID.selectWorkspace, fieldID: "team", type: "select", options: ["Acme", "Globex"])
private let slackCompleteStep = step("""
{"login_id": "sl1", "type": "complete", "step_id": "done"}
""")
private let slackWorkspaceBrowserStep = step("""
{"login_id": "sl1", "type": "cookies", "step_id": "\(WitlySlackStepID.workspaceBrowser)"}
""")

/// A public Google test-style key shape: 40 characters of letters, digits, `-` and `_`.
private let slackTestSiteKey = "6LeIxAcTAAAAAJcZVRqyHh71UMIEGNQ_MXjiZKhI"
private let slackTestToken = String(repeating: "a1B2", count: 30) + "-_.="

/// The pinned bridge script (mautrix/slack v0.2611.0 `login-email-captcha.js`), byte for byte.
private let slackCaptchaTemplate = #"""
config => {
  if (!window.__mautrixSlackCaptchaPromise) {
    window.__mautrixSlackCaptchaPromise = new Promise((resolve, reject) => {
      window.__mautrixSlackRecaptchaLoaded = () => {
        const overlay = document.createElement('div')
        // Google's reCAPTCHA challenge popup uses z-index 2000000000.
        overlay.style.cssText = 'position:fixed;inset:0;z-index:1999999999;' +
          'background:#fff;display:flex;align-items:center;' +
          'justify-content:center;padding:2rem'

        const content = document.createElement('div')
        content.style.cssText = 'display:flex;flex-direction:column;gap:1rem;' +
          'align-items:center;text-align:center;font:16px sans-serif;color:#1d1c1d'

        const heading = document.createElement('strong')
        heading.textContent = 'Complete the Slack verification'
        const challenge = document.createElement('div')
        content.append(heading, challenge)
        overlay.append(content)
        document.body.append(overlay)

        grecaptcha.render(challenge, {
          sitekey: config.siteKey,
          callback: token => resolve({ captcha_token: token }),
          'error-callback': () => reject(new Error('Slack reCAPTCHA failed')),
          'expired-callback': () => reject(new Error('Slack reCAPTCHA token expired')),
        })
      }

      const script = document.createElement('script')
      script.src = 'https://www.google.com/recaptcha/api.js?render=explicit&onload=__mautrixSlackRecaptchaLoaded'
      script.async = true
      script.defer = true
      script.onerror = () => reject(new Error('failed to load Slack reCAPTCHA'))
      document.head.append(script)
    })
  }

  return window.__mautrixSlackCaptchaPromise
}

"""#

/// What the bridge sends as `extract_js`: `"(" + template + ")(" + {"siteKey": …} + ")"`.
private func slackCaptchaExtractJS(siteKey: String = slackTestSiteKey, template: String = slackCaptchaTemplate) -> String {
    "(" + template + ")(" + "{\"siteKey\":\"\(siteKey)\"}" + ")"
}

private func slackCaptchaStep(_ mutate: (inout [String: Any]) -> Void = { _ in }, loginID: String? = "sl1") -> LoginStep {
    var cookies: [String: Any] = [
        "url": "https://slack.com/signin",
        "extract_js": slackCaptchaExtractJS(),
        "fields": [["id": "captcha_token", "required": true, "sources": [["type": "special", "name": "captcha_token"]]]]
    ]
    mutate(&cookies)
    var json: [String: Any] = ["type": "cookies", "step_id": WitlySlackStepID.emailCaptcha, "cookies": cookies]
    if let loginID {
        json["login_id"] = loginID
    }
    // swiftlint:disable:next force_try
    return try! JSONDecoder().decode(LoginStep.self, from: JSONSerialization.data(withJSONObject: json))
}

private let slackTestChallenge = WitlySlackCaptchaChallenge(siteKey: slackTestSiteKey, loginID: "sl1")

struct WitlySlackLoginTests {
    @Test
    func stepsMapToExactlyOneTypedStage() throws {
        #expect(try WitlySlackLogin.stage(for: slackEmailStep) == .email(.init(loginID: "sl1", stepID: WitlySlackStepID.enterEmail, fieldID: "email")))
        guard case .emailCode = try WitlySlackLogin.stage(for: slackCodeStep),
              case .mfa = try WitlySlackLogin.stage(for: slackMFAStep),
              case .workspace(_, let options) = try WitlySlackLogin.stage(for: slackWorkspaceStep) else {
            Issue.record("unexpected stage"); return
        }
        #expect(options == ["Acme", "Globex"])
        #expect(try WitlySlackLogin.stage(for: slackCaptchaStep()) == .captcha(slackTestChallenge))
        #expect(try WitlySlackLogin.stage(for: slackWorkspaceBrowserStep) == .browserRequired)
    }
    
    @Test
    func theCaptchaPromptIsTheKnownStepAndField() throws {
        #expect(slackTestChallenge.prompt == WitlySlackPrompt(loginID: "sl1", stepID: WitlySlackStepID.emailCaptcha, fieldID: "captcha_token"))
        #expect(try WitlySlackLogin.stage(for: slackCaptchaStep()).prompt == slackTestChallenge.prompt)
    }
    
    @Test
    func aCaptchaStepThatDiffersInAnyWayIsUnsupported() {
        let mutations: [(inout [String: Any]) -> Void] = [
            { $0["url"] = "https://slack.com/signin?x=1" },
            { $0["url"] = "https://slack.com/signin/" },
            { $0["url"] = "http://slack.com/signin" },
            { $0["url"] = "https://evil.example/signin" },
            { $0["url"] = "https://user@slack.com/signin" },
            { $0["url"] = nil },
            { $0["hidden"] = true },
            { $0["init_js"] = "alert(1)" },
            { $0["user_agent"] = "Agent" },
            { $0["user_agent_hints"] = ["hint"] },
            { $0["initial_cookies"] = [["name": "a", "value": "b", "domain": "slack.com"]] },
            { $0["wait_for_url_pattern"] = "^https://slack.com/" },
            { $0["extract_js"] = "alert(1)" },
            { $0["extract_js"] = nil },
            { $0["extract_js"] = slackCaptchaExtractJS(template: slackCaptchaTemplate.replacingOccurrences(of: "1999999999", with: "1999999998")) },
            { $0["extract_js"] = slackCaptchaExtractJS() + ";alert(1)" },
            { $0["extract_js"] = "x" + slackCaptchaExtractJS() },
            { $0["extract_js"] = slackCaptchaExtractJS(siteKey: "key\"});alert(1);//aaaaaaaaaaaaaaaaaaaa") },
            { $0["extract_js"] = slackCaptchaExtractJS(siteKey: "key\\u0022aaaaaaaaaaaaaaaaaaaaaaaaaa") },
            { $0["extract_js"] = slackCaptchaExtractJS(siteKey: "short") },
            { $0["extract_js"] = slackCaptchaExtractJS(siteKey: String(repeating: "a", count: 81)) },
            { $0["fields"] = [Any]() },
            { $0["fields"] = [["id": "captcha_token", "required": true, "sources": [["type": "special", "name": "captcha_token"]]],
                              ["id": "extra", "required": true, "sources": [["type": "special", "name": "extra"]]]] },
            { $0["fields"] = [["id": "other", "required": true, "sources": [["type": "special", "name": "captcha_token"]]]] },
            { $0["fields"] = [["id": "captcha_token", "required": false, "sources": [["type": "special", "name": "captcha_token"]]]] },
            { $0["fields"] = [["id": "captcha_token", "required": true, "sources": [["type": "cookie", "name": "captcha_token", "cookie_domain": "slack.com"]]]] },
            { $0["fields"] = [["id": "captcha_token", "required": true, "sources": [["type": "special", "name": "session"]]]] },
            { $0["fields"] = [["id": "captcha_token", "required": true, "sources": [["type": "special", "name": "captcha_token"],
                                                                                    ["type": "cookie", "name": "d", "cookie_domain": "slack.com"]]]] }
        ]
        for (index, mutate) in mutations.enumerated() {
            #expect(throws: WitlySlackLoginError.unsupportedStep, "mutation \(index)") { try WitlySlackLogin.stage(for: slackCaptchaStep(mutate)) }
        }
        
        let userInput = slackInputStep(WitlySlackStepID.emailCaptcha, fieldID: "captcha_token")
        #expect(throws: WitlySlackLoginError.unsupportedStep) { try WitlySlackLogin.stage(for: slackCaptchaStep(loginID: nil)) }
        #expect(throws: WitlySlackLoginError.unsupportedStep) { try WitlySlackLogin.stage(for: slackCaptchaStep(loginID: "")) }
        #expect(throws: WitlySlackLoginError.unsupportedStep) { try WitlySlackLogin.stage(for: userInput) }
    }
    
    @Test
    func theSiteKeyIsOnlyReadAsDataFromTheExactTemplate() {
        #expect(WitlySlackCaptchaChallenge.siteKey(fromExtractJS: slackCaptchaExtractJS()) == slackTestSiteKey)
        #expect(WitlySlackCaptchaChallenge.siteKey(fromExtractJS: slackCaptchaExtractJS(siteKey: "a-b_" + String(repeating: "Z9", count: 8))) == "a-b_" + String(repeating: "Z9", count: 8))
        #expect(WitlySlackCaptchaChallenge.siteKey(fromExtractJS: nil) == nil)
        #expect(WitlySlackCaptchaChallenge.siteKey(fromExtractJS: "") == nil)
        #expect(WitlySlackCaptchaChallenge.siteKey(fromExtractJS: slackCaptchaExtractJS(siteKey: "")) == nil)
        #expect(WitlySlackCaptchaChallenge.siteKey(fromExtractJS: slackCaptchaExtractJS(siteKey: "has space aaaaaaaaaaaaaaaaaaaaaa")) == nil)
    }
    
    @Test
    func onlyTheExactSigninPageAndGoogleFramesAreAllowed() throws {
        for good in ["https://slack.com/signin", "https://slack.com:443/signin", "https://SLACK.com/signin"] {
            #expect(WitlySlackCaptchaChallenge.isCaptchaPageURL(URL(string: good)), "\(good)")
        }
        for bad in ["http://slack.com/signin", "https://slack.com/signin?a=b", "https://slack.com/signin?", "https://slack.com/signin#x",
                    "https://slack.com/signin/", "https://slack.com/signin2", "https://slack.com/", "https://slack.com:8443/signin",
                    "https://slack.com/%73ignin", "https://slack.com/signin%2F",
                    "https://u:p@slack.com/signin", "https://app.slack.com/signin", "https://slack.com.evil.example/signin",
                    "javascript:alert(1)", "about:blank"] {
            #expect(!WitlySlackCaptchaChallenge.isCaptchaPageURL(URL(string: bad)), "\(bad)")
        }
        #expect(!WitlySlackCaptchaChallenge.isCaptchaPageURL(nil))
        
        for good in ["https://www.google.com/recaptcha/api2/anchor?ar=1&k=x", "https://www.recaptcha.net/recaptcha/api2/bframe",
                     "about:blank", "about:srcdoc"] {
            #expect(try WitlySlackCaptchaChallenge.isProviderFrameURL(#require(URL(string: good))), "\(good)")
        }
        for bad in ["http://www.google.com/recaptcha/api2/anchor", "https://www.google.com/search", "https://evil.example/recaptcha/api2/anchor",
                    "https://google.com.evil.example/recaptcha/api2/anchor", "https://slack.com/signin", "javascript:alert(1)",
                    "data:text/html,x", "https://www.google.com:8443/recaptcha/api2/anchor", "https://u@www.google.com/recaptcha/api2/anchor"] {
            #expect(try !WitlySlackCaptchaChallenge.isProviderFrameURL(#require(URL(string: bad))), "\(bad)")
        }
    }
    
    @Test
    func captchaTokensMustBePlainAndBounded() {
        #expect(WitlySlackCaptchaChallenge.validToken(slackTestToken) == slackTestToken)
        for bad in ["", "short", String(repeating: "a", count: 16385), slackTestToken + " ", slackTestToken + "\n", slackTestToken + "\"",
                    slackTestToken + "}", slackTestToken + ";"] {
            #expect(WitlySlackCaptchaChallenge.validToken(bad) == nil, "\(bad.count)")
        }
    }
    
    @Test
    func aCaptchaTokenIsSubmittedOnTheSameLoginAndStep() async throws {
        let api = FakeLoginAPI(flows: ["email"], starts: [:], submits: [.success(slackCodeStep)])
        let progress = try await WitlySlackLogin(api: api, matrixDeviceID: "DEV").submitCaptcha(slackTestChallenge, token: slackTestToken)
        
        guard case .stage(.emailCode) = progress else {
            Issue.record("expected the code step"); return
        }
        let submitted = await api.submitted
        let targets = await api.submittedTargets
        #expect(submitted.count == 1)
        #expect(submitted[0].stepType == "cookies")
        #expect(submitted[0].data == ["captcha_token": slackTestToken])
        #expect(targets[0].loginID == "sl1")
        #expect(targets[0].stepID == WitlySlackStepID.emailCaptcha)
    }
    
    @Test
    func aCaptchaResponseForAnotherLoginOrABadTokenIsRefused() async {
        let api = FakeLoginAPI(flows: ["email"], starts: [:], submits: [.success(slackInputStep(WitlySlackStepID.enterEmailCode, fieldID: "code", type: "2fa_code", loginID: "other"))])
        let login = WitlySlackLogin(api: api, matrixDeviceID: "DEV")
        
        await #expect(throws: WitlySlackLoginError.rejected) { try await login.submitCaptcha(slackTestChallenge, token: "bad token") }
        #expect(await api.submitted.isEmpty)
        await #expect(throws: WitlySlackLoginError.unsupportedStep) { try await login.submitCaptcha(slackTestChallenge, token: slackTestToken) }
    }
    
    @Test
    func theBrowserStepAfterTheCaptchaStaysUnsupported() async throws {
        let api = FakeLoginAPI(flows: ["email"], starts: [:], submits: [.success(slackWorkspaceBrowserStep)])
        let progress = try await WitlySlackLogin(api: api, matrixDeviceID: "DEV").submitCaptcha(slackTestChallenge, token: slackTestToken)
        
        #expect(progress == .stage(.browserRequired))
    }
    
    @Test
    func theKnownStepIDsArePinned() {
        #expect(WitlySlackStepID.all == ["fi.mau.slack.login.enter_email", "fi.mau.slack.login.enter_email_code",
                                         "fi.mau.slack.login.select_workspace", "fi.mau.slack.login.two_factor",
                                         "fi.mau.slack.login.email_captcha", "fi.mau.slack.login.workspace_browser"])
    }
    
    @Test
    func unknownMismatchedOrMalformedStepsAreUnsupported() {
        let unknown = slackInputStep("fi.mau.slack.login.something_new", fieldID: "x")
        let wrongType = step("{\"login_id\": \"sl1\", \"type\": \"display_and_wait\", \"step_id\": \"\(WitlySlackStepID.enterEmail)\"}")
        let noLogin = step("{\"type\": \"user_input\", \"step_id\": \"\(WitlySlackStepID.enterEmail)\", \"user_input\": {\"fields\": [{\"type\": \"email\", \"id\": \"email\", \"name\": \"E\"}]}}")
        let twoFields = step("""
        {"login_id": "sl1", "type": "user_input", "step_id": "\(WitlySlackStepID.enterEmail)",
         "user_input": {"fields": [{"type": "email", "id": "a", "name": "A"}, {"type": "email", "id": "b", "name": "B"}]}}
        """)
        let duplicateOptions = slackInputStep(WitlySlackStepID.selectWorkspace, fieldID: "team", type: "select", options: ["A", "A"])
        let noOptions = slackInputStep(WitlySlackStepID.selectWorkspace, fieldID: "team", type: "select", options: [])
        let wrongFieldType = slackInputStep(WitlySlackStepID.selectWorkspace, fieldID: "team", type: "string", options: ["A"])
        
        for candidate in [unknown, wrongType, noLogin, twoFields, duplicateOptions, noOptions, wrongFieldType,
                          slackInputStep(WitlySlackStepID.enterEmail, fieldID: "email", type: "password")] {
            #expect(throws: WitlySlackLoginError.unsupportedStep) { try WitlySlackLogin.stage(for: candidate) }
        }
    }
    
    @Test
    func startRequiresADeviceIDAndNeverContactsTheBridgeWithoutOne() async {
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep])
        for deviceID in [nil, ""] as [String?] {
            await #expect(throws: WitlySlackLoginError.deviceNotReady) {
                try await WitlySlackLogin(api: api, matrixDeviceID: deviceID).start()
            }
        }
        #expect(await api.startedFlows.isEmpty)
    }
    
    @Test
    func onlyTheAdvertisedEmailFlowIsEverStarted() async throws {
        let others = FakeLoginAPI(flows: ["token", "whatsapp", "instagram-password"], starts: [:])
        await #expect(throws: WitlySlackLoginError.emailLoginUnavailable) {
            try await WitlySlackLogin(api: others, matrixDeviceID: "DEV").start()
        }
        #expect(await others.startedFlows.isEmpty)
        
        let api = FakeLoginAPI(flows: ["token", "email"], starts: ["email": slackEmailStep])
        let progress = try await WitlySlackLogin(api: api, matrixDeviceID: "DEV").start()
        #expect(await api.startedFlows == ["email"])
        guard case .stage(.email) = progress else { Issue.record("expected the email step"); return }
    }
    
    @Test
    func submitsOnlyTheSingleFieldAndTheWorkspaceOptionValue() async throws {
        let api = FakeLoginAPI(flows: ["email"], starts: [:], submits: [.success(slackCodeStep), .success(slackWorkspaceStep)])
        let login = WitlySlackLogin(api: api, matrixDeviceID: "DEV")
        let prompt = WitlySlackPrompt(loginID: "sl1", stepID: WitlySlackStepID.enterEmail, fieldID: "email")
        
        _ = try await login.submit(prompt, value: "a@example.com")
        #expect(await api.submitted.last?.data == ["email": "a@example.com"])
        #expect(await api.submitted.last?.stepType == "user_input")
        
        let team = WitlySlackPrompt(loginID: "sl1", stepID: WitlySlackStepID.selectWorkspace, fieldID: "team")
        await #expect(throws: WitlySlackLoginError.unsupportedStep) {
            try await login.chooseWorkspace(team, options: ["Acme", "Globex"], choice: "Other")
        }
        _ = try await login.chooseWorkspace(team, options: ["Acme", "Globex"], choice: "Globex")
        #expect(await api.submitted.last?.data == ["team": "Globex"])
        #expect(await api.submitted.count == 2)
    }
    
    @Test
    func completeNeedsAFreshConnectedStatus() async throws {
        let prompt = WitlySlackPrompt(loginID: "sl1", stepID: WitlySlackStepID.twoFactor, fieldID: "totp")
        let api = FakeLoginAPI(flows: ["email"], starts: [:], submits: [.success(completeStep), .success(slackCompleteStep), .success(slackCompleteStep), .success(slackCompleteStep)])
        await api.setLoginStatus("LOGGED_OUT")
        let login = WitlySlackLogin(api: api, matrixDeviceID: "DEV")
        
        await #expect(throws: WitlySlackLoginError.unsupportedStep) { try await login.submit(prompt, value: "123456") }
        await #expect(throws: WitlySlackLoginError.notConnected) { try await login.submit(prompt, value: "123456") }
        await api.setLoginStatus("CONNECTED")
        await api.setStatusStale(true)
        await #expect(throws: WitlySlackLoginError.notConnected) { try await login.submit(prompt, value: "123456") }
        await api.setStatusStale(false)
        #expect(try await login.submit(prompt, value: "123456") == .complete)
    }
    
    @Test
    func errorsAreClassifiedWithoutExposingServerText() {
        #expect(WitlySlackLoginError.classify(AGChatAPIError(status: 409, detail: "x", code: "client_encryption_not_ready")) == .encryptionNotReady)
        #expect(WitlySlackLoginError.classify(AGChatAPIError(status: 429, detail: "x")) == .rateLimited)
        #expect(WitlySlackLoginError.classify(AGChatAPIError(status: 400, detail: "x", code: "M_LIMIT_EXCEEDED")) == .rateLimited)
        #expect(WitlySlackLoginError.classify(AGChatAPIError(status: 404, detail: "x")) == .expired)
        #expect(WitlySlackLoginError.classify(AGChatAPIError(status: 400, detail: "x")) == .rejected)
        #expect(WitlySlackLoginError.classify(AGChatAPIError(status: 500, detail: "x")) == .unavailable)
        #expect(WitlySlackLoginError.classify(URLError(.timedOut)) == .unavailable)
    }
    
    @Test
    func inputValidationMatchesEachStepsKeyboard() {
        #expect(WitlySlackInput.email(" a@example.com ") == "a@example.com")
        #expect(WitlySlackInput.email("a@") == nil)
        #expect(WitlySlackInput.email("a b@example.com") == nil)
        #expect(WitlySlackInput.emailCode("AB12cd") == "AB12cd")
        #expect(WitlySlackInput.emailCode("AB1-2cd") == "AB1-2cd")
        for bad in ["AB12c", "AB12cde", "AB1-2c", "AB12-cd", "AB12c!", "AB12cé", "-AB12cd", "AB1--cd"] {
            #expect(WitlySlackInput.emailCode(bad) == nil, "\(bad)")
        }
        #expect(WitlySlackInput.mfa("123456") == "123456")
        for bad in ["12345", "1234567", "12345a", "١٢٣٤٥٦"] {
            #expect(WitlySlackInput.mfa(bad) == nil, "\(bad)")
        }
    }
    
    @Test
    func codeThrottleSpacesSubmitsAndCapsRejections() {
        var throttle = WitlySlackCodeThrottle()
        let start = Date(timeIntervalSince1970: 1000)
        #expect(throttle.canSubmit(at: start))
        throttle.recordSubmit(at: start)
        #expect(!throttle.canSubmit(at: start.addingTimeInterval(1)))
        #expect(throttle.canSubmit(at: start.addingTimeInterval(3)))
        for _ in 0..<WitlySlackCodeThrottle.maximumRejections {
            throttle.recordRejection()
        }
        #expect(throttle.requiresStartOver)
        #expect(!throttle.canSubmit(at: start.addingTimeInterval(60)))
    }
    
    @Test
    func logPathsNeverContainTheLoginID() {
        #expect(AGChatAPIClient.redactedLogPath("/bridges/slack/login/secret-id/step/s/user_input") == "/bridges/slack/login/{id}/step/s/user_input")
        #expect(AGChatAPIClient.redactedLogPath("/bridges/slack/login/start") == "/bridges/slack/login/start")
        #expect(AGChatAPIClient.redactedLogPath("/bridges/slack/login/secret-id/cancel") == "/bridges/slack/login/{id}/cancel")
    }
}

@MainActor
struct WitlySlackConnectViewModelTests {
    private func makeViewModel(_ api: FakeLoginAPI, enabled: Bool = true, deviceID: String? = "DEV",
                               waitForRecovery: (() async -> Bool)? = nil,
                               now: @escaping @Sendable () -> Date = { Date() }) -> WitlyOnboardingConnectViewModel {
        WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareSlackBridge: { }, waitForRecovery: waitForRecovery,
                                        slackLogin: WitlySlackLogin(api: api, matrixDeviceID: deviceID),
                                        slackAccountID: { "test-account" },
                                        isSlackLoginEnabled: enabled, now: now, slackCooldown: .milliseconds(30),
                                        initialPlatform: .slack)
    }
    
    private func waitFor(_ viewModel: WitlyOnboardingConnectViewModel, _ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
    
    private func atEmailStep(submits: [Result<LoginStep, Error>] = [], ticks: SlackTestClock = SlackTestClock(Date(timeIntervalSince1970: 0))) async -> (WitlyOnboardingConnectViewModel, FakeLoginAPI) {
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep], submits: submits)
        let viewModel = makeViewModel(api, now: { ticks.now })
        await waitFor(viewModel) { viewModel.state.phase == .slackEmail }
        return (viewModel, api)
    }
    
    /// Email submitted; the bridge answered with the pinned CAPTCHA step. `submits` are the later bridge answers.
    private func atCaptchaStep(submits: [Result<LoginStep, Error>] = []) async -> (WitlyOnboardingConnectViewModel, FakeLoginAPI) {
        let first: [Result<LoginStep, Error>] = [.success(slackCaptchaStep())]
        let (viewModel, api) = await atEmailStep(submits: first + submits)
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackCaptcha(slackTestChallenge) }
        return (viewModel, api)
    }
    
    @Test
    func theFlagOffMakesSlackUnavailableWithoutContactingTheBridge() async {
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep])
        let viewModel = makeViewModel(api, enabled: false)
        
        #expect(viewModel.state.phase == .slackUnavailable)
        #expect(await api.startedFlows.isEmpty)
    }
    
    /// Its sign-in starts by itself.
    @Test
    func theSignInStartsOnlyOnceTheRecoveryCodeIsSaved() async {
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep])
        var isSaved = false
        let waitForRecovery: () async -> Bool = { isSaved }
        let viewModel = makeViewModel(api, waitForRecovery: waitForRecovery)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        #expect(viewModel.state.errorMessage == "That didn't work. Please try again.", "Slack isn't the cause")
        #expect(viewModel.state.phase == .preparing)
        #expect(await api.startedFlows.isEmpty)
        
        isSaved = true
        viewModel.process(viewAction: .retryPrepare)
        await waitFor(viewModel) { viewModel.state.phase == .slackEmail }
        #expect(viewModel.state.phase == .slackEmail)
        #expect(await api.startedFlows == ["email"])
    }
    
    /// The page can go out of sight meanwhile, such as when a notification opens the chats.
    @Test
    func startingOverWaitsForTheRecoveryCodeToo() async {
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep])
        var isSaved = false
        var waits = 0
        let waitForRecovery: () async -> Bool = {
            waits += 1
            while !isSaved, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
            }
            return isSaved
        }
        let viewModel = makeViewModel(api, waitForRecovery: waitForRecovery)
        await waitFor(viewModel) { waits == 1 }
        viewModel.process(viewAction: .slackSceneInvalidated)
        #expect(viewModel.state.phase == .slackStartOverRequired)
        
        viewModel.process(viewAction: .confirmSlackStartOver)
        await waitFor(viewModel) { waits == 2 }
        #expect(waits == 2)
        #expect(viewModel.state.phase == .preparing)
        #expect(await api.startedFlows.isEmpty)
        
        isSaved = true
        await waitFor(viewModel) { viewModel.state.phase == .slackEmail }
        #expect(viewModel.state.phase == .slackEmail)
        #expect(await api.startedFlows == ["email"])
    }
    
    @Test
    func aMissingDeviceIDStopsBeforeTheLoginStarts() async {
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep])
        let viewModel = makeViewModel(api, deviceID: nil)
        await waitFor(viewModel) { viewModel.state.phase == .slackUnavailable }
        
        #expect(viewModel.state.phase == .slackUnavailable)
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorDeviceNotReady)
        #expect(await api.startedFlows.isEmpty)
    }
    
    @Test
    func theHappyPathMovesThroughEveryStepAndClearsSecrets() async {
        let ticks = SlackTestClock(Date(timeIntervalSince1970: 0))
        let (viewModel, api) = await atEmailStep(submits: [.success(slackCodeStep), .success(slackWorkspaceStep),
                                                           .success(slackMFAStep), .success(slackCompleteStep)], ticks: ticks)
        #expect(viewModel.state.phase.slackKeyboard == .email)
        
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackEmailCode }
        #expect(viewModel.state.bindings.slackEmail.isEmpty)
        #expect(viewModel.state.phase.slackKeyboard == .asciiCode)
        
        viewModel.state.bindings.slackEmailCode = "AB1-2cd"
        viewModel.process(viewAction: .submitSlackEmailCode)
        await waitFor(viewModel) { viewModel.state.phase == .slackWorkspace(["Acme", "Globex"]) }
        #expect(viewModel.state.bindings.slackEmailCode.isEmpty)
        
        viewModel.process(viewAction: .chooseSlackWorkspace("Acme"))
        await waitFor(viewModel) { viewModel.state.phase == .slackMFA }
        #expect(viewModel.state.phase.slackKeyboard == .numberPad)
        
        viewModel.state.bindings.slackMFACode = "123456"
        ticks.advance(by: 10)
        viewModel.process(viewAction: .submitSlackMFA)
        await waitFor(viewModel) { viewModel.state.phase == .connected }
        #expect(viewModel.state.bindings.slackMFACode.isEmpty)
        #expect(await api.submitted.map(\.data) == [["email": "a@example.com"], ["code": "AB1-2cd"], ["team": "Acme"], ["totp": "123456"]])
    }
    
    @Test
    func invalidInputIsNeverSubmitted() async {
        let (viewModel, api) = await atEmailStep()
        viewModel.state.bindings.slackEmail = "nope"
        viewModel.process(viewAction: .submitSlackEmail)
        
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorEmailInvalid)
        #expect(await api.submitted.isEmpty)
    }
    
    @Test
    func aServerFailureOnTheEmailStepIsUnconfirmedAndNeverRetried() async {
        let (viewModel, api) = await atEmailStep(submits: [.failure(AGChatAPIError(status: 500, detail: "x"))])
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        try? await Task.sleep(for: .milliseconds(50))
        
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorEmailUnconfirmed)
        #expect(viewModel.state.phase == .slackEmail)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func aRejectedCodeClearsItAndEnoughRejectionsRequireAStartOver() async {
        let ticks = SlackTestClock(Date(timeIntervalSince1970: 0))
        let rejections = [Result<LoginStep, Error>](repeating: .failure(AGChatAPIError(status: 400, detail: "x")), count: 5)
        let api = FakeLoginAPI(flows: ["email"], starts: ["email": slackEmailStep], submits: [.success(slackCodeStep)] + rejections)
        let viewModel = makeViewModel(api, now: { ticks.now })
        await waitFor(viewModel) { viewModel.state.phase == .slackEmail }
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackEmailCode }
        
        for _ in 0..<5 {
            ticks.advance(by: 10)
            viewModel.state.bindings.slackEmailCode = "AB12cd"
            viewModel.process(viewAction: .submitSlackEmailCode)
            await waitFor(viewModel) { !viewModel.state.isLoading && viewModel.state.bindings.slackEmailCode.isEmpty }
            try? await Task.sleep(for: .milliseconds(20))
        }
        
        #expect(viewModel.state.phase == .slackStartOverRequired)
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorTooManyAttempts)
        #expect(viewModel.state.bindings.slackEmailCode.isEmpty)
    }
    
    @Test
    func aBrowserOnlyStepExplainsItCannotFinishInTheApp() async {
        let (viewModel, api) = await atEmailStep(submits: [.success(slackWorkspaceBrowserStep)])
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackBrowserRequired }
        
        #expect(viewModel.state.phase == .slackBrowserRequired)
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(viewModel.state.phase == .slackBrowserRequired)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func theCaptchaIsOfferedAfterTheEmailButNothingStartsUntilTheUserTaps() async {
        let (viewModel, api) = await atCaptchaStep()
        
        #expect(viewModel.state.phase == .slackCaptcha(slackTestChallenge))
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        #expect(viewModel.state.phase == .slackCaptcha(slackTestChallenge))
        #expect(await api.submitted.count == 1)
        
        viewModel.process(viewAction: .openSlackCaptcha)
        #expect(viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func aUserCompletedCaptchaIsSubmittedOnceOnTheSameAttemptThenTheCodeIsAsked() async {
        let (viewModel, api) = await atCaptchaStep(submits: [.success(slackCodeStep)])
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        await waitFor(viewModel) { viewModel.state.phase == .slackEmailCode }
        
        #expect(viewModel.state.phase == .slackEmailCode)
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        let submitted = await api.submitted
        let targets = await api.submittedTargets
        #expect(submitted.count == 2)
        #expect(submitted[1].stepType == "cookies")
        #expect(submitted[1].data == ["captcha_token": slackTestToken])
        #expect(targets[1].loginID == "sl1")
        #expect(targets[1].stepID == WitlySlackStepID.emailCaptcha)
        
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        #expect(await api.submitted.count == 2)
    }
    
    @Test
    func cancellingTheCaptchaSendsNothingAndAFreshChallengeNeedsAnotherTap() async {
        let (viewModel, api) = await atCaptchaStep()
        viewModel.process(viewAction: .openSlackCaptcha)
        let cancelledPresentation = viewModel.state.slackCaptchaPresentationID
        viewModel.process(viewAction: .cancelSlackCaptcha)
        
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        #expect(viewModel.state.phase == .slackCaptcha(slackTestChallenge))
        #expect(await api.submitted.count == 1)
        
        viewModel.process(viewAction: .openSlackCaptcha)
        #expect(viewModel.state.slackCaptchaPresentationID != cancelledPresentation)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: cancelledPresentation, token: slackTestToken))
        #expect(viewModel.state.bindings.isShowingSlackCaptcha)
    }
    
    @Test
    func aSameStepResponseKeepsTheCaptchaAndNeverRetriesOrReopensByItself() async {
        let (viewModel, api) = await atCaptchaStep(submits: [.success(slackCaptchaStep())])
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        try? await Task.sleep(for: .milliseconds(100))
        
        #expect(viewModel.state.phase == .slackCaptcha(slackTestChallenge))
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorCaptchaRejected)
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(!viewModel.state.isLoading)
        #expect(await api.submitted.count == 2)
        
        viewModel.process(viewAction: .openSlackCaptcha)
        #expect(viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(viewModel.state.errorMessage == nil)
    }
    
    @Test
    func aRejectedCaptchaCanBeStartedAgainOnlyByTheUser() async {
        let (viewModel, api) = await atCaptchaStep(submits: [.failure(AGChatAPIError(status: 400, detail: "x"))])
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        await waitFor(viewModel) { viewModel.state.errorMessage != nil }
        
        #expect(viewModel.state.phase == .slackCaptcha(slackTestChallenge))
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorCaptchaRejected)
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(await api.submitted.count == 2)
    }
    
    @Test
    func leavingTheSceneWhileTheCaptchaIsOpenClosesItAndSendsNothing() async {
        let (viewModel, api) = await atCaptchaStep()
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .slackSceneInactive)
        
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(viewModel.state.phase == .slackCaptcha(slackTestChallenge))
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        #expect(await api.submitted.count == 1)
        
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .slackSceneInvalidated)
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(viewModel.state.phase == .slackStartOverRequired)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func aResultThatArrivesAfterTheAttemptWasDroppedIsIgnored() async {
        let (viewModel, api) = await atCaptchaStep(submits: [.success(slackCodeStep)])
        viewModel.process(viewAction: .openSlackCaptcha)
        viewModel.process(viewAction: .finishSlackCaptcha(presentationID: viewModel.state.slackCaptchaPresentationID, token: slackTestToken))
        viewModel.process(viewAction: .slackSceneInvalidated)
        try? await Task.sleep(for: .milliseconds(100))
        
        #expect(viewModel.state.phase == .slackStartOverRequired)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func aMalformedCaptchaStepMakesSlackUnavailableInsteadOfBeingGuessedAt() async {
        let (viewModel, api) = await atEmailStep(submits: [.success(slackCaptchaStep { $0["init_js"] = "alert(1)" })])
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackUnavailable }
        
        #expect(viewModel.state.phase == .slackUnavailable)
        viewModel.process(viewAction: .openSlackCaptcha)
        #expect(!viewModel.state.bindings.isShowingSlackCaptcha)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func theCaptchaActionDescriptionNeverShowsTheToken() {
        #expect(!"\(WitlyOnboardingConnectViewAction.finishSlackCaptcha(presentationID: UUID(), token: slackTestToken))".contains(slackTestToken))
    }
    
    @Test
    func leavingTheSceneDropsTheAttemptAndEndsOnlyItsLogin() async {
        let (viewModel, api) = await atEmailStep(submits: [.success(slackCodeStep)])
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackEmailCode }
        viewModel.state.bindings.slackEmailCode = "AB12cd"
        
        viewModel.process(viewAction: .slackSceneInactive)
        #expect(viewModel.state.bindings.slackEmailCode.isEmpty)
        #expect(await api.cancelled.isEmpty)
        
        viewModel.process(viewAction: .slackSceneInvalidated)
        await waitForCancel(api)
        #expect(await api.cancelled == ["sl1"])
        #expect(viewModel.state.phase == .slackStartOverRequired)
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlySlackErrorInterrupted)
        #expect(await api.submitted.count == 1)
    }
    
    @Test
    func startOverIsUserControlledAndRestartsAtTheEmailStep() async {
        let ticks = SlackTestClock(Date(timeIntervalSince1970: 0))
        let (viewModel, api) = await atEmailStep(submits: [.success(slackCodeStep)], ticks: ticks)
        viewModel.state.bindings.slackEmail = "a@example.com"
        viewModel.process(viewAction: .submitSlackEmail)
        await waitFor(viewModel) { viewModel.state.phase == .slackEmailCode }
        
        viewModel.process(viewAction: .requestSlackStartOver)
        #expect(viewModel.state.bindings.isConfirmingSlackStartOver)
        ticks.advance(by: 10)
        viewModel.process(viewAction: .confirmSlackStartOver)
        await waitFor(viewModel) { viewModel.state.phase == .slackEmail }
        
        #expect(await api.startedFlows == ["email", "email"])
        #expect(await api.cancelled == ["sl1"])
    }
    
    private func waitForCancel(_ api: FakeLoginAPI) async {
        for _ in 0..<200 {
            guard await api.cancelled.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}

/// A clock the tests advance by hand.
private final nonisolated class SlackTestClock: Sendable {
    private let value: Mutex<Date>
    
    init(_ value: Date) {
        self.value = Mutex(value)
    }
    
    var now: Date {
        value.withLock { $0 }
    }
    
    func advance(by interval: TimeInterval) {
        value.withLock { $0 = $0.addingTimeInterval(interval) }
    }
}
