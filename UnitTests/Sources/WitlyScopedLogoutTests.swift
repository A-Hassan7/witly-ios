//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// Every token here is generated at runtime and every request goes to a stubbed `URLProtocol`:
/// nothing talks to a real Supabase project.
struct WitlyScopedLogoutTests {
    // MARK: - Supabase request shape
    
    @Test
    func revocationUsesLocalScopeAndTheCurrentBearerOnly() async throws {
        let harness = Harness()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        let result = await harness.service.revokeCurrentSession(accessToken: "access-token-under-test")
        
        #expect(result == .revoked)
        let request = try #require(harness.stub.requests(path: Harness.logoutPath).first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.query == "scope=local")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-token-under-test")
        #expect(harness.stub.allRequests.count == 1)
    }
    
    @Test
    func revocationClassifiesServerAndTransportOutcomes() async {
        let harness = Harness()
        
        for status in [400, 401, 403, 404, 503] {
            harness.stub.respond(path: Harness.logoutPath, status: status)
            #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .failed, "bare \(status) must stay unconfirmed")
        }
        
        harness.stub.respond(path: Harness.logoutPath, status: 403, body: Data(#"{"error_code":"bad_jwt"}"#.utf8))
        #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .failed)
        
        harness.stub.respond(path: Harness.logoutPath, status: 403, body: Data(#"{"error_code":"session_not_found"}"#.utf8))
        #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .alreadyInvalid)
        
        harness.stub.respond(path: Harness.logoutPath, error: URLError(.notConnectedToInternet))
        #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .failed)
    }
    
    // MARK: - Explicit sign-out
    
    @Test
    func explicitSignOutClearsLocalSessionAndRevokesOnlyThisSession() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        let session = harness.makeSession()
        let signedIn = harness.freshSession()
        await session.establish(from: signedIn)
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .revoked, localCleared: true))
        #expect(outcome.isFullyConfirmed)
        #expect(harness.persistence.load() == nil)
        #expect(await session.isAuthenticated == false)
        #expect(harness.stub.requests(path: Harness.logoutPath).count == 1)
        #expect(harness.stub.requests(path: Harness.logoutPath).first?.url?.query == "scope=local")
        #expect(harness.stub.requests(path: Harness.logoutPath).first?.value(forHTTPHeaderField: "Authorization") == "Bearer \(signedIn.accessToken)")
        #expect(harness.stub.requests(path: Harness.tokenPath).isEmpty)
    }
    
    @Test
    func offlineSignOutStillClearsLocalAndReportsUnconfirmed() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.logoutPath, error: URLError(.notConnectedToInternet))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .unconfirmed, localCleared: true))
        #expect(outcome.isFullyConfirmed == false)
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func signOutWithoutASessionSendsNothing() async {
        let harness = Harness()
        let session = harness.makeSession()
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome.serverRevocation == .noSession)
        #expect(harness.stub.allRequests.isEmpty)
    }
    
    @Test
    func expiredAccessTokenIsRefreshedBeforeRevocation() async throws {
        let harness = Harness()
        let rotated = harness.freshSession()
        try harness.stub.respond(path: Harness.tokenPath, status: 200, body: JSONEncoder().encode(rotated))
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome.serverRevocation == .revoked)
        #expect(harness.stub.requests(path: Harness.logoutPath).first?.value(forHTTPHeaderField: "Authorization") == "Bearer \(rotated.accessToken)")
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func provenDeadRefreshTokenDuringSignOutCountsAsAlreadyRevoked() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 400, body: Data(#"{"error_code":"refresh_token_not_found"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .alreadyInvalid, localCleared: true))
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
    }
    
    @Test
    func ambiguousRefreshRejectionDuringSignOutIsUnconfirmed() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 401)
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .unconfirmed, localCleared: true))
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
    }
    
    // MARK: - No resurrection
    
    @Test
    func refreshFinishingAfterSignOutCannotRestoreCredentials() async throws {
        let harness = Harness()
        try harness.stub.respond(path: Harness.tokenPath, status: 200, body: JSONEncoder().encode(harness.freshSession()), hold: true)
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        let refreshing = harness.makeSession()
        let signingOut = harness.makeSession()
        await refreshing.establish(from: harness.freshSession())
        
        let refresh = Task { try await refreshing.forceRefresh() }
        try await harness.stub.waitUntilRequested(path: Harness.tokenPath)
        _ = await signingOut.signOutCurrentSession()
        harness.stub.release()
        
        await #expect(throws: SupabaseAuthError.self) { try await refresh.value }
        #expect(harness.persistence.load() == nil)
        #expect(await refreshing.isAuthenticated == false)
    }
    
    @Test
    func staleRejectedRefreshDoesNotRemoveANewerSession() async throws {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 400, hold: true)
        let refreshing = harness.makeSession()
        let signingIn = harness.makeSession()
        await refreshing.establish(from: harness.freshSession(expiresIn: 0))
        
        let refresh = Task { try await refreshing.forceRefresh() }
        try await harness.stub.waitUntilRequested(path: Harness.tokenPath)
        let replacement = harness.freshSession()
        await signingIn.establish(from: replacement)
        harness.stub.release()
        
        await #expect(throws: SupabaseAuthError.self) { try await refresh.value }
        #expect(harness.persistence.load()?.supabaseToken == replacement.accessToken)
    }
    
    @Test
    func definitiveRefreshRejectionStillClearsLocallyWithoutContactingLogout() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 401)
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        await #expect(throws: SupabaseAuthError.self) { try await session.forceRefresh() }
        
        #expect(harness.persistence.load() == nil)
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
    }
    
    // MARK: - Intent
    
    @Test
    func onlyExplicitIntentRevokes() async {
        let signer = RecordingSigner()
        let handler = WitlyExplicitLogoutHandler(signer: signer)
        
        #expect(await handler.completeLogout(intent: .system) == nil)
        #expect(signer.callCount == 0)
        
        #expect(await handler.completeLogout(intent: .explicitCustomerRequest) != nil)
        #expect(signer.callCount == 1)
    }
    
    @Test
    func intentIsConsumedExactlyOnce() {
        var tracker = WitlyLogoutIntentTracker()
        #expect(tracker.consume() == .system)
        
        tracker.markExplicit()
        #expect(tracker.consume() == .explicitCustomerRequest)
        #expect(tracker.consume() == .system)
    }
}

