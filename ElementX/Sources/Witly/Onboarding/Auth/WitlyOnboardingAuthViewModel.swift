//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyOnboardingAuthViewModelType = StateStoreViewModelV2<WitlyOnboardingAuthViewState, WitlyOnboardingAuthViewAction>

/// Drives the sign-up/sign-in step of Witly onboarding: Google OAuth (working, unchanged), email +
/// password (working, against Supabase's real signup/confirm/password-grant contracts — branches on
/// `state.intent` between `signUpWithEmailPassword`/`signInWithEmailPassword`), email/phone OTP
/// (working, phone is the only mechanism for "Mobile number"; email OTP is kept as an explicit
/// fallback off the email + password screen), Apple/Microsoft (routed through the same
/// Supabase-authorize OAuth `signIn(with:)` as Google with explicit provider IDs `apple`/`azure`,
/// but only ever invoked once `WitlyAuthCapabilities` confirms the corresponding flag is enabled —
/// otherwise routed to the honest `unsupportedProvider` explanation, never silently to Google), and
/// passkey (always routed to `unsupportedProvider` — see `WitlyUnsupportedAuthProvider.passkey`,
/// no local ceremony exists to wire up). On success it establishes the `WitlySession` (persisted
/// independently of Element's Matrix keychain — see `WitlySession`) and notifies the flow
/// coordinator via `.authenticated`.
final class WitlyOnboardingAuthViewModel: WitlyOnboardingAuthViewModelType, WitlyOnboardingAuthViewModelProtocol {
    private let witlySession: WitlySession
    private let authService: SupabaseAuthService
    private let oauthPresenter: SupabaseOAuthPresenter
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAuthViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAuthViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(witlySession: WitlySession, presentationAnchor: UIWindow, intent: WitlyOnboardingAuthIntent) {
        self.witlySession = witlySession
        authService = SupabaseAuthService()
        oauthPresenter = SupabaseOAuthPresenter(presentationAnchor: presentationAnchor)
        super.init(initialViewState: .init(intent: intent, bindings: .init()))
    }
    
    override func process(viewAction: WitlyOnboardingAuthViewAction) {
        state.errorMessage = nil
        
        switch viewAction {
        case .continueWithGoogle:
            Task { await signIn(with: .google) }
        case .continueWithApple:
            guard state.capabilities.isAppleSignInEnabled else {
                state.mode = .unsupportedProvider(.apple)
                return
            }
            Task { await signIn(with: .apple) }
        case .continueWithMicrosoft:
            guard state.capabilities.isMicrosoftSignInEnabled else {
                state.mode = .unsupportedProvider(.microsoft)
                return
            }
            Task { await signIn(with: .microsoft) }
        case .tappedUnsupportedProvider(let provider):
            state.mode = .unsupportedProvider(provider)
        case .showEmailPassword:
            state.mode = .emailPassword
        case .showMobileNumber:
            state.mode = .mobileNumber
        case .submitEmailPassword:
            Task { await submitEmailPassword() }
        case .useEmailCodeInstead:
            Task { await sendEmailCode() }
        case .sendEmailCode:
            Task { await sendEmailCode() }
        case .verifyEmailCode:
            Task { await verifyEmailCode() }
        case .sendPhoneCode:
            Task { await sendPhoneCode() }
        case .verifyPhoneCode:
            Task { await verifyPhoneCode() }
        case .goBack:
            goBack()
        }
    }
    
    // MARK: - Private
    
    /// Deliberately a plain switch over the *current* mode (no separate navigation stack) — each
    /// mode has exactly one place it can have been reached from, so this is enough to always land
    /// back where the user came from.
    private func goBack() {
        state.bindings.code = ""
        state.bindings.password = ""
        
        switch state.mode {
        case .chooser:
            break
        case .emailPassword, .mobileNumber, .unsupportedProvider, .emailPasswordConfirmationSent:
            state.mode = .chooser
        case .emailCode:
            state.mode = .emailPassword
        case .phoneCode:
            state.mode = .mobileNumber
        }
    }
    
    private func signIn(with provider: WitlySupportedOAuthProvider) async {
        state.isLoading = true
        defer { state.isLoading = false }
        
        switch await oauthPresenter.signIn(with: provider) {
        case .success(let session):
            await witlySession.establish(from: session)
            actionsSubject.send(.authenticated)
        case .failure(let error):
            // A user-initiated cancellation shouldn't surface as an error.
            guard error.message != "cancelled" else { return }
            // Never log the raw error — it may embed request/response detail — only that this
            // provider's sign-in failed.
            WitlyLog.error("\(provider.supabaseProviderID) sign-in failed")
            state.errorMessage = "Sign-in failed. Please try again."
        }
    }
    
