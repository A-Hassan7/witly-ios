//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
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
    private let keychain = KeychainControllerMock()
    private var flow: WitlyOnboardingFlowCoordinator?
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: defaultsName))
        unfinishedSetup = WitlyUnfinishedSetup(defaults: defaults)
        SetupURLProtocol.isSignedOut.withLock { $0 = false }
        SetupURLProtocol.isSilent.withLock { $0 = false }
        SetupURLProtocol.isAGChatAway.withLock { $0 = false }
        SetupURLProtocol.connectedApp.withLock { $0 = "whatsapp" }
        SetupURLProtocol.appQuestions.withLock { $0 = [] }
        SetupURLProtocol.earlyStarts.withLock { $0 = 0 }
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
    
    // MARK: - The last question
    
    @Test("While AGChat doesn't say whether an app is connected, the page stays, and then the chats come")
    func noAnswerAboutTheApps() async throws {
        let steps = Steps(keychain: keychain)
        try await startUntilTheLastQuestion(steps: steps)
        
        #expect(stack?.stackCoordinators.last is WitlyOnboardingAccountSetupCoordinator, "Nobody is asked to connect an app again")
        #expect(await flow?.isServerAnswering() == false, "The homeserver answers, but the set-up waits for AGChat")
        SetupURLProtocol.isAGChatAway.withLock { $0 = false }
        
        try await wait { steps.signedIn == ["@a:example.com"] }
        #expect(stack?.stackCoordinators.last is WitlyOnboardingAccountSetupCoordinator)
    }
    
    @Test("One question is enough to know whether any app is connected", arguments: ["whatsapp", "instagram", nil])
    func oneQuestionAboutTheApps(connectedApp: String?) async throws {
        SetupURLProtocol.connectedApp.withLock { $0 = connectedApp }
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        try await start(steps: steps)
        try await wait { !steps.restoring.isEmpty }
        // It doesn't wait for the session.
        try await wait { SetupURLProtocol.appQuestions.withLock { $0 } == ["/bridges"] }
        steps.finishRestoring()
        
        if connectedApp == nil {
            try await wait { stack?.stackCoordinators.last is WitlyOnboardingConnectCoordinator }
            #expect(steps.signedIn.isEmpty)
            try await wait { SetupURLProtocol.earlyStarts.withLock { $0 } == 1 }
        } else {
            try await wait { steps.signedIn == ["@a:example.com"] }
            #expect(SetupURLProtocol.earlyStarts.withLock { $0 } == 0, "Nobody chooses an app")
        }
        #expect(SetupURLProtocol.appQuestions.withLock { $0 } == ["/bridges"])
    }
    
    @Test("An early answer that is too old is asked for again")
    func oldAnswerAboutTheApps() async throws {
        SetupURLProtocol.connectedApp.withLock { $0 = nil }
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        try await start(steps: steps, appsAnswerLifetime: .zero)
        try await wait { SetupURLProtocol.appQuestions.withLock { $0.count } == 1 }
        try await wait { !steps.restoring.isEmpty }
        // Meanwhile another phone connects one.
        SetupURLProtocol.connectedApp.withLock { $0 = "instagram" }
        steps.finishRestoring()
        
        try await wait { steps.signedIn == ["@a:example.com"] }
        #expect(SetupURLProtocol.appQuestions.withLock { $0.count } == 2)
    }
    
    @Test("After Back during the last question no other page comes")
    func backDuringTheLastQuestion() async throws {
        let steps = Steps(keychain: keychain)
        try await startUntilTheLastQuestion(steps: steps)
        
        stack?.pop()
        flow?.presentAuth(intent: .signIn)
        SetupURLProtocol.isAGChatAway.withLock { $0 = false }
        
        // It asks every three seconds.
        try await Task.sleep(for: .seconds(4))
        #expect(stack?.stackCoordinators.last is WitlyOnboardingAuthCoordinator)
        #expect(stack?.stackCoordinators.count == 1)
        #expect(steps.signedIn.isEmpty)
        #expect(steps.saved.isEmpty)
    }
    
    // MARK: - Recovery
    
    @Test("A backup that comes after the limit gets its code behind Connect your first app")
    func recoveryGoesOnBehindConnect() async throws {
        let steps = Steps(keychain: keychain)
        let recovery = Recovery()
        try await startUntilConnect(steps: steps, recovery: recovery)
        #expect(!recovery.isDone, "Nobody waited for it")
        
        recovery.hasBackup = true
        try await wait { recovery.isDone }
        #expect(stack?.stackCoordinators.last is WitlyOnboardingConnectCoordinator)
        #expect(steps.signedIn.isEmpty)
        #expect(recovery.tries == 1)
    }
    
    @Test("An app that is tapped before the code is saved gets its sign-in only after that", arguments: [WitlyConnectPlatform.whatsapp, .instagram])
    func appWaitsForRecovery(platform: WitlyConnectPlatform) async throws {
        let steps = Steps(keychain: keychain)
        let recovery = Recovery()
        try await startUntilConnect(steps: steps, recovery: recovery)
        let choice = try #require(stack?.stackCoordinators.last as? WitlyOnboardingConnectCoordinator)
        choice.context.send(viewAction: .choose(platform))
        let app = try #require(stack?.stackCoordinators.last as? WitlyOnboardingConnectCoordinator)
        #expect(app !== choice)
        
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.context.viewState.phase == .preparing)
        #expect(app.context.viewState.errorMessage == nil)
        
        recovery.hasBackup = true
        try await wait { app.context.viewState.phase == (platform == .whatsapp ? .ready : .instagramLogin) }
        #expect(recovery.isDone)
        #expect(recovery.tries == 1)
    }
    
    @Test("Skipping is no way around it: Connected apps waits for the code too, but goes on after the limit", arguments: [true, false])
    func connectedAppsWaitForRecovery(isCodePossible: Bool) async throws {
        let steps = Steps(keychain: keychain)
        let recovery = Recovery()
        try await startUntilConnect(steps: steps, recovery: recovery)
        let choice = try #require(stack?.stackCoordinators.last as? WitlyOnboardingConnectCoordinator)
        choice.context.send(viewAction: .skip)
        try await wait { steps.signedIn == ["@a:example.com"] }
        let userSession = try #require(steps.userSession)
        let setup = try #require(WitlyRecoverySetup.forChats(of: userSession))
        
        let appsStack = NavigationStackCoordinator()
        let limit = Duration.seconds(isCodePossible ? 30 : 1)
        let apps = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: appsStack, witlySession: WitlySession(), matrixDeviceID: nil,
                                                 appsWithChats: Just([]).eraseToAnyPublisher(), diagnostics: .live(dsn: nil),
                                                 waitForRecovery: WitlyRecoverySetup.waitInConnectedApps(of: userSession, within: limit)) { }
        apps.start(opening: .reconnect(.whatsapp))
        let app = try #require(appsStack.stackCoordinators.last as? WitlyOnboardingConnectCoordinator)
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.context.viewState.phase == .preparing)
        
        recovery.hasBackup = isCodePossible
        try await wait { app.context.viewState.phase == .ready }
        #expect(recovery.isDone == isCodePossible)
        #expect(app.context.viewState.errorMessage == nil)
        #expect(recovery.tries == 1)
        recovery.hasBackup = true
        withExtendedLifetime(setup) { }
    }
    
    @Test("The chats go on with the same try")
    func chatsTakeRecoveryOver() async throws {
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        let recovery = Recovery()
        try await start(steps: steps, recovery: recovery)
        try await wait { !steps.restoring.isEmpty }
        steps.finishRestoring()
        try await wait { steps.signedIn == ["@a:example.com"] && recovery.tries == 1 }
        
        let setup = try #require(steps.userSession.flatMap { WitlyRecoverySetup.forChats(of: $0) })
        #expect(setup.isRunning)
        recovery.hasBackup = true
        try await wait { recovery.isDone }
        #expect(recovery.tries == 1)
    }
    
    @Test("Leaving the account ends it, and the next set-up waits for what had begun")
    func leavingEndsRecovery() async throws {
        let steps = Steps(keychain: keychain)
        let recovery = Recovery()
        try await startUntilConnect(steps: steps, recovery: recovery)
        
        flow?.handleAuthenticated()
        try await Task.sleep(for: .milliseconds(200))
        #expect(steps.restoring.count == 1)
        
        recovery.hasBackup = true
        try await wait { steps.restoring.count == 2 }
        #expect(!recovery.isDone)
        #expect(recovery.tries == 1)
        
        steps.finishRestoring()
        try await wait { recovery.isDone }
        #expect(recovery.tries == 2)
    }
    
    // MARK: - Leaving it
    
    @Test("After Back the set-up ends, and what somebody does then stays")
    func backDuringSetup() async throws {
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        try await start(steps: steps)
        try await wait { steps.restoring == ["@a:example.com"] }
        
        stack?.pop()
        #expect(unfinishedSetup.userID == nil)
        #expect(unfinishedSetup.leftMatrixUserID == "@a:example.com", "For when the app is closed before the sign-in is gone")
        flow?.presentAuth(intent: .signIn)
        // The restore can't be broken off, so it still saves the sign-in.
        steps.finishRestoring()
        
        try await wait { steps.saved.isEmpty && keychain.removeRestorationTokenForUsernameCallsCount == 1 }
        try await Task.sleep(for: .milliseconds(300))
        #expect(stack?.stackCoordinators.last is WitlyOnboardingAuthCoordinator)
        #expect(stack?.stackCoordinators.count == 1)
        #expect(steps.readinessChecks == 0, "It doesn't start to sync")
        #expect(unfinishedSetup.leftMatrixUserID == nil)
    }
    
    @Test("Signing in to the same account after Back isn't undone by the next start of the app")
    func sameAccountAfterBack() async throws {
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        try await start(steps: steps)
        try await wait { steps.restoring.count == 1 }
        stack?.pop()
        flow?.handleAuthenticated()
        steps.finishRestoring()
        try await wait { steps.restoring == ["@a:example.com", "@a:example.com"] }
        steps.finishRestoring()
        try await wait { !steps.signedIn.isEmpty }
        
        unfinishedSetup.removeLeftSignIn(from: keychain)
        
        #expect(steps.saved == ["@a:example.com"])
    }
    
    @Test("A new sign-in of the same account forgets an older mark before it is saved, one of another account doesn't",
          arguments: [("@a:example.com", nil), ("@b:example.com", "@b:example.com")] as [(String, String?)])
    func olderMark(userID: String, left: String?) async throws {
        unfinishedSetup.leave(matrixUserID: userID)
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        try await start(steps: steps)
        
        try await wait { steps.restoring == ["@a:example.com"] }
        #expect(steps.saved.isEmpty)
        #expect(unfinishedSetup.leftMatrixUserID == left)
        steps.finishRestoring()
        try await wait { !steps.signedIn.isEmpty }
        
        unfinishedSetup.removeLeftSignIn(from: keychain)
        #expect(steps.saved == ["@a:example.com"])
    }
    
    @Test("Signing in to another account after Back leaves only that one on the phone")
    func anotherAccountAfterBack() async throws {
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        let steps = Steps(keychain: keychain)
        try await start(steps: steps)
        try await wait { steps.restoring == ["@a:example.com"] }
        stack?.pop()
        
        steps.userID = "@b:example.com"
        flow?.handleAuthenticated()
        try await wait { stack?.stackCoordinators.last is WitlyOnboardingAccountSetupCoordinator }
        #expect(steps.restoring == ["@a:example.com"], "The first one has to be gone before")
        steps.finishRestoring()
        
        try await wait { steps.restoring == ["@a:example.com", "@b:example.com"] }
        #expect(steps.saved.isEmpty)
        steps.finishRestoring()
        try await wait { !steps.signedIn.isEmpty }
        #expect(steps.signedIn == ["@b:example.com"])
        
        // The chats take the place of the page, which isn't Back.
        navigationRootCoordinator.setRootCoordinator(nil)
        try await Task.sleep(for: .milliseconds(300))
        #expect(steps.saved == ["@b:example.com"])
    }
    
    @Test("The page shows as soon as somebody has signed in, also if nothing answers")
    func signedInWithoutAnAnswer() async throws {
        SetupURLProtocol.isSilent.withLock { $0 = true }
        try await start()
        #expect(stack?.stackCoordinators.isEmpty == true)
        
        flow?.handleAuthenticated()
        
        try await wait { stack?.stackCoordinators.last is WitlyOnboardingAccountSetupCoordinator }
        #expect(unfinishedSetup.userID == WitlyMadeUp.account.userId)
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
    
    /// A set-up whose restore waits until the test lets it go on, and saves the sign-in as the real one does.
    private final class Steps: WitlyOnboardingFlowCoordinatorDelegate {
        var userID = "@a:example.com"
        private(set) var restoring: [String] = []
        private(set) var saved: Set<String> = []
        private(set) var readinessChecks = 0
        private(set) var signedIn: [String] = []
        private(set) var userSession: UserSessionProtocol?
        private var continuation: CheckedContinuation<Void, Never>?
        
        init(keychain: KeychainControllerMock) {
            keychain.removeRestorationTokenForUsernameClosure = { [weak self] userID in
                self?.saved.remove(userID)
            }
        }
        
        func witlyOnboardingFlowCoordinator(didLoginWithSession userSession: UserSessionProtocol) {
            signedIn.append(userSession.clientProxy.userID)
            self.userSession = userSession
        }
        
        func witlyOnboardingFlowCoordinatorWillLogOut() { }
        
        func finishRestoring() {
            continuation.take()?.resume()
        }
        
        var setupSteps: WitlyOnboardingSetupSteps {
            .init(provision: { [self] in
                .init(userID: userID, accessToken: "example", homeserverURL: "https://hs.example.com", deviceID: "EXAMPLE", isFirstInstall: false)
            }, restore: { [self] credentials in
                restoring.append(credentials.userID)
                await withCheckedContinuation { continuation = $0 }
                saved.insert(credentials.userID)
                return .success(UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: credentials.userID)))))
            }, readiness: { [self] _ in
                readinessChecks += 1
                return .success(())
            }, prepareApp: { })
        }
    }
    
    /// A recovery set-up on a confirmed device that waits for its message backup.
    @MainActor
    private final class Recovery {
        var hasBackup = false
        private(set) var tries = 0
        private(set) var isDone = false
        
        func makeSetup() -> WitlyRecoverySetup {
            let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: .disabled))
            return WitlyRecoverySetup(isUnfinished: { [self] in !isDone }, attempt: { [self] in
                tries += 1
                while !hasBackup {
                    // The SDK's wait goes on too if whoever waits is cancelled.
                    await Task { try? await Task.sleep(for: .milliseconds(10)) }.value
                }
                guard !Task.isCancelled else { return false }
                isDone = true
                return true
            }, securityState: security.asCurrentValuePublisher(),
            reachability: CurrentValueSubject<HomeserverReachability, Never>(.reachable).asCurrentValuePublisher(),
            notificationCenter: NotificationCenter())
        }
    }
    
    private func startUntilConnect(steps: Steps, recovery: Recovery) async throws {
        SetupURLProtocol.connectedApp.withLock { $0 = nil }
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        try await start(steps: steps, recovery: recovery)
        try await wait { !steps.restoring.isEmpty }
        steps.finishRestoring()
        try await wait { stack?.stackCoordinators.last is WitlyOnboardingConnectCoordinator && recovery.tries == 1 }
    }
    
    private func start(steps: Steps? = nil, recovery: Recovery? = nil, appsAnswerLifetime: Duration = .seconds(30)) async throws {
        let userSessionManager = UserSessionManagerMock(.init())
        userSessionManager.clientSessionDelegate = keychain
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SetupURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(urlSession: urlSession), persistence: persistence)
        let flow = WitlyOnboardingFlowCoordinator(parameters: .init(navigationRootCoordinator: navigationRootCoordinator,
                                                                    presentationAnchor: UIWindow(),
                                                                    userSessionManager: userSessionManager,
                                                                    appSettings: .volatile(),
                                                                    appHooks: AppHooks(),
                                                                    userIndicatorController: UserIndicatorControllerMock(),
                                                                    witlySession: session,
                                                                    urlSession: urlSession,
                                                                    unfinishedSetup: unfinishedSetup,
                                                                    appsAnswerLifetime: appsAnswerLifetime,
                                                                    makeRecoverySetup: { _ in recovery?.makeSetup() },
                                                                    setupSteps: steps?.setupSteps))
        flow.delegate = steps
        self.flow = flow
        flow.start(animated: false)
        try await wait { stack != nil }
    }
    
    /// Everything is ready, but AGChat is away.
    private func startUntilTheLastQuestion(steps: Steps) async throws {
        SetupURLProtocol.isAGChatAway.withLock { $0 = true }
        unfinishedSetup.begin(userID: WitlyMadeUp.account.userId)
        try await start(steps: steps)
        try await wait { !steps.restoring.isEmpty }
        steps.finishRestoring()
        try await wait { steps.readinessChecks == 1 }
        try await Task.sleep(for: .milliseconds(300))
    }
    
    private func wait(until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition())
    }
}

