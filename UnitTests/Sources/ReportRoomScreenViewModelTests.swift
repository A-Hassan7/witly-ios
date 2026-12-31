//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Testing

@MainActor
struct ReportRoomScreenViewModelTests {
    private var viewModel: ReportRoomScreenViewModelProtocol
    private var roomProxy: JoinedRoomProxyMock
    
    private var context: ReportRoomScreenViewModelType.Context {
        viewModel.context
    }
    
    init() {
        roomProxy = JoinedRoomProxyMock(.init())
        viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock())
    }
    
    @Test
    func initialState() {
        #expect(context.viewState.bindings.reason.isEmpty)
        #expect(!context.viewState.bindings.shouldLeaveRoom)
    }
    
    @Test
    func reportSuccess() async throws {
        let reason = "Spam"
        
        try await confirmation { confirmation in
            roomProxy.reportRoomReasonClosure = { reasonArgument in
                #expect(reasonArgument == reason)
                confirmation()
                return .success(())
            }
            
            let deferred = deferFulfillment(viewModel.actionsPublisher) { action in
                action == .dismiss(shouldLeaveRoom: false)
            }
            
            context.reason = reason
            context.send(viewAction: .report)
            
            try await deferred.fulfill()
        }
    }
    
    @Test
    func reportAndLeaveSuccess() async throws {
        let reason = "Spam"
        
        try await confirmation(expectedCount: 2) { confirmation in
            roomProxy.reportRoomReasonClosure = { reasonArgument in
                #expect(reasonArgument == reason)
                confirmation()
                return .success(())
            }
            
            roomProxy.leaveRoomClosure = {
                confirmation()
                return .success(())
            }
            
            let deferred = deferFulfillment(viewModel.actionsPublisher) { action in
                action == .dismiss(shouldLeaveRoom: true)
            }
            
            context.reason = reason
            context.shouldLeaveRoom = true
            context.send(viewAction: .report)
            
            try await deferred.fulfill()
        }
        
        #expect(roomProxy.reportRoomReasonCalled)
        #expect(roomProxy.leaveRoomCalled)
    }
    
    @Test
    func reportSuccessLeaveFails() async throws {
        let reason = "Spam"
        
        try await confirmation(expectedCount: 2) { confirmation in
            roomProxy.reportRoomReasonClosure = { reasonArgument in
                #expect(reasonArgument == reason)
                confirmation()
                return .success(())
            }
            
            roomProxy.leaveRoomClosure = {
                confirmation()
                return .failure(.eventNotFound)
            }
            
            let deferred = deferFulfillment(context.observe(\.viewState.bindings.alert)) { $0 != nil }
            
            context.reason = reason
            context.shouldLeaveRoom = true
            context.send(viewAction: .report)
            
            try await deferred.fulfill()
        }
        
        #expect(roomProxy.reportRoomReasonCalled)
        #expect(roomProxy.leaveRoomCalled)
    }
    
    // MARK: - Words (Witly)
    
    private let removal = WitlyLeaving.remove(.init(appName: "WhatsApp", isGroup: true))
    
    @Test("The switch goes once a bridge's bot is known to be in a chat whose app isn't, and what it said doesn't count")
    func theSwitchGoesWithTheBridgesBot() async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in nil }
        let members = CurrentValueSubject<[RoomMemberProxyProtocol], Never>([])
        roomProxy.membersPublisher = members.asCurrentValuePublisher()
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(), witlyLeaving: {
            WitlyReportWords.leaving(roomID: "1", members: $0, clientProxy: clientProxy, isRedesign: true)
        })
        #expect(viewModel.context.viewState.witlyLeaving == .leave)
        viewModel.context.shouldLeaveRoom = true
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.witlyLeaving)) { $0 == .hidden }
        let bot = RoomMemberProxyMock(with: .init(userID: "@whatsappbot-1a2b3c4d:example.com", membership: .join))
        members.send([bot])
        try await deferred.fulfill()
        #expect(!viewModel.context.shouldLeaveRoom)
        
        // Today's look keeps the switch.
        #expect(WitlyReportWords.leaving(roomID: "1", members: [bot], clientProxy: clientProxy, isRedesign: false) == .leave)
    }
    
    @Test(arguments: [(true, "Reported and removed from Chats"), (false, "Chat reported and left")])
    func saysWhetherTheChatWasRemovedOrLeft(isRemoval: Bool, words: String) async throws {
        let indicators = UserIndicatorControllerMock()
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: indicators, witlyLeaving: { _ in isRemoval ? removal : .leave })
        roomProxy.reportRoomReasonReturnValue = .success(())
        roomProxy.leaveRoomReturnValue = .success(())
        
        let deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .dismiss(shouldLeaveRoom: true) }
        viewModel.context.reason = "Spam"
        viewModel.context.shouldLeaveRoom = true
        viewModel.context.send(viewAction: .report)
        try await deferred.fulfill()
        #expect(indicators.submitIndicatorDelayReceivedInvocations.map(\.indicator.title).last == words)
    }
    
    @Test(arguments: [(true, "Reported, but the chat couldn’t be removed.", nil),
                      (false, "Unable to leave chat", "Your report was submitted successfully, but we couldn't leave the chat. Please try again.")] as [(Bool, String, String?)])
    func saysThatTheReportArrivedWhenRemovingFails(isRemoval: Bool, title: String, message: String?) async throws {
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(), witlyLeaving: { _ in isRemoval ? removal : .leave })
        roomProxy.reportRoomReasonReturnValue = .success(())
        roomProxy.leaveRoomReturnValue = .failure(.eventNotFound)
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alert)) { $0 != nil }
        viewModel.context.reason = "Spam"
        viewModel.context.shouldLeaveRoom = true
        viewModel.context.send(viewAction: .report)
        try await deferred.fulfill()
        #expect(viewModel.context.alert?.title == title)
        #expect(viewModel.context.alert?.message == message)
        #expect(viewModel.context.alert?.primaryButton.title == "Dismiss")
        #expect(viewModel.context.alert?.secondaryButton?.title == "Try again")
    }
    
    @Test
    func aFailedReportRemovesNothingAndClaimsNothing() async throws {
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(), witlyLeaving: { _ in removal })
        roomProxy.reportRoomReasonReturnValue = .failure(.eventNotFound)
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alert)) { $0 != nil }
        viewModel.context.reason = "Spam"
        viewModel.context.shouldLeaveRoom = true
        viewModel.context.send(viewAction: .report)
        try await deferred.fulfill()
        #expect(viewModel.context.alert?.id == .reportRoomFailed)
        #expect(viewModel.context.alert?.title == L10n.commonSomethingWentWrong)
        #expect(!roomProxy.leaveRoomCalled)
    }
}
