//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias SessionVerificationViewModelType = StateStoreViewModel<SessionVerificationScreenViewState, SessionVerificationScreenViewAction>

class SessionVerificationScreenViewModel: SessionVerificationViewModelType, SessionVerificationScreenViewModelProtocol {
    private let sessionVerificationControllerProxy: SessionVerificationControllerProxyProtocol
    /// WITLY SEAM (emoji check): changes with the next request.
    private var flow: SessionVerificationScreenFlow {
        didSet { state.flow = flow }
    }
    
    private var stateMachine: SessionVerificationScreenStateMachine
    
    /// WITLY SEAM (emoji check): whether the SDK took the request that this page shows. Until then it may still hold another one.
    private var witlyAcknowledgement: Task<Bool, Never>?
    /// WITLY SEAM (emoji check): counts the checks on this page, as the SDK's answer about an earlier one may still arrive during the next.
    private var witlyCheck = 0
    /// WITLY SEAM (emoji check): whether this page's own request was sent. The SDK can only cancel it after that.
    private var witlyRequest: Task<Bool, Never>?
    /// WITLY SEAM (emoji check): what the page shows after the next tap, as a warning about the emojis stays until then.
    private var witlyNextFlow: SessionVerificationScreenFlow?
    /// WITLY SEAM (emoji check): until the page offers to ask again.
    private var witlyPatience: Task<Void, Never>?
    /// WITLY SEAM (emoji check): whether an old request is being cancelled before a new one is sent. What the SDK says until then is about the
    /// old one, also a second "cancelled", which comes if the emojis were about to.
    private var witlyIsEndingRequest = false
    /// WITLY SEAM (emoji check): whether the SDK still has to say that the request that "Ask again" ended is cancelled. That can come later.
    private var witlyAwaitsCancelled = false
    /// WITLY SEAM (emoji check): whether the other device may not know that the last request is over. It would cancel the next one too.
    private var witlyHasUnsentCancel = false
    /// WITLY SEAM (emoji check): whether the SDK may still have something open of the check that failed. It would cancel the next one too.
    private var witlyMayHaveLeftover = false
    /// WITLY SEAM (emoji check): ends that a moment after the failure.
    private var witlyCleanUp: Task<Void, Never>?
    private let witlyClock: any Clock<Duration>
    
    private var actionsSubject: PassthroughSubject<SessionVerificationScreenViewModelAction, Never> = .init()
    
    var actions: AnyPublisher<SessionVerificationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(sessionVerificationControllerProxy: SessionVerificationControllerProxyProtocol,
         flow: SessionVerificationScreenFlow,
         userSession: UserSessionProtocol,
         verificationState: SessionVerificationScreenStateMachine.State = .initial,
         witlyClock: any Clock<Duration> = ContinuousClock()) { // WITLY SEAM (emoji check)
        self.sessionVerificationControllerProxy = sessionVerificationControllerProxy
        self.witlyClock = witlyClock
        self.flow = flow
        
        stateMachine = SessionVerificationScreenStateMachine(state: verificationState)
        
        super.init(initialViewState: .init(flow: flow,
                                           learnMoreURL: userSession.userSettings.app.encryptionURL,
                                           ownProfile: userSession.clientProxy.userProfilePublisher.value,
                                           verificationState: verificationState),
                   mediaProvider: userSession.mediaProvider)
        
        setupStateMachine()
        
        sessionVerificationControllerProxy.actions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] callback in
                guard let self, !self.witlyIsAboutEndedRequest(callback) else { return } // WITLY SEAM (emoji check)
                
