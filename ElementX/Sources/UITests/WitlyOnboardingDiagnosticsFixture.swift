//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// UI-test-only hosts for the real Witly sign-up and WhatsApp connect screens with a synthetic failure and a
/// recording diagnostics sender: no network, no Sentry. The recorded payload is exposed by the host, not by the
/// production views, as the label of `WitlyOnboardingDiagnosticsFixture.recordIdentifier`.
enum WitlyOnboardingDiagnosticsFixture {
    static let recordIdentifier = "witlyDiagnosticsFixtureRecord"
    
    static func makeCoordinator(for id: UITestsScreenIdentifier) -> CoordinatorProtocol? {
        // Two reports are refused at once, and the third takes its time. The other screens get their answer at once.
        let recorder = WitlyUITestsDiagnosticsRecorder(refusals: id == .witlyDiagnosticsNotSent ? 2 : 0)
        let reporter = WitlyDiagnosticsReporter(sender: WitlyUITestsDiagnosticsSender(recorder: recorder,
                                                                                      delay: id == .witlyDiagnosticsNotSent ? .seconds(2) : .zero),
                                                build: "uitests",
                                                environment: "debug")
        let session = WitlySession(keychainService: "witly.uitests.diagnostics.session")
        
        let navigationStackCoordinator = NavigationStackCoordinator()
        var flow: WitlyFirstAppFlow?
        switch id {
        case .witlyDiagnosticsSignUp:
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [WitlyUITestsServiceUnavailableURLProtocol.self]
            let authService = SupabaseAuthService(urlSession: URLSession(configuration: configuration))
            navigationStackCoordinator.setRootCoordinator(WitlyOnboardingAuthCoordinator(parameters: .init(witlySession: session,
                                                                                                           presentationAnchor: UIWindow(),
                                                                                                           intent: .signUp,
                                                                                                           authService: authService,
                                                                                                           diagnostics: reporter)))
        case .witlyDiagnosticsWhatsAppConnect, .witlyDiagnosticsNotSent:
            navigationStackCoordinator.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
            let firstAppFlow = WitlyFirstAppFlow(navigationStackCoordinator: navigationStackCoordinator,
                                                 parameters: .init(witlySession: session,
                                                                   prepareBridge: { throw WitlyBridgeConnectError.failed("synthetic") },
                                                                   diagnostics: reporter)) { }
            firstAppFlow.start()
            flow = firstAppFlow
        default:
            return nil
        }
        
        return WitlyUITestsDiagnosticsHostCoordinator(content: navigationStackCoordinator, flow: flow, recorder: recorder)
    }
}

// MARK: - Recording

@Observable
private final class WitlyUITestsDiagnosticsRecorder {
    private var summaries: [String] = []
    private var refusals: Int
    
    init(refusals: Int) {
        self.refusals = refusals
    }
    
    /// `count=<sent reports>;<fields of the latest report>`
    var label: String {
        "count=\(summaries.count);\(summaries.last ?? "none")"
    }
    
    func refuses() -> Bool {
        guard refusals > 0 else { return false }
        refusals -= 1
        return true
    }
    
    func record(_ summary: String) {
        summaries.append(summary)
    }
}

private nonisolated struct WitlyUITestsDiagnosticsSender: WitlyDiagnosticsSender {
    let recorder: WitlyUITestsDiagnosticsRecorder
    let delay: Duration
    
    func send(_ event: WitlyDiagnosticsEvent) async throws {
        let summary = try Self.summary(of: event)
        guard await !recorder.refuses() else { throw WitlyDiagnosticsSendError.rejected }
        if delay > .zero {
            try await Task.sleep(for: delay)
        }
        await recorder.record(summary)
    }
    
    /// Summarises the real envelope body so the test sees what would be posted, including every top-level key.
    private static func summary(of event: WitlyDiagnosticsEvent) throws -> String {
        let envelope = try WitlySentryEnvelopeSender.envelope(for: event)
        let lines = String(decoding: envelope, as: UTF8.self).split(separator: "\n")
        guard lines.count == 3,
              let body = try JSONSerialization.jsonObject(with: Data(lines[2].utf8)) as? [String: Any] else {
            throw WitlyDiagnosticsSendError.rejected
        }
        
        let tags = body["tags"] as? [String: String] ?? [:]
        let fingerprint = (body["fingerprint"] as? [String] ?? []).joined(separator: ",")
        let eventID = body["event_id"] as? String ?? ""
        let isValidID = eventID.count == 32 && eventID.allSatisfy(\.isHexDigit) && lines[0].contains(eventID)
        
        return ["flow=\(tags["flow"] ?? "")",
                "stage=\(tags["stage"] ?? "")",
                "code=\(tags["code"] ?? "")",
                "fingerprint=\(fingerprint)",
                "keys=\(body.keys.sorted().joined(separator: ","))",
                "tags=\(tags.keys.sorted().joined(separator: ","))",
                "eventID=\(isValidID ? "valid" : "invalid")"].joined(separator: ";")
    }
}

// MARK: - Synthetic failure

private final nonisolated class WitlyUITestsServiceUnavailableURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 503, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"message":"synthetic"}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

// MARK: - Host

private final class WitlyUITestsDiagnosticsHostCoordinator: CoordinatorProtocol {
    private let content: CoordinatorProtocol
    /// Only kept.
    private let flow: WitlyFirstAppFlow?
    private let recorder: WitlyUITestsDiagnosticsRecorder
    
    init(content: CoordinatorProtocol, flow: WitlyFirstAppFlow?, recorder: WitlyUITestsDiagnosticsRecorder) {
        self.content = content
        self.flow = flow
        self.recorder = recorder
    }
    
    func start() {
        content.start()
    }
    
    func stop() {
        content.stop()
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyUITestsDiagnosticsHost(content: content.toPresentable(), recorder: recorder))
    }
}

private struct WitlyUITestsDiagnosticsHost: View {
    let content: AnyView
    let recorder: WitlyUITestsDiagnosticsRecorder
    
    var body: some View {
        content.overlay(alignment: .topLeading) {
            Text(recorder.label)
                .font(.system(size: 6))
                .allowsHitTesting(false)
                .accessibilityIdentifier(WitlyOnboardingDiagnosticsFixture.recordIdentifier)
        }
    }
}
#endif
