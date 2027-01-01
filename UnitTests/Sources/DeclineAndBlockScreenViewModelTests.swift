//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import Testing

@MainActor
struct DeclineAndBlockScreenViewModelTests {
    var viewModel: DeclineAndBlockScreenViewModelProtocol
    var clientProxy: ClientProxyMock
    
    var context: DeclineAndBlockScreenViewModelType.Context {
        viewModel.context
    }
    
    init() {
        clientProxy = ClientProxyMock(.init())
        viewModel = DeclineAndBlockScreenViewModel(userID: "@alice:matrix.org",
                                                   roomID: "!room:matrix.org",
                                                   clientProxy: clientProxy,
                                                   userIndicatorController: UserIndicatorControllerMock())
    }
    
    @Test
    func initialState() {
        #expect(!context.viewState.isDeclineDisabled)
        #expect(!context.shouldReport)
        #expect(context.shouldBlockUser)
    }
    
    @Test
    mutating func declineDisabled() {
        context.shouldBlockUser = false
        #expect(context.viewState.isDeclineDisabled)
        #expect(!context.shouldReport)
        #expect(!context.shouldBlockUser)
        context.shouldReport = true
        // Should report set to `true` always requires a non empty reason
        #expect(context.viewState.isDeclineDisabled)
        context.reportReason = "Test reason"
        #expect(!context.viewState.isDeclineDisabled)
    }
    
    @Test
    mutating func declineBlockAndReport() async throws {
        let reason = "Test reason"
        clientProxy.roomForIdentifierClosure = { id in
            #expect(id == "!room:matrix.org")
            let roomProxyMock = InvitedRoomProxyMock(.init(id: id))
            roomProxyMock.rejectInvitationReturnValue = .success(())
            return .invited(InvitedRoomProxyMock(.init(id: id)))
        }
        clientProxy.reportRoomForIdentifierReasonClosure = { id, reasonValue in
            #expect(id == "!room:matrix.org")
            #expect(reasonValue == reason)
            return .success(())
        }
        clientProxy.ignoreUserClosure = { userId in
            #expect(userId == "@alice:matrix.org")
            return .success(())
        }
        
        context.shouldReport = true
        context.reportReason = reason
        
        let deferredAction = deferFulfillment(viewModel.actionsPublisher) { action in
            action == .dismiss(hasDeclined: true)
        }
        context.send(viewAction: .decline)
        try await deferredAction.fulfill()
        #expect(clientProxy.roomForIdentifierCalled)
        #expect(clientProxy.reportRoomForIdentifierReasonCalled)
        #expect(clientProxy.ignoreUserCalled)
    }
    
    /// WITLY SEAM (failed report)
    @Test
    mutating func aFailedReportIsSaidThoughTheBlockWorks() async throws {
        let indicators = UserIndicatorControllerMock()
        viewModel = DeclineAndBlockScreenViewModel(userID: "@alice:matrix.org",
                                                   roomID: "!room:matrix.org",
                                                   clientProxy: clientProxy,
                                                   userIndicatorController: indicators)
        clientProxy.roomForIdentifierClosure = { .invited(InvitedRoomProxyMock(.init(id: $0))) }
        clientProxy.reportRoomForIdentifierReasonReturnValue = .failure(.sdkError(ClientProxyMockError.generic))
        clientProxy.ignoreUserReturnValue = .success(())
        context.shouldReport = true
        context.reportReason = "Test reason"
        
        let dismissed = deferFulfillment(viewModel.actionsPublisher) { $0 == .dismiss(hasDeclined: true) }
        context.send(viewAction: .decline)
        try await dismissed.fulfill()
        
        #expect(clientProxy.ignoreUserCallsCount == 1)
        #expect(indicators.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.errorUnknown)
    }
    
    /// WITLY SEAM (decline-words)
    @Test
    mutating func aFailedDeclineCanBeTriedAgain() async throws {
        let room = InvitedRoomProxyMock(.init(id: "!room:matrix.org"))
        room.rejectInvitationReturnValue = .failure(.sdkError(ClientProxyMockError.generic))
        clientProxy.roomForIdentifierClosure = { _ in .invited(room) }
        
        let asked = deferFulfillment(context.observe(\.viewState.bindings.alert)) { $0 != nil }
        context.send(viewAction: .decline)
        try await asked.fulfill()
        
        let alert = try #require(context.viewState.bindings.alert)
        #expect(alert.title == "That didn’t work. Try again.")
        #expect(alert.message == nil)
        #expect(alert.primaryButton.title == L10n.actionDismiss)
        #expect(alert.secondaryButton?.title == L10n.actionTryAgain)
        #expect(!clientProxy.ignoreUserCalled)
    }
}
