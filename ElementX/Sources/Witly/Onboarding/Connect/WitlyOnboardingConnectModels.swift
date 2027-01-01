//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Mirrors the web fork's `ConnectDialog` state machine: picker → preparing → ready → phone →
/// pairing → connected for WhatsApp; picker → preparing → login → (verification) → connected for
/// Instagram, or the Slack email sign-in.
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
    /// Slack email sign-in: one phase per bridge step.
    case slackEmail
    case slackEmailCode
    case slackWorkspace([String])
    case slackMFA
    /// The human check Slack raises before it emails a code. Nothing is loaded until the user starts it.
    case slackCaptcha(WitlySlackCaptchaChallenge)
    /// The bridge needs a browser/provider step the app can't do. Nothing is opened or submitted.
    case slackBrowserRequired
    /// Slack sign-in can't be used (flag off, email flow not advertised, unsupported step, not confirmed).
    case slackUnavailable
    /// The attempt can't continue; the only way forward is a user-confirmed start over.
    case slackStartOverRequired
    case connected
}

enum WitlyConnectPlatform: Equatable {
    case whatsapp
    case instagram
    case slack
    
    var settingsPlatform: WitlyPlatform {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        case .slack: .slack
        }
    }
    
    var name: String {
        switch self {
        case .whatsapp: "WhatsApp"
        case .instagram: "Instagram"
        case .slack: "Slack"
        }
    }
}

struct WitlyOnboardingConnectViewState: BindableState {
    var phase: WitlyOnboardingConnectPhase = .picker
    var platform: WitlyConnectPlatform = .whatsapp
    /// Then "connected" has no way back: it would lead to the picker, to connect the same app again.
    var isFirstApp = false
    /// Whether the picker lists Slack (its sign-in is opt-in per build).
    var isSlackOffered = false
    var errorMessage: String?
    var diagnosticsPrompt: WitlyDiagnosticsPrompt?
    var pairingCode: String?
    var isLoading = false
    /// True while a rate limit keeps Slack submits disabled.
    var isSlackCoolingDown = false
    var slackCaptchaPresentationID: UUID?
    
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
    /// Slack secrets live only while their step is visible; see `WitlyOnboardingConnectViewModel`.
    var slackEmail = ""
    var slackEmailCode = ""
    var slackMFACode = ""
    var isConfirmingSlackStartOver = false
    /// Whether the Slack-only human check sheet is up. Each presentation is a fresh challenge.
    var isShowingSlackCaptcha = false
}

/// The keyboard a Slack step asks for; the view maps it to UIKit.
enum WitlySlackKeyboard: Equatable {
    case email
    /// Letters and digits, so not the number pad.
    case asciiCode
    case numberPad
}

extension WitlyOnboardingConnectPhase {
    var slackKeyboard: WitlySlackKeyboard? {
        switch self {
        case .slackEmail: .email
        case .slackEmailCode: .asciiCode
        case .slackMFA: .numberPad
        default: nil
        }
    }
}

enum WitlyOnboardingConnectViewAction {
    /// In the picker. The app has a page of its own, with `initialPlatform`.
    case choose(WitlyConnectPlatform)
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
    /// The user went to another app, mostly to approve the login there.
    case enteredBackground
    /// The app is in front. After the background, a login that waits asks for its answer again.
    case becameActive
    case submitSlackEmail
    case submitSlackEmailCode
    case submitSlackMFA
    /// The server's own option value, never an index or a name match.
    case chooseSlackWorkspace(String)
    case requestSlackStartOver
    case confirmSlackStartOver
    /// The user tapped to start the Slack human check; this is what opens its sheet.
    case openSlackCaptcha
    case cancelSlackCaptcha
    /// The user's own widget produced a pass result. The token is never kept in state.
    case finishSlackCaptcha(presentationID: UUID?, token: String)
    /// The app left the foreground: typed secrets go, the attempt stays (the user may be fetching the code).
    case slackSceneInactive
    /// The screen went away: the attempt is dropped.
    case slackSceneInvalidated
}

extension WitlyOnboardingConnectViewAction: CustomStringConvertible {
    /// Only the case name for actions that carry a secret, so no token or cookie value can reach a log.
    var description: String {
        switch self {
        case .finishWebChallenge: "finishWebChallenge"
        case .finishSlackCaptcha: "finishSlackCaptcha"
        case .chooseSlackWorkspace: "chooseSlackWorkspace"
        default: "WitlyOnboardingConnectViewAction"
        }
    }
}

enum WitlyOnboardingConnectViewModelAction: Equatable {
    case chose(WitlyConnectPlatform)
    /// The user connected a platform and is done with this step.
    case connected
    case skipped
}
