//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import SwiftUI
import Testing

/// Covers the sign-up chooser's routing (mode transitions, back navigation) and its honest gating of
/// Apple while its `WitlyConfig` capability flag is off. Apple is enabled
/// in this build, so its disabled-path tests turn the flag off themselves. None of these tests
/// perform real network calls: every path exercised here returns from a capability `guard` or a pure
/// state transition before any `Task` touching `SupabaseAuthService`/`SupabaseOAuthPresenter` would run.
@MainActor
struct WitlyOnboardingAuthViewModelTests {
    private func makeViewModel(intent: WitlyOnboardingAuthIntent = .signUp) -> WitlyOnboardingAuthViewModel {
        WitlyOnboardingAuthViewModel(witlySession: WitlySession(), presentationAnchor: UIWindow(), intent: intent)
    }
    
    // MARK: - Chooser routing
    
    @Test
    func showEmailPasswordSwitchesMode() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .showEmailPassword)
        #expect(viewModel.state.mode == .emailPassword)
    }
    
    @Test
    func showMobileNumberSwitchesMode() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .showMobileNumber)
        #expect(viewModel.state.mode == .mobileNumber)
    }
    
    // MARK: - Back navigation (each mode returns to exactly where it came from)
    
    @Test
    func goBackFromEmailPasswordReturnsToChooser() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .showEmailPassword)
        viewModel.process(viewAction: .goBack)
        #expect(viewModel.state.mode == .chooser)
    }
    
    @Test
    func goBackFromMobileNumberReturnsToChooser() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .showMobileNumber)
        viewModel.process(viewAction: .goBack)
        #expect(viewModel.state.mode == .chooser)
    }
    
    @Test
    func goBackFromUnsupportedProviderReturnsToChooser() {
        let viewModel = makeViewModel()
        viewModel.state.mode = .unsupportedProvider(.apple)
        viewModel.process(viewAction: .goBack)
        #expect(viewModel.state.mode == .chooser)
    }
    
    @Test
    func goBackFromEmailCodeReturnsToEmailPasswordNotChooser() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .showEmailPassword)
        viewModel.state.mode = .emailCode(email: "a@b.com")
        viewModel.process(viewAction: .goBack)
        #expect(viewModel.state.mode == .emailPassword)
    }
    
    @Test
    func goBackFromPhoneCodeReturnsToMobileNumberNotChooser() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .showMobileNumber)
        viewModel.state.mode = .phoneCode(phone: "+15555555555")
        viewModel.process(viewAction: .goBack)
        #expect(viewModel.state.mode == .mobileNumber)
    }
    
    // MARK: - Disabled provider status (Apple's capability flag off)
    
    @Test
    func continueWithAppleRoutesToUnsupportedWhenCapabilityDisabled() {
        let viewModel = makeViewModel()
        viewModel.state.capabilities.isAppleSignInEnabled = false
        
        viewModel.process(viewAction: .continueWithApple)
        
        #expect(viewModel.state.mode == .unsupportedProvider(.apple))
    }
    
    @Test
    func disabledProvidersNeverRouteToGoogle() {
        // Regression guard: an unsupported Apple tap must never fall back to `.chooser`
        // staying put (which would look like a silent no-op) nor to any Google-shaped mode — it
        // always lands on its own honest explanation.
        let viewModel = makeViewModel()
        viewModel.state.capabilities.isAppleSignInEnabled = false
        viewModel.process(viewAction: .continueWithApple)
        #expect(viewModel.state.mode != .chooser)
        if case .unsupportedProvider(let provider) = viewModel.state.mode {
            #expect(provider == .apple)
        } else {
            Issue.record("Expected .unsupportedProvider(.apple), got \(viewModel.state.mode)")
        }
    }
    
    // MARK: - Intent
    
    @Test
    func intentIsPreservedFromInitialization() {
        #expect(makeViewModel(intent: .signUp).state.intent == .signUp)
        #expect(makeViewModel(intent: .signIn).state.intent == .signIn)
    }
}

