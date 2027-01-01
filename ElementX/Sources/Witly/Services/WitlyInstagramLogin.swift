//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CryptoKit
import Foundation

/// The bridge login calls that connecting an app needs; `AGChatAPIClient` is the production implementation.
nonisolated protocol WitlyBridgeLoginAPI: Sendable {
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow]
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse
}

nonisolated extension WitlyBridgeLoginAPI {
    /// For the steps that are sent once and never repeated.
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               data: [String: String]) async throws -> LoginStep {
        try await submitBridgeLoginStep(service: service, loginId: loginId, stepId: stepId, stepType: stepType,
                                        txnId: nil, data: data)
    }
}

extension AGChatAPIClient: WitlyBridgeLoginAPI { }

nonisolated struct WitlyLoginPromptField: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case username
        case password
        /// A one-time code (two-factor, approval or confirmation code).
        case code
        case text
    }
    
    let id: String
    let label: String
    let kind: Kind
}

/// A bridge `user_input` step the user has to fill in. Field ids come from the bridge, never hard-coded.
nonisolated struct WitlyLoginPrompt: Equatable, Sendable {
    let loginId: String
    let stepId: String
    let fields: [WitlyLoginPromptField]
    let instructions: String?
    
    var isCredentials: Bool {
        fields.contains { $0.kind == .username } && fields.contains { $0.kind == .password }
    }
}

/// A bridge `display_and_wait` step: the user acts elsewhere (e.g. approves the login in the
/// Instagram app) and the backend long-polls until the bridge moves on.
nonisolated struct WitlyLoginWait: Equatable, Sendable {
    let loginId: String
    let stepId: String
    let instructions: String?
    /// A code the user must compare or enter elsewhere, if the bridge shows one.
    let displayCode: String?
    /// See `LoginStep.txnId`.
    let txnId: String?
}

nonisolated enum WitlyLoginProgress: Equatable, Sendable {
    case input(WitlyLoginPrompt)
    case wait(WitlyLoginWait)
    /// The bridge handed the login to a browser (CAPTCHA, checkpoint, fresh sign-in).
    case webChallenge(WitlyWebChallenge)
    case complete
}

