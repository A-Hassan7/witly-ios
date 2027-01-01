//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import Testing
import UIKit

/// The page "Setting up". No test waits for its two minutes, and nothing asks a server.
struct WitlyAccountSetupTests {
    private let server = FakeServer()
    private let clock = FakeClock()
    
    @Test("After two minutes the page says that it takes longer, and goes on working")
    func longWait() async throws {
        let viewModel = makeViewModel()
        let context = viewModel.context
        #expect(context.viewState.phase == .working)
        
        let deferred = deferFulfillment(context.observe(\.viewState.phase)) { $0 == .takingLong }
        clock.isOver = true
        try await deferred.fulfill()
        #expect(clock.asked == [.seconds(120)])
        
        let finished = deferFulfillment(viewModel.actionsPublisher) { $0 == .finished }
        server.answer = .success(())
        try await finished.fulfill()
    }
    
    @Test("If the server answers and an attempt fails, the page for that shows", arguments: [
        (Failure.server, WitlySetupFailure.other), (.noAnswer, .other), (.otherRefusal, .other), (.accountDeletion, .accountDeletion),
        (.accountDeletionInWords, .accountDeletion)
    ])
    private func failure(_ failure: Failure, expected: WitlySetupFailure) async throws {
        let viewModel = makeViewModel()
        #expect(viewModel.context.viewState.phase == .working)
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.phase)) { $0.isFailed }
        server.answer = .failure(failure.error)
        try await deferred.fulfill()
        #expect(viewModel.context.viewState.phase == .failed(expected))
        
        // The two minutes don't count on this page.
        clock.isOver = true
        let unchanged = deferFailure(viewModel.context.observe(\.viewState.phase), timeout: .milliseconds(200)) { $0 == .takingLong }
        try await unchanged.fulfill()
    }
    
    @Test("Without an answer of the server nothing has failed: the setup is paused, and its next attempt starts with the first answer", arguments: [
        (Failure.noInternet, true), (.noInternet, false), (.noAnswer, false), (.server, false)
    ])
    private func failureWithoutAnAnswer(_ failure: Failure, isAnswering: Bool) async throws {
        let connection = FakeConnection()
        let gate = makeGate(isAnswering: isAnswering) // The next attempt by itself is an hour away.
        let viewModel = makeViewModel(gate: gate, connection: connection.watched)
        
        server.answer = .failure(failure.error)
        try await wait { viewModel.context.viewState.phase == .paused(isTakingLong: false) }
        #expect(gate.failurePublisher.value == nil)
        #expect(server.attempts == 1)
        
        connection.isThere = true
        try await wait { server.attempts == 2 }
        #expect(viewModel.context.viewState.phase == .working)
    }
    
    @Test("The two minutes count on while the setup is paused")
    func longPause() async throws {
        let connection = FakeConnection()
        let viewModel = makeViewModel(gate: makeGate(), connection: connection.watched)
        try await wait { viewModel.context.viewState.phase == .paused(isTakingLong: false) }
        
        clock.isOver = true
        try await wait { viewModel.context.viewState.phase == .paused(isTakingLong: true) }
        
        connection.isThere = true
        try await wait { viewModel.context.viewState.phase == .takingLong }
        #expect(clock.asked == [.seconds(120)], "They don't begin anew")
        
        let finished = deferFulfillment(viewModel.actionsPublisher) { $0 == .finished }
        server.answer = .success(())
        try await finished.fulfill()
    }
    
    @Test("If the server stops answering after a failure the setup is paused, but an account that is being deleted stays so", arguments: [
        (Failure.server, WitlyAccountSetupPhase.paused(isTakingLong: false)), (.accountDeletion, .failed(.accountDeletion))
    ])
    private func pauseAfterFailure(_ failure: Failure, expected: WitlyAccountSetupPhase) async throws {
        let connection = FakeConnection()
        connection.isThere = true
        let watched = connection.watched
        let viewModel = makeViewModel(gate: makeGate(), connection: watched)
        server.answer = .failure(failure.error)
        try await wait { viewModel.context.viewState.phase.isFailed }
        
        connection.isThere = false
        try await wait { watched.isPaused }
        #expect(viewModel.context.viewState.phase == expected)
    }
    
    @Test("Nobody asks the server again for an account that is being deleted, so its page stays")
    func accountDeletion() async {
        let gate = makeGate(retryInterval: .milliseconds(1))
        gate.start()
        server.answer = .failure(Failure.accountDeletion.error)
        
        await #expect(throws: AGChatAPIError.self) { _ = try await gate.readySession() }
        
        #expect(gate.failurePublisher.value == .accountDeletion)
        #expect(server.attempts == 1)
    }
    
    @Test("Only a device that this phone never had counts as new")
    func newDevice() {
        let store = WitlyCryptoIdentityStore(keychainService: "tests.\(UUID().uuidString)")
        #expect(store.isNew(deviceID: "DEVICE"))
        
        store.save(.init(sessionDirectories: .init(), passphrase: Data()), deviceID: "DEVICE")
        defer { store.remove(deviceID: "DEVICE") }
        #expect(!store.isNew(deviceID: "DEVICE"))
    }
    
    @Test("A failure from before the page opened shows at once")
    func earlierFailure() async throws {
        let gate = makeGate()
        gate.start()
        server.answer = .failure(Failure.server.error)
        try await wait { gate.failurePublisher.value != nil }
        
        #expect(makeViewModel(gate: gate).context.viewState.phase == .failed(.other))
    }
    
    @Test("Try again starts at once and has two new minutes")
    func tryAgain() async throws {
        let viewModel = makeViewModel() // The next attempt by itself is an hour away.
        let failed = deferFulfillment(viewModel.context.observe(\.viewState.phase)) { $0.isFailed }
        server.answer = .failure(Failure.server.error)
        try await failed.fulfill()
        #expect(server.attempts == 1)
        
        viewModel.context.send(viewAction: .tryAgain)
        #expect(viewModel.context.viewState.phase == .working)
        try await wait { server.attempts == 2 && clock.asked.count == 2 }
        
        let finished = deferFulfillment(viewModel.actionsPublisher) { $0 == .finished }
        server.answer = .success(())
        try await finished.fulfill()
    }
    
    @Test("The failed page goes on by itself once the setup works")
    func finishAfterFailure() async throws {
        let viewModel = makeViewModel(gate: makeGate(retryInterval: .milliseconds(1)))
        let failed = deferFulfillment(viewModel.context.observe(\.viewState.phase)) { $0.isFailed }
        server.answer = .failure(Failure.server.error)
        try await failed.fulfill()
        
        let finished = deferFulfillment(viewModel.actionsPublisher) { $0 == .finished }
        server.answer = .success(())
        try await finished.fulfill()
    }
    
    @Test("A server that is still at it hasn't failed")
    func slowServer() async throws {
        let gate = makeGate()
        gate.start()
        server.answer = .failure(WitlyProvisioningError.timedOut)
        try await wait { server.attempts == 2 }
        #expect(gate.failurePublisher.value == nil)
        
        server.answer = .success(())
        _ = try await gate.readySession()
        #expect(gate.failurePublisher.value == nil)
    }
    
    @Test("One or two lost checks in a row are no failure, three are", arguments: [(2, true), (3, false)])
    func lostChecks(count: Int, isReady: Bool) async throws {
        let checks = OSAllocatedUnfairLock(initialState: 0)
        let provisioning = WitlyProvisioning(start: { .make(.provisioning) }, check: {
            let check = checks.withLock {
                $0 += 1
                return $0
            }
            guard check > count else { throw URLError(.networkConnectionLost) }
            return .make(.ready)
        }, pollInterval: .milliseconds(1))
        
        if isReady {
            try await provisioning.waitForHomeserverReady()
        } else {
            await #expect(throws: URLError.self) { try await provisioning.waitForHomeserverReady() }
        }
        #expect(checks.withLock { $0 } == 3)
    }
    
    @Test("A homeserver that is ready at once isn't asked about again")
    func readyAtOnce() async throws {
        let pauses = OSAllocatedUnfairLock<[Duration]>(initialState: [])
        let provisioning = WitlyProvisioning(start: { .make(.ready) }, check: {
            Issue.record("The first answer was enough")
            return .make(.ready)
        }, sleep: { pause in pauses.withLock { $0.append(pause) } })
        
        try await provisioning.waitForHomeserverReady()
        
        #expect(pauses.withLock { $0 }.isEmpty)
    }
    
    @Test("After a lost check the next one comes after three seconds, also at the beginning")
    func pausesAfterLostChecks() async {
        let pauses = OSAllocatedUnfairLock<[Duration]>(initialState: [])
        let provisioning = WitlyProvisioning(start: { .make(.provisioning) }, check: { throw URLError(.networkConnectionLost) },
                                             sleep: { pause in pauses.withLock { $0.append(pause) } })
        
        await #expect(throws: URLError.self) { try await provisioning.waitForHomeserverReady() }
        
        #expect(pauses.withLock { $0 } == [.milliseconds(500), .seconds(3), .seconds(3)])
    }
    
    @Test("The server is asked soon at first and then every three seconds, for three minutes")
    func pausesBetweenChecks() async {
        let pauses = OSAllocatedUnfairLock<[Duration]>(initialState: [])
        let provisioning = WitlyProvisioning(start: { .make(.provisioning) }, check: { .make(.provisioning) },
                                             sleep: { pause in pauses.withLock { $0.append(pause) } })
        
        await #expect(throws: WitlyProvisioningError.timedOut) { try await provisioning.waitForHomeserverReady() }
        
        let waited = pauses.withLock { $0 }
        #expect(waited.prefix(6) == [.milliseconds(500), .seconds(1), .seconds(1), .seconds(2), .seconds(3), .seconds(3)])
        #expect(waited.count == 63, "Three requests more than with three seconds from the start")
        #expect(waited.reduce(.zero, +) == .milliseconds(181_500))
    }
    
    // MARK: - Helpers
    
    private func makeViewModel() -> WitlyOnboardingAccountSetupViewModel {
        makeViewModel(gate: makeGate())
    }
    
    private func makeViewModel(gate: WitlyOnboardingSessionGate,
                               connection: WitlySetupConnection = .init { true }) -> WitlyOnboardingAccountSetupViewModel {
        WitlyOnboardingAccountSetupViewModel(sessionGate: gate, connection: connection) { [clock] in try await clock.sleep($0) }
    }
    
    private func makeGate(retryInterval: Duration = .seconds(3600), isAnswering: Bool = true) -> WitlyOnboardingSessionGate {
        let session = UserSessionMock(.init())
        let isServerAnswering = { isAnswering }
        return WitlyOnboardingSessionGate(provision: { [server] in try await server.provision() },
                                          preparer: .init(restore: { _ in .success(session) }, readiness: { _ in .success(()) }),
                                          retryInterval: retryInterval, isServerAnswering: isServerAnswering)
    }
}