// MARK: - Deleted account

struct WitlyDeletedAccountPresenceTests {
    private static let userPath = "/auth/v1/user"
    
    @Test
    func noSessionCountsAsGone() async {
        let harness = Harness()
        
        #expect(await harness.makeSession().accountPresence() == .gone)
        #expect(harness.stub.allRequests.isEmpty)
    }
    
    @Test
    func existingUserIsPresent() async {
        let harness = Harness()
        harness.stub.respond(path: Self.userPath, status: 200, body: Data(#"{"id":"user-1"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        #expect(await session.accountPresence() == .present)
        #expect(await session.isAuthenticated)
    }
    
    @Test
    func userNotFoundIsGoneAndClearsTheLocalSession() async {
        let harness = Harness()
        harness.stub.respond(path: Self.userPath, status: 403, body: Data(#"{"error_code":"user_not_found"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        #expect(await session.accountPresence() == .gone)
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func aRefreshRejectionThatRemovedTheSessionIsGone() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 400, body: Data(#"{"error_code":"refresh_token_not_found"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        #expect(await session.accountPresence() == .gone)
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func ambiguousAndTransientFailuresConcludeNothing() async {
        let harness = Harness()
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        for status in [401, 403, 404, 500, 503] {
            harness.stub.respond(path: Self.userPath, status: status)
            #expect(await session.accountPresence() == .unknown, "a bare \(status) must not sign anyone out")
        }
        
        harness.stub.respond(path: Self.userPath, status: 403, body: Data(#"{"error_code":"bad_jwt"}"#.utf8))
        #expect(await session.accountPresence() == .unknown)
        
        harness.stub.respond(path: Self.userPath, error: URLError(.notConnectedToInternet))
        #expect(await session.accountPresence() == .unknown)
        
        #expect(harness.persistence.load() != nil)
    }
}

@MainActor
struct WitlyDeletedAccountWatcherTests {
    private actor ScriptedChecker: WitlyAccountPresenceChecking {
        private var results: [WitlyAccountPresence]
        private(set) var checkCount = 0
        
        init(_ results: [WitlyAccountPresence]) {
            self.results = results
        }
        
        func accountPresence() async -> WitlyAccountPresence {
            checkCount += 1
            return results.isEmpty ? .present : results.removeFirst()
        }
    }
    
    private final class Counter {
        var value = 0
    }
    
    @Test
    func signsOutOnceWhenTheAccountIsGone() async throws {
        let checker = ScriptedChecker([.gone])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker, sleep: { _ in }, onAccountGone: { signOuts.value += 1 })
        
        watcher.homeserverBecameUnreachable()
        watcher.homeserverBecameUnreachable()
        try await waitUntil { signOuts.value > 0 }
        try await Task.sleep(for: .milliseconds(50))
        
        #expect(signOuts.value == 1)
        #expect(await checker.checkCount == 1)
    }
    
    @Test
    func keepsCheckingWhileTheAnswerIsUnclear() async throws {
        let checker = ScriptedChecker([.unknown, .present, .gone])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker, sleep: { _ in }, onAccountGone: { signOuts.value += 1 })
        
        watcher.homeserverBecameUnreachable()
        try await waitUntil { signOuts.value > 0 }
        
        #expect(await checker.checkCount == 3)
    }
    
    @Test
    func neverSignsOutWhileAccountIsPresent() async throws {
        let checker = ScriptedChecker([.present, .present])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker, sleep: { _ in }, onAccountGone: { signOuts.value += 1 })
        
        watcher.homeserverBecameUnreachable()
        try await waitUntil { await checker.checkCount >= 2 }
        watcher.homeserverRecovered()
        
        #expect(signOuts.value == 0)
    }
    
    @Test
    func recoveryStopsTheChecksBeforeTheyRun() async throws {
        let checker = ScriptedChecker([.gone])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker,
                                                 sleep: { _ in try await Task.sleep(for: .seconds(60)) },
                                                 onAccountGone: { signOuts.value += 1 })
        
        watcher.homeserverBecameUnreachable()
        watcher.homeserverRecovered()
        try await Task.sleep(for: .milliseconds(100))
        
        #expect(await checker.checkCount == 0)
        #expect(signOuts.value == 0)
    }
    
    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<300 {
            if await condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting")
    }
}

// MARK: - Helpers

private struct Harness {
    static let logoutPath = "/auth/v1/logout"
    static let tokenPath = "/auth/v1/token"
    
    let host = "supabase-\(UUID().uuidString.lowercased()).test"
    let persistence = InMemoryPersistence()
    let stub: StubTransport
    let service: SupabaseAuthService
    
    init() {
        stub = StubTransport(host: host)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        service = SupabaseAuthService(urlSession: URLSession(configuration: configuration),
                                      baseURL: "https://\(host)",
                                      apiKey: "synthetic-api-key")
    }
    
    /// Sessions made here share `persistence`, like several `WitlySession()` instances share the Keychain.
    func makeSession() -> WitlySession {
        WitlySession(authService: service, persistence: persistence)
    }
    
    func freshSession(expiresIn: Int = 3600) -> SupabaseSession {
        SupabaseSession(accessToken: "access-\(UUID().uuidString)",
                        refreshToken: "refresh-\(UUID().uuidString)",
                        expiresIn: expiresIn,
                        user: SupabaseUser(id: "user-\(UUID().uuidString)", email: nil, phone: nil))
    }
}

private final nonisolated class InMemoryPersistence: WitlySessionPersisting {
    let identifier = UUID().uuidString
    private let storage = OSAllocatedUnfairLock<WitlySessionData?>(initialState: nil)
    
    func load() -> WitlySessionData? {
        storage.withLock { $0 }
    }
    
    func save(_ data: WitlySessionData) throws {
        storage.withLock { $0 = data }
    }
    
    func remove() throws {
        storage.withLock { $0 = nil }
    }
}

private final nonisolated class RecordingSigner: WitlyCurrentSessionSigningOut {
    private let calls = OSAllocatedUnfairLock(initialState: 0)
    var callCount: Int {
        calls.withLock { $0 }
    }
    
    func signOutCurrentSession() async -> WitlySignOutOutcome {
        calls.withLock { $0 += 1 }
        return WitlySignOutOutcome(serverRevocation: .revoked, localCleared: true)
    }
}

/// Per-test view onto the shared `StubURLProtocol`, keyed by a unique host so tests never interfere.
private nonisolated struct StubTransport {
    let host: String
    
    var allRequests: [URLRequest] {
        StubURLProtocol.state.withLock { $0.requests[host] ?? [] }
    }
    
    func respond(path: String, status: Int, body: Data = Data("{}".utf8), hold: Bool = false) {
        StubURLProtocol.state.withLock {
            $0.routes["\(host)\(path)"] = .init(status: status, body: body, error: nil, hold: hold)
            $0.released[host] = false
        }
    }
    
    func respond(path: String, error: URLError) {
        StubURLProtocol.state.withLock {
            $0.routes["\(host)\(path)"] = .init(status: 0, body: Data(), error: error.code.rawValue, hold: false)
        }
    }
    
    func requests(path: String) -> [URLRequest] {
        allRequests.filter { $0.url?.path == path }
    }
    
    func release() {
        StubURLProtocol.state.withLock { $0.released[host] = true }
    }
    
    func waitUntilRequested(path: String) async throws {
        for _ in 0..<500 {
            if !requests(path: path).isEmpty {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw URLError(.timedOut)
    }
}

private final nonisolated class StubURLProtocol: URLProtocol {
    struct Route {
        var status: Int
        var body: Data
        var error: Int?
        var hold: Bool
    }
    
    struct State {
        var routes: [String: Route] = [:]
        var requests: [String: [URLRequest]] = [:]
        var released: [String: Bool] = [:]
    }
    
    static let state = OSAllocatedUnfairLock(initialState: State())
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let request = request
        let host = request.url?.host ?? ""
        let key = host + (request.url?.path ?? "")
        let route = Self.state.withLock { state -> Route? in
            state.requests[host, default: []].append(request)
            return state.routes[key]
        }
        
        // Held responses simulate a slow in-flight request; this thread is owned by the stub.
        while let route, route.hold, Self.state.withLock({ $0.released[host] != true }) {
            Thread.sleep(forTimeInterval: 0.005)
        }
        
        guard let route else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if let error = route.error {
            client?.urlProtocol(self, didFailWithError: URLError(URLError.Code(rawValue: error)))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: route.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: route.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