nonisolated enum WitlyInstagramLoginError: Error, Equatable, Sendable {
    /// The bridge doesn't offer a username/password login this app can drive.
    case passwordLoginUnavailable
    /// Instagram wants a check (security checkpoint, CAPTCHA, consent, recovery) that the bridge can't
    /// hand to the in-app browser, so it has to be done in Instagram itself.
    case verificationRequiredInInstagram
    case rateLimited
    case accountSuspended
    /// The login session expired, or the login has moved on without us.
    case expired
    /// The login ended while Instagram waited for the user's approval: it was refused, or it took too long.
    case notApproved
    /// The bridge rejected the request (typically a wrong username, password or code).
    case rejected
    /// A step this app can't render (e.g. a choice list) or a browser step with an untrusted URL.
    case unsupportedStep
    /// Instagram refused a sign-in step mid-flow, or the bridge failed at it — typically worth retrying.
    case stepFailed
    /// No answer of the bridge arrived, because the connection or our own server is away.
    case failed
    
    /// Maps a backend error (`code` is the bridge's errcode, see docs/mobile-integration.md). Some mean something else
    /// while the login waits for the user's approval.
    static func classify(_ error: Error, isAwaitingApproval: Bool = false) -> WitlyInstagramLoginError {
        if let error = error as? WitlyInstagramLoginError {
            return error
        }
        guard let api = error as? AGChatAPIError else {
            return .failed
        }
        switch api.code {
        // The bridge has no code of its own for a refused approval. In its web login this one stands for that, too.
        case "FI.MAU.META_UNSUPPORTED_WEB_CHECKPOINT" where isAwaitingApproval:
            return .notApproved
        case "FI.MAU.META_CHECKPOINT_ERROR", "FI.MAU.META_CHALLENGE_ERROR",
             "FI.MAU.META_CONSENT_ERROR",
             "FI.MAU.META_GOOGLE_RECAPTCHA", "FI.MAU.META_ACCOUNT_RECOVERY_REQUIRED",
             "FI.MAU.META_PASSWORD_RESET_REQUIRED", "FI.MAU.META_UNSUPPORTED_LOGIN_STEP",
             "FI.MAU.META_WEB_CHECKPOINT_CAPTCHA", "FI.MAU.META_UNSUPPORTED_WEB_CHECKPOINT",
             "FI.MAU.META_UNSUPPORTED_CAA_STEP", "FI.MAU.META_RISKY_CONTACT_POINT",
             "FI.MAU.META_NO_CHALLENGE",
             "FI.MAU.IG_CAA_FALLBACK_DISABLED":
            return .verificationRequiredInInstagram
        case "FI.MAU.META_RATE_LIMITED":
            return .rateLimited
        case "FI.MAU.META_ACCOUNT_SUSPENDED", "FI.MAU.META_ACCOUNT_PENDING_DELETION":
            return .accountSuspended
        case "FI.MAU.META_AFAD_STOPPED":
            return .notApproved
        case "M_NOT_FOUND", "M_BAD_STATE",
             "FI.MAU.BRIDGE.LOGIN_TIMED_OUT", "FI.MAU.BRIDGE.LOGIN_CANCELLED", "FI.MAU.BRIDGE.LOGIN_LOST":
            return .expired
        case "FI.MAU.META_CAA_FAILED", "FI.MAU.META_CAA_CLIENT_HTTP_FAILED",
             "FI.MAU.META_CAA_REQUEST_FAILED",
             "FI.MAU.META_WEB_CHECKPOINT_FAILED", "FI.MAU.META_CLIENT_HTTP_FAILED",
             "FI.MAU.IG_MISSING_AUTH",
             "FI.MAU.META_TOKEN_EXCHANGE_FAILED", "FI.MAU.META_INBOX_LOAD_FAILED":
            return .stepFailed
        default:
            if api.status >= 500, let code = api.code, code.hasPrefix("M_") || code.hasPrefix("FI.MAU.") {
                // The bridge did answer, so neither our server nor the internet was away.
                return .stepFailed
            }
            guard api.status == 400 else { return .failed }
            // The username and password were right, or Instagram wouldn't have asked for an approval.
            return isAwaitingApproval ? .notApproved : .rejected
        }
    }
}

