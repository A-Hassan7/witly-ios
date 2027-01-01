//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// Regression tests for the Instagram "Waiting for this message" bug: a bridge backfills as soon as its
/// login completes and can only share history keys with devices that already have keys, so onboarding
/// must restore the Matrix session and get its encryption ready before any bridge login.
@MainActor
struct WitlyEncryptionReadinessTests {
    private static let credentials = WitlyInstallationMatrixCredentials(userID: "@user:hs.example",
                                                                        accessToken: "token",
                                                                        homeserverURL: "https://hs.example",
                                                                        deviceID: "instDEVICE",
                                                                        isFirstInstall: false)
    
    private func makeClientProxy(emitsSync: Bool = true, hasKeys: Bool = true) -> ClientProxyMock {
        let clientProxy = ClientProxyMock(.init(deviceID: "instDEVICE"))
        let actions = PassthroughSubject<ClientProxyAction, Never>()
        clientProxy.actionsPublisher = actions.eraseToAnyPublisher()
        clientProxy.resumeServicesClosure = {
            if emitsSync {
                actions.send(.receivedSyncUpdate)
            }
        }
        clientProxy.curve25519Base64ReturnValue = hasKeys ? "curve" : nil
        clientProxy.ed25519Base64ReturnValue = hasKeys ? "ed" : nil
        return clientProxy
    }
    
    // MARK: - Encryption readiness
    
    @Test
    func readyOnceSyncHasRunAndIdentityKeysExist() async {
        let clientProxy = makeClientProxy()
        let result = await WitlyEncryptionReadiness(syncTimeout: .seconds(5)).prepare(clientProxy: clientProxy)
        #expect(throws: Never.self) { try result.get() }
        #expect(clientProxy.resumeServicesCallsCount == 1)
    }
    
    @Test
    func notReadyWhenSyncNeverResponds() async {
        let clientProxy = makeClientProxy(emitsSync: false)
        let result = await WitlyEncryptionReadiness(syncTimeout: .milliseconds(50)).prepare(clientProxy: clientProxy)
        #expect(failure(of: result) == .syncDidNotStart)
    }
    
    /// `ClientProxy` syncs as soon as it exists, and setting up recovery comes before the check.
    @Test
    func anAnswerBeforeTheCheckIsNotWaitedFor() async {
        let clientProxy = makeClientProxy(emitsSync: false)
        clientProxy.witlyHasSynced = true
        let result = await WitlyEncryptionReadiness(syncTimeout: .seconds(5)).prepare(clientProxy: clientProxy)
        #expect(throws: Never.self) { try result.get() }
        #expect(clientProxy.resumeServicesCallsCount == 1)
    }
    
    @Test
    func anAnswerAfterAFailedCheckCountsForTheNext() async {
        let clientProxy = makeClientProxy(emitsSync: false)
        let readiness = WitlyEncryptionReadiness(syncTimeout: .milliseconds(50))
        let first = await readiness.prepare(clientProxy: clientProxy)
        #expect(failure(of: first) == .syncDidNotStart)
        
        clientProxy.witlyHasSynced = true
        let second = await readiness.prepare(clientProxy: clientProxy)
        #expect(throws: Never.self) { try second.get() }
    }
    
    /// Through a real `ClientProxy`. A stop of sync changes nothing, as the device has been in touch with its server.
    @Test
    func theClientRemembersItsFirstAnswer() async throws {
        let roomListService = RoomListServiceSDKMock(.init())
        let client = ClientSDKMock(.init(homeserverURL: Self.credentials.homeserverURL, userID: Self.credentials.userID))
        client.ignoredUsersReturnValue = []
        client.syncServiceReturnValue = SyncServiceBuilderSDKMock(.init(syncService: SyncServiceSDKMock(.init(roomListService: roomListService))))
        let clientProxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                                userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        let listener = try #require(roomListService.stateListenerReceivedListener)
        #expect(!clientProxy.witlyHasSynced)
        
        let firstUpdate = deferFulfillment(clientProxy.actionsPublisher.map(\.isSyncUpdate)) { $0 }
        listener.onUpdate(state: .settingUp)
        listener.onUpdate(state: .running)
        try await firstUpdate.fulfill()
        #expect(clientProxy.witlyHasSynced)
        
        await clientProxy.pauseServices()
        #expect(clientProxy.witlyHasSynced)
    }
    
    @Test
    func anEarlierAnswerDoesNotReplaceTheIdentityKeys() async {
        let clientProxy = makeClientProxy(emitsSync: false, hasKeys: false)
        clientProxy.witlyHasSynced = true
        let result = await WitlyEncryptionReadiness(syncTimeout: .seconds(5)).prepare(clientProxy: clientProxy)
        #expect(failure(of: result) == .missingIdentityKeys)
    }
    
    @Test
    func notReadyWithoutIdentityKeys() async {
        let clientProxy = makeClientProxy(hasKeys: false)
        let result = await WitlyEncryptionReadiness(syncTimeout: .seconds(5)).prepare(clientProxy: clientProxy)
        #expect(failure(of: result) == .missingIdentityKeys)
    }
    
    // MARK: - Session preparation
    