                switch callback {
                case .receivedVerificationRequest(let details):
                    // Incoming verification requests are handled on the higher levels
                    self.witlyTakeNextRequest(details) // WITLY SEAM (emoji check): except while this page is in their way.
                case .acceptedVerificationRequest:
                    self.stateMachine.processEvent(.didAcceptVerificationRequest)
                case .startedSasVerification:
                    self.stateMachine.processEvent(.didStartSasVerification)
                case .receivedVerificationData(let emojis):
                    guard self.stateMachine.state == .sasVerificationStarted else {
                        MXLog.warning("Callbacks: Ignoring receivedVerificationData due to invalid state.")
                        return
                    }
                    
                    self.stateMachine.processEvent(.didReceiveChallenge(emojis: emojis))
                case .finished:
                    self.stateMachine.processEvent(.didAcceptChallenge)
                case .cancelled:
                    self.witlyNextFlow = nil // WITLY SEAM (emoji check): the SDK holds that request by now, so it is the one that ended.
                    self.witlyCleanUpIfNeeded() // WITLY SEAM (emoji check)
                    self.stateMachine.processEvent(.didCancel)
                case .failed:
                    self.stateMachine.processEvent(.didFail)
                }
            }
            .store(in: &cancellables)
        
        userSession.clientProxy.userProfilePublisher
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.ownProfile, on: self)
            .store(in: &cancellables)
        
        switch flow {
        case .deviceResponder(let details), .userResponder(let details):
            witlyAcknowledge(details) // WITLY SEAM (emoji check)
        case .userInitiator(let userID): // WITLY SEAM (emoji check): for the title while the page waits.
            Task { [weak self] in
                guard case .success(let profile) = await userSession.clientProxy.profile(for: userID) else { return }
                self?.state.witlyPersonName = profile.displayName
            }
        default:
            break
        }
    }
    
    override func process(viewAction: SessionVerificationScreenViewAction) {
        switch viewAction {
        case .acceptVerificationRequest:
            stateMachine.processEvent(.acceptVerificationRequest)
        case .ignoreVerificationRequest:
            actionsSubject.send(.finished)
        case .requestVerification:
            stateMachine.processEvent(.requestVerification)
        case .restart:
            stateMachine.processEvent(.restart)
        case .witlyTryAgain: // WITLY SEAM (emoji check)
            witlyTryAgain()
        case .witlyAskAgain: // WITLY SEAM (emoji check)
            witlyAskAgain()
        case .accept:
            stateMachine.processEvent(.acceptChallenge)
        case .decline:
            stateMachine.processEvent(.declineChallenge)
        case .cancel:
            stateMachine.processEvent(.cancel)
            actionsSubject.send(.finished)
        case .done:
            actionsSubject.send(.finished)
        }
    }
    
    func stop() {
        // WITLY SEAM (emoji check): what the SDK says from now on is for another page. The answer to the cancel below comes directly.
        cancellables.removeAll()
        if witlyMayHaveLeftover {
            Task { await witlyFinishCleanUp() } // Not later, as the next page may have begun a check by then.
        }
        
        switch stateMachine.state {
        case .initial, .verified, .cancelled: // non-cancellable states
            return
        default:
            stateMachine.processEvent(.cancel)
        }
    }
    
    // MARK: - Private
    
    private func setupStateMachine() {
        stateMachine.addTransitionHandler { [weak self] context in
            guard let self else { return }
            
            state.verificationState = context.toState
            if context.toState != .requestingVerification { // WITLY SEAM (emoji check): an answer, or the end.
                witlyPatience?.cancel()
                state.witlyOffersToAskAgain = false
            }
            
            switch (context.fromState, context.event, context.toState) {
            case (.initial, .acceptVerificationRequest, .acceptingVerificationRequest):
                acceptVerificationRequest()
            case (.initial, .requestVerification, .requestingVerification):
                state.witlyAsksItself = true // WITLY SEAM (emoji check)
                witlyRequest = Task { [check = witlyCheck] in // WITLY SEAM (emoji check): the result too.
                    if self.witlyCleanUp != nil {
                        await self.witlyFinishCleanUp()
                        // The page may have been closed meanwhile.
                        guard check == self.witlyCheck, self.stateMachine.state == .requestingVerification else { return true }
                    }
                    if self.witlyHasUnsentCancel, await !self.witlyEndRequest(of: check) { return false }
                    return await self.witlySendRequest(of: check)
                }
            case (.acceptingVerificationRequest, .didAcceptVerificationRequest, .verificationRequestAccepted),
                 (.requestingVerification, .didAcceptVerificationRequest, .verificationRequestAccepted):
                // Either side may start the SAS verification, the SDK resolves the conflict if both do.
                startSasVerification()
            case (_, .restart, _): // WITLY SEAM (emoji check)
                witlyCheck += 1
                witlyRequest = nil
                witlyAwaitsCancelled = false
                state.witlyAsksItself = false
                state.witlyEmojisDiffer = false
            case (_, .didStartSasVerification, _): // WITLY SEAM (emoji check): new emojis come, also if a page over this one asked for them.
                state.witlyEmojisDiffer = false
            case (.showingChallenge, .acceptChallenge, .acceptingChallenge):
                state.witlyEmojisDiffer = false // WITLY SEAM (emoji check)
                acceptChallenge()
            case (.showingChallenge, .declineChallenge, .decliningChallenge):
                state.witlyEmojisDiffer = true // WITLY SEAM (emoji check)
                declineChallenge()
            case (_, .cancel, .cancelling),
                 (_, .didFail, .cancelling): // WITLY SEAM (emoji check): so that the other device doesn't wait either.
                cancelVerification()
            case (_, _, .verified):
                actionsSubject.send(.finished)
            case (.initial, _, .cancelled):
                switch flow {
                case .deviceResponder, .userResponder:
                    actionsSubject.send(.finished)
                default:
                    break
                }
            default:
                break
            }
        }
        
        stateMachine.addErrorHandler { context in
            MXLog.error("Failed transition with context: \(context)")
        }
    }
    
    private func acceptVerificationRequest() {
        Task { [check = witlyCheck] in // WITLY SEAM (emoji check)
            guard flow.isResponder else {
                fatalError("Incorrect API usage.")
            }
            
            // WITLY SEAM (emoji check): the SDK accepts the request it holds, whichever this page shows.
            guard await witlyAcknowledgement?.value == true else { return }
            // The page may have been closed meanwhile.
            guard check == witlyCheck, stateMachine.state == .acceptingVerificationRequest else { return }
            
            switch await sessionVerificationControllerProxy.acceptVerificationRequest() {
            case .success:
                // Need to wait for the callback from the remote
                break
            case .failure:
                witlyProcess(.didFail, of: check)
            }
        }
    }
    
    private func requestVerification() async -> Result<Void, SessionVerificationControllerProxyError> {
        switch flow {
        case .deviceInitiator:
            return await sessionVerificationControllerProxy.requestDeviceVerification()
        case .userInitiator(let userID):
            return await sessionVerificationControllerProxy.requestUserVerification(userID)
        // WITLY SEAM (emoji check): the two below, for "Try again" on the device that was asked. The other one can't be told to ask again.
        case .deviceResponder(let details):
            // Only that device. With a second confirmed one, a request to the account's devices would leave out the new one.
            return await sessionVerificationControllerProxy.requestOwnDeviceVerification(details.deviceID)
        case .userResponder(let details):
            return await sessionVerificationControllerProxy.requestUserVerification(details.senderProfile.id)
        }
    }
    
    private func cancelVerification() {
        Task { [check = witlyCheck, request = witlyRequest] in // WITLY SEAM (emoji check)
            // Until a request was sent, the SDK would cancel the one before it. One that couldn't be sent isn't held by the SDK.
            guard await request?.value != false else { return }
            
            let result = await sessionVerificationControllerProxy.cancelVerification()
            // The SDK may have said so before, and this page may be under another one that has begun a new check since.
            guard stateMachine.state == .cancelling else { return }
            
            switch result {
            case .success:
                witlyProcess(.didCancel, of: check)
            case .failure:
                witlyProcess(.didFail, of: check)
            }
        }
    }
    
    private func startSasVerification() {
        Task { [check = witlyCheck] in // WITLY SEAM (emoji check)
            switch await sessionVerificationControllerProxy.startSasVerification() {
            case .success:
                // Need to wait for the callback from the remote
                break
            case .failure:
                witlyProcess(.didFail, of: check)
            }
        }
    }
    
    private func acceptChallenge() {
        Task { [check = witlyCheck] in // WITLY SEAM (emoji check)
            switch await sessionVerificationControllerProxy.approveVerification() {
            case .success:
                // Need to wait for the callback from the remote
                break
            case .failure:
                witlyProcess(.didFail, of: check)
            }
        }
    }
    
    private func declineChallenge() {
        Task { [check = witlyCheck] in // WITLY SEAM (emoji check)
            let result = await sessionVerificationControllerProxy.declineVerification()
            guard case .decliningChallenge = stateMachine.state else { return } // As in `cancelVerification()`.
            
            switch result {
            case .success:
                witlyProcess(.didCancel, of: check)
            case .failure:
                witlyProcess(.didFail, of: check)
            }
        }
    }
    
    // MARK: - WITLY SEAM (emoji check)
    
    /// What the SDK answered, unless the page shows another check by now.
    private func witlyProcess(_ event: SessionVerificationScreenStateMachine.Event, of check: Int) {
        guard check == witlyCheck else {
            MXLog.info("Ignoring `\(event)`, which is about an earlier verification.")
            return
        }
        stateMachine.processEvent(event)
    }
    
    /// Closes the page if the SDK doesn't take the request.
    private func witlyAcknowledge(_ details: SessionVerificationRequestDetails) {
        witlyAcknowledgement = Task {
            await witlyFinishCleanUp() // The SDK can only end the request it holds, which is still the one before.
            
            switch await sessionVerificationControllerProxy.acknowledgeVerificationRequest(details: details) {
            case .success:
                return true
            case .failure where witlyNextFlow != nil:
                witlyNextFlow = nil // The page still shows the warning, and "Try again" sends a request.
                return false
            case .failure:
                // Back to the start first, or closing the page would cancel the other request.
                if stateMachine.state == .acceptingVerificationRequest {
                    stateMachine.processEvent(.didFail)
                }
                actionsSubject.send(.finished)
                return false
            }
        }
    }
    
    /// Ends what the SDK may still have open of a check with an own device that it cancelled before the emojis came.
    ///
    /// If the other device answers in the moment in which its request is ended, the SDK keeps that answer as a check of its own. It cancels
    /// the next one because of it, and can then keep the answer to that one, so each try would fail until the app starts again.
    private func witlyCleanUpIfNeeded() {
        switch flow {
        case .deviceInitiator, .deviceResponder: break
        case .userInitiator, .userResponder: return // Each cancel is a message in the chat.
        }
        switch stateMachine.state {
        case .requestingVerification, .acceptingVerificationRequest, .verificationRequestAccepted, .sasVerificationStarted: break
        default: return
        }
        
        witlyMayHaveLeftover = true
        witlyCleanUp = Task { [weak self, witlyClock] in
            // The other device's answer may still be on its way.
            try? await witlyClock.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.witlyEndLeftover()
        }
    }
    
    /// Returns once nothing is left of the failed check, without waiting for the moment after it.
    private func witlyFinishCleanUp() async {
        if witlyMayHaveLeftover {
            witlyCleanUp?.cancel()
        }
        await witlyCleanUp?.value
        await witlyEndLeftover()
    }
    
    private func witlyEndLeftover() async {
        guard witlyMayHaveLeftover else { return }
        
        witlyMayHaveLeftover = false
        witlyIsEndingRequest = true
        defer { witlyIsEndingRequest = false }
        // The SDK ends it on this device first. So if the other one can't be told, the next request is still worth a try.
        _ = await sessionVerificationControllerProxy.cancelVerification()
    }
    
    /// Sends a request of its own, also on the device that was asked before. Nothing of the failed check is used again.
    private func witlyTryAgain() {
        guard stateMachine.state == .cancelled else { return }
        
        if witlyNextFlow != nil {
            witlyShowNextRequest() // The other device was faster, and the SDK would cancel both requests.
            return
        }
        
        stateMachine.processEvent(.restart)
        stateMachine.processEvent(.requestVerification)
    }
    
    /// Asks the same devices or the same person once more, as the first request can get lost on a device that doesn't know this one yet.
    /// Only after a tap. The page goes on waiting, and a second tap does nothing, as the button is gone until this request is old too.
    private func witlyAskAgain() {
        guard state.witlyOffersToAskAgain else { return }
        
        state.witlyOffersToAskAgain = false
        witlyRequest = Task { [check = witlyCheck] in
            // The other device may have answered in this moment, or the page was closed. The request is still open then.
            guard check == witlyCheck, stateMachine.state == .requestingVerification else { return true }
            
            witlyAwaitsCancelled = true
            guard await witlyEndRequest(of: check) else { return false }
            return await witlySendRequest(of: check)
        }
    }
    
    /// Ends the request that the SDK holds, also for the other device, as two open ones cancel each other. Returns whether a new one can be sent.
    private func witlyEndRequest(of check: Int) async -> Bool {
        witlyIsEndingRequest = true
        defer { witlyIsEndingRequest = false }
        
        guard case .success = await sessionVerificationControllerProxy.cancelVerification() else {
            witlyHasUnsentCancel = true
            witlyProcess(.didFail, of: check)
            return false
        }
        witlyHasUnsentCancel = false
        
        guard check == witlyCheck, stateMachine.state == .requestingVerification else {
            witlyProcess(.didCancel, of: check) // The page was closed.
            return false
        }
        return true
    }
    
    /// Returns whether the request was sent.
    private func witlySendRequest(of check: Int) async -> Bool {
        switch await requestVerification() {
        case .success:
            // Need to wait for the callback from the remote
            witlyWaitForAnswer(to: check)
            return true
        case .failure:
            witlyProcess(.didFail, of: check)
            return false
        }
    }
    
    /// Offers to ask again if nobody has answered after a while.
    private func witlyWaitForAnswer(to check: Int) {
        guard check == witlyCheck, stateMachine.state == .requestingVerification else { return }
        
        let patience: Duration = switch flow {
        case .deviceInitiator, .deviceResponder: .seconds(20)
        case .userInitiator, .userResponder: .seconds(60) // Somebody else has to notice it first.
        }
        witlyPatience?.cancel()
        witlyPatience = Task { [weak self, witlyClock] in
            try? await witlyClock.sleep(for: patience)
            guard !Task.isCancelled else { return }
            self?.state.witlyOffersToAskAgain = true
        }
    }
    
    /// Whether the SDK speaks of a request that was ended for a new one. It doesn't say which one it means, but it says "cancelled" last.
    private func witlyIsAboutEndedRequest(_ callback: SessionVerificationControllerProxyAction) -> Bool {
        guard witlyIsEndingRequest || witlyAwaitsCancelled else { return false }
        
        switch callback {
        case .receivedVerificationRequest:
            return false
        case .cancelled:
            witlyAwaitsCancelled = false
            return true
        default:
            return true
        }
    }
    
    /// After a failed check both devices say so, and "Try again" on one sends a request to the other. There this page is in the way of a
    /// new one, so it shows the request itself. Otherwise it would stay open unseen, and the SDK cancels two requests at once.
    ///
    /// The warning that the emojis didn't match stays until somebody taps, or another device could take it away before it was read.
    private func witlyTakeNextRequest(_ details: SessionVerificationRequestDetails) {
        guard stateMachine.state == .cancelled else { return }
        
        let sender = details.senderProfile.id
        switch flow {
        case .deviceInitiator:
            // One of the first pages, so a new page opens over it as a sheet. The SDK holds that one's request next.
            if witlyMayHaveLeftover {
                witlyMayHaveLeftover = false
                witlyCleanUp?.cancel()
            }
            return
        case .deviceResponder where sender == state.ownProfile.id:
            witlyNextFlow = .deviceResponder(requestDetails: details)
        case .userInitiator(let userID) where sender == userID:
            witlyNextFlow = .userResponder(requestDetails: details)
        case .userResponder(let earlier) where sender == earlier.senderProfile.id:
            witlyNextFlow = .userResponder(requestDetails: details)
        default:
            return
        }
        
        witlyAcknowledge(details)
        if !state.witlyEmojisDiffer {
            witlyShowNextRequest()
        }
    }
    
    private func witlyShowNextRequest() {
        guard let nextFlow = witlyNextFlow else { return }
        
        witlyNextFlow = nil
        witlyHasUnsentCancel = false // The SDK holds the new one.
        flow = nextFlow
        stateMachine.processEvent(.restart)
    }
}
