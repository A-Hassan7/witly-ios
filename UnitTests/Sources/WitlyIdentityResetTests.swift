//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// Nothing leads to Element's reset of an identity that the account has, and the page "Confirm your digital identity" still has a way on.
@MainActor
struct WitlyIdentityResetTests {
    private let clientProxy = ClientProxyMock(.init())
    private let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
    
    @Test
    func thePageNeverStartsAReset() async throws {
        let page = makePage()
        let deferred = deferFailure(page.actionsPublisher, timeout: .seconds(1)) { $0.isReset }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
    }
    
    @Test
    func theInboxNeverStartsAReset() async throws {
        let userSession = userSession
        let inbox = HomeScreenViewModel(userSession: userSession,
                                        availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                        selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                        analyticsService: AnalyticsServiceMock(.init()),
                                        bugReportService: BugReportServiceMock(.init()),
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
    
    // MARK: An account without an identity
    
    @Test(arguments: [WitlyMissingIdentity.replaced, .signedDevice])
    func theSignUpIsRepairedOnceByItselfAndThePageGoesOnLoading(outcome: WitlyMissingIdentity) async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        var looks = 0
        let page = makePage(timeout: .seconds(1)) {
            looks += 1
            return outcome
        }
        let shown = deferFailure(page.context.observe(\.viewState.availableActions), timeout: .milliseconds(500)) { $0 != nil }
        try await shown.fulfill()
        #expect(looks == 1)
        
        // The device is never confirmed.
        let deferred = deferFulfillment(page.context.observe(\.viewState.witlyOffersCheckAgain)) { $0 }
        try await deferred.fulfill()
        security.send(security.value)
        try await Task.sleep(for: .milliseconds(100))
        #expect(looks == 1)
        #expect(!page.context.viewState.witlyOffersReset)
    }
    
    @Test
    func tryAgainLooksForTheIdentityOnceMore() async throws {
        var outcome = WitlyMissingIdentity.notMissing
        var looks = 0
        let page = try await pageWithoutAWayOn {
            looks += 1
            return outcome
        }
        #expect(looks == 1)
        
        outcome = .replaced
        page.context.send(viewAction: .witlyCheckAgain)
        try await Task.sleep(for: .milliseconds(1200))
        #expect(looks == 2)
        #expect(page.context.viewState.availableActions == nil)
        security.send(.init(verificationState: .verified, recoveryState: .disabled))
        let deferred = deferFailure(page.context.observe(\.viewState.availableActions), timeout: .seconds(1)) { $0 != nil }
        try await deferred.fulfill()
    }
    
    @Test
    func theResetIsOfferedWhenOnlyTheUserCanDecide() async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let page = makePage { .needsReset }
        let offered = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await offered.fulfill()
        #expect(page.context.viewState.witlyOffersReset)
        #expect(!page.context.viewState.witlyOffersCheckAgain)
        
        let deferred = deferFulfillment(page.actionsPublisher) { $0 == .reset(hasConfirmationOptions: false) }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
    }
    
    @Test
    func theResetClosesAgainWhenTheAccountHasAnIdentityByNow() async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        var outcome = WitlyMissingIdentity.needsReset
        let page = makePage { outcome }
        let offered = deferFulfillment(page.context.observe(\.viewState.witlyOffersReset)) { $0 }
        try await offered.fulfill()
        try await waitForActions(of: page)
        
        outcome = .notMissing
        let deferred = deferFailure(page.actionsPublisher, timeout: .seconds(1)) { $0.isReset }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
        #expect(page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test
    func anotherWayToConfirmNeedsNoNewIdentity() async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        let page = makePage {
            Issue.record("Nothing has to be looked for")
            return .replaced
        }
        try await waitForActions(of: page)
        #expect(page.context.viewState.availableActions == [.interactiveVerification])
    }
    
    // MARK: The page of the reset
    
    /// The reset is only offered because of a message backup or recovery that would go, whatever the chats say.
    @Test
    func thePageNeverSaysThatNothingIsLost() async {
        let mode = await WitlyIdentityReset.mode(hasConfirmationOptions: false) { false }
        #expect(mode == .noOptionsWithEncryptedRooms)
        #expect(await WitlyIdentityReset.mode(hasConfirmationOptions: true) { false } == .hasConfirmationOptions)
    }
    
    @Test
    func theResetStartsWhileTheIdentityIsMissing() async throws {
        let reset = resetScreen(mayStart: true)
        clientProxy.resetIdentityReturnValue = .success(nil)
        let deferred = deferFulfillment(reset.actionsPublisher) {
            if case .resetFinished = $0 {
                true
            } else {
                false
            }
        }
        try confirm(reset)
        try await deferred.fulfill()
        #expect(clientProxy.resetIdentityCallsCount == 1)
    }
    
    /// Also what the homeserver doesn't say: `mayStart` is only true for a clear answer.
    @Test
    func theResetStopsWhenTheAccountHasAnIdentityByThen() async throws {
        let reset = resetScreen(mayStart: false)
        let deferred = deferFulfillment(reset.actionsPublisher) {
            if case .cancel = $0 {
                true
            } else {
                false
            }
        }
        try confirm(reset)
        try await deferred.fulfill()
        #expect(!clientProxy.resetIdentityCalled)
        #expect(await !WitlyIdentityReset.mayStart(for: clientProxy), "Nothing is known about this one.")
    }
    
    // MARK: - Private
    
    private func resetScreen(mayStart: Bool) -> EncryptionResetScreenViewModel {
        EncryptionResetScreenViewModel(clientProxy: clientProxy, userIndicatorController: UserIndicatorControllerMock(), witlyMayStart: { mayStart })
    }
    
    private func confirm(_ reset: EncryptionResetScreenViewModel) throws {
        reset.context.send(viewAction: .reset)
        try #require(reset.context.alertInfo).primaryButton.action?()
    }
    
    private var userSession: UserSessionMock {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        return userSession
    }
    
    private func makePage(timeout: Duration = .seconds(10),
                          replaceMissingIdentity: @escaping () async -> WitlyMissingIdentity = { .notMissing }) -> IdentityConfirmationScreenViewModel {
        IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(),
                                            witlyReplaceMissingIdentity: replaceMissingIdentity, witlyReplacedTimeout: timeout)
    }
    
    private func waitForActions(of page: IdentityConfirmationScreenViewModel) async throws {
        let deferred = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await deferred.fulfill()
    }
    
    /// No other device and no recovery, as on a first device that isn't confirmed yet.
    private func pageWithoutAWayOn(replaceMissingIdentity: @escaping () async -> WitlyMissingIdentity = { .notMissing }) async throws -> IdentityConfirmationScreenViewModel {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let page = makePage(replaceMissingIdentity: replaceMissingIdentity)
        try await waitForActions(of: page)
        #expect(page.context.viewState.witlyOffersCheckAgain)
        return page
    }
    
    private func state(_ actions: [IdentityConfirmationScreenViewState.AvailableActions]?,
                       savedCode: IdentityConfirmationScreenViewState.WitlySavedCodeState = .untried) -> IdentityConfirmationScreenViewState {
        .init(availableActions: actions, witlySavedCode: savedCode, isUnverified: true, learnMoreURL: "https://one.example.com",
              userProfile: .init(userID: "@one:one.example.com"))
    }
}

private extension IdentityConfirmationScreenViewModelAction {
    var isReset: Bool {
        if case .reset = self {
            true
        } else {
            false
        }
    }
}
