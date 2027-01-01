//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import Testing
import UIKit

@MainActor
@Suite(.serialized)
struct WitlyOnboardingDiagnosticsTests {
    private let dsn = "https://publickey@sentry.example.com:8443/prefix/42"
    
    // MARK: - DSN
    
    @Test
    func dsnPreservesHostPortAndPathPrefix() throws {
        let parsed = try #require(WitlySentryDSN(dsn))
        #expect(parsed.publicKey == "publickey")
        #expect(parsed.envelopeURL.absoluteString == "https://sentry.example.com:8443/prefix/api/42/envelope/")
    }
    
    @Test
    func dsnRejectsInvalidInput() {
        #expect(WitlySentryDSN(nil) == nil)
        #expect(WitlySentryDSN("http://key@sentry.example.com/42") == nil)
        #expect(WitlySentryDSN("https://key@sentry.example.com/project_id") == nil)
        #expect(WitlySentryDSN("https://key:secret@sentry.example.com/42") == nil)
        #expect(WitlySentryDSN("https://sentry.example.com/42") == nil)
        #expect(WitlySentryDSN("https://key@sentry.example.com/42?x=1") == nil)
        #expect(WitlySentryEnvelopeSender(dsn: "https://username@sentry.localhost/project_id") == nil)
    }
    
    // MARK: - Envelope
    
