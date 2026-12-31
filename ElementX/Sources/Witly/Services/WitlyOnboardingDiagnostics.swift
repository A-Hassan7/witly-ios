//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

// One-shot, user-approved onboarding diagnostics. Deliberately independent of analytics consent and of
// the global Sentry SDK (no `SentrySDK.start`, no shared scope, no breadcrumbs or attachments): a failed
// onboarding step is captured as a tiny in-memory draft, and only if the user explicitly shares that
// draft is it POSTed as a single Sentry envelope. See `docs/witly-onboarding-diagnostics.md`.

nonisolated enum WitlyDiagnosticsFlow: String, Sendable {
    case signUp = "sign_up"
    case signIn = "sign_in"
    case whatsAppConnect = "whatsapp_connect"
}

nonisolated enum WitlyDiagnosticsStage: String, Sendable {
    case emailPassword = "email_password"
    case emailOTPSend = "email_otp_send"
    case emailOTPVerify = "email_otp_verify"
    case phoneOTPSend = "phone_otp_send"
    case phoneOTPVerify = "phone_otp_verify"
    case oauthGoogle = "oauth_google"
    case oauthApple = "oauth_apple"
    case oauthMicrosoft = "oauth_microsoft"
    case bridgePrepare = "bridge_prepare"
    case bridgeStart = "bridge_start"
    case bridgePairing = "bridge_pairing"
}

nonisolated enum WitlyDiagnosticsFailureCode: String, Sendable {
    case timeout
    case network
    case serverError = "server_error"
    case requestRejected = "request_rejected"
    case invalidResponse = "invalid_response"
    case bridgeFailed = "bridge_failed"
    case unexpected
    
    /// Maps an error to a fixed code, or `nil` when the failure is expected/user-driven (cancellation,
    /// invalid credentials or codes, validation rejections) and so must not prompt. Only the error's
    /// type and status are inspected — never its message.
    static func classify(_ error: Error) -> WitlyDiagnosticsFailureCode? {
        if error is CancellationError {
            return nil
        }
        
        switch error {
        case let error as SupabaseAuthError:
            if error.message == "cancelled" {
                return nil
            }
            if error.status == SupabaseAuthError.oauthCallbackTimeoutStatus {
                return .timeout
            }
            if error.status == -1 {
                return .invalidResponse
            }
            if error.status >= 500 {
                return .serverError
            }
            return nil
        case let error as AGChatAPIError:
            if error.status == -1 {
                return .timeout
            }
            if error.status >= 500 {
                return .serverError
            }
            return .requestRejected
        case let error as WitlyBridgeConnectError:
            switch error {
            case .timedOut: return .timeout
            case .failed: return .bridgeFailed
            }
        case let error as URLError:
            switch error.code {
            case .cancelled: return nil
            case .timedOut: return .timeout
            default: return .network
            }
        default:
            return .unexpected
        }
    }
}

nonisolated struct WitlyDiagnosticsEvent: Sendable, Equatable {
    let eventID: String
    let timestamp: Date
    let flow: WitlyDiagnosticsFlow
    let stage: WitlyDiagnosticsStage
    let code: WitlyDiagnosticsFailureCode
    let build: String
    let environment: String
    let elapsedMilliseconds: Int
}

/// What the alert is currently showing for the draft event.
nonisolated struct WitlyDiagnosticsPrompt: Sendable, Equatable {
    enum Phase: Sendable, Equatable {
        case offer, sending, notSent, sent
    }
    
    let eventID: String
    var phase = Phase.offer {
        didSet { step += 1 }
    }
    
    /// Tells a second "not sent" from the first, also when nobody saw the "sending" between them.
    private(set) var step = 0
}

// MARK: - Sending

nonisolated protocol WitlyDiagnosticsSender: Sendable {
    func send(_ event: WitlyDiagnosticsEvent) async throws
}