    private func submitEmailPassword() async {
        switch state.intent {
        case .signUp:
            await signUpWithEmailPassword()
        case .signIn:
            await signInWithEmailPassword()
        }
    }
    
    private func signUpWithEmailPassword() async {
        let email = state.bindings.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = state.bindings.password
        guard email.contains("@") else {
            state.errorMessage = "Enter a valid email address."
            return
        }
        guard password.count >= 8 else {
            state.errorMessage = "Password must be at least 8 characters."
            return
        }
        
        state.isLoading = true
        // Cleared unconditionally and immediately after the single request that needs it — the
        // password is never kept in state, logged, or persisted beyond this point.
        defer {
            state.isLoading = false
            state.bindings.password = ""
        }
        
        do {
            switch try await authService.signUpWithPassword(email: email, password: password) {
            case .session(let session):
                await witlySession.establish(from: session)
                actionsSubject.send(.authenticated)
            case .confirmationRequired:
                // No session yet — nothing to provision. The flow coordinator only proceeds once
                // `.authenticated` fires, so this deliberately leaves the user here.
                state.mode = .emailPasswordConfirmationSent(email: email)
            }
        } catch let error as SupabaseAuthError {
            // Only the HTTP status is logged — `error.message` may be a server string that embeds
            // the submitted email.
            WitlyLog.error("Email/password sign-up failed (status \(error.status))")
            state.errorMessage = "Couldn't create your account. Please try again."
        } catch {
            WitlyLog.error("Email/password sign-up failed with an unexpected error")
            state.errorMessage = "Couldn't create your account. Please try again."
        }
    }
    
    private func signInWithEmailPassword() async {
        let email = state.bindings.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = state.bindings.password
        guard email.contains("@"), !password.isEmpty else {
            state.errorMessage = "Enter your email and password."
            return
        }
        
        state.isLoading = true
        // Cleared unconditionally and immediately after the single request that needs it — the
        // password is never kept in state, logged, or persisted beyond this point.
        defer {
            state.isLoading = false
            state.bindings.password = ""
        }
        
        do {
            let session = try await authService.signInWithPassword(email: email, password: password)
            await witlySession.establish(from: session)
            actionsSubject.send(.authenticated)
        } catch let error as SupabaseAuthError {
            // Deliberately the same generic message regardless of whether the email doesn't exist
            // or the password is wrong — distinguishing them would leak which emails are registered.
            // Only the HTTP status is logged.
            WitlyLog.error("Email/password sign-in failed (status \(error.status))")
            state.errorMessage = "Incorrect email or password."
        } catch {
            WitlyLog.error("Email/password sign-in failed with an unexpected error")
            state.errorMessage = "Incorrect email or password."
        }
    }
    
    private func sendEmailCode() async {
        let email = state.bindings.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@") else {
            state.errorMessage = "Enter a valid email address."
            return
        }
        
        state.isLoading = true
        defer { state.isLoading = false }
        
        do {
            try await authService.sendEmailOTP(email: email, redirectTo: nil, createUser: state.intent == .signUp)
            state.mode = .emailCode(email: email)
        } catch {
            WitlyLog.error("Failed sending email OTP")
            state.errorMessage = "Couldn't send the code. Please try again."
        }
    }
    
    private func verifyEmailCode() async {
        guard case .emailCode(let email) = state.mode else { return }
        
        state.isLoading = true
        defer { state.isLoading = false }
        
        do {
            let session = try await authService.verifyEmailOTP(email: email, token: state.bindings.code)
            await witlySession.establish(from: session)
            actionsSubject.send(.authenticated)
        } catch {
            WitlyLog.error("Failed verifying email OTP")
            state.errorMessage = "That code didn't work. Please try again."
        }
    }
    
    private func sendPhoneCode() async {
        let phone = state.bindings.phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phone.isEmpty else {
            state.errorMessage = "Enter a valid phone number."
            return
        }
        
        state.isLoading = true
        defer { state.isLoading = false }
        
        do {
            try await authService.sendPhoneOTP(phone: phone, createUser: state.intent == .signUp)
            state.mode = .phoneCode(phone: phone)
        } catch {
            WitlyLog.error("Failed sending phone OTP")
            state.errorMessage = "Couldn't send the code. Please try again."
        }
    }
    
    private func verifyPhoneCode() async {
        guard case .phoneCode(let phone) = state.mode else { return }
        
        state.isLoading = true
        defer { state.isLoading = false }
        
        do {
            let session = try await authService.verifyPhoneOTP(phone: phone, token: state.bindings.code)
            await witlySession.establish(from: session)
            actionsSubject.send(.authenticated)
        } catch {
            WitlyLog.error("Failed verifying phone OTP")
            state.errorMessage = "That code didn't work. Please try again."
        }
    }
}
