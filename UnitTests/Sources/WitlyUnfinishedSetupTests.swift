//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import SwiftUI
import Testing

/// Opening the app again after it was closed while Witly was being set up.
@Suite(.serialized)
final class WitlyUnfinishedSetupTests {
    private let defaultsName = "tests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let unfinishedSetup: WitlyUnfinishedSetup
    private let persistence = WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account)
    private let navigationRootCoordinator = NavigationRootCoordinator()
    private var flow: WitlyOnboardingFlowCoordinator?
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: defaultsName))
        unfinishedSetup = WitlyUnfinishedSetup(defaults: defaults)
        SetupURLProtocol.isSignedOut.withLock { $0 = false }
    }
    
    isolated deinit {
        defaults.removePersistentDomain(forName: defaultsName)
    }
    
    @Test("A set-up that the app was closed in goes on by itself")
    func closedDuringSetup() async throws {
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        try await start()
        
        #expect(stack?.rootCoordinator is WitlyOnboardingIntroCoordinator, "Back leads to the start page")
        #expect(stack?.stackCoordinators.last is WitlyOnboardingAccountSetupCoordinator)
        #expect(unfinishedSetup.userID != nil, "It may be closed again")
    }
    
    /// A log-out by the system can leave the sign-in behind.
    @Test("A saved sign-in alone shows the start page")
    func noSetupBegun() async throws {
        try await start()
        
        #expect(stack?.rootCoordinator is WitlyOnboardingIntroCoordinator)
        #expect(stack?.stackCoordinators.isEmpty == true)
    }
    
    @Test("A set-up of another account, or one without a sign-in, shows the start page", arguments: [true, false])
    func setupOfAnotherAccount(isSignedIn: Bool) async throws {
        unfinishedSetup.begin(userID: isSignedIn ? "another" : WitlyMadeUp.account.userId)
        if !isSignedIn {
            persistence.remove()
        }
        try await start()
        
        #expect(stack?.stackCoordinators.isEmpty == true)
    }
    
    @Test("If the server has ended the sign-in, the set-up leads back to the start page")
    func signInIsGone() async throws {
        SetupURLProtocol.isSignedOut.withLock { $0 = true }
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        try await start()
        
        try await wait { stack?.stackCoordinators.isEmpty == true }
        #expect(persistence.load() == nil)
        #expect(unfinishedSetup.userID == nil)
    }
    
    @Test("Once the chats are there, the set-up counts as finished")
    func sessionStarted() {
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let witly = WitlyRootFlow(signOut: WitlySignOut(), unfinishedSetup: unfinishedSetup)
        #expect(unfinishedSetup.userID != nil)
        
        witly.sessionStarted(UserSessionMock(.init(clientProxy: ClientProxyMock(.init()))), appLockService: AppLockServiceMock.mock())
        
        #expect(unfinishedSetup.userID == nil)
    }
    
    // MARK: - Helpers
    
    private var stack: NavigationStackCoordinator? {
        navigationRootCoordinator.rootCoordinator as? NavigationStackCoordinator
    }
    
    private func start() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SetupURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(urlSession: urlSession), persistence: persistence)
        let flow = WitlyOnboardingFlowCoordinator(parameters: .init(navigationRootCoordinator: navigationRootCoordinator,
                                                                    presentationAnchor: UIWindow(),
                                                                    userSessionManager: UserSessionManagerMock(),
                                                                    appSettings: .volatile(),
                                                                    appHooks: AppHooks(),
                                                                    userIndicatorController: UserIndicatorControllerMock(),
                                                                    witlySession: session,
                                                                    urlSession: urlSession,
                                                                    unfinishedSetup: unfinishedSetup))
        self.flow = flow
        flow.start(animated: false)
        try await wait { stack != nil }
    }
    
    private func wait(until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition())
    }
}

/// A homeserver that is never ready, so that the set-up stays where it is.
private final nonisolated class SetupURLProtocol: URLProtocol {
    static let isSignedOut = OSAllocatedUnfairLock(initialState: false)
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let isSignedOut = Self.isSignedOut.withLock { $0 }
        let isRefresh = url.path().hasPrefix("/auth/v1/token")
        let status = isSignedOut ? (isRefresh ? 400 : 401) : 200
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"homeserver_id": "example", "status": "PROVISIONING", "doublepuppet_registered": false}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
