//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Foundation
import Testing

@MainActor
struct SessionVerificationViewModelTests {
    var viewModel: SessionVerificationScreenViewModelProtocol!
    var context: SessionVerificationViewModelType.Context!
    var sessionVerificationController: SessionVerificationControllerProxyMock!
    
    init() throws {
        sessionVerificationController = SessionVerificationControllerProxyMock.configureMock(requestDelay: .milliseconds(500))
        viewModel = SessionVerificationScreenViewModel(sessionVerificationControllerProxy: sessionVerificationController,
                                                       flow: .deviceInitiator,
                                                       userSession: UserSessionMock(.init()))
        context = viewModel.context
    }
    
    @Test
    func requestVerification() async throws {
        #expect(context.viewState.verificationState == .initial)
        
        context.send(viewAction: .requestVerification)
        
        try await Task.sleep(for: .milliseconds(100))
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == 1)
        #expect(context.viewState.verificationState == .requestingVerification)
    }
    
    @Test
    func verificationCancellation() async throws {
        #expect(context.viewState.verificationState == .initial)
        
        context.send(viewAction: .requestVerification)
        
        viewModel.stop()
        
        #expect(context.viewState.verificationState == .cancelling)
        
        let deferred = deferFulfillment(context.$viewState) { state in
            state.verificationState == .cancelled
        }
        
        try await deferred.fulfill()
        
        #expect(context.viewState.verificationState == .cancelled)
        
        context.send(viewAction: .restart)
        
        #expect(context.viewState.verificationState == .initial)
        
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == 1)
        #expect(sessionVerificationController.cancelVerificationCallsCount == 1)
    }
    
    @Test
    mutating func receiveChallenge() async throws {
        try await setupChallengeReceived()
    }
    
    @Test
    mutating func acceptChallenge() async throws {
        try await setupChallengeReceived()
        
        let deferred = deferFulfillment(sessionVerificationController.actions
            .delay(for: .seconds(0.1), scheduler: DispatchQueue.main)) { callback in
                if case .finished = callback {
                    return true
                }
                return false
            }
        
        context.send(viewAction: .accept)
        
        try await deferred.fulfill()
        
        #expect(context.viewState.verificationState == .verified)
        #expect(sessionVerificationController.approveVerificationCallsCount == 1)
    }
    
    @Test
    mutating func declineChallenge() async throws {
        try await setupChallengeReceived()
        
        let deferred = deferFulfillment(sessionVerificationController.actions
            .delay(for: .seconds(0.1), scheduler: DispatchQueue.main)) { callback in
                if case .cancelled = callback {
                    return true
                }
                return false
            }
        
        context.send(viewAction: .decline)
        
        try await deferred.fulfill()
        
        #expect(context.viewState.verificationState == .cancelled)
        #expect(sessionVerificationController.declineVerificationCallsCount == 1)
    }
    
    @Test
    func failingToStartCancelsTheVerification() async throws {
        sessionVerificationController.startSasVerificationClosure = { .failure(.failedStartingSasVerification) }
        
        let deferred = deferFulfillment(context.$viewState) { $0.verificationState == .cancelled }
        context.send(viewAction: .requestVerification)
        try await deferred.fulfill()
        
        #expect(sessionVerificationController.startSasVerificationCallsCount == 1)
        #expect(sessionVerificationController.cancelVerificationCallsCount == 1)
    }
    
    @Test
    func failingToApproveShowsTheEmojisAgain() async throws {
        let emojis = SessionVerificationControllerProxyMock.emojis
        sessionVerificationController.approveVerificationClosure = { .failure(.failedApprovingVerification) }
        let viewModel = makeViewModel(flow: .deviceInitiator, verificationState: .showingChallenge(emojis: emojis))
        
        let deferred = deferFulfillment(viewModel.context.$viewState,
                                        keyPath: \.verificationState,
                                        transitionValues: [.showingChallenge(emojis: emojis), .acceptingChallenge(emojis: emojis), .showingChallenge(emojis: emojis)])
        viewModel.context.send(viewAction: .accept)
        try await deferred.fulfill()
        
        #expect(sessionVerificationController.approveVerificationCallsCount == 1)
    }
    
    @Test
    func acceptingWaitsUntilTheRequestIsAcknowledged() async throws {
        let (acknowledgements, acknowledge) = AsyncStream<Void>.makeStream()
        sessionVerificationController.acknowledgeVerificationRequestDetailsClosure = { _ in
            for await _ in acknowledgements {
                break
            }
            return .success(())
        }
        let actions = sessionVerificationController.actions
        sessionVerificationController.acceptVerificationRequestClosure = {
            actions.send(.acceptedVerificationRequest)
            return .success(())
        }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails))
        
        viewModel.context.send(viewAction: .acceptVerificationRequest)
        try await Task.sleep(for: .milliseconds(100))
        #expect(sessionVerificationController.acceptVerificationRequestCallsCount == 0)
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        acknowledge.yield()
        try await deferred.fulfill()
        #expect(sessionVerificationController.acceptVerificationRequestCallsCount == 1)
    }
    
    @Test
    func requestThatIsNotAcknowledgedClosesThePage() async throws {
        sessionVerificationController.acknowledgeVerificationRequestDetailsClosure = { _ in
            try? await Task.sleep(for: .milliseconds(100))
            return .failure(.failedAcknowledgingVerificationRequest)
        }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails))
        
        let deferred = deferFulfillment(viewModel.actions) { $0 == .finished }
        viewModel.context.send(viewAction: .acceptVerificationRequest)
        try await deferred.fulfill()
        viewModel.stop()
        
        // The SDK still holds another request, which must be neither accepted nor cancelled.
        try await Task.sleep(for: .milliseconds(100))
        #expect(viewModel.context.viewState.verificationState == .initial)
        #expect(sessionVerificationController.acceptVerificationRequestCallsCount == 0)
        #expect(sessionVerificationController.cancelVerificationCallsCount == 0)
    }
    
    // MARK: - Private
    
    private var requestDetails: SessionVerificationRequestDetails {
        .init(senderProfile: UserProfile(userID: "@bob:matrix.org"),
              flowID: "123",
              deviceID: "CODEMISTAKE",
              deviceDisplayName: nil,
              firstSeenDate: .init(timeIntervalSince1970: 0))
    }
    
    private func makeViewModel(flow: SessionVerificationScreenFlow,
                               verificationState: SessionVerificationScreenStateMachine.State = .initial) -> SessionVerificationScreenViewModel {
        SessionVerificationScreenViewModel(sessionVerificationControllerProxy: sessionVerificationController,
                                           flow: flow,
                                           userSession: UserSessionMock(.init()),
                                           verificationState: verificationState)
    }
    
    private mutating func setupChallengeReceived() async throws {
        let actionsPublisher = sessionVerificationController.actions.delay(for: .seconds(0.1), scheduler: DispatchQueue.main)
        
        let deferred = deferFulfillment(actionsPublisher,
                                        keyPath: \.self,
                                        transitionValues: [.acceptedVerificationRequest,
                                                           .startedSasVerification,
                                                           .receivedVerificationData(SessionVerificationControllerProxyMock.emojis)])
        context.send(viewAction: .requestVerification)
        try await deferred.fulfill()
        
        #expect(context.viewState.verificationState == .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == 1)
        #expect(sessionVerificationController.startSasVerificationCallsCount == 1)
    }
}