/// Drives the bridge's Instagram username/password login through whatever steps it raises. Holds no
/// state of its own: every call gets the step it continues from, so a retry is just a new `start`.
/// Nothing here logs or stores credentials, codes or step payloads.
nonisolated struct WitlyInstagramLogin: Sendable {
    /// The only flow used: the bridge's web username/password flow. `android` (Android emulation) is
    /// deliberately ignored — Instagram rejects its approve-from-another-device step — and `instagram` is a
    /// manual cookie paste. Browser verification arrives as a step of this flow.
    static let passwordFlowIDs = ["instagram-password"]
    
    private let api: any WitlyBridgeLoginAPI
    
    init(api: any WitlyBridgeLoginAPI) {
        self.api = api
    }
    
    func tracked(by openLogins: WitlyOpenLogins) -> WitlyInstagramLogin {
        WitlyInstagramLogin(api: openLogins.tracking(api))
    }
    
    /// Starts the advertised username/password flow with the credentials, after checking its first step
    /// really asks for a username and password.
    func start(username: String, password: String) async throws -> WitlyLoginProgress {
        let advertised = try await api.bridgeLoginFlows(service: .instagram).map(\.id)
        
        for flowID in Self.passwordFlowIDs.filter(advertised.contains) {
            let first = try await api.startBridgeLogin(service: .instagram, flowId: flowID)
            let progress = try Self.progress(from: first)
            if progress == .complete {
                // An earlier login had finished (`WitlyOpenLogins`).
                return try await finish(progress)
            }
            guard case .input(let prompt) = progress, prompt.isCredentials,
                  let usernameField = prompt.fields.first(where: { $0.kind == .username }),
                  let passwordField = prompt.fields.first(where: { $0.kind == .password })
            else {
                continue
            }
            return try await submit(prompt, values: [usernameField.id: username, passwordField.id: password])
        }
        throw WitlyInstagramLoginError.passwordLoginUnavailable
    }
    
    func submit(_ prompt: WitlyLoginPrompt, values: [String: String]) async throws
        -> WitlyLoginProgress {
        let step = try await api.submitBridgeLoginStep(service: .instagram, loginId: prompt.loginId, stepId: prompt.stepId,
                                                       stepType: "user_input", data: values)
        return try await finish(Self.progress(from: step, loginId: prompt.loginId))
    }
    
    /// Can be sent again when it breaks off (`WitlyLoginWaiter`): the bridge runs each step only once.
    func wait(_ wait: WitlyLoginWait) async throws -> WitlyLoginProgress {
        let step = try await api.submitBridgeLoginStep(service: .instagram, loginId: wait.loginId, stepId: wait.stepId,
                                                       stepType: "display_and_wait", txnId: wait.txnId, data: [:])
        return try await finish(Self.progress(from: step, loginId: wait.loginId))
    }
    
    /// Resumes the same bridge login with the cookies the in-app browser collected for `challenge`.
    func submitCookies(_ challenge: WitlyWebChallenge, values: [String: String]) async throws
        -> WitlyLoginProgress {
        let step = try await api.submitBridgeLoginStep(service: .instagram, loginId: challenge.loginId, stepId: challenge.stepId,
                                                       stepType: "cookies", data: values)
        return try await finish(Self.progress(from: step, loginId: challenge.loginId))
    }
    
    func status() async throws -> BridgeStatusResponse {
        try await api.bridgeStatus(service: .instagram)
    }
    
    /// `complete` only counts once the backend agrees the bridge is logged in — not merely deployed.
    private func finish(_ progress: WitlyLoginProgress) async throws -> WitlyLoginProgress {
        guard progress == .complete else { return progress }
        guard try await status().loginStatus == "CONNECTED" else {
            throw WitlyInstagramLoginError.failed
        }
        return .complete
    }
    
    static func progress(from step: LoginStep, loginId: String? = nil) throws -> WitlyLoginProgress {
        do {
            return try parse(step, loginId: step.loginId ?? loginId)
        } catch {
            // Type and id only — never instructions, fields, URLs or values — so a refusal is diagnosable.
            WitlyLog.warning("Refused Instagram login step type=\(step.type) id=\(step.stepId)")
            throw error
        }
    }
    
    private static func parse(_ step: LoginStep, loginId: String?) throws -> WitlyLoginProgress {
        switch step.type {
        case "complete":
            return .complete
        case "user_input":
            guard let loginId, !step.stepId.isEmpty, let fields = step.userInput?.fields,
                  !fields.isEmpty
            else {
                throw WitlyInstagramLoginError.unsupportedStep
            }
            let mapped = try fields.map { field -> WitlyLoginPromptField in
                guard field.type != "select" else { throw WitlyInstagramLoginError.unsupportedStep }
                return WitlyLoginPromptField(id: field.id, label: field.name, kind: kind(of: field.type))
            }
            return .input(WitlyLoginPrompt(loginId: loginId, stepId: step.stepId, fields: mapped,
                                           instructions: step.instructions))
        case "display_and_wait":
            guard let loginId, !step.stepId.isEmpty else {
                throw WitlyInstagramLoginError.unsupportedStep
            }
            let data = step.displayAndWait?.type == "code" ? step.displayAndWait?.data : nil
            return .wait(WitlyLoginWait(loginId: loginId, stepId: step.stepId, instructions: step.instructions,
                                        displayCode: data, txnId: step.txnId))
        case "cookies":
            guard let loginId, !step.stepId.isEmpty else {
                throw WitlyInstagramLoginError.unsupportedStep
            }
            return try .webChallenge(WitlyWebChallenge.make(from: step, loginId: loginId))
        default:
            // Anything new: never silently handled.
            throw WitlyInstagramLoginError.unsupportedStep
        }
    }
    
    private static func kind(of type: String) -> WitlyLoginPromptField.Kind {
        switch type {
        case "username", "email": .username
        case "password": .password
        case "2fa_code", "token", "code": .code
        default: .text
        }
    }
}

// MARK: - Slack email sign-in

