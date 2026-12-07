//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Whether the chooser was reached from "Get started" (new account) or "Sign in" (returning user).
/// Both sign-in paths (Google/Apple/Microsoft OAuth, email + phone OTP) behave identically either
/// way — Supabase OAuth/OTP upsert the account regardless — so this only changes the email +
/// password screen's copy and which Supabase endpoint it calls (`signUpWithPassword` vs
/// `signInWithPassword`): a password *sign-up* must never silently log an existing user in, and a
/// password *sign-in* must never silently create a new account.
enum WitlyOnboardingAuthIntent: Equatable {
    case signUp
    case signIn
}

/// A provider shown in the sign-up chooser that isn't wired up end-to-end yet. Tapping one of these
/// never fakes a sign-in — it only shows why, so the UI is always honest about what's actually
/// available. See `WitlyConfig`'s capability flags for the exact blockers.
enum WitlyUnsupportedAuthProvider: Equatable {
    case apple
    case microsoft
    case passkey
    
    var title: String {
        switch self {
        case .apple: "Apple"
        case .microsoft: "Microsoft"
        case .passkey: "Passkey"
        }
    }
    
    /// Exact, honest reason this provider isn't offered yet — never a generic "coming soon": each
    /// one names the specific missing piece so the explanation stays accurate as pieces land. Kept
    /// in sync with the capability-flag comments in `WitlyConfig`.
    var unavailableReason: String {
        switch self {
        case .apple:
            "Sign in with Apple isn't enabled on this account yet — it needs an Apple sign-in provider configured on the server."
        case .microsoft:
            "Microsoft sign-in isn't enabled on this account yet — it needs a Microsoft sign-in provider configured on the server."
        case .passkey:
            "Passkeys aren't available yet — this needs an associated domain and relying-party setup that isn't configured yet. Use email, phone or one of the sign-in options above instead."
        }
    }
}

/// Which step of the sign-up/sign-in flow is currently shown.
enum WitlyOnboardingAuthMode: Equatable {
    /// The main chooser: Google / Apple / Microsoft, then "Email & password" / "Mobile number" /
    /// "Passkey".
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
    var isMicrosoftSignInEnabled = false
    var isPasskeySignInEnabled = false
    
    static let current = WitlyAuthCapabilities(isAppleSignInEnabled: WitlyConfig.isAppleSignInEnabled,
                                               isMicrosoftSignInEnabled: WitlyConfig.isMicrosoftSignInEnabled,
                                               isPasskeySignInEnabled: WitlyConfig.isPasskeySignInEnabled)
}

struct WitlyOnboardingAuthViewState: BindableState {
    /// Fixed for the lifetime of the screen — set once from how the user reached it (`"Get
    /// started"` vs `"Sign in"`, see `WitlyOnboardingAuthIntent`) and never flipped by anything in
    /// the chooser itself.
    let intent: WitlyOnboardingAuthIntent
    var mode: WitlyOnboardingAuthMode = .chooser
    var capabilities = WitlyAuthCapabilities.current
    var isLoading = false
    var errorMessage: String?
    var diagnosticsPrompt: WitlyDiagnosticsPrompt?
    
    var bindings: WitlyOnboardingAuthViewStateBindings
}

struct WitlyOnboardingAuthViewStateBindings {
    var emailAddress = ""
    /// Only ever read once to submit a request, then cleared immediately — never persisted, logged,
    /// or kept around longer than the single request that needs it.
    var password = ""
    var phoneNumber = ""
    var code = ""
}

enum WitlyOnboardingAuthViewAction {
    case continueWithGoogle
    case continueWithApple
    case continueWithMicrosoft
    case tappedUnsupportedProvider(WitlyUnsupportedAuthProvider)
    case showEmailPassword
    case showMobileNumber
    case submitEmailPassword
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
