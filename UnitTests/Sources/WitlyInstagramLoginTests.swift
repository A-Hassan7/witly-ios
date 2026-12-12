//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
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
    
    private(set) var startedFlows: [String] = []
    private(set) var submitted: [(stepType: String, data: [String: String])] = []
    
    init(flows: [String], starts: [String: LoginStep], submits: [Result<LoginStep, Error>] = []) {
        self.flows = flows
        self.starts = starts
        self.submits = submits
    }
    
    func setLoginStatus(_ status: String) {
        loginStatus = status
    }
    
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        flows.map { BridgeLoginFlow(id: $0, name: nil, description: nil) }
    }
    
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        startedFlows.append(flowId)
        return starts[flowId]!
    }
    
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               data: [String: String]) async throws -> LoginStep {
        submitted.append((stepType, data))
        return try submits.removeFirst().get()
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        try JSONDecoder().decode(BridgeStatusResponse.self, from: Data("""
        {"bridge_id": "b", "service": "instagram", "deploy_status": "READY", "registration_status": "REGISTERED",
         "login_status": "\(loginStatus)", "remote_state": "CONNECTED", "remote_state_checked_at": null}
        """.utf8))
    }
}

private func step(_ json: String) -> LoginStep {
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
    func stepsThatCannotBeRenderedAreRefusedNotGuessed() throws {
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
        ("FI.MAU.META_AFAD_STOPPED", .expired),
        ("M_NOT_FOUND", .expired),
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
        #expect(WitlyInstagramLoginError.classify(URLError(.notConnectedToInternet)) == .failed)
    }
}

// MARK: - View model

@MainActor
struct WitlyInstagramConnectViewModelTests {
    private func makeViewModel(_ api: FakeLoginAPI) -> WitlyOnboardingConnectViewModel {
        WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareInstagramBridge: { },
                                        instagramLogin: WitlyInstagramLogin(api: api))
    }
    
    private func waitFor(_ viewModel: WitlyOnboardingConnectViewModel, _ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
    
    private func logIn(_ viewModel: WitlyOnboardingConnectViewModel) async {
        viewModel.process(viewAction: .connectInstagram)
        await waitFor(viewModel) { viewModel.state.phase == .instagramLogin }
        viewModel.context.instagramUsername = "ali"
        viewModel.context.instagramPassword = "pw"
        viewModel.process(viewAction: .submitInstagramCredentials)
    }
    
    @Test
    func selectingInstagramGoesStraightToTheLoginForm() async {
        let viewModel = makeViewModel(FakeLoginAPI(flows: [], starts: [:]))
        viewModel.process(viewAction: .connectInstagram)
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
        #expect(viewModel.state.offersOpenInstagram)
        #expect(viewModel.state.errorMessage == WitlyOnboardingConnectViewModel.instagramMessage(for: .verificationRequiredInInstagram, verifying: false))
        #expect(viewModel.state.errorMessage?.contains("FI.MAU") == false)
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
        viewModel.process(viewAction: .connectInstagram)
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
                                        instagramLogin: WitlyInstagramLogin(api: api))
    }
    
    private func waitFor(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
    
    private func logIn(_ viewModel: WitlyOnboardingConnectViewModel) async {
        viewModel.process(viewAction: .connectInstagram)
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