    @Test
    func encryptionRetriesReuseTheOneRestoredSession() async throws {
        let session = UserSessionMock(.init(clientProxy: makeClientProxy()))
        var restores = 0
        var readinessChecks = 0
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in
            restores += 1
            return .success(session)
        }, readiness: { _ in
            readinessChecks += 1
            return readinessChecks < 3 ? .failure(.syncDidNotStart) : .success(())
        }, maxAttempts: 3, retryDelay: .milliseconds(1))
        
        let prepared = try await preparer.prepare(credentials: Self.credentials).get()
        #expect(same(prepared, session))
        #expect(restores == 1)
        #expect(readinessChecks == 3)
    }
    
    @Test
    func restoreFailureIsRetried() async throws {
        let session = UserSessionMock(.init(clientProxy: makeClientProxy()))
        var restores = 0
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in
            restores += 1
            return restores == 1 ? .failure(.failedRestoringSession(CancellationError())) : .success(session)
        }, readiness: { _ in .success(()) }, retryDelay: .milliseconds(1))
        
        _ = try await preparer.prepare(credentials: Self.credentials).get()
        #expect(restores == 2)
    }
    
    @Test
    func persistentEncryptionFailureIsReported() async {
        let session = UserSessionMock(.init(clientProxy: makeClientProxy()))
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in .success(session) },
                                                  readiness: { _ in .failure(.missingIdentityKeys) },
                                                  maxAttempts: 2, retryDelay: .milliseconds(1))
        
        guard case .failure(.encryption(.missingIdentityKeys)) = await preparer.prepare(credentials: Self.credentials) else {
            Issue.record("Expected the encryption failure to be reported")
            return
        }
        #expect(preparer.restoredSession.map { same($0, session) } == true)
    }
    
    // MARK: - Onboarding order
    
    @Test
    func connectWaitsForEncryptionAndHandOffReusesTheSession() async throws {
        var events: [String] = []
        let session = UserSessionMock(.init(clientProxy: makeClientProxy()))
        var readinessChecks = 0
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in
            events.append("restore")
            return .success(session)
        }, readiness: { _ in
            readinessChecks += 1
            events.append("encryption-check")
            return readinessChecks == 1 ? .failure(.syncDidNotStart) : .success(())
        }, maxAttempts: 1, retryDelay: .milliseconds(1))
        var failures = 0
        let gate = WitlyOnboardingSessionGate(provision: {
            events.append("provision")
            return Self.credentials
        }, preparer: preparer, retryInterval: .milliseconds(1), onFailure: {
            failures += 1
        }, onReady: { _, _ in
            events.append("ready")
        })
        
        gate.start()
        #expect(!gate.isReady)
        
        // Connect is only presented after this returns, and the hand-off to the app awaits it again.
        let forConnect = try await gate.readySession()
        events.append("connect")
        let forHandOff = try await gate.readySession()
        
        #expect(events == ["provision", "restore", "encryption-check", "encryption-check", "ready", "connect"])
        #expect(gate.isReady)
        #expect(failures == 1)
        #expect(same(forConnect, session) && same(forHandOff, session))
        #expect(gate.deviceID == "instDEVICE")
    }
    
    @Test
    func provisioningFailureIsRetriedBeforeAnySessionWork() async throws {
        var provisions = 0
        let session = UserSessionMock(.init(clientProxy: makeClientProxy()))
        let preparer = WitlyMatrixSessionPreparer(restore: { _ in .success(session) },
                                                  readiness: { _ in .success(()) })
        let gate = WitlyOnboardingSessionGate(provision: {
            provisions += 1
            if provisions == 1 {
                throw WitlyInstallationSessionError.requestFailed
            }
            return Self.credentials
        }, preparer: preparer, retryInterval: .milliseconds(1))
        
        _ = try await gate.readySession()
        #expect(provisions == 2)
    }
    
    // MARK: - Backend gate retry
    
    @Test
    func loginStartIsRetriedUntilTheServerSeesTheDeviceKeys() async throws {
        let attempts = Counter()
        let sleeps = Recorder()
        let result = try await WitlyEncryptionGateRetry.run(delays: [.seconds(1), .seconds(2), .seconds(4)],
                                                            sleep: { await sleeps.append($0) }) {
            let attempt = await attempts.increment()
            if attempt == 1 {
                throw AGChatAPIError(status: 409, detail: "not ready", code: "client_encryption_not_ready")
            }
            if attempt == 2 {
                throw AGChatAPIError(status: 503, detail: "check failed", code: "encryption_check_failed")
            }
            return "started"
        }
        #expect(result == "started")
        #expect(await attempts.value == 3)
        #expect(await sleeps.values == [.seconds(1), .seconds(2)])
    }
    
    @Test
    func otherErrorsAreNotRetried() async {
        let attempts = Counter()
        await #expect(throws: AGChatAPIError.self) {
            try await WitlyEncryptionGateRetry.run(delays: [.seconds(1)], sleep: { _ in }) { () async throws -> String in
                await attempts.increment()
                throw AGChatAPIError(status: 409, detail: "bridge is being removed")
            }
        }
        #expect(await attempts.value == 1)
    }
    
    @Test
    func retriesStopWhenTheDelaysRunOut() async {
        let attempts = Counter()
        await #expect(throws: AGChatAPIError.self) {
            try await WitlyEncryptionGateRetry.run(delays: [.seconds(1)], sleep: { _ in }) { () async throws -> String in
                await attempts.increment()
                throw AGChatAPIError(status: 409, detail: "not ready", code: "client_encryption_not_ready")
            }
        }
        #expect(await attempts.value == 2)
    }
}

private func same(_ lhs: UserSessionProtocol, _ rhs: UserSessionProtocol) -> Bool {
    (lhs as AnyObject) === (rhs as AnyObject)
}

private func failure(of result: Result<Void, WitlyEncryptionReadinessError>) -> WitlyEncryptionReadinessError? {
    if case .failure(let error) = result {
        return error
    }
    return nil
}

private actor Counter {
    private(set) var value = 0
    
    @discardableResult
    func increment() -> Int {
        value += 1
        return value
    }
}

private actor Recorder {
    private(set) var values: [Duration] = []
    
    func append(_ value: Duration) {
        values.append(value)
    }
}