/// What the page says when signing in with a password or a code fails, and when signing up does.
@MainActor
@Suite(.serialized)
struct WitlySignInFailureTests {
    private static let wrongPassword = "Incorrect email or password."
    private static let wrongCode = "That code didn't work. Please try again."
    private static let failed = "Sign-in failed. Please try again."
    
    nonisolated enum Way: CaseIterable {
        case password, emailCode, phoneCode
    }
    
    /// On the page for signing in again.
    @Test
    func aDifferentAccountLeadsBackToTheWaysToSignIn() async throws {
        SignInURLProtocol.outcome.withLock { $0 = .session }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SignInURLProtocol.self]
        let words = WitlyOnboardingAuthWords.otherAccount(isPhone: true)
        let viewModel = WitlyOnboardingAuthViewModel(presentationAnchor: UIWindow(), intent: .signIn, words: .signInAgain(isPhone: true),
                                                     authService: SupabaseAuthService(urlSession: URLSession(configuration: configuration))) { _ in .words(words) }
        #expect(viewModel.state.words?.title == "Sign in again")
        var actions = 0
        let cancellable = viewModel.actionsPublisher.sink { _ in actions += 1 }
        defer { cancellable.cancel() }
        viewModel.state.mode = .emailPassword
        viewModel.state.bindings.emailAddress = "user@example.com"
        viewModel.state.bindings.password = "password"
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.words)) { $0 == words }
        viewModel.process(viewAction: .submitEmailPassword)
        try await deferred.fulfill()
        #expect(viewModel.state.mode == .chooser)
        #expect(viewModel.state.bindings.password.isEmpty)
        #expect(viewModel.state.errorMessage == nil)
        #expect(actions == 0)
    }
    
    @Test
    func aRefusedPasswordIsCalledWrong() async throws {
        #expect(try await message(.password, after: .answer(400, errorCode: "invalid_credentials")) == Self.wrongPassword)
        // Without a code, as older servers answer.
        #expect(try await message(.password, after: .answer(400, errorCode: nil)) == Self.wrongPassword)
    }
    
    /// The server says so before it looks at the password, so other words would tell that the email has an account.
    @Test
    func aBlockedAccountLooksLikeAWrongPassword() async throws {
        #expect(try await message(.password, after: .answer(400, errorCode: "user_banned")) == Self.wrongPassword)
    }
    
    @Test(arguments: [Way.emailCode, .phoneCode])
    func aRefusedCodeIsCalledWrong(way: Way) async throws {
        #expect(try await message(way, after: .answer(403, errorCode: "otp_expired")) == Self.wrongCode)
        // An empty one.
        #expect(try await message(way, after: .answer(400, errorCode: "validation_failed")) == Self.wrongCode)
    }
    
    @Test(arguments: Way.allCases)
    func withoutAnAnswerItSaysSo(way: Way) async throws {
        for outcome in [SignInURLProtocol.Outcome.noAnswer(.notConnectedToInternet), .noAnswer(.networkConnectionLost), .noAnswer(.timedOut),
                        .noAnswer(.cannotFindHost), .noAnswer(.secureConnectionFailed), .answer(503, errorCode: nil),
                        .answer(522, errorCode: nil)] {
            #expect(try await message(way, after: outcome) == UntranslatedL10n.screenWitlySignInNoConnection)
        }
    }
    
    @Test("A code that nobody was asked to send says so too", arguments: [WitlyOnboardingAuthViewAction.sendEmailCode, .sendPhoneCode])
    func sendingACodeWithoutAnAnswer(action: WitlyOnboardingAuthViewAction) async throws {
        let (viewModel, _) = makeSignUp(.session, signIn: .noAnswer(.notConnectedToInternet))
        viewModel.state.bindings.phoneNumber = "+15555555555"
        
        #expect(try await message(after: action, in: viewModel) == UntranslatedL10n.screenWitlySignInNoConnection)
        #expect(viewModel.state.isUnanswered)
        #expect(viewModel.state.mode == .emailPassword)
    }
    
    @Test("If the answer to a request for a code got lost, being refused another one leads to the page for it", arguments: [
        (WitlyOnboardingAuthViewAction.sendEmailCode, "over_email_send_rate_limit", WitlyOnboardingAuthMode.emailCode(email: "user@example.com")),
        (.sendPhoneCode, "over_sms_send_rate_limit", .phoneCode(phone: "+15555555555"))
    ])
    func codeWhoseAnswerGotLost(action: WitlyOnboardingAuthViewAction, errorCode: String, codePage: WitlyOnboardingAuthMode) async throws {
        let (viewModel, _) = makeSignUp(.session, signIn: .noAnswer(.networkConnectionLost))
        viewModel.state.bindings.phoneNumber = "+15555555555"
        _ = try await message(after: action, in: viewModel)
        // A try without a connection in between changes nothing.
        SignInURLProtocol.outcome.withLock { $0 = .noAnswer(.notConnectedToInternet) }
        _ = try await message(after: action, in: viewModel)
        
        SignInURLProtocol.outcome.withLock { $0 = .answer(429, errorCode: errorCode) }
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.mode)) { $0 == codePage }
        viewModel.process(viewAction: action)
        try await deferred.fulfill()
        #expect(viewModel.state.errorMessage == nil)
    }
    
    @Test("Being refused a code stays an error if none can have been sent", arguments: [
        (SignInURLProtocol.Outcome.noAnswer(.notConnectedToInternet), "+15555555555", "over_sms_send_rate_limit"), // It never left the phone.
        (.answer(500, errorCode: nil), "+15555555555", "over_sms_send_rate_limit"),
        (.noAnswer(.networkConnectionLost), "+15555555556", "over_sms_send_rate_limit"), // To another number.
        (.noAnswer(.networkConnectionLost), "+15555555555", "over_request_rate_limit")
    ])
    func refusedCode(first: SignInURLProtocol.Outcome, phone: String, errorCode: String) async throws {
        let (viewModel, _) = makeSignUp(.session, signIn: first)
        viewModel.state.mode = .mobileNumber
        viewModel.state.bindings.phoneNumber = "+15555555555"
        _ = try await message(after: .sendPhoneCode, in: viewModel)
        
        viewModel.state.bindings.phoneNumber = phone
        SignInURLProtocol.outcome.withLock { $0 = .answer(429, errorCode: errorCode) }
        #expect(try await message(after: .sendPhoneCode, in: viewModel) == "Couldn't send the code. Please try again.")
        #expect(viewModel.state.mode == .mobileNumber)
    }
    
    @Test("What was typed stays without an answer, and the next try takes the sentence away", arguments: [WitlyOnboardingAuthIntent.signUp, .signIn])
    func typedWithoutAnAnswer(intent: WitlyOnboardingAuthIntent) async throws {
        let (viewModel, session) = makeSignUp(.noAnswer(.timedOut), signIn: .noAnswer(.timedOut))
        viewModel.state.intent = intent
        
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == UntranslatedL10n.screenWitlySignInNoConnection)
        #expect(viewModel.state.bindings.emailAddress == "user@example.com")
        #expect(viewModel.state.bindings.password == "password")
        #expect(!viewModel.state.isLoading)
        
        SignInURLProtocol.signUp.withLock { $0 = .session }
        SignInURLProtocol.outcome.withLock { $0 = .session }
        let deferred = deferFulfillment(viewModel.actionsPublisher) { _ in true }
        viewModel.process(viewAction: .submitEmailPassword)
        #expect(viewModel.state.errorMessage == nil)
        #expect(!viewModel.state.isUnanswered)
        try await deferred.fulfill()
        #expect(await session.isAuthenticated)
    }
    
    @Test(arguments: Way.allCases)
    func aFaultBlamesNeitherThePasswordNorTheCode(way: Way) async throws {
        #expect(try await message(way, after: .answer(500, errorCode: nil)) == Self.failed)
        #expect(try await message(way, after: .answer(429, errorCode: "over_request_rate_limit")) == Self.failed)
        // From something in between, not from Supabase itself.
        #expect(try await message(way, after: .answer(403, errorCode: nil)) == Self.failed)
        // Supabase itself says that it took too long.
        #expect(try await message(way, after: .answer(504, errorCode: "request_timeout")) == Self.failed)
        // An answer that can't be read.
        #expect(try await message(way, after: .answer(200, errorCode: nil)) == Self.failed)
    }
    
    // MARK: - Signing up
    
    @Test("Signing up again with the right password signs in, whatever the server says about the email",
          arguments: [SignInURLProtocol.Outcome.answer(422, errorCode: "user_already_exists"), .user])
    func signUpWithTheRightPassword(signUp: SignInURLProtocol.Outcome) async throws {
        let (viewModel, session) = makeSignUp(signUp, signIn: .session)
        #expect(await !session.isAuthenticated)
        let deferred = deferFulfillment(viewModel.actionsPublisher) { _ in true }
        
        viewModel.process(viewAction: .submitEmailPassword)
        
        try await deferred.fulfill()
        #expect(await session.isAuthenticated)
        #expect(viewModel.state.errorMessage == nil)
        #expect(viewModel.state.mode == .emailPassword)
    }
    
    @Test("If the answer to a sign-up got lost, trying again goes on with the account it made")
    func signUpWhoseAnswerGotLost() async throws {
        let (viewModel, session) = makeSignUp(.noAnswer(.networkConnectionLost), signIn: .noAnswer(.networkConnectionLost))
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == UntranslatedL10n.screenWitlySignInNoConnection)
        #expect(!viewModel.state.canSignInInstead)
        
        // The server is there again, but not for the sign-in. Nobody has looked at the password, so the email isn't to blame.
        SignInURLProtocol.signUp.withLock { $0 = .answer(422, errorCode: "user_already_exists") }
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == UntranslatedL10n.screenWitlySignInNoConnection)
        #expect(!viewModel.state.canSignInInstead)
        #expect(viewModel.state.bindings.password == "password")
        
        SignInURLProtocol.outcome.withLock { $0 = .session }
        let deferred = deferFulfillment(viewModel.actionsPublisher) { _ in true }
        viewModel.process(viewAction: .submitEmailPassword)
        try await deferred.fulfill()
        #expect(await session.isAuthenticated)
        #expect(viewModel.state.errorMessage == nil)
    }
    
    @Test("If the sign-in to an account that exists fails for another reason than the password, the email isn't blamed", arguments: [
        SignInURLProtocol.Outcome.answer(429, errorCode: "over_request_rate_limit"), .answer(500, errorCode: nil),
        .answer(504, errorCode: "request_timeout")
    ])
    func signUpWhoseSignInFails(signIn: SignInURLProtocol.Outcome) async throws {
        let (viewModel, _) = makeSignUp(.answer(422, errorCode: "user_already_exists"), signIn: signIn)
        
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == "Couldn't create your account. Please try again.")
        #expect(!viewModel.state.canSignInInstead)
        #expect(viewModel.state.bindings.password == "password")
    }
    
    /// The app can't tell there whether the account is new. That page has "Sign in".
    @Test("Where emails are confirmed, a sign-in without an answer leads to the page about the email")
    func signUpThatNeedsConfirmationWithoutAnAnswer() async throws {
        let (viewModel, _) = makeSignUp(.user, signIn: .noAnswer(.networkConnectionLost))
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.mode)) { $0 == .emailPasswordConfirmationSent(email: "user@example.com") }
        
        viewModel.process(viewAction: .submitEmailPassword)
        
        try await deferred.fulfill()
        #expect(viewModel.state.errorMessage == nil)
        #expect(!viewModel.state.isUnanswered)
    }
    
    @Test("An email that can't sign up leads to signing in, and stays typed",
          arguments: ["user_already_exists", "email_exists", "user_banned", "email_address_not_authorized"])
    func signUpWithARefusedEmail(errorCode: String) async throws {
        let (viewModel, session) = makeSignUp(.answer(422, errorCode: errorCode), signIn: .answer(400, errorCode: "invalid_credentials"))
        #expect(!viewModel.state.canSignInInstead)
        
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == UntranslatedL10n.screenWitlySignUpEmailRefused)
        #expect(viewModel.state.canSignInInstead)
        #expect(viewModel.state.intent == .signUp, "It doesn't switch by itself, which would say that the email has an account")
        #expect(viewModel.state.diagnosticsPrompt == nil)
        #expect(await !session.isAuthenticated)
        
        viewModel.state.bindings.password = "another"
        viewModel.process(viewAction: .signInInstead)
        
        #expect(viewModel.state.intent == .signIn)
        #expect(viewModel.state.mode == .emailPassword)
        #expect(viewModel.state.bindings.emailAddress == "user@example.com")
        #expect(viewModel.state.bindings.password.isEmpty)
        #expect(viewModel.state.errorMessage == nil)
        #expect(!viewModel.state.canSignInInstead)
    }
    
    /// Where emails are confirmed, the server answers the same for one that has an account. The page mustn't say more.
    @Test("Without the right password, the page asks to confirm the email as for a new account")
    func signUpThatNeedsConfirmation() async throws {
        let (viewModel, _) = makeSignUp(.user, signIn: .answer(400, errorCode: "invalid_credentials"))
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.mode)) { $0 == .emailPasswordConfirmationSent(email: "user@example.com") }
        
        viewModel.process(viewAction: .submitEmailPassword)
        
        try await deferred.fulfill()
        #expect(viewModel.state.errorMessage == nil)
        #expect(!viewModel.state.canSignInInstead)
        
        viewModel.process(viewAction: .signInInstead)
        
        #expect(viewModel.state.mode == .emailPassword)
        #expect(viewModel.state.intent == .signIn)
        #expect(viewModel.state.bindings.emailAddress == "user@example.com")
        #expect(viewModel.state.bindings.password.isEmpty)
    }
    
    @Test("A password that the server finds too weak stays typed, and only its own sentence shows")
    func signUpWithAWeakPassword() async throws {
        let (viewModel, session) = makeSignUp(.answer(422, errorCode: "weak_password"), signIn: .session)
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.passwordError)) { $0 == UntranslatedL10n.screenWitlySignUpPasswordWeak }
        viewModel.process(viewAction: .submitEmailPassword)
        
        try await deferred.fulfill()
        #expect(viewModel.state.bindings.password == "password")
        #expect(viewModel.state.errorMessage == nil)
        #expect(!viewModel.state.canSignInInstead)
        #expect(await !session.isAuthenticated)
    }
    
    @Test("A password that is too short or too long is told apart before anything is sent", arguments: [
        (String(repeating: "a", count: 7), "Password must be at least 8 characters."),
        (String(repeating: "a", count: 73), UntranslatedL10n.screenWitlySignUpPasswordTooLong),
        (String(repeating: "é", count: 37), UntranslatedL10n.screenWitlySignUpPasswordTooManyBytes),
        (String(repeating: "a", count: 72), nil)
    ] as [(String, String?)])
    func passwordLength(password: String, words: String?) async throws {
        let (viewModel, session) = makeSignUp(.session, signIn: .session)
        viewModel.state.bindings.password = password
        
        guard let words else {
            let deferred = deferFulfillment(viewModel.actionsPublisher) { _ in true }
            viewModel.process(viewAction: .submitEmailPassword)
            try await deferred.fulfill()
            return
        }
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.passwordError)) { $0 == words }
        viewModel.process(viewAction: .submitEmailPassword)
        
        try await deferred.fulfill()
        #expect(viewModel.state.bindings.password == password)
        #expect(await !session.isAuthenticated)
    }
    
    @Test("If no more emails are sent for now, everything stays typed to try again")
    func signUpWithTooManyEmails() async throws {
        let (viewModel, _) = makeSignUp(.answer(429, errorCode: "over_email_send_rate_limit"), signIn: .session)
        
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == UntranslatedL10n.screenWitlySignUpTooManyEmails)
        #expect(viewModel.state.bindings.emailAddress == "user@example.com")
        #expect(viewModel.state.bindings.password == "password")
        #expect(!viewModel.state.canSignInInstead)
        #expect(!viewModel.state.isLoading)
    }
    
    @Test("A sign-up that fails for another reason doesn't blame the email", arguments: [
        (SignInURLProtocol.Outcome.answer(500, errorCode: nil), "Couldn't create your account. Please try again."),
        (.answer(429, errorCode: "over_request_rate_limit"), "Couldn't create your account. Please try again."),
        (.answer(400, errorCode: "email_address_invalid"), "Enter a valid email address."),
        (.answer(400, errorCode: "validation_failed"), "Enter a valid email address.")
    ])
    func signUpThatFails(signUp: SignInURLProtocol.Outcome, words: String) async throws {
        // The password would be right, but nobody asked.
        let (viewModel, session) = makeSignUp(signUp, signIn: .session)
        
        #expect(try await message(after: .submitEmailPassword, in: viewModel) == words)
        #expect(!viewModel.state.canSignInInstead)
        #expect(await !session.isAuthenticated)
    }
    
    // MARK: - Helpers
    
    private func makeSignUp(_ signUp: SignInURLProtocol.Outcome, signIn: SignInURLProtocol.Outcome) -> (WitlyOnboardingAuthViewModel, WitlySession) {
        SignInURLProtocol.signUp.withLock { $0 = signUp }
        SignInURLProtocol.outcome.withLock { $0 = signIn }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SignInURLProtocol.self]
        let authService = SupabaseAuthService(urlSession: URLSession(configuration: configuration))
        let persistence = WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: nil)
        let session = WitlySession(authService: authService, persistence: persistence)
        let viewModel = WitlyOnboardingAuthViewModel(witlySession: session, presentationAnchor: UIWindow(), intent: .signUp, authService: authService)
        viewModel.state.mode = .emailPassword
        viewModel.state.bindings.emailAddress = "user@example.com"
        viewModel.state.bindings.password = "password"
        return (viewModel, session)
    }
    
    private func message(after action: WitlyOnboardingAuthViewAction, in viewModel: WitlyOnboardingAuthViewModel) async throws -> String? {
        // What an earlier try left goes at once.
        viewModel.process(viewAction: action)
        #expect(viewModel.state.errorMessage == nil)
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.errorMessage)) { $0 != nil }
        try await deferred.fulfill()
        return viewModel.state.errorMessage
    }
    
    private func message(_ way: Way, after outcome: SignInURLProtocol.Outcome) async throws -> String? {
        SignInURLProtocol.outcome.withLock { $0 = outcome }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SignInURLProtocol.self]
        let viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(), presentationAnchor: UIWindow(), intent: .signIn,
                                                     authService: SupabaseAuthService(urlSession: URLSession(configuration: configuration)))
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.errorMessage)) { $0 != nil }
        
        switch way {
        case .password:
            viewModel.state.mode = .emailPassword
            viewModel.state.bindings.emailAddress = "user@example.com"
            viewModel.state.bindings.password = "password"
            viewModel.process(viewAction: .submitEmailPassword)
        case .emailCode:
            viewModel.state.mode = .emailCode(email: "user@example.com")
            viewModel.state.bindings.code = "123456"
            viewModel.process(viewAction: .verifyEmailCode)
        case .phoneCode:
            viewModel.state.mode = .phoneCode(phone: "+15555555555")
            viewModel.state.bindings.code = "123456"
            viewModel.process(viewAction: .verifyPhoneCode)
        }
        
        try await deferred.fulfill()
        return viewModel.state.errorMessage
    }
}

