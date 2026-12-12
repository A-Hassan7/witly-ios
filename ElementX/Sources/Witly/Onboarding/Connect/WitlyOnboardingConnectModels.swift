//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Mirrors the web fork's `ConnectDialog` state machine: picker → preparing → ready → phone →
/// pairing → connected for WhatsApp; picker → preparing → login → (verification) → connected for
/// Instagram. Messenger and Discord are shown as "coming soon".
enum WitlyOnboardingConnectPhase: Equatable {
    case picker
    case preparing
    /// I2-3: preparation finished, but we don't auto-advance — wait for the user to tap Continue.
    case ready
    case phone
    case pairing
    /// Instagram username + password.
    case instagramLogin
    /// A further Instagram step with fields to fill in (typically a two-factor code).
    case instagramVerification(WitlyLoginPrompt)
    /// Instagram is waiting for the user to approve the login elsewhere.
    case instagramWaiting(WitlyLoginWait)
    /// Instagram wants a check done in the in-app browser (CAPTCHA, checkpoint, fresh sign-in).
    case instagramWebChallenge(WitlyWebChallenge)
    case connected
}

enum WitlyConnectPlatform: Equatable {
    case whatsapp
    case instagram
    
    var name: String {
        switch self {
        case .whatsapp: "WhatsApp"
        case .instagram: "Instagram"
        }
    }
}

struct WitlyOnboardingConnectViewState: BindableState {
    var phase: WitlyOnboardingConnectPhase = .picker
    var platform: WitlyConnectPlatform = .whatsapp
    var errorMessage: String?
    /// Set when `errorMessage` is Instagram asking for a check that only Instagram itself can complete.
    var offersOpenInstagram = false
    var diagnosticsPrompt: WitlyDiagnosticsPrompt?
    var pairingCode: String?
    var isLoading = false
    
    var bindings: WitlyOnboardingConnectViewStateBindings
}

struct WitlyOnboardingConnectViewStateBindings {
    var phoneNumber = "+44"
    var instagramUsername = ""
    /// Held only while the form is on screen; cleared on success, cancel and failure.
    var instagramPassword = ""
    /// Values for the fields of an Instagram verification step, keyed by the bridge's field id.
    var verificationValues: [String: String] = [:]
    /// Whether the in-app browser sheet for an Instagram web challenge is up.
    var isShowingWebChallenge = false
}

enum WitlyOnboardingConnectViewAction {
    case connectWhatsApp
    case connectInstagram
    case skip
    case retryPrepare
    case confirmReady
    case submitPhone
    case submitInstagramCredentials
    case submitInstagramVerification
    /// The in-app browser reached a logged-in page; `cookies` are only the ones the bridge asked for.
    case finishWebChallenge(cookies: [String: String])
    case cancelWebChallenge
    case reopenWebChallenge
    case startOver
    case finish
    case shareDiagnostics
    case dismissDiagnostics
}

enum WitlyOnboardingConnectViewModelAction {
    /// The user is done with this step, whether they connected a platform or skipped.
    case finished
}