/// The step IDs the Slack email login may raise. Anything else is unsupported, never guessed at.
nonisolated enum WitlySlackStepID {
    static let prefix = "fi.mau.slack.login."
    static let enterEmail = prefix + "enter_email"
    static let enterEmailCode = prefix + "enter_email_code"
    static let selectWorkspace = prefix + "select_workspace"
    static let twoFactor = prefix + "two_factor"
    static let emailCaptcha = prefix + "email_captcha"
    static let workspaceBrowser = prefix + "workspace_browser"
    
    static let all: Set<String> = [enterEmail, enterEmailCode, selectWorkspace, twoFactor, emailCaptcha, workspaceBrowser]
}

/// A bridge step that takes exactly one value. IDs come from the step; instructions and field labels are
/// deliberately not kept, so nothing server-provided is shown or logged.
nonisolated struct WitlySlackPrompt: Equatable, Sendable {
    let loginID: String
    let stepID: String
    let fieldID: String
}

/// The only CAPTCHA step this app performs: the human check mautrix/slack v0.2611.0 raises after the email
/// and before the code (`slackCaptchaStep` in `pkg/connector/login-email.go`). The bridge sends it as a
/// `cookies` step whose `extract_js` is a pinned template plus one JSON `siteKey`. That script is never
/// run: it is only compared with the template, and the key is read as plain data. The widget itself is
/// drawn by app-owned code (`WitlySlackCaptchaSheet`). Anything that differs in any way is refused.
nonisolated struct WitlySlackCaptchaChallenge: Equatable, Sendable {
    static let pageURLString = "https://slack.com/signin"
    static let fieldID = "captcha_token"
    
    /// SHA-256 of `"(" + login-email-captcha.js + ")("`, byte for byte, as the bridge builds `extract_js`.
    private static let templateDigest = "7b49e9de7e2d9479e133f3c6157833ba5f301edff37748a991331d21c37b7f99"
    private static let templateByteCount = 1738
    private static let siteKeyPrefix = Array("{\"siteKey\":\"".utf8)
    private static let siteKeySuffix = Array("\"})".utf8)
    private static let providerFrameHosts: Set = ["www.google.com", "google.com", "www.recaptcha.net", "recaptcha.net"]
    
    let loginID: String
    let siteKey: String
    
    var prompt: WitlySlackPrompt {
        WitlySlackPrompt(loginID: loginID, stepID: WitlySlackStepID.emailCaptcha, fieldID: Self.fieldID)
    }
    
    init(siteKey: String, loginID: String) {
        self.siteKey = siteKey
        self.loginID = loginID
    }
    
    init(step: LoginStep) throws {
        guard step.type == "cookies", step.stepId == WitlySlackStepID.emailCaptcha,
              step.displayAndWait == nil, step.userInput == nil,
              let loginID = step.loginId, !loginID.isEmpty,
              let params = step.cookies, params.url == Self.pageURLString, params.hidden != true,
              params.userAgent?.isEmpty ?? true, params.userAgentHints?.isEmpty ?? true,
              params.initialCookies?.isEmpty ?? true, params.initJS?.isEmpty ?? true,
              params.waitForURLPattern?.isEmpty ?? true,
              let fields = params.fields, fields.count == 1, let field = fields.first,
              field.id == Self.fieldID, field.required == true,
              let sources = field.sources, sources.count == 1, let source = sources.first,
              source.type == "special", source.name == Self.fieldID, source.cookieDomain?.isEmpty ?? true,
              let siteKey = Self.siteKey(fromExtractJS: params.extractJS)
        else { throw WitlySlackLoginError.unsupportedStep }
        self.init(siteKey: siteKey, loginID: loginID)
    }
    
    /// The site key if `script` is exactly the pinned template followed by `{"siteKey":"<key>"})`.
    /// The key has to be plain letters, digits, `-` or `_`, so no escape or quote can ever be part of it.
    static func siteKey(fromExtractJS script: String?) -> String? {
        guard let script else { return nil }
        let bytes = Array(script.utf8)
        guard bytes.count > templateByteCount + siteKeyPrefix.count + siteKeySuffix.count else { return nil }
        let digest = SHA256.hash(data: bytes[..<templateByteCount]).map { String(format: "%02x", $0) }.joined()
        let tail = Array(bytes[templateByteCount...])
        guard digest == templateDigest, tail.starts(with: siteKeyPrefix), tail.ends(with: siteKeySuffix) else { return nil }
        let key = tail[siteKeyPrefix.count..<(tail.count - siteKeySuffix.count)]
        guard (20...80).contains(key.count), key.allSatisfy({ isSiteKeyByte($0) }) else { return nil }
        return String(decoding: key, as: UTF8.self)
    }
    
    /// Exactly `https://slack.com/signin`: no userinfo, no other port than 443, no query, no fragment.
    static func isCaptchaPageURL(_ url: URL?) -> Bool {
        guard let url, let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "https", components.host?.lowercased() == "slack.com",
              components.user == nil, components.password == nil, components.port == nil || components.port == 443,
              components.percentEncodedPath == "/signin", components.percentEncodedQuery == nil, components.percentEncodedFragment == nil
        else { return false }
        return true
    }
    
    /// The reCAPTCHA frames the widget needs, over https from Google's own hosts; nothing else may load as a frame.
    static func isProviderFrameURL(_ url: URL) -> Bool {
        if url.absoluteString == "about:blank" || url.absoluteString == "about:srcdoc" {
            return true
        }
        guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              let host = url.host?.lowercased(), providerFrameHosts.contains(host),
              url.path.hasPrefix("/recaptcha/")
        else { return false }
        return true
    }
    
    /// A solved widget's response, unchanged, or `nil` if it isn't a plain token.
    static func validToken(_ text: String) -> String? {
        let bytes = Array(text.utf8)
        guard (20...16384).contains(bytes.count), bytes.allSatisfy({ isSiteKeyByte($0) || $0 == UInt8(ascii: ".") || $0 == UInt8(ascii: "=") })
        else { return nil }
        return text
    }
    
    private static func isSiteKeyByte(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
            || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
            || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
            || byte == UInt8(ascii: "-") || byte == UInt8(ascii: "_")
    }
}

