//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import Testing
import UIKit

/// Covers the sign-up chooser's routing (mode transitions, back navigation) and its honest gating of
/// Apple/Microsoft while their corresponding `WitlyConfig` capability flags are off. Apple is enabled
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
    
    @Test
    func tappedUnsupportedProviderShowsExplanationWithoutAuthenticating() {
        let viewModel = makeViewModel()
        viewModel.process(viewAction: .tappedUnsupportedProvider(.passkey))
        #expect(viewModel.state.mode == .unsupportedProvider(.passkey))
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
        viewModel.process(viewAction: .tappedUnsupportedProvider(.apple))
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
    
    // MARK: - Disabled provider status (Apple/Microsoft capability flag off)
    
    @Test
    func continueWithAppleRoutesToUnsupportedWhenCapabilityDisabled() {
        let viewModel = makeViewModel()
        viewModel.state.capabilities.isAppleSignInEnabled = false
        
        viewModel.process(viewAction: .continueWithApple)
        
        #expect(viewModel.state.mode == .unsupportedProvider(.apple))
    }
    
    @Test
    func continueWithMicrosoftRoutesToUnsupportedWhenCapabilityDisabled() {
        let viewModel = makeViewModel()
        #expect(viewModel.state.capabilities.isMicrosoftSignInEnabled == false)
        
        viewModel.process(viewAction: .continueWithMicrosoft)
        
        #expect(viewModel.state.mode == .unsupportedProvider(.microsoft))
    }
    
    @Test
    func disabledProvidersNeverRouteToGoogle() {
        // Regression guard: an unsupported Apple/Microsoft tap must never fall back to `.chooser`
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
    
    // MARK: - Intent is fixed for the screen's lifetime
    
    @Test
    func intentIsPreservedFromInitialization() {
        #expect(makeViewModel(intent: .signUp).state.intent == .signUp)
        #expect(makeViewModel(intent: .signIn).state.intent == .signIn)
    }
}

/// What the page says when signing in with a password or a code fails.
@MainActor
@Suite(.serialized)
struct WitlySignInFailureTests {
    private static let wrongPassword = "Incorrect email or password."
    private static let wrongCode = "That code didn't work. Please try again."
    private static let failed = "Sign-in failed. Please try again."
    
    nonisolated enum Way: CaseIterable {
        case password, emailCode, phoneCode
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
    func withoutInternetItSaysSo(way: Way) async throws {
        #expect(try await message(way, after: .noAnswer(.notConnectedToInternet)) == UntranslatedL10n.screenWitlyDevicesOffline)
        #expect(try await message(way, after: .noAnswer(.networkConnectionLost)) == UntranslatedL10n.screenWitlyDevicesOffline)
    }
    
    @Test(arguments: Way.allCases)
    func aFaultBlamesNeitherThePasswordNorTheCode(way: Way) async throws {
        #expect(try await message(way, after: .answer(500, errorCode: nil)) == Self.failed)
        #expect(try await message(way, after: .answer(429, errorCode: "over_request_rate_limit")) == Self.failed)
        // From something in between, not from Supabase itself.
        #expect(try await message(way, after: .answer(403, errorCode: nil)) == Self.failed)
        #expect(try await message(way, after: .noAnswer(.timedOut)) == Self.failed)
        // An answer that can't be read.
        #expect(try await message(way, after: .answer(200, errorCode: nil)) == Self.failed)
    }
    
    // MARK: - Helpers
    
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

private final nonisolated class SignInURLProtocol: URLProtocol {
    enum Outcome {
        case answer(Int, errorCode: String?)
        case noAnswer(URLError.Code)
    }
    
    static let outcome = OSAllocatedUnfairLock(initialState: Outcome.answer(500, errorCode: nil))
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        switch Self.outcome.withLock({ $0 }) {
        case .answer(let status, let errorCode):
            guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data((errorCode.map { #"{"error_code":"\#($0)"}"# } ?? "{}").utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .noAnswer(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }
    
    override func stopLoading() { }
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