final nonisolated class SignInURLProtocol: URLProtocol {
    enum Outcome {
        case answer(Int, errorCode: String?)
        case noAnswer(URLError.Code)
        case session
        /// The account without a sign-in, as its email has to be confirmed first.
        case user
    }
    
    static let outcome = OSAllocatedUnfairLock(initialState: Outcome.answer(500, errorCode: nil))
    static let signUp = OSAllocatedUnfairLock(initialState: Outcome.answer(500, errorCode: nil))
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let isSignUp = request.url?.path() == "/auth/v1/signup"
        switch (isSignUp ? Self.signUp : Self.outcome).withLock({ $0 }) {
        case .answer(let status, let errorCode):
            send(errorCode.map { #"{"error_code":"\#($0)"}"# } ?? "{}", status: status)
        case .session:
            send(#"{"access_token": "example", "refresh_token": "example", "expires_in": 3600, "user": {"id": "example"}}"#, status: 200)
        case .user:
            send(#"{"id": "example"}"#, status: 200)
        case .noAnswer(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }
    
    override func stopLoading() { }
    
    private func send(_ json: String, status: Int) {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Pins the exact Supabase provider IDs/scopes `WitlySupportedOAuthProvider` maps to — these are the
/// values that end up on the wire (`/auth/v1/authorize?provider=…&scopes=…`), so a typo here would be
/// a silent, hard-to-notice breakage rather than a compile error.
struct WitlySupportedOAuthProviderTests {
    @Test
    func googleMapsToGoogleProviderIDWithNoExplicitScopes() {
        #expect(WitlySupportedOAuthProvider.google.supabaseProviderID == "google")
        #expect(WitlySupportedOAuthProvider.google.scopes == nil)
    }
    
    @Test
    func appleMapsToAppleProviderIDWithEmailScope() {
        #expect(WitlySupportedOAuthProvider.apple.supabaseProviderID == "apple")
        #expect(WitlySupportedOAuthProvider.apple.scopes == "email")
    }
    
    @Test
    func microsoftMapsToAzureProviderIDWithEmailScope() {
        #expect(WitlySupportedOAuthProvider.microsoft.supabaseProviderID == "azure")
        #expect(WitlySupportedOAuthProvider.microsoft.scopes == "email")
    }
}

/// What iOS is told about the fields for an email and a password, which decides whether it offers a saved password.
@MainActor
struct WitlyOnboardingAuthFieldTests {
    /// Neither says that somebody signs in, and the password isn't a new one either: that brings up iOS's own sheet.
    @Test
    func aNewAccountAsksForNoSavedPassword() async throws {
        let shown = try ShownAuthForm(intent: .signUp)
        defer { shown.close() }
        try await shown.expect(email: .emailAddress, password: nil)
    }
    
    @Test
    func somebodyWithAnAccountIsOfferedTheSavedPassword() async throws {
        let shown = try ShownAuthForm(intent: .signIn)
        defer { shown.close() }
        try await shown.expect(email: .username, password: .password)
    }
    
    /// The same form goes on for signing in.
    @Test
    func signingInInsteadOffersTheSavedPassword() async throws {
        let shown = try ShownAuthForm(intent: .signUp)
        defer { shown.close() }
        try await shown.expect(email: .emailAddress, password: nil)
        shown.viewModel.process(viewAction: .signInInstead)
        try await shown.expect(email: .username, password: .password)
    }
}

/// The form for an email and a password, in a window.
@MainActor
private final class ShownAuthForm {
    let viewModel: WitlyOnboardingAuthViewModel
    private let window: UIWindow
    
    init(intent: WitlyOnboardingAuthIntent) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(), presentationAnchor: window, intent: intent)
        viewModel.process(viewAction: .showEmailPassword)
        window.rootViewController = UIHostingController(rootView: WitlyOnboardingAuthScreen(context: viewModel.context))
        window.makeKeyAndVisible()
    }
    
    func expect(email: UITextContentType, password: UITextContentType?, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let expected = [email.rawValue, password?.rawValue ?? ""]
        for _ in 0..<500 where contentTypes != expected {
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(contentTypes == expected, sourceLocation: sourceLocation)
    }
    
    func close() {
        window.isHidden = true
    }
    
    /// Of the email, then of the password. Empty where there is none.
    private var contentTypes: [String] {
        let fields = Self.textFields(in: window)
        return (fields.filter { !$0.isSecureTextEntry } + fields.filter(\.isSecureTextEntry)).map { $0.textContentType?.rawValue ?? "" }
    }
    
    private static func textFields(in view: UIView) -> [UITextField] {
        [view as? UITextField].compactMap(\.self) + view.subviews.flatMap(textFields)
    }
}