nonisolated enum WitlyDiagnosticsSendError: Error {
    case rejected
}

/// A validated Sentry DSN reduced to what ingestion needs: the public key and the envelope endpoint.
nonisolated struct WitlySentryDSN: Equatable, Sendable {
    let publicKey: String
    let envelopeURL: URL
    
    /// HTTPS only, numeric project ID, public key only (a secret key is rejected). Host, port and any
    /// path prefix (self-hosted installs under a sub-path) are preserved.
    init?(_ string: String?) {
        guard let string, let components = URLComponents(string: string),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              let key = components.user, !key.isEmpty,
              key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              components.password == nil, components.query == nil, components.fragment == nil
        else { return nil }
        
        var segments = components.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard let projectID = segments.popLast(), !projectID.isEmpty,
              projectID.allSatisfy({ $0.isASCII && $0.isNumber })
        else { return nil }
        
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = host
        endpoint.port = components.port
        endpoint.path = "/" + (segments + ["api", projectID, "envelope"]).joined(separator: "/") + "/"
        guard let url = endpoint.url else { return nil }
        
        publicKey = key
        envelopeURL = url
    }
}

/// Sends one event as a Sentry envelope: https://develop.sentry.dev/sdk/foundations/envelopes/
/// A hand-built request keeps this free of the Sentry SDK's global state, scope and breadcrumbs.
nonisolated struct WitlySentryEnvelopeSender: WitlyDiagnosticsSender {
    private let dsn: WitlySentryDSN
    private let protocolClasses: [AnyClass]?
    
    /// Fails closed: returns `nil` for a missing or invalid DSN. `protocolClasses` lets tests intercept
    /// requests without touching the network.
    init?(dsn: String?, protocolClasses: [AnyClass]? = nil) {
        guard let dsn = WitlySentryDSN(dsn) else { return nil }
        self.dsn = dsn
        self.protocolClasses = protocolClasses
    }
    
    func send(_ event: WitlyDiagnosticsEvent) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        configuration.waitsForConnectivity = false
        if let protocolClasses {
            configuration.protocolClasses = protocolClasses
        }
        let session = URLSession(configuration: configuration, delegate: RedirectDenier(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        
        var request = URLRequest(url: dsn.envelopeURL)
        request.httpMethod = "POST"
        request.httpBody = try Self.envelope(for: event)
        request.httpShouldHandleCookies = false
        request.setValue("application/x-sentry-envelope", forHTTPHeaderField: "Content-Type")
        request.setValue("WitlyDiagnostics/1", forHTTPHeaderField: "User-Agent")
        request.setValue("Sentry sentry_version=7, sentry_key=\(dsn.publicKey), sentry_client=witly-diagnostics/1",
                         forHTTPHeaderField: "X-Sentry-Auth")
        
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WitlyDiagnosticsSendError.rejected
        }
    }
    
    /// Header line, item header line, single error event — newline separated. Deterministic for a given
    /// event, so a retry resends the same event ID and bytes.
    static func envelope(for event: WitlyDiagnosticsEvent) throws -> Data {
        let timestamp = event.timestamp.timeIntervalSince1970
        let payload: [String: Any] = [
            "event_id": event.eventID,
            "timestamp": timestamp,
            "platform": "cocoa",
            "level": "error",
            "logger": "witly.onboarding",
            "environment": event.environment,
            "logentry": ["formatted": "\(event.flow.rawValue).\(event.stage.rawValue).\(event.code.rawValue)"],
            "fingerprint": [event.flow.rawValue, event.stage.rawValue, event.code.rawValue],
            "tags": ["flow": event.flow.rawValue, "stage": event.stage.rawValue,
                     "code": event.code.rawValue, "build": event.build],
            "extra": ["elapsed_ms": event.elapsedMilliseconds],
            "sdk": ["name": "witly.diagnostics", "version": "1"]
        ]
        let body = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        let envelopeHeader: [String: Any] = ["event_id": event.eventID]
        let itemHeader: [String: Any] = ["type": "event", "length": body.count]
        
        var data = try JSONSerialization.data(withJSONObject: envelopeHeader, options: [.sortedKeys])
        data.append(0x0A)
        try data.append(JSONSerialization.data(withJSONObject: itemHeader, options: [.sortedKeys]))
        data.append(0x0A)
        data.append(body)
        data.append(0x0A)
        return data
    }
}