/// "Log out" on that page, in the whole flow.
final class WitlyAccountSetupLogOutTests {
    private static let userID = "@user:hs.example"
    
    private let server = FakeServer()
    private let navigationRootCoordinator = NavigationRootCoordinator()
    private let userSessionManager = UserSessionManagerMock(.init())
    private let keychain = KeychainControllerMock()
    private let persistence = FakePersistence()
    private let delegate = FakeDelegate()
    private let indicators = UserIndicatorControllerMock()
    private let defaultsName = "tests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let unfinishedSetup: WitlyUnfinishedSetup
    private let flow: WitlyOnboardingFlowCoordinator
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: defaultsName))
        unfinishedSetup = WitlyUnfinishedSetup(defaults: defaults)
        userSessionManager.clientSessionDelegate = keychain
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoAppsURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: .init(urlSession: urlSession, baseURL: "https://setup.example", apiKey: "key"), persistence: persistence)
        flow = WitlyOnboardingFlowCoordinator(parameters: .init(navigationRootCoordinator: navigationRootCoordinator,
                                                                presentationAnchor: UIWindow(),
                                                                userSessionManager: userSessionManager,
                                                                appSettings: .volatile(),
                                                                appHooks: AppHooks(),
                                                                userIndicatorController: indicators,
                                                                witlySession: session,
                                                                urlSession: urlSession,
                                                                unfinishedSetup: unfinishedSetup))
        flow.delegate = delegate
        flow.start(animated: false)
        unfinishedSetup.begin(userID: "user")
    }
    
    isolated deinit {
        defaults.removePersistentDomain(forName: defaultsName)
    }
    
    @Test("Without internet Log out leads to Welcome at once, and nothing of the setup comes after it")
    func logOutWhileRunning() async throws {
        var restores = 0
        let gate = makeGate { restores += 1 }
        let page = try open(gate)
        try await wait { server.attempts == 1 }
        #expect(persistence.load() != nil)
        
        page.context.send(viewAction: .logOut)
        
        try expectWelcome()
        #expect(navigationRootCoordinator.alertInfo == nil)
        try await wait { persistence.load() == nil }
        
        // Without the cancel it would go on with this answer, and end with a session.
        server.answer = .success(())
        await #expect(throws: CancellationError.self) { _ = try await gate.readySession() }
        #expect(gate.restoredSession == nil)
        #expect(restores == 0)
        #expect(!userSessionManager.addNewSessionCalled)
        try expectWelcome()
    }
    
    @Test("Log out on the page after a failure leads to Welcome too, also for an account that is being deleted", arguments: [Failure.server, .accountDeletion])
    private func logOutAfterFailure(_ failure: Failure) async throws {
        let page = try open(makeGate())
        let failed = deferFulfillment(page.context.observe(\.viewState.phase)) { $0.isFailed }
        server.answer = .failure(failure.error)
        try await failed.fulfill()
        
        page.context.send(viewAction: .logOut)
        
        try expectWelcome()
        #expect(navigationRootCoordinator.alertInfo == nil)
        try await wait { persistence.load() == nil }
    }
    
    @Test("Log out after an attempt without internet leads to Welcome too")
    func logOutAfterAnAttemptWithoutInternet() async throws {
        let page = try open(makeGate())
        server.answer = .failure(Failure.noInternet.error)
        try await wait { server.attempts == 1 && server.answer == nil }
        #expect(page.context.viewState.phase == .working)
        
        page.context.send(viewAction: .logOut)
        
        try expectWelcome()
        #expect(navigationRootCoordinator.alertInfo == nil)
        try await wait { persistence.load() == nil }
    }
    
    @Test("Once this phone has keys, Log out asks first and then signs out as everywhere else")
    func logOutWithKeys() async throws {
        let gate = makeGate(isReady: false)
        let page = try open(gate)
        server.answer = .success(())
        try await wait { gate.restoredSession != nil }
        
        page.context.send(viewAction: .logOut)
        try await wait { navigationRootCoordinator.alertInfo != nil }
        #expect(try stack.stackCoordinators.count == 1)
        #expect(!userSessionManager.logoutUserIDCalled)
        
        #expect(navigationRootCoordinator.alertInfo?.title != UntranslatedL10n.screenWitlySetupLogOutTitle)
        try await confirm(navigationRootCoordinator.alertInfo)
        
        try await wait { (try? stack.stackCoordinators.isEmpty) == true }
        try expectWelcome()
        #expect(delegate.logOuts == 1)
        #expect(userSessionManager.addNewSessionCallsCount == 1)
        #expect(userSessionManager.logoutUserIDReceivedUserID == Self.userID)
    }
    
    @Test("If this phone had no chats before, the question is a small one")
    func logOutWithNewKeys() async throws {
        let gate = makeGate(isReady: false, isNewDevice: true)
        let page = try open(gate)
        server.answer = .success(())
        try await wait { gate.restoredSession != nil }
        
        page.context.send(viewAction: .logOut)
        
        let question = try #require(navigationRootCoordinator.alertInfo)
        #expect(question.title == "Log out?")
        #expect(question.message == "You can log in again at any time.")
        #expect(question.primaryButton.title == "Log out")
        #expect(question.secondaryButton?.title == L10n.actionCancel)
        #expect(!userSessionManager.logoutUserIDCalled)
        
        question.primaryButton.action?()
        try expectWelcome()
        try await expectOnlyTheSignInIsGone()
    }
    
    /// Otherwise its client would sync again with the next connection.
    @Test("After the small log-out nothing keeps the session")
    func logOutLetsTheSessionGo() async throws {
        let made = WeakSession()
        weak var weakGate: WitlyOnboardingSessionGate?
        try await openAndLogOut(made: made) { weakGate = $0 }
        
        try await wait { made.session == nil }
        try await wait { weakGate == nil }
        #expect(made.wasMade)
    }
    
    @Test("A gate that was ended keeps no session either, and doesn't begin again", arguments: [true, false])
    func endedGate(isReady: Bool) async throws {
        let made = WeakSession()
        let gate = makeGate(making: made, isReady: isReady)
        gate.start()
        server.answer = .success(())
        try await wait { isReady ? gate.isReady : gate.restoredSession != nil }
        
        #expect(await gate.end()?.clientProxy.userID == Self.userID)
        
        try await wait { made.session == nil }
        await #expect(throws: CancellationError.self) { _ = try await gate.readySession() }
        #expect(server.attempts == 1)
    }
    
    @Test("If the app is closed before the sign-in is gone, its next start removes it, and only that")
    func closedDuringTheLogOut() async throws {
        let opening = FakeServer()
        let page = try open(makeGate(isNewDevice: true) {
            await Task { _ = try? await opening.provision() }.value
        })
        server.answer = .success(())
        try await wait { opening.attempts == 1 }
        page.context.send(viewAction: .logOut)
        try #require(navigationRootCoordinator.alertInfo).primaryButton.action?()
        #expect(unfinishedSetup.leftMatrixUserID == Self.userID)
        
        // The next start. The sign-in was saved after the log-out.
        var saved: Set<String> = [Self.userID, "@other:hs.example"]
        let keychainAtStart = KeychainControllerMock()
        keychainAtStart.removeRestorationTokenForUsernameClosure = { saved.remove($0) }
        WitlyUnfinishedSetup(defaults: defaults).removeLeftSignIn(from: keychainAtStart)
        #expect(saved == ["@other:hs.example"])
        #expect(!keychainAtStart.removeAllRestorationTokensCalled)
        #expect(unfinishedSetup.leftMatrixUserID == nil)
        
        // The one after that has nothing to do.
        WitlyUnfinishedSetup(defaults: defaults).removeLeftSignIn(from: keychainAtStart)
        #expect(keychainAtStart.removeRestorationTokenForUsernameCallsCount == 1)
        
        opening.answer = .success(())
        try await wait { keychain.removeRestorationTokenForUsernameCalled }
    }
    
    @Test("While the session is being opened Log out asks too, and waits for the session to sign it out")
    func logOutWhileOpening() async throws {
        let opening = FakeServer()
        let gate = makeGate {
            // The SDK can't be cancelled either.
            await Task { _ = try? await opening.provision() }.value
        }
        let page = try open(gate)
        server.answer = .success(())
        try await wait { opening.attempts == 1 }
        #expect(gate.restoredSession == nil)
        
        page.context.send(viewAction: .logOut)
        try await wait { navigationRootCoordinator.alertInfo != nil }
        navigationRootCoordinator.alertInfo?.primaryButton.action?()
        
        try await wait { indicators.submitIndicatorDelayCalled }
        #expect(try stack.stackCoordinators.count == 1)
        #expect(!userSessionManager.logoutUserIDCalled)
        
        opening.answer = .success(())
        try await wait { (try? stack.stackCoordinators.isEmpty) == true }
        try expectWelcome()
        #expect(userSessionManager.addNewSessionCallsCount == 1)
        #expect(userSessionManager.logoutUserIDReceivedUserID == Self.userID)
        #expect(!gate.isReady)
    }
    
    @Test("If this phone had no chats before, Welcome doesn't wait for the session that is being opened")
    func logOutWhileOpeningOnANewDevice() async throws {
        let opening = FakeServer()
        let gate = makeGate(isNewDevice: true) {
            await Task { _ = try? await opening.provision() }.value
        }
        let page = try open(gate)
        server.answer = .success(())
        try await wait { opening.attempts == 1 }
        
        page.context.send(viewAction: .logOut)
        let question = try #require(navigationRootCoordinator.alertInfo)
        question.primaryButton.action?()
        try expectWelcome()
        #expect(!keychain.removeRestorationTokenForUsernameCalled)
        #expect(unfinishedSetup.leftMatrixUserID == Self.userID)
        
        // It saves the sign-in only now.
        opening.answer = .success(())
        try await expectOnlyTheSignInIsGone()
        try expectWelcome()
    }
    
    @Test("A log-out that was confirmed goes on when the setup is done just after that", arguments: [true, false])
    func finishAfterTheAnswer(isNewDevice: Bool) async throws {
        let readiness = FakeServer()
        let gate = makeWaitingGate(isNewDevice: isNewDevice) { _ = try? await readiness.provision() }
        let page = try open(gate)
        server.answer = .success(())
        try await wait { gate.restoredSession != nil }
        page.context.send(viewAction: .logOut)
        try await wait { navigationRootCoordinator.alertInfo != nil }
        let question = try #require(navigationRootCoordinator.alertInfo)
        readiness.answer = .success(())
        try await wait { (try? stack.stackCoordinators.last is WitlyOnboardingConnectCoordinator) == true }
        
        // As if the answer had been on its way.
        if isNewDevice {
            question.primaryButton.action?()
            try expectWelcome()
            try await expectOnlyTheSignInIsGone()
        } else {
            try await confirm(question)
            try await wait { (try? stack.stackCoordinators.isEmpty) == true }
            try expectWelcome()
            #expect(userSessionManager.logoutUserIDCallsCount == 1)
        }
    }
    
    @Test("When the setup is done the page goes on by itself, also below the question", arguments: [true, false])
    func finishBelowTheQuestion(isNewDevice: Bool) async throws {
        let readiness = FakeServer()
        let gate = makeWaitingGate(isNewDevice: isNewDevice) { _ = try? await readiness.provision() }
        let page = try open(gate)
        server.answer = .success(())
        try await wait { gate.restoredSession != nil }
        page.context.send(viewAction: .logOut)
        try await wait { navigationRootCoordinator.alertInfo != nil }
        
        readiness.answer = .success(())
        
        try await wait { (try? stack.stackCoordinators.last is WitlyOnboardingConnectCoordinator) == true }
        #expect(try stack.stackCoordinators.count == 1)
        #expect(navigationRootCoordinator.alertInfo == nil)
        #expect(!userSessionManager.logoutUserIDCalled)
    }
    
    // MARK: - Helpers
    
    private var stack: NavigationStackCoordinator {
        get throws {
            try #require(navigationRootCoordinator.rootCoordinator as? NavigationStackCoordinator)
        }
    }
    
    private func open(_ gate: WitlyOnboardingSessionGate) throws -> WitlyOnboardingAccountSetupCoordinator {
        flow.presentAccountSetup(waitingFor: gate)
        return try #require(stack.stackCoordinators.last as? WitlyOnboardingAccountSetupCoordinator)
    }
    
    /// The usual question looks once more whether it has to warn of something else, and would ask again.
    private func confirm(_ question: AlertInfo<UUID>?) async throws {
        var question = question
        for _ in 0..<2 where !userSessionManager.logoutUserIDCalled {
            navigationRootCoordinator.alertInfo = nil
            question?.primaryButton.action?()
            try await wait { userSessionManager.logoutUserIDCalled || navigationRootCoordinator.alertInfo != nil }
            question = navigationRootCoordinator.alertInfo
        }
    }
    
    /// The device goes on when the same account signs in again, so nothing signs it out.
    private func expectOnlyTheSignInIsGone() async throws {
        try await wait { keychain.removeRestorationTokenForUsernameCalled && persistence.load() == nil }
        #expect(keychain.removeRestorationTokenForUsernameReceivedUsername == Self.userID)
        #expect(!userSessionManager.logoutUserIDCalled)
        #expect(!userSessionManager.addNewSessionCalled)
        #expect(delegate.logOuts == 0)
        try await wait { unfinishedSetup.leftMatrixUserID == nil }
    }
    
    /// Keeps neither the page nor the gate.
    private func openAndLogOut(made: WeakSession, onGate: (WitlyOnboardingSessionGate) -> Void) async throws {
        let gate = makeGate(making: made, isReady: false)
        onGate(gate)
        let page = try open(gate)
        server.answer = .success(())
        try await wait { gate.restoredSession != nil }
        page.context.send(viewAction: .logOut)
        try #require(navigationRootCoordinator.alertInfo).primaryButton.action?()
        try await expectOnlyTheSignInIsGone()
    }
    
    /// On a new device. Unlike the other gates it makes its session only when it opens it, so that nothing else holds that.
    private func makeGate(making made: WeakSession, isReady: Bool) -> WitlyOnboardingSessionGate {
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in
            let session = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: Self.userID))))
            made.session = session
            made.wasMade = true
            return .success(session)
        }, readiness: { _ in
            if !isReady {
                try? await Task.sleep(for: .seconds(3600))
            }
            return .success(())
        })
        let isNew = { (_: WitlyInstallationMatrixCredentials) in true }
        return WitlyOnboardingSessionGate(provision: { [server] in try await server.provision() }, preparer: preparer,
                                          retryInterval: .seconds(3600), isNewDevice: isNew)
    }
    
    private func expectWelcome() throws {
        #expect(unfinishedSetup.userID == nil, "The next start of the app doesn't go on with it")
        #expect(try stack.stackCoordinators.isEmpty)
        #expect(try stack.rootCoordinator is WitlyOnboardingIntroCoordinator)
    }
    
    /// - Parameter isReady: otherwise the keys are there, and the session never gets ready.
    private func makeGate(isReady: Bool = true, isNewDevice: Bool = false, onRestore: @escaping () async -> Void = { }) -> WitlyOnboardingSessionGate {
        makeWaitingGate(isNewDevice: isNewDevice, onRestore: onRestore) {
            guard !isReady else { return }
            try? await Task.sleep(for: .seconds(3600))
        }
    }
    
    private func makeWaitingGate(isNewDevice: Bool = false, onRestore: (() async -> Void)? = nil,
                                 untilReady: @escaping () async -> Void) -> WitlyOnboardingSessionGate {
        let session = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: Self.userID))))
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in
            await onRestore?()
            return .success(session)
        }, readiness: { _ in
            await untilReady()
            return .success(())
        })
        let isNew = { (_: WitlyInstallationMatrixCredentials) in isNewDevice }
        return WitlyOnboardingSessionGate(provision: { [server] in try await server.provision() }, preparer: preparer,
                                          retryInterval: .seconds(3600), isNewDevice: isNew)
    }
}

