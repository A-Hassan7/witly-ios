//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// That the app goes on hearing from the SDK about verifications, whatever happens while it starts to listen.
@MainActor
struct SessionVerificationControllerProxyTests {
    private let encryption = EncryptionSDKMock(.init())
    private let controller = SessionVerificationControllerSDKMock()
    private let held = HeldCalls()
    
    @Test("Two updates at once make one proxy, which still hears from the SDK")
    func updatesAtOnce() async throws {
        let clientProxy = try await makeClientProxy()
        #expect(clientProxy.sessionVerificationController == nil)
        
        try update(to: .unverified)
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        try await Task.sleep(for: .milliseconds(200)) // For the second one.
        held.answerAll(with: .success(controller))
        
        try await waitUntil { clientProxy.verificationStatePublisher.value == .unverified }
        try await Task.sleep(for: .milliseconds(200)) // For a proxy that would go.
        #expect(held.count == 1)
        #expect(controller.setDelegateDelegateCallsCount == 1)
        try await expectToHear(from: #require(clientProxy.sessionVerificationController))
    }
    
    @Test("If the first try fails, the update that waited makes its own")
    func failureWhileAnotherWaits() async throws {
        let clientProxy = try await makeClientProxy()
        
        try update(to: .unverified)
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        try await Task.sleep(for: .milliseconds(200)) // For the second one.
        held.answerAll(with: .failure(URLError(.notConnectedToInternet)))
        
        try await waitUntil { held.count == 2 && !held.calls.isEmpty }
        held.answerAll(with: .success(controller))
        
        try await waitUntil { clientProxy.sessionVerificationController != nil }
        #expect(controller.setDelegateDelegateCallsCount == 1)
        try await expectToHear(from: #require(clientProxy.sessionVerificationController))
    }
    
    @Test("A try that fails doesn't stay, also if the user has signed out meanwhile", arguments: [true, false])
    func failure(isSignedOut: Bool) async throws {
        let clientProxy = try await makeClientProxy()
        
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        if isSignedOut {
            _ = await clientProxy.logout()
        }
        held.answerAll(with: .failure(URLError(.notConnectedToInternet)))
        try await waitUntil { clientProxy.verificationStatePublisher.value == .unverified }
        #expect(clientProxy.sessionVerificationController == nil)
        
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        held.answerAll(with: .success(controller))
        try await waitUntil { clientProxy.sessionVerificationController != nil }
        try await expectToHear(from: #require(clientProxy.sessionVerificationController))
    }
    
    @Test("After a try that failed, somebody who asks for the controller makes it, and the state is sent again for those who listen for requests")
    func askingAfterFailure() async throws {
        let clientProxy = try await makeClientProxy()
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        held.answerAll(with: .failure(URLError(.notConnectedToInternet)))
        try await waitUntil { clientProxy.verificationStatePublisher.value == .unverified }
        
        let sentAgain = deferFulfillment(clientProxy.verificationStatePublisher.dropFirst()) { $0 == .unverified }
        let asking = Task { _ = await clientProxy.witlyMakeVerificationController() }
        try await waitUntil { !held.calls.isEmpty }
        held.answerAll(with: .success(controller))
        await asking.value
        try await sentAgain.fulfill()
        try await expectToHear(from: #require(clientProxy.sessionVerificationController))
    }
    
    @Test("The newest state stays when several updates waited for the proxy")
    func newestState() async throws {
        let clientProxy = try await makeClientProxy()
        
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        try update(to: .verified)
        try await Task.sleep(for: .milliseconds(200)) // For the second one.
        held.answerAll(with: .success(controller))
        
        try await waitUntil { clientProxy.verificationStatePublisher.value == .verified }
        try await Task.sleep(for: .milliseconds(200))
        #expect(clientProxy.verificationStatePublisher.value == .verified)
    }
    
    @Test("The state that the SDK said last stays, also if it says another one right before it")
    func orderOfUpdates() async throws {
        let clientProxy = try await makeClientProxy()
        try update(to: .unverified)
        try await waitUntil { !held.calls.isEmpty }
        held.answerAll(with: .success(controller))
        try await waitUntil { clientProxy.verificationStatePublisher.value == .unverified }
        let listener = try #require(encryption.verificationStateListenerListenerReceivedListener)
        
        // Many times, as only some of them would arrive in the wrong order.
        for round in 0..<100 {
            let isVerified = round.isMultiple(of: 2)
            // The first one from a thread in the background, where whatever it starts is slower.
            await Task.detached(priority: .background) {
                listener.onUpdate(status: isVerified ? .unverified : .verified)
            }.value
            listener.onUpdate(status: isVerified ? .verified : .unverified)
            
            try await Task.sleep(for: .milliseconds(10)) // For one that comes too late.
            let state: SessionVerificationState = isVerified ? .verified : .unverified
            try await waitUntil { clientProxy.verificationStatePublisher.value == state }
        }
    }
    
    @Test("A proxy that goes leaves the SDK's delegate to the newer one")
    func olderProxyGoes() async throws {
        var older: SessionVerificationControllerProxy? = .init(sessionVerificationController: controller)
        weak var weakOlder = older
        let newer = SessionVerificationControllerProxy(sessionVerificationController: controller)
        older = nil
        #expect(weakOlder == nil)
        
        try await expectToHear(from: newer)
    }
    
    // MARK: - Helpers
    
    /// The calls to the SDK that wait for an answer.
    private final class HeldCalls {
        private(set) var calls: [CheckedContinuation<SessionVerificationController, Error>] = []
        /// How many there have been, also those with an answer.
        private(set) var count = 0
        
        func hold() async throws -> SessionVerificationController {
            count += 1
            return try await withCheckedThrowingContinuation { calls.append($0) }
        }
        
        func answerAll(with result: Result<SessionVerificationController, Error>) {
            let answered = calls
            calls = []
            answered.forEach { $0.resume(with: result) }
        }
    }
    
    private func makeClientProxy() async throws -> ClientProxy {
        let client = ClientSDKMock(.init(userID: "@alice:matrix.org"))
        client.encryptionReturnValue = encryption
        client.getSessionVerificationControllerClosure = { [held] in try await held.hold() }
        return try await ClientProxy(client: client,
                                     networkMonitor: NetworkMonitorMock(.init()),
                                     userSettings: .mock(),
                                     analyticsService: AnalyticsServiceMock(.init()))
    }
    
    private func update(to state: VerificationState) throws {
        try #require(encryption.verificationStateListenerListenerReceivedListener).onUpdate(status: state)
    }
    
    /// Lets the SDK say something to its delegate.
    private func expectToHear(from proxy: SessionVerificationControllerProxyProtocol) async throws {
        let delegate = try #require(controller.setDelegateDelegateReceivedDelegate)
        let deferred = deferFulfillment(proxy.actions) { $0 == .acceptedVerificationRequest }
        delegate.didAcceptVerificationRequest()
        try await deferred.fulfill()
    }
}
