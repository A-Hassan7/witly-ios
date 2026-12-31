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
    private let diagnostics: WitlyDiagnosticsReporter
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAuthViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAuthViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(witlySession: WitlySession, presentationAnchor: UIWindow, intent: WitlyOnboardingAuthIntent,
         authService: SupabaseAuthService = SupabaseAuthService(),
         diagnostics: WitlyDiagnosticsReporter = .unavailable) {
        self.witlySession = witlySession
        self.authService = authService
        self.diagnostics = diagnostics
        oauthPresenter = SupabaseOAuthPresenter(presentationAnchor: presentationAnchor)
        super.init(initialViewState: .init(intent: intent, bindings: .init()))
    }
    
    override func process(viewAction: WitlyOnboardingAuthViewAction) {
        switch viewAction {
        case .shareDiagnostics:
            shareDiagnostics()
            return
        case .dismissDiagnostics:
            clearDiagnostics()
            return
        default:
            break
        }
        
        guard !state.isLoading else { return }
        // Any new attempt or navigation drops a pending diagnostics draft.
        clearDiagnostics()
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
        case .shareDiagnostics, .dismissDiagnostics:
            break
        }
    }
    
    // MARK: - Private
    
    private var diagnosticsFlow: WitlyDiagnosticsFlow {
        state.intent == .signUp ? .signUp : .signIn
    }
    
    private func reportFailure(_ error: Error, stage: WitlyDiagnosticsStage, startedAt: Date) {
        guard let code = WitlyDiagnosticsFailureCode.classify(error) else { return }
        state.diagnosticsPrompt = diagnostics.capture(flow: diagnosticsFlow, stage: stage, code: code, startedAt: startedAt)
    }
    
    private func shareDiagnostics() {
        guard var prompt = state.diagnosticsPrompt, prompt.phase == .offer || prompt.phase == .notSent else { return }
        prompt.phase = .sending
        state.diagnosticsPrompt = prompt
        
        Task {
            let sent = await diagnostics.send(eventID: prompt.eventID)
            guard state.diagnosticsPrompt?.eventID == prompt.eventID else { return }
            if sent {
                state.diagnosticsPrompt?.phase = .sent
            } else if diagnostics.hasDraft(eventID: prompt.eventID) {
                state.diagnosticsPrompt?.phase = .notSent
            } else {
                state.diagnosticsPrompt = nil
            }
        }
    }
    
    private func clearDiagnostics() {
        state.diagnosticsPrompt = nil
        diagnostics.discard()
    }
    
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
        guard !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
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
            state.errorMessage = Self.signInFailed
            reportFailure(error, stage: provider.diagnosticsStage, startedAt: startedAt)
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
        
        guard !state.isLoading else { return }
        state.isLoading = true
        let startedAt = Date()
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
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        } catch {
            WitlyLog.error("Email/password sign-up failed with an unexpected error")
            state.errorMessage = "Couldn't create your account. Please try again."
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        }
    }
    
    private static let signInFailed = "Sign-in failed. Please try again."
    
    /// Nobody should doubt a password or a code that was never looked at.
    private func signInFailureMessage(for error: Error, ifRefused refused: String) -> String {
        switch error {
        case let error as SupabaseAuthError where error.refusesPasswordOrCode: refused
        case let error as URLError where error.isWitlyOffline: UntranslatedL10n.screenWitlyDevicesOffline
        default: Self.signInFailed
        }
    }
    
    private func signInWithEmailPassword() async {
        let email = state.bindings.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = state.bindings.password
        guard email.contains("@"), !password.isEmpty else {
            state.errorMessage = "Enter your email and password."
            return
        }
        
        guard !state.isLoading else { return }
        state.isLoading = true
        let startedAt = Date()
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
            state.errorMessage = signInFailureMessage(for: error, ifRefused: "Incorrect email or password.")
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        } catch {
            WitlyLog.error("Email/password sign-in failed with an unexpected error")
            state.errorMessage = signInFailureMessage(for: error, ifRefused: "Incorrect email or password.")
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        }
    }
    
    private func sendEmailCode() async {
        let email = state.bindings.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@") else {
            state.errorMessage = "Enter a valid email address."
            return
        }
        
        guard !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
        do {
            try await authService.sendEmailOTP(email: email, redirectTo: nil, createUser: state.intent == .signUp)
            state.mode = .emailCode(email: email)
        } catch {
            WitlyLog.error("Failed sending email OTP")
            state.errorMessage = "Couldn't send the code. Please try again."
            reportFailure(error, stage: .emailOTPSend, startedAt: startedAt)
        }
    }
    
    private func verifyEmailCode() async {
        guard case .emailCode(let email) = state.mode, !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
        do {
            let session = try await authService.verifyEmailOTP(email: email, token: state.bindings.code)
            await witlySession.establish(from: session)
            actionsSubject.send(.authenticated)
        } catch {
            WitlyLog.error("Failed verifying email OTP")
            state.errorMessage = signInFailureMessage(for: error, ifRefused: "That code didn't work. Please try again.")
            reportFailure(error, stage: .emailOTPVerify, startedAt: startedAt)
        }
    }
    
    private func sendPhoneCode() async {
        let phone = state.bindings.phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phone.isEmpty else {
            state.errorMessage = "Enter a valid phone number."
            return
        }
        
        guard !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
        do {
            try await authService.sendPhoneOTP(phone: phone, createUser: state.intent == .signUp)
            state.mode = .phoneCode(phone: phone)
        } catch {
            WitlyLog.error("Failed sending phone OTP")
            state.errorMessage = "Couldn't send the code. Please try again."
            reportFailure(error, stage: .phoneOTPSend, startedAt: startedAt)
        }
    }
    
    private func verifyPhoneCode() async {
        guard case .phoneCode(let phone) = state.mode, !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
        do {
            let session = try await authService.verifyPhoneOTP(phone: phone, token: state.bindings.code)
            await witlySession.establish(from: session)
            actionsSubject.send(.authenticated)
        } catch {
            WitlyLog.error("Failed verifying phone OTP")
            state.errorMessage = signInFailureMessage(for: error, ifRefused: "That code didn't work. Please try again.")
            reportFailure(error, stage: .phoneOTPVerify, startedAt: startedAt)
        }
    }
}

private extension WitlySupportedOAuthProvider {
    var diagnosticsStage: WitlyDiagnosticsStage {
        switch self {
        case .google: .oauthGoogle
        case .apple: .oauthApple
        case .microsoft: .oauthMicrosoft
        }
    }
}
