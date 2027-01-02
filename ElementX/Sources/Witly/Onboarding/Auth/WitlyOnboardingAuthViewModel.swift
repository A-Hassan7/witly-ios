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
/// fallback off the email + password screen), and Apple (routed through the same Supabase-authorize
/// OAuth `signIn(with:)` as Google, but only ever invoked once `WitlyAuthCapabilities` confirms its
/// flag is enabled — otherwise routed to the honest `unsupportedProvider` explanation, never silently
/// to Google). On success it establishes the `WitlySession` (persisted
/// independently of Element's Matrix keychain — see `WitlySession`) and notifies the flow
/// coordinator via `.authenticated`.
final class WitlyOnboardingAuthViewModel: WitlyOnboardingAuthViewModelType, WitlyOnboardingAuthViewModelProtocol {
    /// Takes the new sign-in over, or says why it can't.
    private let onSession: (SupabaseSession) async -> WitlyOnboardingAuthRefusal?
    private let authService: SupabaseAuthService
    private let oauthPresenter: SupabaseOAuthPresenter
    private let diagnostics: WitlyDiagnosticsReporter
    
    /// The email or number that may have been sent a code, although the answer got lost.
    private var lostCodeDestination: String?
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAuthViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAuthViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    convenience init(witlySession: WitlySession, presentationAnchor: UIWindow, intent: WitlyOnboardingAuthIntent,
                     authService: SupabaseAuthService = SupabaseAuthService(),
                     diagnostics: WitlyDiagnosticsReporter = .unavailable) {
        self.init(presentationAnchor: presentationAnchor, intent: intent, authService: authService, diagnostics: diagnostics) {
            await witlySession.establish(from: $0)
            return nil
        }
    }
    
    init(presentationAnchor: UIWindow, intent: WitlyOnboardingAuthIntent, words: WitlyOnboardingAuthWords? = nil, authService: SupabaseAuthService = SupabaseAuthService(),
         diagnostics: WitlyDiagnosticsReporter = .unavailable, onSession: @escaping (SupabaseSession) async -> WitlyOnboardingAuthRefusal?) {
        self.onSession = onSession
        self.authService = authService
        self.diagnostics = diagnostics
        oauthPresenter = SupabaseOAuthPresenter(presentationAnchor: presentationAnchor)
        super.init(initialViewState: .init(intent: intent, words: words, bindings: .init()))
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
        state.isUnanswered = false
        state.canSignInInstead = false
        state.passwordError = nil
        
        switch viewAction {
        case .continueWithGoogle:
            Task { await signIn(with: .google) }
        case .continueWithApple:
            guard state.capabilities.isAppleSignInEnabled else {
                state.mode = .unsupportedProvider(.apple)
                return
            }
            Task { await signIn(with: .apple) }
        case .showEmailPassword:
            state.mode = .emailPassword
        case .showMobileNumber:
            state.mode = .mobileNumber
        case .submitEmailPassword:
            Task { await submitEmailPassword() }
        case .signInInstead:
            state.bindings.password = ""
            state.intent = .signIn
            state.mode = .emailPassword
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
    
    private func accept(_ session: SupabaseSession) async {
        switch await onSession(session) {
        case nil:
            actionsSubject.send(.authenticated)
        case .problem(let text):
            state.errorMessage = text
        case .words(let words):
            state.words = words
            state.errorMessage = nil
            state.bindings.code = ""
            state.bindings.password = ""
            state.mode = .chooser
        }
    }
    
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
        lostCodeDestination = nil
        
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
            await accept(session)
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
            state.errorMessage = Self.invalidEmail
            return
        }
        if let passwordError = Self.passwordError(for: password) {
            state.passwordError = passwordError
            return
        }
        
        guard !state.isLoading else { return }
        state.isLoading = true
        let startedAt = Date()
        // Cleared immediately after the single request that needs it — the password is never kept in state, logged, or
        // persisted beyond this point. Only one that is weak, or that couldn't be used yet, stays typed.
        var isPasswordKept = false
        defer {
            state.isLoading = false
            if !isPasswordKept {
                state.bindings.password = ""
            }
        }
        
        do {
            switch try await authService.signUpWithPassword(email: email, password: password) {
            case .session(let session):
                WitlyLog.info("Account created after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s")
                await accept(session)
            case .confirmationRequired:
                // The server answers the same for an email that has an account already.
                guard await (try? signInToExistingAccount(email: email, password: password)) != true else { return }
                // No session yet — nothing to provision. The flow coordinator only proceeds once
                // `.authenticated` fires, so this deliberately leaves the user here.
                state.mode = .emailPasswordConfirmationSent(email: email)
            }
        } catch let error as SupabaseAuthError {
            // Only the HTTP status is logged — `error.message` may be a server string that embeds
            // the submitted email.
            WitlyLog.error("Email/password sign-up failed (status \(error.status))")
            if error.refusesPasswordAsWeak {
                state.passwordError = UntranslatedL10n.screenWitlySignUpPasswordWeak
                isPasswordKept = true
            } else if error.refusesMoreEmails {
                state.errorMessage = UntranslatedL10n.screenWitlySignUpTooManyEmails
                isPasswordKept = true
            } else if error.refusesEmail {
                do {
                    guard try await !signInToExistingAccount(email: email, password: password) else { return }
                    state.errorMessage = UntranslatedL10n.screenWitlySignUpEmailRefused
                    state.canSignInInstead = true
                } catch {
                    // Nobody looked at the password.
                    isPasswordKept = true
                    if !showUnanswered(error) {
                        state.errorMessage = Self.signUpFailed
                    }
                }
            } else {
                isPasswordKept = showUnanswered(error)
                if !isPasswordKept {
                    state.errorMessage = error.refusesEmailAsMistyped ? Self.invalidEmail : Self.signUpFailed
                }
            }
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        } catch {
            WitlyLog.error("Email/password sign-up failed with an unexpected error")
            // The account may exist now. Trying again leads on then, as the email is refused and the password is right.
            isPasswordKept = showUnanswered(error)
            if !isPasswordKept {
                state.errorMessage = Self.signUpFailed
            }
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        }
    }
    
