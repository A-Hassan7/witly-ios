//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing
import UIKit

/// Covers the sign-up chooser's routing (mode transitions, back navigation) and its honest gating of
/// Apple/Microsoft while their corresponding `WitlyConfig` capability flags are off — which is the
/// real state of this build (Ali confirmed neither provider is enabled in Supabase yet, see
/// `WitlyConfig`'s capability-flag comments). None of these tests perform real network calls: every
/// path exercised here returns from a capability `guard` or a pure state transition before any
/// `Task` touching `SupabaseAuthService`/`SupabaseOAuthPresenter` would run.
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
    
    // MARK: - Disabled provider status (Apple/Microsoft not enabled in Supabase yet)
    
    @Test
    func continueWithAppleRoutesToUnsupportedWhenCapabilityDisabled() {
        let viewModel = makeViewModel()
        #expect(viewModel.state.capabilities.isAppleSignInEnabled == false)
        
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
