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
    
    @Test("A verification that was confirmed here is finished, also if the answer to confirming it got lost")
    func finishedAfterLostAnswer() async throws {
        let emojis = SessionVerificationControllerProxyMock.emojis
        sessionVerificationController.approveVerificationClosure = { .failure(.failedApprovingVerification) }
        let viewModel = makeViewModel(flow: .deviceInitiator, verificationState: .showingChallenge(emojis: emojis))
        
        let deferred = deferFulfillment(viewModel.context.$viewState,
                                        keyPath: \.verificationState,
                                        transitionValues: [.showingChallenge(emojis: emojis), .acceptingChallenge(emojis: emojis), .showingChallenge(emojis: emojis)])
        viewModel.context.send(viewAction: .accept)
        try await deferred.fulfill()
        
        let deferredAction = deferFulfillment(viewModel.actions) { $0 == .finished }
        sessionVerificationController.actions.send(.finished)
        try await deferredAction.fulfill()
        #expect(viewModel.context.viewState.verificationState == .verified)
    }
    
    @Test("A page that was closed while its request is acknowledged accepts nothing")
    func closingBeforeTheRequestIsAcknowledged() async throws {
        let (acknowledgements, acknowledge) = AsyncStream<Void>.makeStream()
        sessionVerificationController.acknowledgeVerificationRequestDetailsClosure = { _ in
            for await _ in acknowledgements {
                break
            }
            return .success(())
        }
        sessionVerificationController.cancelVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails))
        
        viewModel.context.send(viewAction: .acceptVerificationRequest)
        #expect(viewModel.context.viewState.verificationState == .acceptingVerificationRequest)
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.stop()
        try await deferred.fulfill()
        
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .cancelled }
        acknowledge.yield()
        try await deferredFailure.fulfill()
        #expect(!sessionVerificationController.acceptVerificationRequestCalled)
    }
    
    @Test("\"Try again\" requests a new verification and uses nothing of the old one, also on the device that was asked",
          arguments: [Flow.deviceInitiator, .deviceResponder, .userInitiator, .userResponder])
    func tryAgain(flow: Flow) async throws {
        sessionVerificationController.requestUserVerificationReturnValue = .success(())
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .cancelled)
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == 0)
        #expect(sessionVerificationController.requestUserVerificationCallsCount == 0)
        
        await waitForConfirmation("A new request is sent", timeout: .seconds(10)) { confirm in
            switch flow {
            case .deviceInitiator:
                sessionVerificationController.requestDeviceVerificationClosure = {
                    confirm()
                    return .success(())
                }
            case .deviceResponder:
                // The device that the failed check was with, and no other.
                sessionVerificationController.requestOwnDeviceVerificationClosure = { deviceID in
                    #expect(deviceID == "CODEMISTAKE")
                    confirm()
                    return .success(())
                }
            case .userInitiator, .userResponder:
                sessionVerificationController.requestUserVerificationClosure = { userID in
                    #expect(userID == "@bob:matrix.org")
                    confirm()
                    return .success(())
                }
            }
            viewModel.context.send(viewAction: .witlyTryAgain)
            // A second tap sends nothing.
            viewModel.context.send(viewAction: .witlyTryAgain)
        }
        
        #expect(viewModel.context.viewState.verificationState == .requestingVerification)
        #expect(viewModel.context.viewState.witlyAsksItself, "The page is about its own request now")
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == (flow == .deviceInitiator ? 1 : 0))
        #expect(sessionVerificationController.requestOwnDeviceVerificationCallsCount == (flow == .deviceResponder ? 1 : 0))
        #expect(sessionVerificationController.requestUserVerificationCallsCount == (flow == .userInitiator || flow == .userResponder ? 1 : 0))
        #expect(!sessionVerificationController.acceptVerificationRequestCalled)
        #expect(!sessionVerificationController.startSasVerificationCalled)
        #expect(!sessionVerificationController.approveVerificationCalled)
        
        // The new emojis still have to be compared.
        sessionVerificationController.startSasVerificationClosure = { .success(()) }
        let emojis = SessionVerificationControllerProxyMock.emojis
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .showingChallenge(emojis: emojis) }
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        sessionVerificationController.actions.send(.startedSasVerification)
        sessionVerificationController.actions.send(.receivedVerificationData(emojis))
        try await deferred.fulfill()
        #expect(!sessionVerificationController.approveVerificationCalled)
    }
    
    @Test("A late answer to cancelling the old verification doesn't end the new one", arguments: [true, false])
    func lateCancelAnswerAfterTryingAgain(isCancelled: Bool) async throws {
        let (answers, answer) = AsyncStream<Void>.makeStream()
        sessionVerificationController.cancelVerificationClosure = {
            for await _ in answers {
                break
            }
            return isCancelled ? .success(()) : .failure(.failedCancellingVerification)
        }
        sessionVerificationController.requestDeviceVerificationClosure = { .success(()) }
        sessionVerificationController.startSasVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: .deviceInitiator, verificationState: .verificationRequestAccepted)
        
        // Given a verification that failed, and that the SDK reports as cancelled before the other device was told
        let deferred = deferFulfillment(viewModel.context.$viewState,
                                        keyPath: \.verificationState,
                                        transitionValues: [.verificationRequestAccepted, .cancelling, .cancelled])
        sessionVerificationController.actions.send(.failed)
        sessionVerificationController.actions.send(.cancelled)
        try await deferred.fulfill()
        
        // When the next one has been accepted
        let deferredNext = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        viewModel.context.send(viewAction: .witlyTryAgain)
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        try await deferredNext.fulfill()
        
        // Then the late answer changes nothing
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .verificationRequestAccepted }
        answer.yield()
        try await deferredFailure.fulfill()
        #expect(sessionVerificationController.cancelVerificationCallsCount == 1)
    }
    
    @Test("A late answer to \"They don't match\" doesn't end the new verification")
    func lateDeclineAnswerAfterTryingAgain() async throws {
        let (answers, answer) = AsyncStream<Void>.makeStream()
        sessionVerificationController.declineVerificationClosure = {
            for await _ in answers {
                break
            }
            return .success(())
        }
        sessionVerificationController.requestDeviceVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: .deviceInitiator, verificationState: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .decline)
        sessionVerificationController.actions.send(.cancelled)
        try await deferred.fulfill()
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        #expect(viewModel.context.viewState.verificationState == .requestingVerification)
        
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .requestingVerification }
        answer.yield()
        try await deferredFailure.fulfill()
        #expect(sessionVerificationController.declineVerificationCallsCount == 1)
    }
    
    @Test("A new request that can't be sent says that it didn't work, and can be tried again")
    func tryAgainFailure() async throws {
        sessionVerificationController.requestOwnDeviceVerificationClosure = { _ in .failure(.failedRequestingVerification) }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: .cancelled)
        
        for count in 1...2 {
            let deferred = deferFulfillment(viewModel.context.$viewState,
                                            keyPath: \.verificationState,
                                            transitionValues: [.cancelled, .initial, .requestingVerification, .cancelled])
            viewModel.context.send(viewAction: .witlyTryAgain)
            try await deferred.fulfill()
            
            #expect(viewModel.context.viewState.title == "That didn’t work")
            #expect(sessionVerificationController.requestOwnDeviceVerificationCallsCount == count)
            #expect(!sessionVerificationController.requestDeviceVerificationCalled, "No other device is asked instead.")
        }
    }
    
    @Test("Only the device where somebody tapped that the emojis don't match says so",
          arguments: [Flow.deviceInitiator, .deviceResponder, .userInitiator, .userResponder], [true, false])
    func failureWords(flow: Flow, isDeclinedHere: Bool) async throws {
        sessionVerificationController.declineVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        if isDeclinedHere {
            viewModel.context.send(viewAction: .decline)
        } else {
            sessionVerificationController.actions.send(.cancelled)
        }
        try await deferred.fulfill()
        
        let viewState = viewModel.context.viewState
        #expect(viewState.title == (isDeclinedHere ? "The emoji didn’t match" : "That didn’t work"))
        switch flow {
        case .deviceInitiator, .deviceResponder:
            #expect(viewState.message == (isDeclinedHere ? "The device wasn’t confirmed. Try again, and if they’re different again, don’t confirm it."
                    : "The device wasn’t confirmed. Keep Witly open on both devices, then try again."))
        case .userInitiator, .userResponder:
            #expect(viewState.message == "Nothing was confirmed. Try again when you’re both in Witly.")
        }
    }
    
    @Test("A device that has asked says what the other one has to do until the emojis come, the first time and after \"Try again\"",
          arguments: [Flow.deviceInitiator, .deviceResponder, .userInitiator, .userResponder], ["Priya", nil] as [String?])
    func waitingWords(flow: Flow, name: String?) async throws {
        sessionVerificationController.requestDeviceVerificationClosure = { .success(()) }
        sessionVerificationController.requestOwnDeviceVerificationClosure = { _ in .success(()) }
        sessionVerificationController.requestUserVerificationClosure = { _ in .success(()) }
        sessionVerificationController.startSasVerificationClosure = { .success(()) }
        let person = UserProfile(userID: "@bob:matrix.org", displayName: name)
        let clientProxy = ClientProxyMock(.init())
        clientProxy.profileForReturnValue = .success(person)
        let details = SessionVerificationRequestDetails(senderProfile: person, flowID: "123", deviceID: "CODEMISTAKE", deviceDisplayName: nil, firstSeenDate: .init(timeIntervalSince1970: 0))
        let screenFlow: SessionVerificationScreenFlow = switch flow {
        case .deviceInitiator: .deviceInitiator
        case .deviceResponder: .deviceResponder(requestDetails: details)
        case .userInitiator: .userInitiator(userID: person.id)
        case .userResponder: .userResponder(requestDetails: details)
        }
        let isForDevice = flow == .deviceInitiator || flow == .deviceResponder
        let title = isForDevice ? "Check your other device" : "Waiting for \(name ?? person.id)…"
        let message = isForDevice ? "Open Witly there and accept the request." : "Ask them to open Witly and accept the request."
        
        // The device that was asked only asks itself after "Try again".
        for isAgain in screenFlow.isResponder ? [true] : [false, true] {
            let viewModel = makeViewModel(flow: screenFlow, verificationState: isAgain ? .cancelled : .initial, clientProxy: clientProxy)
            #expect(viewModel.context.viewState.title != title)
            
            let deferred = deferFulfillment(viewModel.context.$viewState) { $0.title == title }
            viewModel.context.send(viewAction: isAgain ? .witlyTryAgain : .requestVerification)
            try await deferred.fulfill()
            #expect(viewModel.context.viewState.verificationState == .requestingVerification)
            #expect(viewModel.context.viewState.message == message)
            
            let deferredStart = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .sasVerificationStarted }
            sessionVerificationController.actions.send(.acceptedVerificationRequest)
            sessionVerificationController.actions.send(.startedSasVerification)
            try await deferredStart.fulfill()
            #expect(viewModel.context.viewState.title == title)
            #expect(viewModel.context.viewState.message == message)
        }
    }
    
    @Test("A device that was asked doesn't say that it waits for the other one")
    func wordsAfterAccepting() {
        for state: SessionVerificationScreenStateMachine.State in [.acceptingVerificationRequest, .verificationRequestAccepted, .sasVerificationStarted] {
            let viewState = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: state).context.viewState
            #expect(viewState.title == L10n.screenSessionVerificationRequestTitle)
            #expect(viewState.message == L10n.screenSessionVerificationRequestSubtitle)
        }
    }
    
    @Test("After the emojis didn't match, a next verification that fails for another reason doesn't say so")
    func failureAfterMismatch() async throws {
        sessionVerificationController.declineVerificationClosure = { .success(()) }
        sessionVerificationController.requestDeviceVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: .deviceInitiator, verificationState: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
        
        let deferredMismatch = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .decline)
        try await deferredMismatch.fulfill()
        #expect(viewModel.context.viewState.title == "The emoji didn’t match")
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        let deferredFailure = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        sessionVerificationController.actions.send(.cancelled)
        try await deferredFailure.fulfill()
        #expect(viewModel.context.viewState.title == "That didn’t work")
    }
    
    @Test("A failed page shows the next request of the same device owner or person, and accepts it only after a tap",
          arguments: [Flow.deviceResponder, .userInitiator, .userResponder])
    func nextRequestAfterFailure(flow: Flow) async throws {
        sessionVerificationController.acceptVerificationRequestReturnValue = .success(())
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .cancelled)
        let senderID = flow == .deviceResponder ? viewModel.context.viewState.ownProfile.id : "@bob:matrix.org"
        let nextRequest = requestDetails(from: senderID, flowID: "456")
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .initial }
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: nextRequest))
        try await deferred.fulfill()
        
        switch (flow, viewModel.context.viewState.flow) {
        case (.deviceResponder, .deviceResponder(let details)), (.userInitiator, .userResponder(let details)), (.userResponder, .userResponder(let details)):
            #expect(details == nextRequest)
        default:
            Issue.record("The page doesn't show the request.")
        }
        #expect(!sessionVerificationController.acceptVerificationRequestCalled)
        
        await waitForConfirmation("The request is accepted", timeout: .seconds(10)) { confirm in
            sessionVerificationController.acceptVerificationRequestClosure = {
                confirm()
                return .success(())
            }
            viewModel.context.send(viewAction: .acceptVerificationRequest)
        }
        #expect(sessionVerificationController.acknowledgeVerificationRequestDetailsReceivedDetails == nextRequest)
        #expect(!sessionVerificationController.requestDeviceVerificationCalled)
        #expect(!sessionVerificationController.requestOwnDeviceVerificationCalled)
    }
    
    @Test("A page leaves a request alone that is from somebody else, or that comes while its own verification goes on or in a new page",
          arguments: [(Flow.deviceResponder, true, false), (.userResponder, true, false), (.userInitiator, false, true), (.deviceInitiator, true, true)])
    func otherRequests(flow: Flow, hasFailed: Bool, isFromTheSame: Bool) async throws {
        let verificationState: SessionVerificationScreenStateMachine.State = hasFailed ? .cancelled : .requestingVerification
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: verificationState)
        let senderID = if !isFromTheSame {
            "@eve:matrix.org"
        } else if flow == .deviceInitiator {
            viewModel.context.viewState.ownProfile.id
        } else {
            "@bob:matrix.org"
        }
        let request = requestDetails(from: senderID, flowID: "456")
        
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != verificationState }
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: request))
        try await deferredFailure.fulfill()
        #expect(!sessionVerificationController.acknowledgeVerificationRequestDetailsReceivedInvocations.contains(request))
    }
    
    @Test("A late answer to ending a verification is ignored once another page has started the next one",
          arguments: [true, false], [true, false])
    func lateAnswerOnCoveredPage(isDeclined: Bool, isSuccess: Bool) async throws {
        let (answers, answer) = AsyncStream<Void>.makeStream()
        sessionVerificationController.cancelVerificationClosure = {
            for await _ in answers {
                break
            }
            return isSuccess ? .success(()) : .failure(.failedCancellingVerification)
        }
        sessionVerificationController.declineVerificationClosure = {
            for await _ in answers {
                break
            }
            return isSuccess ? .success(()) : .failure(.failedDecliningVerification)
        }
        let viewModel = makeViewModel(flow: .deviceInitiator,
                                      verificationState: isDeclined ? .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis) : .verificationRequestAccepted)
        
        // Given a page whose verification has ended, without an answer yet
        let deferredEnd = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        if isDeclined {
            viewModel.context.send(viewAction: .decline)
        } else {
            sessionVerificationController.actions.send(.failed)
        }
        sessionVerificationController.actions.send(.cancelled)
        try await deferredEnd.fulfill()
        
        // When the page over it starts the next one
        let deferredStart = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .sasVerificationStarted }
        sessionVerificationController.actions.send(.startedSasVerification)
        try await deferredStart.fulfill()
        
        // Then the late answer cancels nothing
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .sasVerificationStarted }
        answer.yield()
        try await deferredFailure.fulfill()
        #expect(sessionVerificationController.declineVerificationCallsCount == (isDeclined ? 1 : 0))
        #expect(sessionVerificationController.cancelVerificationCallsCount == (isDeclined ? 0 : 1))
    }
    
    @Test("A closed page leaves the next request to the page that opens for it")
    func nextRequestAfterClosing() async throws {
        sessionVerificationController.cancelVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: .userInitiator(userID: "@bob:matrix.org"), verificationState: .verificationRequestAccepted)
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.stop()
        try await deferred.fulfill()
        
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .cancelled }
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: requestDetails))
        sessionVerificationController.actions.send(.startedSasVerification)
        try await deferredFailure.fulfill()
        #expect(!sessionVerificationController.acknowledgeVerificationRequestDetailsCalled)
        #expect(sessionVerificationController.cancelVerificationCallsCount == 1)
        #expect(viewModel.context.viewState.verificationState == .cancelled)
    }
    
    @Test("Cancelling waits until the request was sent, and leaves the SDK alone if it couldn't be", arguments: [true, false])
    func cancellingWhileTheRequestIsSent(isSent: Bool) async throws {
        let (answers, answer) = AsyncStream<Void>.makeStream()
        sessionVerificationController.requestOwnDeviceVerificationClosure = { _ in
            for await _ in answers {
                break
            }
            return isSent ? .success(()) : .failure(.failedRequestingVerification)
        }
        sessionVerificationController.cancelVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: .cancelled)
        viewModel.context.send(viewAction: .witlyTryAgain)
        
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .cancel)
        try await deferredFailure.fulfill()
        #expect(viewModel.context.viewState.verificationState == .cancelling)
        #expect(!sessionVerificationController.cancelVerificationCalled)
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        answer.yield()
        try await deferred.fulfill()
        #expect(sessionVerificationController.cancelVerificationCallsCount == (isSent ? 1 : 0))
    }
    
    @Test("The device that was asked can cancel whenever it waits")
    func cancelButtonWhileWaiting() {
        let emojis = SessionVerificationControllerProxyMock.emojis
        let waiting: [SessionVerificationScreenStateMachine.State] = [.acceptingVerificationRequest, .requestingVerification, .verificationRequestAccepted, .startingSasVerification,
                                                                      .sasVerificationStarted, .acceptingChallenge(emojis: emojis), .decliningChallenge(emojis: emojis), .cancelling]
        for state in waiting {
            #expect(makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: state).context.viewState.witlyShowsCancelButton, "\(state)")
        }
        // These have other buttons.
        for state: SessionVerificationScreenStateMachine.State in [.initial, .showingChallenge(emojis: emojis), .cancelled] {
            #expect(!makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: state).context.viewState.witlyShowsCancelButton, "\(state)")
        }
    }
    
    @Test("A page that waits for the other side has a wheel in place of its buttons, and the emojis keep theirs")
    func wheelWhileWaiting() {
        let emojis = SessionVerificationControllerProxyMock.emojis
        let waiting: [SessionVerificationScreenStateMachine.State] = [.acceptingVerificationRequest, .requestingVerification, .verificationRequestAccepted,
                                                                      .startingSasVerification, .sasVerificationStarted, .cancelling]
        let others: [SessionVerificationScreenStateMachine.State] = [.initial, .showingChallenge(emojis: emojis), .acceptingChallenge(emojis: emojis),
                                                                     .decliningChallenge(emojis: emojis), .verified, .cancelled]
        for flow in [Flow.deviceInitiator, .deviceResponder, .userInitiator, .userResponder] {
            for state in waiting {
                let viewState = makeViewModel(flow: screenFlow(flow), verificationState: state).context.viewState
                #expect(viewState.witlyShowsWheel, "\(flow), \(state)")
                // That page has the back button, see `OnboardingFlowCoordinatorTests`.
                #expect(viewState.witlyShowsCancelButton || flow == .deviceInitiator, "\(flow), \(state)")
            }
            for state in others {
                #expect(!makeViewModel(flow: screenFlow(flow), verificationState: state).context.viewState.witlyShowsWheel, "\(flow), \(state)")
            }
        }
    }
    
    @Test("\"Cancel\" stops the request and closes the sheet", arguments: [Flow.deviceResponder, .userInitiator, .userResponder])
    func cancellingARequest(flow: Flow) async throws {
        sessionVerificationController.requestDeviceVerificationClosure = { .success(()) }
        sessionVerificationController.requestOwnDeviceVerificationClosure = { _ in .success(()) }
        sessionVerificationController.requestUserVerificationClosure = { _ in .success(()) }
        sessionVerificationController.cancelVerificationClosure = { .success(()) }
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .cancelled)
        viewModel.context.send(viewAction: .witlyTryAgain)
        #expect(viewModel.context.viewState.verificationState == .requestingVerification)
        
        let deferredAction = deferFulfillment(viewModel.actions) { $0 == .finished }
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .cancel)
        try await deferredAction.fulfill()
        try await deferred.fulfill()
        #expect(sessionVerificationController.cancelVerificationCallsCount == 1)
    }
    
    @Test("The warning about the emojis stays when a request comes, which \"Try again\" then shows",
          arguments: [Flow.deviceResponder, .userInitiator, .userResponder])
    func nextRequestAfterMismatch(flow: Flow) async throws {
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
        let request = try await receiveRequestAfterMismatch(on: viewModel, flow: flow)
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        
        #expect(viewModel.context.viewState.verificationState == .initial)
        #expect(!viewModel.context.viewState.witlyAsksItself)
        switch viewModel.context.viewState.flow {
        case .deviceResponder(let details), .userResponder(let details):
            #expect(details == request)
        default:
            Issue.record("The page doesn't show the request.")
        }
        #expect(!sessionVerificationController.acceptVerificationRequestCalled)
        #expect(!sessionVerificationController.requestDeviceVerificationCalled)
        #expect(!sessionVerificationController.requestOwnDeviceVerificationCalled)
        #expect(!sessionVerificationController.requestUserVerificationCalled)
    }
    
    @Test("If the request behind the warning has ended or the SDK doesn't take it, \"Try again\" sends a new one", arguments: [true, false])
    func lostRequestAfterMismatch(isTaken: Bool) async throws {
        sessionVerificationController.requestOwnDeviceVerificationClosure = { _ in .success(()) }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
        let deferredAction = deferFailure(viewModel.actions, timeout: .milliseconds(600)) { $0 == .finished }
        
        // The page's first request has been taken before.
        try await receiveRequestAfterMismatch(on: viewModel, flow: .deviceResponder) {
            if !isTaken {
                sessionVerificationController.acknowledgeVerificationRequestDetailsClosure = { _ in .failure(.failedAcknowledgingVerificationRequest) }
            }
        }
        if isTaken {
            sessionVerificationController.actions.send(.cancelled)
        }
        try await deferredAction.fulfill()
        #expect(viewModel.context.viewState.title == "The emoji didn’t match")
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        #expect(viewModel.context.viewState.verificationState == .requestingVerification)
    }
    
    @Test("After a next request from another device of the account, \"Try again\" asks that one")
    func tryAgainAfterNextRequest() async throws {
        sessionVerificationController.requestOwnDeviceVerificationClosure = { _ in .success(()) }
        let viewModel = makeViewModel(flow: .deviceResponder(requestDetails: requestDetails), verificationState: .cancelled)
        let nextRequest = requestDetails(from: viewModel.context.viewState.ownProfile.id, flowID: "456", deviceID: "ANOTHER")
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .initial }
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: nextRequest))
        try await deferred.fulfill()
        sessionVerificationController.acceptVerificationRequestReturnValue = .success(())
        let deferredFailure = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .acceptVerificationRequest)
        sessionVerificationController.actions.send(.cancelled)
        try await deferredFailure.fulfill()
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        try await waitUntil { sessionVerificationController.requestOwnDeviceVerificationCalled }
        #expect(sessionVerificationController.requestOwnDeviceVerificationReceivedInvocations == ["ANOTHER"])
        #expect(!sessionVerificationController.requestDeviceVerificationCalled)
    }
    
    // MARK: - Asking again
    
    @Test("Without an answer the page offers to ask again, and does it only after a tap: it ends the old request, then asks the same as before",
          arguments: [Flow.deviceInitiator, .deviceResponder, .userInitiator, .userResponder])
    func askAgain(flow: Flow) async throws {
        let isForDevice = flow == .deviceInitiator || flow == .deviceResponder
        let patience: Duration = isForDevice ? .seconds(20) : .seconds(60)
        let request = switch flow {
        case .deviceInitiator: "ask the devices"
        case .deviceResponder: "ask CODEMISTAKE"
        case .userInitiator, .userResponder: "ask @bob:matrix.org"
        }
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .cancelled, clock: clock)
        viewModel.context.send(viewAction: .witlyTryAgain)
        #expect(await clock.waitForScheduledSleep() == patience)
        
        clock.advance(by: patience - .seconds(1))
        #expect(clock.hasPendingSleep)
        #expect(!viewModel.context.viewState.witlyOffersToAskAgain)
        viewModel.context.send(viewAction: .witlyAskAgain) // Not offered yet.
        clock.advance(by: .seconds(1))
        try await waitUntil { viewModel.context.viewState.witlyOffersToAskAgain }
        let title = viewModel.context.viewState.title
        try await Task.sleep(for: .milliseconds(100)) // For a request that nobody asked for.
        #expect(calls.list == [request])
        
        viewModel.context.send(viewAction: .witlyAskAgain)
        #expect(!viewModel.context.viewState.witlyOffersToAskAgain, "It goes at once")
        #expect(await clock.waitForScheduledSleep() == patience)
        #expect(calls.list == [request, "cancel", request])
        #expect(viewModel.context.viewState.verificationState == .requestingVerification)
        #expect(viewModel.context.viewState.title == title)
        
        // The SDK says late that the old request has ended.
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .requestingVerification }
        sessionVerificationController.actions.send(.cancelled)
        try await deferredFailure.fulfill()
        
        clock.advance(by: patience)
        try await waitUntil { viewModel.context.viewState.witlyOffersToAskAgain }
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        try await deferred.fulfill()
        #expect(!viewModel.context.viewState.witlyOffersToAskAgain)
        #expect(!sessionVerificationController.approveVerificationCalled, "The emojis still have to be compared")
    }
    
    @Test("An answer in time ends the wait, and nothing is offered")
    func answerBeforeTheOffer() async throws {
        let clock = ManualClock()
        recordCalls()
        let viewModel = makeViewModel(flow: .deviceInitiator, clock: clock)
        viewModel.context.send(viewAction: .requestVerification)
        await clock.waitForScheduledSleep()
        
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        try await waitUntil { !clock.hasPendingSleep }
        #expect(viewModel.context.viewState.verificationState == .verificationRequestAccepted)
        #expect(!viewModel.context.viewState.witlyOffersToAskAgain)
    }
    
    @Test("If the other device answers in the moment of the tap, the verification goes on and nothing new is sent")
    func answerAtTheTap() async throws {
        let calls = recordCalls()
        let viewModel = try await makeViewModelThatOffersToAskAgain()
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        sessionVerificationController.actions.send(.acceptedVerificationRequest) // On its way to the page.
        viewModel.context.send(viewAction: .witlyAskAgain)
        try await deferred.fulfill()
        
        try await waitUntil { sessionVerificationController.startSasVerificationCalled }
        try await Task.sleep(for: .milliseconds(200)) // For a request that would be sent.
        #expect(calls.list == ["ask the devices"])
        #expect(viewModel.context.viewState.verificationState == .verificationRequestAccepted)
    }
    
    @Test("An answer to the request that is being ended starts nothing, and the new one is sent once the old one is over")
    func answerWhileCancelling() async throws {
        let calls = recordCalls()
        let viewModel = try await makeViewModelThatOffersToAskAgain()
        let (answers, answer) = AsyncStream<Void>.makeStream()
        sessionVerificationController.cancelVerificationClosure = {
            calls.list.append("cancel")
            for await _ in answers {
                break
            }
            return .success(())
        }
        
        viewModel.context.send(viewAction: .witlyAskAgain)
        try await waitUntil { calls.list.last == "cancel" }
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .requestingVerification }
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        sessionVerificationController.actions.send(.startedSasVerification)
        // One for the request, and one for the emojis that were about to come.
        sessionVerificationController.actions.send(.cancelled)
        sessionVerificationController.actions.send(.cancelled)
        try await deferredFailure.fulfill()
        #expect(calls.list == ["ask the devices", "cancel"], "It waits until the old one is over")
        #expect(!sessionVerificationController.startSasVerificationCalled)
        
        answer.yield()
        try await waitUntil { calls.list == ["ask the devices", "cancel", "ask the devices"] }
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        try await deferred.fulfill()
    }
    
    @Test("A quick second tap sends nothing")
    func askAgainTwice() async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelThatOffersToAskAgain(clock: clock)
        
        viewModel.context.send(viewAction: .witlyAskAgain)
        viewModel.context.send(viewAction: .witlyAskAgain)
        await clock.waitForScheduledSleep()
        viewModel.context.send(viewAction: .witlyAskAgain)
        
        try await Task.sleep(for: .milliseconds(200)) // For a second one.
        #expect(calls.list == ["ask the devices", "cancel", "ask the devices"])
    }
    
    @Test("A page that is closed while it asks again leaves no request open", arguments: [true, false])
    func closingWhileAskingAgain(isCancelling: Bool) async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelThatOffersToAskAgain(clock: clock)
        let (answers, answer) = AsyncStream<Void>.makeStream()
        if isCancelling {
            sessionVerificationController.cancelVerificationClosure = {
                calls.list.append("cancel")
                for await _ in answers {
                    break
                }
                return .success(())
            }
        } else {
            sessionVerificationController.requestDeviceVerificationClosure = {
                calls.list.append("ask the devices")
                for await _ in answers {
                    break
                }
                return .success(())
            }
        }
        
        viewModel.context.send(viewAction: .witlyAskAgain)
        try await waitUntil { calls.list.count == (isCancelling ? 2 : 3) }
        viewModel.stop()
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        answer.yield()
        try await deferred.fulfill()
        
        try await Task.sleep(for: .milliseconds(200)) // For a request that would stay open.
        #expect(calls.list == (isCancelling ? ["ask the devices", "cancel"] : ["ask the devices", "cancel", "ask the devices", "cancel"]))
        #expect(!clock.hasPendingSleep)
    }
    
    @Test("If the old request can't be ended or the new one can't be sent, the page says that it didn't work", arguments: [true, false])
    func askAgainFailure(isCancelling: Bool) async throws {
        let calls = recordCalls()
        let viewModel = try await makeViewModelThatOffersToAskAgain()
        if isCancelling {
            sessionVerificationController.cancelVerificationClosure = {
                calls.list.append("cancel")
                return .failure(.failedCancellingVerification)
            }
        } else {
            sessionVerificationController.requestDeviceVerificationClosure = {
                calls.list.append("ask the devices")
                return .failure(.failedRequestingVerification)
            }
        }
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .witlyAskAgain)
        try await deferred.fulfill()
        #expect(viewModel.context.viewState.title == "That didn’t work")
        #expect(calls.list == (isCancelling ? ["ask the devices", "cancel"] : ["ask the devices", "cancel", "ask the devices"]))
    }
    
    @Test("After a cancel that couldn't be sent, \"Try again\" sends it first, as the other device still has the old request", arguments: [true, false])
    func tryAgainAfterUnsentCancel(isSentAtOnce: Bool) async throws {
        let calls = recordCalls()
        let viewModel = try await makeViewModelThatOffersToAskAgain()
        let failures = isSentAtOnce ? 1 : 2
        sessionVerificationController.cancelVerificationClosure = {
            calls.list.append("cancel")
            return calls.list.count { $0 == "cancel" } > failures ? .success(()) : .failure(.failedCancellingVerification)
        }
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .witlyAskAgain)
        try await deferred.fulfill()
        
        if !isSentAtOnce {
            let deferredAgain = deferFulfillment(viewModel.context.$viewState,
                                                 keyPath: \.verificationState,
                                                 transitionValues: [.cancelled, .initial, .requestingVerification, .cancelled])
            viewModel.context.send(viewAction: .witlyTryAgain)
            try await deferredAgain.fulfill()
            #expect(calls.list == ["ask the devices", "cancel", "cancel"], "Without it nothing new is sent")
        }
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        try await waitUntil { calls.list.last == "ask the devices" && calls.list.count > 2 }
        #expect(calls.list == ["ask the devices", "cancel"] + (isSentAtOnce ? [] : ["cancel"]) + ["cancel", "ask the devices"])
        
        let deferredAnswer = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        try await deferredAnswer.fulfill()
    }
    
    // MARK: - After a failed try
    
    @Test("A moment after a failed try the page ends what is left of it, so that the next one works from either device",
          arguments: [Flow.deviceInitiator, .deviceResponder])
    func failedTryIsEnded(flow: Flow) async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelWithFailedTry(flow: flow, clock: clock)
        
        #expect(await clock.waitForScheduledSleep() == .seconds(1))
        #expect(calls.list.isEmpty)
        clock.advance(by: .seconds(1))
        try await waitUntil { calls.list == ["cancel"] }
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        let request = flow == .deviceInitiator ? "ask the devices" : "ask CODEMISTAKE"
        try await waitUntil { calls.list.count > 1 }
        #expect(calls.list == ["cancel", request], "It is ended only once")
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        sessionVerificationController.actions.send(.acceptedVerificationRequest)
        try await deferred.fulfill()
    }
    
    @Test("\"Try again\" right after a failed try first ends what is left of it, also if the other device can't be told", arguments: [true, false])
    func tryAgainAtOnce(isSent: Bool) async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelWithFailedTry(flow: .deviceInitiator, clock: clock)
        let (answers, answer) = AsyncStream<Void>.makeStream()
        sessionVerificationController.cancelVerificationClosure = {
            calls.list.append("cancel")
            for await _ in answers {
                break
            }
            return isSent ? .success(()) : .failure(.failedCancellingVerification)
        }
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        try await waitUntil { calls.list == ["cancel"] }
        // What the SDK says now is about the failed try.
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.verificationState != .requestingVerification }
        sessionVerificationController.actions.send(.cancelled)
        try await deferredFailure.fulfill()
        #expect(calls.list == ["cancel"], "Nothing new is sent before")
        
        answer.yield()
        try await waitUntil { calls.list.count > 1 }
        #expect(calls.list == ["cancel", "ask the devices"])
        #expect(viewModel.context.viewState.verificationState == .requestingVerification)
    }
    
    @Test("A page that is closed right after a failed try ends what is left of it at once, and sends nothing new", arguments: [true, false])
    func closingAfterFailedTry(isTryingAgain: Bool) async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelWithFailedTry(flow: .deviceInitiator, clock: clock)
        
        if isTryingAgain {
            viewModel.context.send(viewAction: .witlyTryAgain)
        }
        viewModel.stop()
        
        // The second one is for the new try, which the page can't know to be unsent yet.
        let expectedCalls = isTryingAgain ? ["cancel", "cancel"] : ["cancel"]
        try await waitUntil { calls.list.count == expectedCalls.count }
        try await Task.sleep(for: .milliseconds(200)) // For a request that would stay open.
        #expect(calls.list == expectedCalls)
        #expect(!clock.hasPendingSleep)
    }
    
    @Test("A request that comes right after a failed try is taken once nothing is left of that, and never ended with it")
    func nextRequestAfterFailedTry() async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        sessionVerificationController.acknowledgeVerificationRequestDetailsClosure = { details in
            calls.list.append("take \(details.flowID)")
            return .success(())
        }
        let viewModel = try await makeViewModelWithFailedTry(flow: .deviceResponder, clock: clock)
        let request = requestDetails(from: viewModel.context.viewState.ownProfile.id, flowID: "456")
        
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: request))
        
        try await waitUntil { calls.list.last == "take 456" }
        #expect(calls.list == ["take 123", "cancel", "take 456"])
        #expect(!clock.hasPendingSleep)
    }
    
    @Test("The page of a new device leaves the next request to the page that opens for it, also right after a failed try")
    func nextRequestOverFailedTry() async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelWithFailedTry(flow: .deviceInitiator, clock: clock)
        await clock.waitForScheduledSleep()
        
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: requestDetails(from: viewModel.context.viewState.ownProfile.id, flowID: "456")))
        
        try await waitUntil { !clock.hasPendingSleep }
        try await Task.sleep(for: .milliseconds(200)) // For a cancel that would end the new one.
        #expect(calls.list.isEmpty)
    }
    
    @Test("A failed try with another person sends nothing more into the chat", arguments: [Flow.userInitiator, .userResponder])
    func failedTryWithPerson(flow: Flow) async throws {
        let clock = ManualClock()
        let calls = recordCalls()
        let viewModel = try await makeViewModelWithFailedTry(flow: flow, clock: clock)
        
        viewModel.context.send(viewAction: .witlyTryAgain)
        try await waitUntil { !calls.list.isEmpty }
        #expect(calls.list == ["ask @bob:matrix.org"])
    }
    
    // MARK: - Words
    
    @Test("The sentence over \"Ask again\" speaks of the other device, or of the person by name",
          arguments: [Flow.deviceInitiator, .deviceResponder, .userInitiator, .userResponder], ["Priya", nil] as [String?])
    func askAgainWords(flow: Flow, name: String?) async throws {
        let person = UserProfile(userID: "@bob:matrix.org", displayName: name)
        let clientProxy = ClientProxyMock(.init())
        clientProxy.profileForReturnValue = .success(person)
        let details = SessionVerificationRequestDetails(senderProfile: person, flowID: "123", deviceID: "CODEMISTAKE", deviceDisplayName: nil, firstSeenDate: .init(timeIntervalSince1970: 0))
        let screenFlow: SessionVerificationScreenFlow = switch flow {
        case .deviceInitiator: .deviceInitiator
        case .deviceResponder: .deviceResponder(requestDetails: details)
        case .userInitiator: .userInitiator(userID: person.id)
        case .userResponder: .userResponder(requestDetails: details)
        }
        let viewModel = makeViewModel(flow: screenFlow, verificationState: .requestingVerification, clientProxy: clientProxy)
        
        let message = if flow == .deviceInitiator || flow == .deviceResponder {
            "Nothing there? Unlock your other device and open Witly. If it still doesn’t show, ask again."
        } else {
            "Nothing there for \(name ?? "them")? Ask them to open Witly. If it still doesn’t show, ask again."
        }
        try await waitUntil { viewModel.context.viewState.witlyAskAgainMessage == message }
    }
    
    // MARK: - Private
    
    /// What was asked of the SDK, in order.
    private final class Calls {
        var list: [String] = []
    }
    
    /// Lets each call succeed without an answer from the other side.
    @discardableResult
    private func recordCalls() -> Calls {
        let calls = Calls()
        sessionVerificationController.requestDeviceVerificationClosure = {
            calls.list.append("ask the devices")
            return .success(())
        }
        sessionVerificationController.requestOwnDeviceVerificationClosure = { deviceID in
            calls.list.append("ask \(deviceID)")
            return .success(())
        }
        sessionVerificationController.requestUserVerificationClosure = { userID in
            calls.list.append("ask \(userID)")
            return .success(())
        }
        sessionVerificationController.cancelVerificationClosure = {
            calls.list.append("cancel")
            return .success(())
        }
        sessionVerificationController.startSasVerificationClosure = { .success(()) }
        return calls
    }
    
    /// A page that has asked the other devices once and waited in vain.
    private func makeViewModelThatOffersToAskAgain(clock: ManualClock = ManualClock()) async throws -> SessionVerificationScreenViewModel {
        let viewModel = makeViewModel(flow: .deviceInitiator, clock: clock)
        viewModel.context.send(viewAction: .requestVerification)
        await clock.waitForScheduledSleep()
        clock.advance(by: .seconds(20))
        try await waitUntil { viewModel.context.viewState.witlyOffersToAskAgain }
        return viewModel
    }
    
    /// A page whose check the SDK has cancelled right after the other side had accepted it.
    private func makeViewModelWithFailedTry(flow: Flow, clock: ManualClock) async throws -> SessionVerificationScreenViewModel {
        let viewModel = makeViewModel(flow: screenFlow(flow), verificationState: .verificationRequestAccepted, clock: clock)
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        sessionVerificationController.actions.send(.cancelled)
        try await deferred.fulfill()
        return viewModel
    }
    
    /// Taps that the emojis don't match, and expects that the warning stays when the next request comes.
    @discardableResult
    private func receiveRequestAfterMismatch(on viewModel: SessionVerificationScreenViewModel,
                                             flow: Flow,
                                             beforeRequest: () -> Void = { }) async throws -> SessionVerificationRequestDetails {
        sessionVerificationController.declineVerificationClosure = { .success(()) }
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .decline)
        try await deferred.fulfill()
        #expect(viewModel.context.viewState.title == "The emoji didn’t match")
        beforeRequest()
        
        let request = requestDetails(from: flow == .deviceResponder ? viewModel.context.viewState.ownProfile.id : "@bob:matrix.org", flowID: "456")
        let deferredFailure = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.title != "The emoji didn’t match" }
        sessionVerificationController.actions.send(.receivedVerificationRequest(details: request))
        try await deferredFailure.fulfill()
        #expect(sessionVerificationController.acknowledgeVerificationRequestDetailsReceivedDetails == request)
        return request
    }
    
    enum Flow {
        case deviceInitiator, deviceResponder, userInitiator, userResponder
    }
    
    private func screenFlow(_ flow: Flow) -> SessionVerificationScreenFlow {
        switch flow {
        case .deviceInitiator: .deviceInitiator
        case .deviceResponder: .deviceResponder(requestDetails: requestDetails)
        case .userInitiator: .userInitiator(userID: "@bob:matrix.org")
        case .userResponder: .userResponder(requestDetails: requestDetails)
        }
    }
    
    private func requestDetails(from senderID: String, flowID: String, deviceID: String = "CODEMISTAKE") -> SessionVerificationRequestDetails {
        .init(senderProfile: UserProfile(userID: senderID),
              flowID: flowID,
              deviceID: deviceID,
              deviceDisplayName: nil,
              firstSeenDate: .init(timeIntervalSince1970: 0))
    }
    
    private var requestDetails: SessionVerificationRequestDetails {
        .init(senderProfile: UserProfile(userID: "@bob:matrix.org"),
              flowID: "123",
              deviceID: "CODEMISTAKE",
              deviceDisplayName: nil,
              firstSeenDate: .init(timeIntervalSince1970: 0))
    }
    
    private func makeViewModel(flow: SessionVerificationScreenFlow,
                               verificationState: SessionVerificationScreenStateMachine.State = .initial,
                               clientProxy: ClientProxyMock = ClientProxyMock(.init()),
                               clock: any Clock<Duration> = ContinuousClock()) -> SessionVerificationScreenViewModel {
        SessionVerificationScreenViewModel(sessionVerificationControllerProxy: sessionVerificationController,
                                           flow: flow,
                                           userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                           verificationState: verificationState,
                                           witlyClock: clock)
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