/// A homeserver that is never ready, so that the set-up stays where it is. WhatsApp is connected unless a test says otherwise.
private final nonisolated class SetupURLProtocol: URLProtocol {
    static let isSignedOut = OSAllocatedUnfairLock(initialState: false)
    static let isSilent = OSAllocatedUnfairLock(initialState: false)
    static let isAGChatAway = OSAllocatedUnfairLock(initialState: false)
    static let connectedApp = OSAllocatedUnfairLock<String?>(initialState: "whatsapp")
    /// The paths that were asked for about the apps.
    static let appQuestions = OSAllocatedUnfairLock<[String]>(initialState: [])
    /// How often the app said that the user is choosing an app.
    static let earlyStarts = OSAllocatedUnfairLock(initialState: 0)
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, !Self.isSilent.withLock({ $0 }) else { return }
        let isSignedOut = Self.isSignedOut.withLock { $0 }
        let isRefresh = url.path().hasPrefix("/auth/v1/token")
        let isAway = Self.isAGChatAway.withLock { $0 } && url.host() == URL(string: WitlyConfig.apiBase)?.host()
        let status = isAway ? 503 : isSignedOut ? (isRefresh ? 400 : 401) : 200
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let isAboutApps = url.path().hasPrefix("/bridges")
        if request.httpMethod == "POST", url.path() == "/bridges/prepare" {
            Self.earlyStarts.withLock { $0 += 1 }
        } else if isAboutApps {
            Self.appQuestions.withLock { $0.append(url.path()) }
        }
        let connectedApp = Self.connectedApp.withLock { $0 }
        let answer = if isAboutApps {
            "[" + ["whatsapp", "instagram"].map {
                #"{"bridge_id": "example", "service": "\#($0)", "deploy_status": "READY", "registration_status": "REGISTERED", "login_status": "\#($0 == connectedApp ? "CONNECTED" : "LOGGED_OUT")", "remote_state": "NOT_PROVISIONED"}"#
            }.joined(separator: ", ") + "]"
        } else {
            #"{"homeserver_id": "example", "status": "PROVISIONING", "doublepuppet_registered": false}"#
        }
        client?.urlProtocol(self, didLoad: Data(answer.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