    /// What is wrong with a new password, before it is sent. The server takes 72 bytes, and calls more than that invalid without
    /// saying what.
    private static func passwordError(for password: String) -> String? {
        if password.count < 8 {
            "Password must be at least 8 characters."
        } else if password.count > 72 {
            UntranslatedL10n.screenWitlySignUpPasswordTooLong
        } else if password.utf8.count > 72 {
            UntranslatedL10n.screenWitlySignUpPasswordTooManyBytes
        } else {
            nil
        }
    }
    
    /// For somebody who signed up before, and whose app was closed or got no answer. Only the right password does anything, so a
    /// stranger learns nothing.
    /// - Returns: Whether they are signed in now. Throws if the password wasn't refused, as then nobody looked at it.
    private func signInToExistingAccount(email: String, password: String) async throws -> Bool {
        do {
            let session = try await authService.signInWithPassword(email: email, password: password)
            WitlyLog.info("Signed in to an existing account from the sign-up page")
            await accept(session)
            return true
        } catch let error as SupabaseAuthError where error.refusesPasswordOrCode {
            return false
        }
    }
    
    private static let invalidEmail = "Enter a valid email address."
    private static let signUpFailed = "Couldn't create your account. Please try again."
    private static let signInFailed = "Sign-in failed. Please try again."
    
    /// Nobody should doubt a password or a code that was never looked at.
    private func showSignInFailure(_ error: Error, ifRefused refused: String) {
        guard !showUnanswered(error) else { return }
        state.errorMessage = (error as? SupabaseAuthError)?.refusesPasswordOrCode == true ? refused : Self.signInFailed
    }
    
    /// - Returns: Whether nothing answered, which the form says now.
    private func showUnanswered(_ error: Error) -> Bool {
        guard WitlySetupConnection.isUnanswered(error) else { return false }
        state.errorMessage = UntranslatedL10n.screenWitlySignInNoConnection
        state.isUnanswered = true
        return true
    }
    
    /// If the answer to a request for a code got lost, the server may have sent one, and then refuses another so soon. That one works, so the
    /// page for it comes.
    private func handleCodeFailure(_ error: Error, for destination: String, codePage: WitlyOnboardingAuthMode, stage: WitlyDiagnosticsStage,
                                   startedAt: Date) {
        if lostCodeDestination == destination, (error as? SupabaseAuthError)?.refusesMoreCodes == true {
            lostCodeDestination = nil
            state.mode = codePage
            return
        }
        
        if !showUnanswered(error) {
            lostCodeDestination = nil
            state.errorMessage = "Couldn't send the code. Please try again."
        } else if !Self.neverLeftThePhone(error) {
            lostCodeDestination = destination
        }
        reportFailure(error, stage: stage, startedAt: startedAt)
    }
    
    private static func neverLeftThePhone(_ error: Error) -> Bool {
        guard let error = error as? URLError else { return false }
        return [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost]
            .contains(error.code)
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
        // Cleared immediately after the single request that needs it — the password is never kept in state, logged, or
        // persisted beyond this point. Only one that got no answer stays typed.
        defer {
            state.isLoading = false
            if !state.isUnanswered {
                state.bindings.password = ""
            }
        }
        
        do {
            let session = try await authService.signInWithPassword(email: email, password: password)
            await accept(session)
        } catch let error as SupabaseAuthError {
            // Deliberately the same generic message regardless of whether the email doesn't exist
            // or the password is wrong — distinguishing them would leak which emails are registered.
            // Only the HTTP status is logged.
            WitlyLog.error("Email/password sign-in failed (status \(error.status))")
            showSignInFailure(error, ifRefused: "Incorrect email or password.")
            reportFailure(error, stage: .emailPassword, startedAt: startedAt)
        } catch {
            WitlyLog.error("Email/password sign-in failed with an unexpected error")
            showSignInFailure(error, ifRefused: "Incorrect email or password.")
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
            lostCodeDestination = nil
            state.mode = .emailCode(email: email)
        } catch {
            WitlyLog.error("Failed sending email OTP")
            handleCodeFailure(error, for: email, codePage: .emailCode(email: email), stage: .emailOTPSend, startedAt: startedAt)
        }
    }
    
    private func verifyEmailCode() async {
        guard case .emailCode(let email) = state.mode, !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
        do {
            let session = try await authService.verifyEmailOTP(email: email, token: state.bindings.code)
            await accept(session)
        } catch {
            WitlyLog.error("Failed verifying email OTP")
            showSignInFailure(error, ifRefused: "That code didn't work. Please try again.")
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
            lostCodeDestination = nil
            state.mode = .phoneCode(phone: phone)
        } catch {
            WitlyLog.error("Failed sending phone OTP")
            handleCodeFailure(error, for: phone, codePage: .phoneCode(phone: phone), stage: .phoneOTPSend, startedAt: startedAt)
        }
    }
    
    private func verifyPhoneCode() async {
        guard case .phoneCode(let phone) = state.mode, !state.isLoading else { return }
        state.isLoading = true
        defer { state.isLoading = false }
        let startedAt = Date()
        
        do {
            let session = try await authService.verifyPhoneOTP(phone: phone, token: state.bindings.code)
            await accept(session)
        } catch {
            WitlyLog.error("Failed verifying phone OTP")
            showSignInFailure(error, ifRefused: "That code didn't work. Please try again.")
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