private extension Array where Element == UInt8 {
    nonisolated func ends(with suffix: [UInt8]) -> Bool {
        count >= suffix.count && Array(self[(count - suffix.count)...]) == suffix
    }
}

/// One typed state per step: a step can only ever be one of these.
nonisolated enum WitlySlackStage: Equatable, Sendable {
    case email(WitlySlackPrompt)
    case emailCode(WitlySlackPrompt)
    /// `options` are the server's own values, in the server's order.
    case workspace(WitlySlackPrompt, options: [String])
    case mfa(WitlySlackPrompt)
    /// The human check before the email code; the user completes it themselves.
    case captcha(WitlySlackCaptchaChallenge)
    /// The bridge needs a browser or provider sign-in step this app doesn't perform.
    case browserRequired
    
    var prompt: WitlySlackPrompt? {
        switch self {
        case .email(let prompt), .emailCode(let prompt), .mfa(let prompt), .workspace(let prompt, _): prompt
        case .captcha(let challenge): challenge.prompt
        case .browserRequired: nil
        }
    }
}

nonisolated enum WitlySlackProgress: Equatable, Sendable {
    case stage(WitlySlackStage)
    /// Only produced once the bridge status confirmed the login is `CONNECTED`.
    case complete
}

nonisolated enum WitlySlackLoginError: Error, Equatable, Sendable {
    /// The bridge doesn't advertise the email flow (and no other flow is ever substituted).
    case emailLoginUnavailable
    /// This installation's Matrix device ID is missing, so the login must not start.
    case deviceNotReady
    case unsupportedStep
    case rejected
    case expired
    case rateLimited
    case encryptionNotReady
    /// `complete` was reported but the fresh bridge status doesn't say connected.
    case notConnected
    /// A server or network failure: the outcome of the request is unknown.
    case unavailable
    
    static func classify(_ error: Error) -> WitlySlackLoginError {
        if let error = error as? WitlySlackLoginError {
            return error
        }
        guard let error = error as? AGChatAPIError else { return .unavailable }
        switch (error.status, error.code) {
        case (409, "client_encryption_not_ready"): return .encryptionNotReady
        case (429, _), (_, "M_LIMIT_EXCEEDED"): return .rateLimited
        case (404, _), (_, "M_NOT_FOUND"): return .expired
        case (400, _): return .rejected
        default: return .unavailable
        }
    }
}