private final class WeakSession {
    weak var session: UserSessionMock?
    var wasMade = false
}

private func wait(until isRight: () -> Bool) async throws {
    for _ in 0..<1000 where !isRight() {
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(isRight())
}

private nonisolated enum Failure: CaseIterable {
    case server, noInternet, noAnswer, accountDeletion, accountDeletionInWords, otherRefusal
    
    var error: Error {
        switch self {
        case .server: WitlyProvisioningError.failed
        case .noInternet: URLError(.notConnectedToInternet)
        case .noAnswer: URLError(.timedOut)
        case .accountDeletion: AGChatAPIError(status: 403, detail: "Words that may change", code: "deletion_pending")
        // From an older server.
        case .accountDeletionInWords: AGChatAPIError(status: 403, detail: "Account is pending deletion")
        case .otherRefusal: AGChatAPIError(status: 403, detail: "A device was signed out. Sign in to Witly again.")
        }
    }
}

/// Each attempt takes one answer, and waits for it.
private final class FakeServer {
    var answer: Result<Void, Error>?
    private(set) var attempts = 0
    
    func provision() async throws -> WitlyInstallationMatrixCredentials {
        attempts += 1
        while true {
            if let answer {
                self.answer = nil
                try answer.get()
                return .init(userID: "@user:hs.example", accessToken: "token", homeserverURL: "https://hs.example", deviceID: "DEVICE", isFirstInstall: false)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}

/// Silent until somebody says otherwise. The page finds out after a moment instead of 15 seconds.
private final class FakeConnection {
    var isThere = false
    
    var watched: WitlySetupConnection {
        .init(patience: .milliseconds(300), tick: .milliseconds(20)) { [self] in isThere }
    }
}

private final class FakeClock {
    var isOver = false
    private(set) var asked: [Duration] = []
    
    func sleep(_ duration: Duration) async throws {
        asked.append(duration)
        while !isOver {
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}

private final class FakeDelegate: WitlyOnboardingFlowCoordinatorDelegate {
    private(set) var logOuts = 0
    
    func witlyOnboardingFlowCoordinator(didLoginWithSession userSession: UserSessionProtocol) { }
    
    func witlyOnboardingFlowCoordinatorWillLogOut() {
        logOuts += 1
    }
}

/// Signed in until something signs out.
private final nonisolated class FakePersistence: WitlySessionPersisting {
    let identifier = UUID().uuidString
    private let storage = OSAllocatedUnfairLock<WitlySessionData?>(initialState: .init(supabaseToken: "token", supabaseRefreshToken: "refresh",
                                                                                       supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970,
                                                                                       userId: "user", email: nil))
    
    func load() -> WitlySessionData? {
        storage.withLock { $0 }
    }
    
    func save(_ data: WitlySessionData) {
        storage.withLock { $0 = data }
    }
    
    func remove() {
        storage.withLock { $0 = nil }
    }
}

/// AGChat answers that no app is connected. Nothing else answers.
private final nonisolated class NoAppsURLProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, url.host() == URL(string: WitlyConfig.apiBase)?.host(),
              let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

private extension WitlyAccountSetupPhase {
    var isFailed: Bool {
        if case .failed = self {
            true
        } else {
            false
        }
    }
}

private extension ProvisionStatusResponse {
    nonisolated static func make(_ status: ProvisionStatus) -> ProvisionStatusResponse {
        .init(homeserverId: "id", status: status, doublepuppetRegistered: true, serverName: nil, homeserverUrl: nil, matrixUserId: nil)
    }
}
