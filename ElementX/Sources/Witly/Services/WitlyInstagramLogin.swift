//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The three bridge login calls `WitlyInstagramLogin` needs; `AGChatAPIClient` is the production implementation.
nonisolated protocol WitlyBridgeLoginAPI: Sendable {
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow]
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               data: [String: String]) async throws -> LoginStep
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse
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
}

nonisolated enum WitlyLoginProgress: Equatable, Sendable {
    case input(WitlyLoginPrompt)
    case wait(WitlyLoginWait)
    case complete
}

nonisolated enum WitlyInstagramLoginError: Error, Equatable, Sendable {
    /// The bridge doesn't offer a username/password login this app can drive.
    case passwordLoginUnavailable
    /// Instagram wants a check (security checkpoint, CAPTCHA, consent, recovery) that has to be done
    /// in Instagram itself — the bridge ends the login and gives no way to resume it.
    case verificationRequiredInInstagram
    case rateLimited
    case accountSuspended
    /// The login session or an approval request expired or was denied.
    case expired
    /// The bridge rejected the request (typically a wrong username, password or code).
    case rejected
    /// A step this app can't render (e.g. cookies or a choice list).
    case unsupportedStep
    case failed
    
    /// Maps a backend error (`code` is the bridge's errcode, see docs/mobile-integration.md).
    static func classify(_ error: Error) -> WitlyInstagramLoginError {
        if let error = error as? WitlyInstagramLoginError {
            return error
        }
        guard let api = error as? AGChatAPIError else {
            return .failed
        }
        switch api.code {
        case "FI.MAU.META_CHECKPOINT_ERROR", "FI.MAU.META_CHALLENGE_ERROR", "FI.MAU.META_CONSENT_ERROR",
             "FI.MAU.META_GOOGLE_RECAPTCHA", "FI.MAU.META_ACCOUNT_RECOVERY_REQUIRED",
             "FI.MAU.META_PASSWORD_RESET_REQUIRED", "FI.MAU.META_UNSUPPORTED_LOGIN_STEP":
            return .verificationRequiredInInstagram
        case "FI.MAU.META_RATE_LIMITED":
            return .rateLimited
        case "FI.MAU.META_ACCOUNT_SUSPENDED":
            return .accountSuspended
        case "FI.MAU.META_AFAD_STOPPED", "M_NOT_FOUND":
            return .expired
        default:
            return api.status == 400 ? .rejected : .failed
        }
    }
}

/// Drives the bridge's Instagram username/password login through whatever steps it raises. Holds no
/// state of its own: every call gets the step it continues from, so a retry is just a new `start`.
/// Nothing here logs or stores credentials, codes or step payloads.
nonisolated struct WitlyInstagramLogin: Sendable {
    /// Username/password flows the bridge may advertise, most preferred first. Anything else
    /// (`instagram` is the browser-cookies flow) is never used.
    static let passwordFlowIDs = ["android", "instagram-password"]
    
    private let api: any WitlyBridgeLoginAPI
    
    init(api: any WitlyBridgeLoginAPI) {
        self.api = api
    }
    
    /// Picks the advertised username/password flow and starts it with the credentials. Each candidate is
    /// verified by its first step actually asking for a username and password.
    func start(username: String, password: String) async throws -> WitlyLoginProgress {
        let advertised = try await api.bridgeLoginFlows(service: .instagram).map(\.id)
        let candidates = Self.passwordFlowIDs.filter(advertised.contains)
        
        for flowID in candidates {
            let first = try await api.startBridgeLogin(service: .instagram, flowId: flowID)
            guard case .input(let prompt) = try Self.progress(from: first), prompt.isCredentials,
                  let usernameField = prompt.fields.first(where: { $0.kind == .username }),
                  let passwordField = prompt.fields.first(where: { $0.kind == .password })
            else {
                continue
            }
            return try await submit(prompt, values: [usernameField.id: username, passwordField.id: password])
        }
        throw WitlyInstagramLoginError.passwordLoginUnavailable
    }
    
    func submit(_ prompt: WitlyLoginPrompt, values: [String: String]) async throws -> WitlyLoginProgress {
        let step = try await api.submitBridgeLoginStep(service: .instagram, loginId: prompt.loginId, stepId: prompt.stepId,
                                                       stepType: "user_input", data: values)
        return try await finish(Self.progress(from: step, loginId: prompt.loginId))
    }
    
    func wait(_ wait: WitlyLoginWait) async throws -> WitlyLoginProgress {
        let step = try await api.submitBridgeLoginStep(service: .instagram, loginId: wait.loginId, stepId: wait.stepId,
                                                       stepType: "display_and_wait", data: [:])
        return try await finish(Self.progress(from: step, loginId: wait.loginId))
    }
    
    /// `complete` only counts once the backend agrees the bridge is logged in — not merely deployed.
    private func finish(_ progress: WitlyLoginProgress) async throws -> WitlyLoginProgress {
        guard progress == .complete else { return progress }
        guard try await api.bridgeStatus(service: .instagram).loginStatus == "CONNECTED" else {
            throw WitlyInstagramLoginError.failed
        }
        return .complete
    }
    
    static func progress(from step: LoginStep, loginId: String? = nil) throws -> WitlyLoginProgress {
        let loginId = step.loginId ?? loginId
        switch step.type {
        case "complete":
            return .complete
        case "user_input":
            guard let loginId, !step.stepId.isEmpty, let fields = step.userInput?.fields, !fields.isEmpty else {
                throw WitlyInstagramLoginError.unsupportedStep
            }
            let mapped = try fields.map { field -> WitlyLoginPromptField in
                guard field.type != "select" else { throw WitlyInstagramLoginError.unsupportedStep }
                return WitlyLoginPromptField(id: field.id, label: field.name, kind: kind(of: field.type))
            }
            return .input(WitlyLoginPrompt(loginId: loginId, stepId: step.stepId, fields: mapped,
                                           instructions: step.instructions))
        case "display_and_wait":
            guard let loginId, !step.stepId.isEmpty else { throw WitlyInstagramLoginError.unsupportedStep }
            let data = step.displayAndWait?.type == "code" ? step.displayAndWait?.data : nil
            return .wait(WitlyLoginWait(loginId: loginId, stepId: step.stepId, instructions: step.instructions,
                                        displayCode: data))
        default:
            // `cookies` and anything new: never silently handled.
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