/// Validation of what the user typed. Each returns the exact value to submit, or `nil`.
nonisolated enum WitlySlackInput {
    static func email(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard value.count <= 254, parts.count == 2, parts.allSatisfy({ !$0.isEmpty }),
              !value.contains(where: \.isWhitespace) else { return nil }
        return value
    }
    
    /// Six ASCII letters or digits, optionally written as two groups of three joined by a hyphen.
    static func emailCode(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = Array(value.utf8)
        let hyphenIndex = bytes.count == 7 ? 3 : nil
        guard bytes.count == 6 || hyphenIndex != nil else { return nil }
        for (index, byte) in bytes.enumerated() {
            if index == hyphenIndex {
                guard byte == UInt8(ascii: "-") else { return nil }
            } else {
                guard isASCIIAlphanumeric(byte) else { return nil }
            }
        }
        return value
    }
    
    static func mfa(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.utf8.count == 6, value.utf8.allSatisfy({ $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }) else { return nil }
        return value
    }
    
    private static func isASCIIAlphanumeric(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
            || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
            || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
    }
}

/// Limits how fast codes can be tried: a gap between submits and a cap on rejected codes.
nonisolated struct WitlySlackCodeThrottle: Equatable, Sendable {
    static let minimumInterval: TimeInterval = 2
    static let maximumRejections = 5
    
    private(set) var rejectedCount = 0
    private var lastSubmit: Date?
    
    var requiresStartOver: Bool {
        rejectedCount >= Self.maximumRejections
    }
    
    func canSubmit(at now: Date) -> Bool {
        guard !requiresStartOver else { return false }
        if let lastSubmit, now.timeIntervalSince(lastSubmit) < Self.minimumInterval {
            return false
        }
        return true
    }
    
    mutating func recordSubmit(at now: Date) {
        lastSubmit = now
    }
    
    mutating func recordRejection() {
        rejectedCount += 1
    }
}

