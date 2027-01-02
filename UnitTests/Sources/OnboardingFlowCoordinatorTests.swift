//
// Copyright 2025 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Testing

// TODO: Rebuild as a UI test, unit tests can't interact with the presented screens.
@MainActor
struct OnboardingFlowCoordinatorTests {
    private let sessionSecurityStateSubject = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unknown, recoveryState: .unknown))
    private let navigationStackCoordinator = NavigationStackCoordinator()
    private let onboardingFlowCoordinator: OnboardingFlowCoordinator
    /// WITLY SEAM (emoji check)
    private let sessionVerificationController = SessionVerificationControllerProxyMock.configureMock()
    private let clientProxy = ClientProxyMock(.init())
    
    init() {
        clientProxy.sessionVerificationController = sessionVerificationController // WITLY SEAM (emoji check)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = sessionSecurityStateSubject.asCurrentValuePublisher()
        
        let flowParameters = CommonFlowParameters(userSession: userSession,
                                                  availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                  emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(userSession: UserSessionMock(.init())),
                                                  appMediator: AppMediatorMock(.init()),
                                                  analytics: AnalyticsServiceMock(.init()),
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  stateMachineFactory: PublishedStateMachineFactory())
        
        onboardingFlowCoordinator = OnboardingFlowCoordinator(isNewLogin: true,
                                                              appLockService: AppLockServiceMock(),
                                                              navigationStackCoordinator: navigationStackCoordinator,
                                                              flowParameters: flowParameters)
    }
    
    @Test
    func newAccountBecomingVerifiedSkipsIdentityConfirmation() async throws {
        onboardingFlowCoordinator.start()
        #expect(navigationStackCoordinator.rootCoordinator is IdentityConfirmationScreenCoordinator)
        
        let deferred = deferFulfillment(navigationStackCoordinator.observe(\.stackCoordinators.count)) { $0 == 1 }
        sessionSecurityStateSubject.send(.init(verificationState: .verified, recoveryState: .unknown))
        try await deferred.fulfill()
        
        #expect(navigationStackCoordinator.stackCoordinators.last is NotificationPermissionsScreenCoordinator)
    }
    
    /// WITLY SEAM (emoji check)
    @Test("The page that asks another device opens over the first one, and going back from it stops the request")
    func backFromAskingAnotherDevice() async throws {
        let viewModel = try await openPageForAnotherDevice()
        viewModel.context.send(viewAction: .requestVerification)
        #expect(viewModel.context.viewState.witlyShowsWheel)
        
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        navigationStackCoordinator.pop()
        try await deferred.fulfill()
        #expect(navigationStackCoordinator.stackCoordinators.isEmpty)
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == 1)
        #expect(sessionVerificationController.cancelVerificationCallsCount == 1)
    }
    
    /// WITLY SEAM (emoji check)
    @Test("If the app couldn't make the controller, the page that asks another device opens and says so, and \"Try again\" finds a later one")
    func askingAnotherDeviceWithoutController() async throws {
        clientProxy.sessionVerificationController = nil
        let viewModel = try await openPageForAnotherDevice()
        
        let failed = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .cancelled }
        viewModel.context.send(viewAction: .requestVerification)
        try await failed.fulfill()
        #expect(viewModel.context.viewState.title == "That didn’t work")
        
        clientProxy.sessionVerificationController = sessionVerificationController
        let accepted = deferFulfillment(viewModel.context.$viewState) { $0.verificationState == .verificationRequestAccepted }
        viewModel.context.send(viewAction: .witlyTryAgain)
        try await accepted.fulfill()
        #expect(sessionVerificationController.requestDeviceVerificationCallsCount == 1)
    }
    
    /// WITLY SEAM (account-deletion)
    @Test("The page for a lost recovery code opens from the first one, and leads to the code, to starting fresh and to deleting the account")
    func lostCode() async throws {
        sessionSecurityStateSubject.send(.init(verificationState: .unverified, recoveryState: .unknown))
        onboardingFlowCoordinator.start()
        let firstPage = try #require(navigationStackCoordinator.rootCoordinator as? IdentityConfirmationScreenCoordinator)
        let viewModel = try #require(Mirror(reflecting: firstPage).descendant("viewModel") as? IdentityConfirmationScreenViewModel)
        viewModel.state.witlyCanDeleteAccount = true
        viewModel.state.availableActions = [.recovery]
        
        let opened = deferFulfillment(navigationStackCoordinator.observe(\.stackCoordinators.count)) { $0 == 1 }
        viewModel.context.send(viewAction: .witlyLostCode)
        try await opened.fulfill()
        let page = try #require(navigationStackCoordinator.stackCoordinators.last as? WitlyLostCodeScreenCoordinator)
        let actions = try #require(Mirror(reflecting: page).descendant("actionsSubject") as? PassthroughSubject<WitlyLostCodeScreenCoordinatorAction, Never>)
        
        let deferred = deferFulfillment(onboardingFlowCoordinator.actions) { action in
            if case .witlyDeleteAccount = action { true } else { false }
        }
        actions.send(.deleteAccount)
        try await deferred.fulfill()
        #expect(navigationStackCoordinator.stackCoordinators.last === page, "Closing the deletion leads back here")
        
        let startsFresh = deferFulfillment(onboardingFlowCoordinator.actions) { action in
            if case .witlyStartFresh = action { true } else { false }
        }
        actions.send(.startFresh)
        try await startsFresh.fulfill()
        #expect(navigationStackCoordinator.stackCoordinators.last === page, "Cancel leads back here")
        
        actions.send(.recoveryKey)
        #expect(navigationStackCoordinator.stackCoordinators.count == 2)
    }
    
    // MARK: - WITLY SEAM (emoji check)
    
    /// Starts the first pages and taps "Use another device".
    private func openPageForAnotherDevice() async throws -> SessionVerificationScreenViewModel {
        sessionSecurityStateSubject.send(.init(verificationState: .unverified, recoveryState: .unknown))
        onboardingFlowCoordinator.start()
        let firstPage = try #require(navigationStackCoordinator.rootCoordinator as? IdentityConfirmationScreenCoordinator)
        let firstViewModel = try #require(Mirror(reflecting: firstPage).descendant("viewModel") as? IdentityConfirmationScreenViewModel)
        
        let opened = deferFulfillment(navigationStackCoordinator.observe(\.stackCoordinators.count)) { $0 == 1 }
        firstViewModel.context.send(viewAction: .otherDevice)
        try await opened.fulfill()
        let page = try #require(navigationStackCoordinator.stackCoordinators.last as? SessionVerificationScreenCoordinator)
        return try #require(Mirror(reflecting: page).descendant("viewModel") as? SessionVerificationScreenViewModel)
    }
}