    @Test
    func envelopeContainsOnlyFixedFields() throws {
        let event = makeEvent()
        let text = try #require(String(data: WitlySentryEnvelopeSender.envelope(for: event), encoding: .utf8))
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        #expect(lines.count == 3)
        
        let header = try json(lines[0])
        #expect(header["event_id"] as? String == event.eventID)
        let item = try json(lines[1])
        #expect(item["type"] as? String == "event")
        #expect(item["length"] as? Int == lines[2].utf8.count)
        
        let payload = try json(lines[2])
        #expect(payload["event_id"] as? String == event.eventID)
        #expect(payload["fingerprint"] as? [String] == ["sign_up", "email_password", "server_error"])
        #expect(payload["environment"] as? String == "debug")
        #expect((payload["logentry"] as? [String: String])?["formatted"] == "sign_up.email_password.server_error")
        #expect((payload["extra"] as? [String: Int])?["elapsed_ms"] == 1234)
        #expect(Set(payload.keys) == ["event_id", "timestamp", "platform", "level", "logger", "environment",
                                      "logentry", "fingerprint", "tags", "extra", "sdk"])
        #expect(event.eventID.count == 32)
    }
    
    // MARK: - Sender
    
    @Test
    func senderPostsEnvelopeWithPublicKeyOnly() async throws {
        StubURLProtocol.reset(status: 200)
        let sender = try #require(WitlySentryEnvelopeSender(dsn: dsn, protocolClasses: [StubURLProtocol.self]))
        
        try await sender.send(makeEvent())
        
        let request = try #require(StubURLProtocol.state.withLock { $0.requests.first })
        #expect(request.url?.absoluteString == "https://sentry.example.com:8443/prefix/api/42/envelope/")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-sentry-envelope")
        #expect(request.value(forHTTPHeaderField: "X-Sentry-Auth")?.contains("sentry_key=publickey") == true)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }
    
    @Test
    func senderThrowsOnNon2xx() async throws {
        StubURLProtocol.reset(status: 429)
        let sender = try #require(WitlySentryEnvelopeSender(dsn: dsn, protocolClasses: [StubURLProtocol.self]))
        await #expect(throws: WitlyDiagnosticsSendError.self) {
            try await sender.send(makeEvent())
        }
    }
    
    // MARK: - Reporter
    
    @Test
    func captureNeverSendsWithoutExplicitShare() {
        let sender = RecordingSender()
        let reporter = WitlyDiagnosticsReporter(sender: sender)
        
        let prompt = reporter.capture(flow: .signUp, stage: .emailPassword, code: .network, startedAt: Date())
        
        #expect(prompt?.phase == .offer)
        #expect(sender.events.isEmpty)
    }
    
    @Test
    func unavailableReporterProducesNoPrompt() {
        #expect(WitlyDiagnosticsReporter.unavailable.capture(flow: .signUp, stage: .emailPassword,
                                                             code: .network, startedAt: Date()) == nil)
    }
    
    @Test
    func failedSendKeepsSameEventIDForExplicitRetry() async throws {
        let sender = RecordingSender(failures: 1)
        let reporter = WitlyDiagnosticsReporter(sender: sender)
        let prompt = try #require(reporter.capture(flow: .signIn, stage: .oauthGoogle, code: .timeout, startedAt: Date()))
        
        #expect(await reporter.send(eventID: prompt.eventID) == false)
        #expect(await reporter.send(eventID: prompt.eventID) == true)
        #expect(await reporter.send(eventID: prompt.eventID) == false) // already delivered, no duplicate
        
        #expect(sender.events.count == 2)
        #expect(Set(sender.events.map(\.eventID)) == [prompt.eventID])
    }
    
    @Test
    func staleOrDiscardedDraftIsNotSent() async throws {
        let sender = RecordingSender()
        let reporter = WitlyDiagnosticsReporter(sender: sender)
        let first = try #require(reporter.capture(flow: .signUp, stage: .emailPassword, code: .network, startedAt: Date()))
        _ = reporter.capture(flow: .signUp, stage: .emailPassword, code: .network, startedAt: Date())
        
        #expect(await reporter.send(eventID: first.eventID) == false)
        reporter.discard()
        #expect(sender.events.isEmpty)
    }
    
    @Test
    func draftExpiresAfterTimeToLive() async throws {
        let clock = OSAllocatedUnfairLock(initialState: Date(timeIntervalSince1970: 1000))
        let sender = RecordingSender()
        let reporter = WitlyDiagnosticsReporter(sender: sender, timeToLive: 60, now: { clock.withLock { $0 } })
        let prompt = try #require(reporter.capture(flow: .signUp, stage: .emailPassword, code: .network, startedAt: Date()))
        
        clock.withLock { $0 = $0.addingTimeInterval(61) }
        
        #expect(await reporter.send(eventID: prompt.eventID) == false)
        #expect(reporter.hasDraft(eventID: prompt.eventID) == false)
        #expect(sender.events.isEmpty)
    }
    
    // MARK: - Classification
    
    @Test
    func classifierIgnoresExpectedFailures() {
        #expect(WitlyDiagnosticsFailureCode.classify(CancellationError()) == nil)
        #expect(WitlyDiagnosticsFailureCode.classify(URLError(.cancelled)) == nil)
        #expect(WitlyDiagnosticsFailureCode.classify(SupabaseAuthError(message: "bad", status: 400)) == nil)
        #expect(WitlyDiagnosticsFailureCode.classify(SupabaseAuthError(message: "cancelled", status: -1)) == nil)
    }
    
    @Test
    func classifierMapsUnexpectedFailures() {
        #expect(WitlyDiagnosticsFailureCode.classify(SupabaseAuthError(message: "x", status: 503)) == .serverError)
        #expect(WitlyDiagnosticsFailureCode.classify(SupabaseAuthError(message: "callback", status: SupabaseAuthError.oauthCallbackTimeoutStatus)) == .timeout)
        #expect(WitlyDiagnosticsFailureCode.classify(URLError(.timedOut)) == .timeout)
        #expect(WitlyDiagnosticsFailureCode.classify(URLError(.notConnectedToInternet)) == .network)
        #expect(WitlyDiagnosticsFailureCode.classify(WitlyBridgeConnectError.timedOut) == .timeout)
    }
    
    // MARK: - Alert
    
    /// SwiftUI has to see the first alert close, or it doesn't open the second.
    @Test(arguments: [WitlyDiagnosticsPrompt.Phase.sent, .notSent])
    func anAnswerThatComesAtOnceGetsAnAlertOfItsOwn(answer: WitlyDiagnosticsPrompt.Phase) async throws {
        let alert = WitlyDiagnosticsAlertState(pause: .seconds(1))
        var prompt = WitlyDiagnosticsPrompt(eventID: "one")
        await alert.show(prompt)
        #expect(alert.isPresented)
        #expect(alert.prompt?.phase == .offer)
        
        // Nobody saw it being sent, and the first alert still counts as open.
        prompt.phase = .sending
        prompt.phase = answer
        let closed = deferFulfillment(alert.observe(\.isPresented)) { !$0 }
        let showing = Task { [prompt] in await alert.show(prompt) }
        try await closed.fulfill()
        #expect(alert.prompt?.phase == .offer, "The words stay while it closes.")
        await showing.value
        #expect(alert.isPresented)
        #expect(alert.prompt?.phase == answer)
    }
    
    @Test
    func aSlowAnswerOpensItsAlertOnlyWhenItIsThere() async {
        let alert = WitlyDiagnosticsAlertState(pause: .zero)
        var prompt = WitlyDiagnosticsPrompt(eventID: "one")
        await alert.show(prompt)
        prompt.phase = .sending
        await alert.show(prompt)
        #expect(!alert.isPresented)
        prompt.phase = .sent
        await alert.show(prompt)
        #expect(alert.isPresented)
        #expect(alert.prompt?.phase == .sent)
        
        await alert.show(nil)
        #expect(!alert.isPresented)
    }
    
    /// The page was left, or the user tried again, before the answer had its alert.
    @Test
    func anAlertThatIsNoLongerWantedDoesNotOpen() async {
        let alert = WitlyDiagnosticsAlertState(pause: .seconds(10))
        var prompt = WitlyDiagnosticsPrompt(eventID: "one")
        await alert.show(prompt)
        prompt.phase = .sent
        let showing = Task { [prompt] in await alert.show(prompt) }
        await Task.yield()
        showing.cancel()
        await showing.value
        #expect(!alert.isPresented)
        #expect(alert.prompt?.phase == .offer)
    }
    
    /// The first alert has no pause in which it could be called off.
    @Test
    func aPageThatWasLeftOpensNoFirstAlert() async {
        let alert = WitlyDiagnosticsAlertState(pause: .zero)
        let showing = Task { await alert.show(.init(eventID: "one")) }
        showing.cancel()
        await showing.value
        #expect(!alert.isPresented)
        #expect(alert.prompt == nil)
    }
    
    /// A view is only told about a value that is different.
    @Test
    func everyAnswerIsANewPrompt() async throws {
        StubURLProtocol.reset(status: 500)
        let viewModel = makeAuthViewModel(sender: RecordingSender(failures: 2))
        let offered = deferFulfillment(viewModel.context.observe(\.viewState.diagnosticsPrompt)) { $0 != nil }
        submitSignIn(viewModel)
        try await offered.fulfill()
        
        var seen = try [#require(viewModel.state.diagnosticsPrompt)]
        for answer in [WitlyDiagnosticsPrompt.Phase.notSent, .notSent, .sent] {
            let last = seen.last
            let answered = deferFulfillment(viewModel.context.observe(\.viewState.diagnosticsPrompt)) { $0?.phase == answer && $0 != last }
            viewModel.context.send(viewAction: .shareDiagnostics)
            try await answered.fulfill()
            let prompt = try #require(viewModel.state.diagnosticsPrompt)
            #expect(!seen.contains(prompt))
            seen.append(prompt)
        }
    }
    
    // MARK: - Auth view model
    
    @Test
    func serverFailureOffersDiagnosticsWithoutSending() async throws {
        StubURLProtocol.reset(status: 500)
        let sender = RecordingSender()
        let viewModel = makeAuthViewModel(sender: sender)
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.diagnosticsPrompt)) { $0 != nil }
        
        submitSignIn(viewModel)
        try await deferred.fulfill()
        
        #expect(viewModel.state.diagnosticsPrompt?.phase == .offer)
        #expect(viewModel.state.errorMessage != nil)
        #expect(sender.events.isEmpty)
    }
    
    @Test
    func invalidCredentialsDoNotOfferDiagnostics() async throws {
        StubURLProtocol.reset(status: 400)
        let viewModel = makeAuthViewModel(sender: RecordingSender())
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.errorMessage)) { $0 != nil }
        
        submitSignIn(viewModel)
        try await deferred.fulfill()
        
        #expect(viewModel.state.diagnosticsPrompt == nil)
    }
    
    @Test
    func newAttemptClearsPromptAndDraft() async throws {
        StubURLProtocol.reset(status: 500)
        let sender = RecordingSender()
        let reporter = WitlyDiagnosticsReporter(sender: sender)
        let viewModel = makeAuthViewModel(reporter: reporter)
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.diagnosticsPrompt)) { $0 != nil }
        submitSignIn(viewModel)
        try await deferred.fulfill()
        let eventID = try #require(viewModel.state.diagnosticsPrompt?.eventID)
        
        viewModel.process(viewAction: .goBack)
        viewModel.context.send(viewAction: .shareDiagnostics)
        
        #expect(viewModel.state.diagnosticsPrompt == nil)
        #expect(await reporter.send(eventID: eventID) == false)
        #expect(sender.events.isEmpty)
    }
    
    // MARK: - Connect view model
    
    /// Getting ready can fail before the page of the app has slid in. The choice below it goes out of sight only after that.
    @Test(arguments: [false, true])
    func theChoiceLeavesTheReportOfTheAppAlone(isDismissed: Bool) async throws {
        let sender = RecordingSender()
        let stack = NavigationStackCoordinator()
        stack.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
        let flow = WitlyFirstAppFlow(navigationStackCoordinator: stack,
                                     parameters: .init(witlySession: WitlySession(keychainService: "witly.tests.firstApp"),
                                                       prepareBridge: { throw WitlyBridgeConnectError.failed("synthetic") },
                                                       diagnostics: WitlyDiagnosticsReporter(sender: sender))) { }
        flow.start()
        let choice = try #require(stack.stackCoordinators.last as? WitlyOnboardingConnectCoordinator).context
        choice.send(viewAction: .choose(.whatsapp))
        let app = try #require(stack.stackCoordinators.last as? WitlyOnboardingConnectCoordinator).context
        let offered = deferFulfillment(app.observe(\.viewState.diagnosticsPrompt)) { $0?.phase == .offer }
        try await offered.fulfill()
        
        // As the page does when it goes out of sight.
        choice.send(viewAction: .dismissDiagnostics)
        #expect(app.viewState.diagnosticsPrompt?.phase == .offer)
        if isDismissed {
            app.send(viewAction: .dismissDiagnostics)
            app.send(viewAction: .shareDiagnostics)
            #expect(app.viewState.diagnosticsPrompt == nil)
            #expect(sender.events.isEmpty)
        } else {
            let sent = deferFulfillment(app.observe(\.viewState.diagnosticsPrompt)) { $0?.phase == .sent }
            app.send(viewAction: .shareDiagnostics)
            try await sent.fulfill()
            #expect(sender.events.count == 1)
        }
    }
    
    // MARK: - Helpers
    
    private func makeEvent() -> WitlyDiagnosticsEvent {
        WitlyDiagnosticsEvent(eventID: "0123456789abcdef0123456789abcdef",
                              timestamp: Date(timeIntervalSince1970: 1_700_000_000),
                              flow: .signUp, stage: .emailPassword, code: .serverError,
                              build: "1.0 (1)", environment: "debug", elapsedMilliseconds: 1234)
    }
    
    private func json(_ line: Substring) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }
    
    private func makeAuthViewModel(sender: RecordingSender) -> WitlyOnboardingAuthViewModel {
        makeAuthViewModel(reporter: WitlyDiagnosticsReporter(sender: sender))
    }
    
    private func makeAuthViewModel(reporter: WitlyDiagnosticsReporter) -> WitlyOnboardingAuthViewModel {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return WitlyOnboardingAuthViewModel(witlySession: WitlySession(),
                                            presentationAnchor: UIWindow(),
                                            intent: .signIn,
                                            authService: SupabaseAuthService(urlSession: URLSession(configuration: configuration)),
                                            diagnostics: reporter)
    }
    
    private func submitSignIn(_ viewModel: WitlyOnboardingAuthViewModel) {
        viewModel.state.mode = .emailPassword
        viewModel.state.bindings.emailAddress = "user@example.com"
        viewModel.state.bindings.password = "password"
        viewModel.process(viewAction: .submitEmailPassword)
    }
}

private final nonisolated class RecordingSender: WitlyDiagnosticsSender {
    private let lock: OSAllocatedUnfairLock<(events: [WitlyDiagnosticsEvent], failures: Int)>
    
    var events: [WitlyDiagnosticsEvent] {
        lock.withLock { $0.events }
    }
    
    init(failures: Int = 0) {
        lock = OSAllocatedUnfairLock(initialState: ([], failures))
    }
    
    func send(_ event: WitlyDiagnosticsEvent) async throws {
        let shouldFail = lock.withLock { state -> Bool in
            state.events.append(event)
            guard state.failures > 0 else { return false }
            state.failures -= 1
            return true
        }
        if shouldFail {
            throw WitlyDiagnosticsSendError.rejected
        }
    }
}

private final nonisolated class StubURLProtocol: URLProtocol {
    struct State {
        var status = 200
        var requests: [URLRequest] = []
    }
    
    static let state = OSAllocatedUnfairLock(initialState: State())
    
    static func reset(status: Int) {
        state.withLock { $0 = State(status: status) }
    }
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let request = request
        let status = Self.state.withLock { state -> Int in
            state.requests.append(request)
            return state.status
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