/// Drives the bridge's Slack email login. Stateless like `WitlyInstagramLogin`: the caller keeps the
/// current prompt. It only ever starts the advertised email flow, never submits cookies other than the one
/// user-completed CAPTCHA token, never runs bridge scripts, and never falls back to another flow or platform.
nonisolated struct WitlySlackLogin: Sendable {
    /// The flow ID that must be advertised before a login starts. Pinned to the bridge source; still requires a live smoke test.
    static let emailFlowID = "email"
    
    private let api: any WitlyBridgeLoginAPI
    private let matrixDeviceID: String?
    
    init(api: any WitlyBridgeLoginAPI, matrixDeviceID: String?) {
        self.api = api
        self.matrixDeviceID = matrixDeviceID
    }
    
    func tracked(by openLogins: WitlyOpenLogins) -> WitlySlackLogin {
        WitlySlackLogin(api: openLogins.tracking(api), matrixDeviceID: matrixDeviceID)
    }
    
    /// Starts the login. The bridge sends nothing yet: the email is only sent by submitting an address.
    func start() async throws -> WitlySlackProgress {
        guard matrixDeviceID?.isEmpty == false else { throw WitlySlackLoginError.deviceNotReady }
        let flows = try await api.bridgeLoginFlows(service: .slack)
        guard flows.contains(where: { $0.id == Self.emailFlowID }) else { throw WitlySlackLoginError.emailLoginUnavailable }
        let step = try await api.startBridgeLogin(service: .slack, flowId: Self.emailFlowID)
        return try await progress(for: step)
    }
    
    func submit(_ prompt: WitlySlackPrompt, value: String) async throws -> WitlySlackProgress {
        let step = try await api.submitBridgeLoginStep(service: .slack, loginId: prompt.loginID, stepId: prompt.stepID,
                                                       stepType: "user_input", data: [prompt.fieldID: value])
        guard step.loginId == prompt.loginID else { throw WitlySlackLoginError.unsupportedStep }
        return try await progress(for: step)
    }
    
    /// Submits the pass result of the human check on the same bridge attempt. The only `cookies` submit the app
    /// ever makes: one `captcha_token` the user's own widget produced, for the challenge's own login and step.
    func submitCaptcha(_ challenge: WitlySlackCaptchaChallenge, token: String) async throws -> WitlySlackProgress {
        guard let token = WitlySlackCaptchaChallenge.validToken(token) else { throw WitlySlackLoginError.rejected }
        let prompt = challenge.prompt
        let step = try await api.submitBridgeLoginStep(service: .slack, loginId: prompt.loginID, stepId: prompt.stepID,
                                                       stepType: "cookies", data: [prompt.fieldID: token])
        guard step.loginId == prompt.loginID else { throw WitlySlackLoginError.unsupportedStep }
        return try await progress(for: step)
    }
    
    /// Submits the server's own option value; a choice that isn't exactly one of the offered options is refused.
    func chooseWorkspace(_ prompt: WitlySlackPrompt, options: [String], choice: String) async throws -> WitlySlackProgress {
        guard options.contains(choice) else { throw WitlySlackLoginError.unsupportedStep }
        return try await submit(prompt, value: choice)
    }
    
    static func stage(for step: LoginStep) throws -> WitlySlackStage {
        guard WitlySlackStepID.all.contains(step.stepId) else { throw WitlySlackLoginError.unsupportedStep }
        switch (step.type, step.stepId) {
        case ("cookies", WitlySlackStepID.emailCaptcha):
            return try .captcha(WitlySlackCaptchaChallenge(step: step))
        case ("cookies", WitlySlackStepID.workspaceBrowser):
            return .browserRequired
        case ("user_input", WitlySlackStepID.enterEmail):
            return try .email(prompt(for: step, expecting: "email"))
        case ("user_input", WitlySlackStepID.enterEmailCode):
            return try .emailCode(prompt(for: step, expecting: "2fa_code"))
        case ("user_input", WitlySlackStepID.twoFactor):
            return try .mfa(prompt(for: step, expecting: "2fa_code"))
        case ("user_input", WitlySlackStepID.selectWorkspace):
            return try workspace(for: step)
        default:
            throw WitlySlackLoginError.unsupportedStep
        }
    }
    
    private func progress(for step: LoginStep) async throws -> WitlySlackProgress {
        if step.type == "complete" {
            // A fresh status read, so a late or contradictory `complete` is never taken for a connection.
            let status = try await api.bridgeStatus(service: .slack)
            guard status.service == .slack, status.isReadyForLogin, status.statusStale == false,
                  status.loginStatus == "CONNECTED" else { throw WitlySlackLoginError.notConnected }
            return .complete
        }
        return try .stage(Self.stage(for: step))
    }
    
    private static func singleField(of step: LoginStep) throws -> (loginID: String, field: LoginStepField) {
        guard let loginID = step.loginId, !loginID.isEmpty, !step.stepId.isEmpty,
              let fields = step.userInput?.fields, fields.count == 1, let field = fields.first, !field.id.isEmpty
        else { throw WitlySlackLoginError.unsupportedStep }
        return (loginID, field)
    }
    
    private static func prompt(for step: LoginStep, expecting fieldType: String) throws -> WitlySlackPrompt {
        let (loginID, field) = try singleField(of: step)
        guard field.type == fieldType else { throw WitlySlackLoginError.unsupportedStep }
        return WitlySlackPrompt(loginID: loginID, stepID: step.stepId, fieldID: field.id)
    }
    
    private static func workspace(for step: LoginStep) throws -> WitlySlackStage {
        let (loginID, field) = try singleField(of: step)
        guard field.type == "select", let options = field.options, !options.isEmpty,
              options.allSatisfy({ !$0.isEmpty }), Set(options).count == options.count
        else { throw WitlySlackLoginError.unsupportedStep }
        return .workspace(WitlySlackPrompt(loginID: loginID, stepID: step.stepId, fieldID: field.id), options: options)
    }
}
