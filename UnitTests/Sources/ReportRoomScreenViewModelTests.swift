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
    
    @Test(arguments: [(.whatsapp, "Reported and removed from Witly"), (.instagram, "Reported and removed from Witly"), (.slack, "Reported and removed from Witly"),
                      (.unknown, "Chat reported and left")] as [(WitlyPlatformIdentity, String)])
    func saysThatAChatFromAnotherAppWasRemoved(platform: WitlyPlatformIdentity, words: String) async throws {
        let indicators = UserIndicatorControllerMock()
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: indicators, witlyPlatform: platform)
        roomProxy.reportRoomReasonReturnValue = .success(())
        roomProxy.leaveRoomReturnValue = .success(())
        
        let deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .dismiss(shouldLeaveRoom: true) }
        viewModel.context.reason = "Spam"
        viewModel.context.shouldLeaveRoom = true
        viewModel.context.send(viewAction: .report)
        try await deferred.fulfill()
        #expect(indicators.submitIndicatorDelayReceivedInvocations.map(\.indicator.title).last == words)
    }
    
    @Test(arguments: [(.whatsapp, "Reported, but the chat couldn’t be removed.", "Try again from the chat’s info."),
                      (.unknown, "Unable to leave chat", "Your report was submitted successfully, but we couldn't leave the chat. Please try again.")] as [(WitlyPlatformIdentity, String, String)])
    func saysThatTheReportArrivedWhenRemovingFails(platform: WitlyPlatformIdentity, title: String, message: String) async throws {
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(), witlyPlatform: platform)
        roomProxy.reportRoomReasonReturnValue = .success(())
        roomProxy.leaveRoomReturnValue = .failure(.eventNotFound)
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alert)) { $0 != nil }
        viewModel.context.reason = "Spam"
        viewModel.context.shouldLeaveRoom = true
        viewModel.context.send(viewAction: .report)
        try await deferred.fulfill()
        #expect(viewModel.context.alert?.title == title)
        #expect(viewModel.context.alert?.message == message)
    }
    
    @Test
    func aFailedReportRemovesNothingAndClaimsNothing() async throws {
        let viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(), witlyPlatform: .whatsapp)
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
