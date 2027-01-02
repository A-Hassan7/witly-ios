//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Whether the chooser was reached from "Get started" (new account) or "Sign in" (returning user).
/// Both sign-in paths (Google/Apple OAuth, email + phone OTP) behave identically either
/// way — Supabase OAuth/OTP upsert the account regardless — so this only changes the email +
/// password screen's copy and which Supabase endpoint it calls (`signUpWithPassword` vs
/// `signInWithPassword`): a password *sign-in*
/// must never silently create a new account.
enum WitlyOnboardingAuthIntent: Equatable {
    case signUp
    case signIn
}

/// A provider shown in the sign-up chooser that isn't wired up end-to-end yet. Tapping one of these
/// never fakes a sign-in — it only shows why, so the UI is always honest about what's actually
/// available. See `WitlyConfig`'s capability flags for the exact blockers.
enum WitlyUnsupportedAuthProvider: Equatable {
    case apple
    
    var title: String {
        switch self {
        case .apple: "Apple"
        }
    }
    
    /// Plain, honest reason this provider isn't offered yet, with the options that do work. Setup
    /// details (providers, domains) stay in the `WitlyConfig` capability-flag comments, not in
    /// customer copy.
    var unavailableReason: String {
        switch self {
        case .apple:
            "Sign in with Apple isn't available yet. Use email, phone or one of the other sign-in options instead."
        }
    }
}

/// Which step of the sign-up/sign-in flow is currently shown.
enum WitlyOnboardingAuthMode: Equatable {
    /// The main chooser: Google / Apple, then "Email & password" / "Mobile number".
    case chooser
    /// Dedicated email + password screen (only shown once "Email & password" is tapped).
    case emailPassword
    /// The account was created but needs email confirmation before a session exists.
    case emailPasswordConfirmationSent(email: String)
    /// Fallback OTP step, reachable from `emailPassword` via "Use a code instead" — preserves the
    /// previously-working passwordless path rather than removing it.
    case emailCode(email: String)
    /// Dedicated mobile number screen (only shown once "Mobile number" is tapped).
    case mobileNumber
    case phoneCode(phone: String)
    /// A chooser option that's shown but not yet configured; tapping it explains why instead of
    /// pretending to authenticate.
    case unsupportedProvider(WitlyUnsupportedAuthProvider)
}

/// Which sign-up providers are safe to offer right now. Always explicit/config-driven — never
/// inferred — so a provider can only appear "available" once it's genuinely configured end-to-end
/// (entitlement + backend). See `WitlyConfig`.
struct WitlyAuthCapabilities: Equatable {
    var isAppleSignInEnabled = false
    
    static let current = WitlyAuthCapabilities(isAppleSignInEnabled: WitlyConfig.isAppleSignInEnabled)
}

/// What the chooser says where somebody signs in again, in place of its usual words.
struct WitlyOnboardingAuthWords: Equatable {
    let title: String
    let message: String
}

/// Why a new sign-in can't be used.
enum WitlyOnboardingAuthRefusal: Equatable {
    case problem(String)
    /// The chooser says it, and everything can be tried once more.
    case words(WitlyOnboardingAuthWords)
}

struct WitlyOnboardingAuthViewState: BindableState {
    /// From how the user reached the screen (`"Get started"` vs `"Sign in"`, see `WitlyOnboardingAuthIntent`). Only
    /// `signInInstead` changes it.
    var intent: WitlyOnboardingAuthIntent
    var mode: WitlyOnboardingAuthMode = .chooser
    var words: WitlyOnboardingAuthWords?
    var capabilities = WitlyAuthCapabilities.current
    var isLoading = false
    var errorMessage: String?
    /// Whether `errorMessage` says that nothing answered. That blames nothing that was typed.
    var isUnanswered = false
    /// What is wrong with a new password. It stands under its field.
    var passwordError: String?
    /// Whether a sign-up was refused because of the email, so that "Sign in" stands under the error.
    var canSignInInstead = false
    var diagnosticsPrompt: WitlyDiagnosticsPrompt?
    
    var bindings: WitlyOnboardingAuthViewStateBindings
}

struct WitlyOnboardingAuthViewStateBindings {
    var emailAddress = ""
    /// Only ever read once to submit a request, then cleared immediately — never persisted, logged,
    /// or kept around longer than the single request that needs it. It stays typed where the person
    /// has to change it, or only to try again later.
    var password = ""
    var phoneNumber = ""
    var code = ""
}

enum WitlyOnboardingAuthViewAction {
    case continueWithGoogle
    case continueWithApple
    case showEmailPassword
    case showMobileNumber
    case submitEmailPassword
    case signInInstead
    case useEmailCodeInstead
    case sendEmailCode
    case verifyEmailCode
    case sendPhoneCode
    case verifyPhoneCode
    case goBack
    case shareDiagnostics
    case dismissDiagnostics
}

enum WitlyOnboardingAuthViewModelAction {
    /// The user has successfully signed in with Supabase; the `WitlySession` has been established.
    case authenticated
}