private final nonisolated class RedirectDenier: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// MARK: - Reporter

/// Holds at most one in-memory draft event. Nothing is sent without an explicit `send(eventID:)` for that
/// draft, there is no queue or persistence, and a failed send keeps the same event ID for an explicit retry.
final class WitlyDiagnosticsReporter {
    private struct Draft {
        let event: WitlyDiagnosticsEvent
        let createdAt: Date
    }
    
    static let unavailable = WitlyDiagnosticsReporter(sender: nil)
    
    private let sender: (any WitlyDiagnosticsSender)?
    private let build: String
    private let environment: String
    private let timeToLive: TimeInterval
    private let now: () -> Date
    private var draft: Draft?
    private var isSending = false
    
    var isAvailable: Bool {
        sender != nil
    }
    
    init(sender: (any WitlyDiagnosticsSender)?,
         build: String = "unknown",
         environment: String = "production",
         timeToLive: TimeInterval = 600,
         now: @escaping () -> Date = Date.init) {
        self.sender = sender
        self.build = build
        self.environment = environment
        self.timeToLive = timeToLive
        self.now = now
    }
    
    /// Uses the app's existing native Sentry DSN; an invalid or missing DSN yields an unavailable reporter.
    static func live(dsn: String?) -> WitlyDiagnosticsReporter {
        let reader = InfoPlistReader.main
        #if DEBUG
        let environment = "debug"
        #else
        let environment = "production"
        #endif
        return WitlyDiagnosticsReporter(sender: WitlySentryEnvelopeSender(dsn: dsn),
                                        build: "\(reader.bundleShortVersionString) (\(reader.bundleVersion))",
                                        environment: environment)
    }
    
    /// Replaces any previous draft and returns the prompt to show, or `nil` when unavailable.
    func capture(flow: WitlyDiagnosticsFlow, stage: WitlyDiagnosticsStage, code: WitlyDiagnosticsFailureCode,
                 startedAt: Date) -> WitlyDiagnosticsPrompt? {
        discard()
        guard isAvailable else { return nil }
        
        let timestamp = now()
        let event = WitlyDiagnosticsEvent(eventID: UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(),
                                          timestamp: timestamp,
                                          flow: flow,
                                          stage: stage,
                                          code: code,
                                          build: build,
                                          environment: environment,
                                          elapsedMilliseconds: max(0, Int(timestamp.timeIntervalSince(startedAt) * 1000)))
        draft = Draft(event: event, createdAt: timestamp)
        return WitlyDiagnosticsPrompt(eventID: event.eventID)
    }
    
    /// Sends the draft with this ID. Returns `false` when nothing was sent (expired, stale ID, a send
    /// already in flight, or a failure); a failure keeps the draft so a retry reuses the same event ID.
    func send(eventID: String) async -> Bool {
        guard let sender, let draft, draft.event.eventID == eventID, !isSending else { return false }
        guard now().timeIntervalSince(draft.createdAt) <= timeToLive else {
            discard()
            return false
        }
        
        isSending = true
        defer { isSending = false }
        
        do {
            try await sender.send(draft.event)
        } catch {
            WitlyLog.info("Onboarding diagnostics were not sent")
            return false
        }
        
        if self.draft?.event.eventID == eventID {
            self.draft = nil
        }
        return true
    }
    
    func hasDraft(eventID: String) -> Bool {
        draft?.event.eventID == eventID
    }
    
    func discard() {
        draft = nil
    }
}
