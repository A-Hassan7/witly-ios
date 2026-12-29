//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// Nothing leads to Element's reset of the identity, and the page "Confirm your digital identity" still has a way on.
@MainActor
struct WitlyIdentityResetTests {
    private let clientProxy = ClientProxyMock(.init())
    private let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
    
    @Test
    func thePageNeverStartsAReset() async throws {
        let page = makePage()
        let deferred = deferFailure(page.actionsPublisher, timeout: .seconds(1)) { $0 == .reset }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
    }
    
    @Test
    func theInboxNeverStartsAReset() async throws {
        let inbox = HomeScreenViewModel(userSession: userSession,
                                        selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                        appSettings: .volatile(),
                                        analyticsService: AnalyticsServiceMock(.init()),
                                        bugReportService: BugReportServiceMock(.init()),
                                        notificationManager: NotificationManagerMock(),
                                        userIndicatorController: UserIndicatorControllerMock())
        let deferred = deferFailure(inbox.actions, timeout: .seconds(1)) {
            if case .presentEncryptionResetScreen = $0 {
                true
            } else {
                false
            }
        }
        inbox.context.send(viewAction: .resetEncryption)
        try await deferred.fulfill()
    }
    
    @Test
    func tryAgainFindsAnotherDevice() async throws {
        let page = try await pageWithoutAWayOn()
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        
        page.context.send(viewAction: .witlyCheckAgain)
        #expect(page.context.viewState.availableActions == nil, "It shows that it is loading")
        let found = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await found.fulfill()
        #expect(page.context.viewState.availableActions == [.interactiveVerification])
        #expect(!page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test
    func tryAgainStaysWhenNothingChanged() async throws {
        let page = try await pageWithoutAWayOn()
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .failure(.sdkError(ClientProxyMockError.generic))
        
        page.context.send(viewAction: .witlyCheckAgain)
        let checked = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await checked.fulfill()
        #expect(page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test
    func tryAgainLeavesAConfirmedDeviceToTheFlow() async throws {
        let page = try await pageWithoutAWayOn()
        page.context.send(viewAction: .witlyCheckAgain)
        security.send(.init(verificationState: .verified, recoveryState: .disabled))
        let deferred = deferFailure(page.context.observe(\.viewState.availableActions), timeout: .seconds(2)) { $0 != nil }
        try await deferred.fulfill()
    }
    
    @Test
    func tryAgainOnlyShowsWhereThereIsNoOtherWay() {
        #expect(state([]).witlyOffersCheckAgain)
        #expect(state([], savedCode: .notSaved).witlyOffersCheckAgain)
        #expect(!state(nil).witlyOffersCheckAgain)
        #expect(!state([.recovery]).witlyOffersCheckAgain)
        #expect(!state([.interactiveVerification]).witlyOffersCheckAgain)
        #expect(!state([], savedCode: .trying).witlyOffersCheckAgain)
        #expect(!state([], savedCode: .failed).witlyOffersCheckAgain)
    }
    
    // MARK: - Private
    
    private var userSession: UserSessionMock {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        return userSession
    }
    
    private func makePage() -> IdentityConfirmationScreenViewModel {
        IdentityConfirmationScreenViewModel(userSession: userSession, appSettings: .volatile(), userIndicatorController: UserIndicatorControllerMock())
    }
    
    /// No other device and no recovery, as on a first device that isn't confirmed yet.
    private func pageWithoutAWayOn() async throws -> IdentityConfirmationScreenViewModel {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let page = makePage()
        let deferred = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await deferred.fulfill()
        #expect(page.context.viewState.witlyOffersCheckAgain)
        return page
    }
    
    private func state(_ actions: [IdentityConfirmationScreenViewState.AvailableActions]?,
                       savedCode: IdentityConfirmationScreenViewState.WitlySavedCodeState = .untried) -> IdentityConfirmationScreenViewState {
        .init(availableActions: actions, witlySavedCode: savedCode, learnMoreURL: "https://one.example.com")
    }
}
