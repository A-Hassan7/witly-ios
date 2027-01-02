//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

@MainActor
struct UserSessionFlowCoordinatorTests {
    private var userSessionFlowCoordinator: UserSessionFlowCoordinator!
    private var rootCoordinator: NavigationRootCoordinator!
    private let flowParameters: CommonFlowParameters
    private let userIndicatorController: UserIndicatorControllerMock
    private let stateMachineFactory = PublishedStateMachineFactory()
    
    private let networkReachabilitySubject: CurrentValueSubject<NetworkMonitorReachability, Never> = .init(.reachable)
    private let homeserverReachabilitySubject: CurrentValueSubject<HomeserverReachability, Never> = .init(.reachable)
    private let loadingStateSubject: CurrentValueSubject<ClientProxyLoadingState, Never> = .init(.notLoading)
    private let elementCallService = ElementCallServiceMock(.init())
    private var tabCoordinator: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>? {
        rootCoordinator?.rootCoordinator as? NavigationTabCoordinator
    }
    
    private var chatsSplitCoordinator: NavigationSplitCoordinator? {
        tabCoordinator?.tabCoordinators.first as? NavigationSplitCoordinator
    }
    
    private var detailCoordinator: CoordinatorProtocol? {
        chatsSplitCoordinator?.detailCoordinator
    }
    
    private var detailNavigationStack: NavigationStackCoordinator? {
        detailCoordinator as? NavigationStackCoordinator
    }
    
    init() async throws {
        rootCoordinator = NavigationRootCoordinator()
        
        let clientProxy = ClientProxyMock(.init(userID: "hi@bob", deviceID: "call-device-id", roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))))
        clientProxy.homeserverReachabilityPublisher = homeserverReachabilitySubject.asCurrentValuePublisher()
        clientProxy.loadingStatePublisher = loadingStateSubject.asCurrentValuePublisher()
        
        let networkMonitor = NetworkMonitorMock(.init())
        networkMonitor.reachabilityPublisher = networkReachabilitySubject.asCurrentValuePublisher()
        let appMediator = AppMediatorMock(.init())
        appMediator.networkMonitor = networkMonitor
        
        userIndicatorController = UserIndicatorControllerMock()
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, elementCallService: elementCallService))
        
        flowParameters = CommonFlowParameters(userSession: userSession,
                                              availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                              bugReportService: BugReportServiceMock(.init()),
                                              timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                              emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                              linkMetadataProvider: LinkMetadataProvider(userSession: UserSessionMock(.init())),
                                              appMediator: appMediator,
                                              analytics: AnalyticsServiceMock(.init()),
                                              userIndicatorController: userIndicatorController,
                                              stateMachineFactory: stateMachineFactory)
        
        userSessionFlowCoordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                                navigationRootCoordinator: rootCoordinator,
                                                                appLockService: AppLockServiceMock(),
                                                                flowParameters: flowParameters)
        
        userSessionFlowCoordinator.start()
    }
    
    // MARK: Navigation
    
    @Test("The flow starts on the room list without a room")
    func initialState() {
        #expect(chatsSplitCoordinator != nil)
        #expect(detailCoordinator == nil)
    }
    
    @Test("The settings route presents the settings screen")
    mutating func settingsPresentation() async throws {
        try await process(route: .settings, expectedUserSessionState: .settingsScreen)
        #expect((tabCoordinator?.sheetCoordinator as? NavigationStackCoordinator)?.rootCoordinator is SettingsScreenCoordinator)
    }
    
    @Test("The room route presents the room")
    mutating func roomPresentation() async throws {
        try await process(route: .room(roomID: "1", via: []), expectedChatsState: .roomList(detailState: .room(roomID: "1")))
        #expect(detailNavigationStack?.rootCoordinator is RoomScreenCoordinator)
        #expect(detailCoordinator != nil)
    }
    
    @Test("Presenting a room closes the settings screen")
    mutating func roomPresentationClearsSettings() async throws {
        try await process(route: .settings, expectedUserSessionState: .settingsScreen)
        #expect((tabCoordinator?.sheetCoordinator as? NavigationStackCoordinator)?.rootCoordinator is SettingsScreenCoordinator)
        #expect(detailCoordinator == nil)
        
        try await process(route: .room(roomID: "1", via: []),
                          expectedUserSessionState: .tabBar,
                          expectedChatsState: .roomList(detailState: .room(roomID: "1")))
        #expect(tabCoordinator?.sheetCoordinator == nil)
        #expect(detailNavigationStack?.rootCoordinator is RoomScreenCoordinator)
        #expect(detailCoordinator != nil)
    }
    
    @Test("The child room route pushes the room above the current one")
    mutating func childRoomPresentation() async throws {
        try await process(route: .room(roomID: "1", via: []), expectedChatsState: .roomList(detailState: .room(roomID: "1")))
        let detailNavigationStack = try #require(detailNavigationStack, "There must be a navigation stack.")
        #expect(detailNavigationStack.rootCoordinator is RoomScreenCoordinator)
        #expect(detailCoordinator != nil)
        
        let deferred = deferFulfillment(detailNavigationStack.observe(\.stackCoordinators.count)) { $0 == 1 }
        try await process(route: .childRoom(roomID: "2", via: []))
        try await deferred.fulfill()
        #expect(detailNavigationStack.rootCoordinator is RoomScreenCoordinator)
        #expect(detailCoordinator != nil)
        #expect(detailNavigationStack.stackCoordinators.count == 1)
        #expect(detailNavigationStack.stackCoordinators.first is RoomScreenCoordinator)
    }
    
    @Test("Sharing media to a room opens the room with an upload preview")
    mutating func shareMediaRouteWithRoom() async throws {
        try await process(route: .event(eventID: "1", roomID: "1", via: []), expectedChatsState: .roomList(detailState: .room(roomID: "1")))
        #expect(detailNavigationStack?.rootCoordinator is RoomScreenCoordinator)
        #expect(tabCoordinator?.sheetCoordinator == nil)
        #expect(chatsSplitCoordinator?.sheetCoordinator == nil)
        
        let sharePayload: ShareExtensionPayload = .mediaFiles(roomID: "2", mediaFiles: [.init(url: .picturesDirectory, suggestedName: nil)])
        try await process(route: .share(sharePayload),
                          expectedChatsState: .roomList(detailState: .room(roomID: "2")))
        
        let splitCoordinator = try #require(chatsSplitCoordinator)
        let deferredSheet = deferFulfillment(splitCoordinator.observe(\.sheetCoordinatorID)) { $0 != nil }
        try await deferredSheet.fulfill()
        
        #expect(detailNavigationStack?.rootCoordinator is RoomScreenCoordinator)
        #expect(tabCoordinator?.sheetCoordinator == nil)
        #expect(splitCoordinator.sheetCoordinator is MediaUploadPreviewScreenCoordinator)
    }
    
    @Test("Sharing text to a room opens the room without an upload preview")
    mutating func shareTextRouteWithRoom() async throws {
        try await process(route: .event(eventID: "1", roomID: "1", via: []), expectedChatsState: .roomList(detailState: .room(roomID: "1")))
        #expect(detailNavigationStack?.rootCoordinator is RoomScreenCoordinator)
        #expect(tabCoordinator?.sheetCoordinator == nil)
        #expect(chatsSplitCoordinator?.sheetCoordinator == nil)
        
        let sharePayload: ShareExtensionPayload = .text(roomID: "2", text: "Important text")
        try await process(route: .share(sharePayload),
                          expectedChatsState: .roomList(detailState: .room(roomID: "2")))
        
        #expect(detailNavigationStack?.rootCoordinator is RoomScreenCoordinator)
        #expect(tabCoordinator?.sheetCoordinator == nil)
        #expect(chatsSplitCoordinator?.sheetCoordinator == nil, "The media upload sheet shouldn't be shown when sharing text.")
    }
    
    // MARK: Indicators
    
    @Test("Reachability indicators follow the network and the homeserver")
    func reachabilityIndicators() async throws {
        // Given a flow in its initial state.
        try await Task.sleep(for: .milliseconds(100))
        
        // Then no reachability indicators should be shown.
        #expect(!userIndicatorController.submitIndicatorDelayCalled)
        #expect(retractReachabilityIndicatorCallsCount == 1) // The initial state removes the indicator.
        
        // When the homeserver becomes unreachable.
        homeserverReachabilitySubject.send(.unreachable)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then a server unreachable indicator should be shown.
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == 1)
        #expect(userIndicatorController.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.commonServerUnreachable)
        #expect(retractReachabilityIndicatorCallsCount == 1)
        
        // When the network also becomes unreachable.
        networkReachabilitySubject.send(.unreachable)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then the server unreachable indicator should be replaced with an offline indicator.
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == 2)
        #expect(userIndicatorController.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.commonOffline)
        #expect(retractReachabilityIndicatorCallsCount == 1)
        
        // When the homeserver becomes reachable again.
        homeserverReachabilitySubject.send(.reachable)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then there should still be an offline indicator (as we don't yet support air-gapped servers on iOS).
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == 3)
        #expect(userIndicatorController.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.commonOffline)
        #expect(retractReachabilityIndicatorCallsCount == 1)
        
        // When the network becomes reachable again.
        networkReachabilitySubject.send(.reachable)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then the indicator should be hidden now as everything is back to normal
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == 3)
        #expect(retractReachabilityIndicatorCallsCount == 2)
        
        // When the client is suspended.
        homeserverReachabilitySubject.send(.suspended)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then no unreachable indicator should be shown as the pause is intentional.
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == 3)
        #expect(retractReachabilityIndicatorCallsCount == 3)
    }
    
    /// WITLY SEAM (account-deletion)
    @Test
    func anAccountDeletionHidesThatTheServerIsGone() async throws {
        userSessionFlowCoordinator.witlyIsDeletingAccountSubject.send(true)
        homeserverReachabilitySubject.send(.unreachable)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!userIndicatorController.submitIndicatorDelayCalled)
        
        networkReachabilitySubject.send(.unreachable)
        try await Task.sleep(for: .milliseconds(100))
        #expect(userIndicatorController.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.commonOffline)
        networkReachabilitySubject.send(.reachable)
        
        // The deletion screen was closed before the end.
        userSessionFlowCoordinator.witlyIsDeletingAccountSubject.send(false)
        try await Task.sleep(for: .milliseconds(100))
        #expect(userIndicatorController.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.commonServerUnreachable)
    }
    
    /// WITLY SEAM (account-deletion)
    @Test
    func startingDuringAnAccountDeletionShowsItInsteadOfTheInbox() throws {
        let accepted = WitlyAcceptedDeletion(userID: "hi@bob", defaults: UserDefaults(suiteName: "deletion-\(UUID().uuidString)"))
        accepted.remember(.now)
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyAcceptedDeletion: accepted)
        coordinator.start()
        
        let cover = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        #expect(cover.rootCoordinator is WitlyAccountDeletionScreenCoordinator)
        #expect(coordinator.witlyIsDeletingAccountSubject.value)
    }
    
    /// WITLY SEAM (start-fresh)
    @Test("An interrupted start opens over everything, and a route doesn't close it", arguments: [false, true])
    func interruptedStart(showsBar: Bool) async throws {
        let startFresh = WitlyStartFreshStandIn()
        startFresh.state = .begun
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyStartingFresh: startFresh,
                                                     witlyShowsBar: showsBar)
        coordinator.start()
        // Such as the page about the backup before a log-out, which `clearRoute` leaves.
        let hasFirstPages = tabCoordinator?.fullScreenCoverCoordinator != nil
        if !hasFirstPages {
            tabCoordinator?.setSheetCoordinator(NavigationStackCoordinator())
        }
        await coordinator.witlyStartFreshFlow.looking?.value
        #expect(tabCoordinator?.sheetCoordinator == nil)
        #expect(startFresh.hasLookedAgain)
        // The onboarding may be there, and then it is over that.
        let front = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        let pages = { (front.fullScreenCoverCoordinator ?? front) as? NavigationStackCoordinator }
        let page = try #require(pages()?.rootCoordinator as? WitlyStartFreshScreenCoordinator)
        #expect(page.model.page == .unfinished)
        #expect(coordinator.witlyHidesVerification)
        #expect(coordinator.witlyIsCovered)
        
        coordinator.handleAppRoute(.roomList, animated: false)
        coordinator.clearRoute(animated: false)
        #expect(tabCoordinator?.fullScreenCoverCoordinator === front)
        #expect(pages()?.rootCoordinator === page)
    }
    
    /// WITLY SEAM (start-fresh)
    @Test("\"Continue\" after a start elsewhere, and \"Try again\" after a change, lead to the first page, which looks again. Cancel leads back",
          arguments: [WitlyStartFreshModel.End.startedElsewhere, .changed, .closed])
    func startedElsewhere(end: WitlyStartFreshModel.End) async throws {
        let userSession = try #require(flowParameters.userSession as? UserSessionMock)
        let clientProxy = try #require(userSession.clientProxy as? ClientProxyMock)
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        userSession.sessionSecurityStatePublisher = CurrentValuePublisher<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
        let coordinator = UserSessionFlowCoordinator(isNewLogin: true,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyStartingFresh: WitlyStartFreshStandIn())
        coordinator.start()
        let firstPages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        let firstPage = try #require(firstPages.rootCoordinator as? IdentityConfirmationScreenCoordinator)
        let viewModel = try #require(Mirror(reflecting: firstPage).descendant("viewModel") as? IdentityConfirmationScreenViewModel)
        let shown = deferFulfillment(viewModel.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await shown.fulfill()
        firstPages.push(WitlyLostCodeScreenCoordinator(lost: .device, userSession: userSession))
        
        coordinator.witlyStartFreshFlow.open()
        let pages = try #require(firstPages.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        let model = try #require(pages.rootCoordinator as? WitlyStartFreshScreenCoordinator).model
        switch end {
        case .startedElsewhere:
            model.stand(on: .startedElsewhere)
            model.goOn()
        case .changed:
            model.standAfterChange()
            model.tryAgain()
        default:
            model.close()
        }
        
        #expect(firstPages.fullScreenCoverCoordinator == nil)
        #expect(tabCoordinator?.fullScreenCoverCoordinator === firstPages)
        #expect(firstPages.rootCoordinator === firstPage)
        #expect(firstPages.stackCoordinators.count == (end == .closed ? 1 : 0))
        #expect((viewModel.context.viewState.availableActions == nil) == (end != .closed))
    }
    
    /// WITLY SEAM (start-fresh)
    @Test("On an old phone \"Was this you?\" comes before the page for the new code, and both answers lead there", arguments: [true, false])
    func wasThisYouBeforeTheNewCode(itWasMe: Bool) async throws {
        let userSession = try #require(flowParameters.userSession as? UserSessionMock)
        userSession.sessionSecurityStatePublisher = CurrentValuePublisher<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
        let server = WitlyWasThisYouServer()
        server.entries = [.invented("r1", of: "B", at: 1)]
        let suite = "tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyStartingFresh: WitlyStartFreshStandIn(),
                                                     witlyWasThisYou: server.makeWasThisYou(userID: "hi@bob", suite: suite))
        coordinator.start()
        #expect(tabCoordinator?.fullScreenCoverCoordinator == nil, "The page for the new code would cover the question")
        await coordinator.witlyStartFreshFlow.asking?.value
        
        let pages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        let model = try #require(pages.rootCoordinator as? WitlyStartFreshScreenCoordinator).model
        #expect(model.page == .wasThisYou)
        model.answer(itWasMe: itWasMe)
        if !itWasMe {
            #expect(model.page == .takeBack)
            model.close()
        }
        let firstPages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        #expect(firstPages.rootCoordinator is IdentityConfirmationScreenCoordinator)
    }
    
    /// WITLY SEAM (start-fresh)
    @Test("\"It wasn't me\" about a start from before the user's own last one leads to Your devices, which says what to do there")
    func wasntMeBeforeTheOwnStart() async throws {
        let userSession = try #require(flowParameters.userSession as? UserSessionMock)
        userSession.sessionSecurityStatePublisher = CurrentValuePublisher<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: .enabled))
        userSession.userSettings.account.hasRunIdentityConfirmationOnboarding = true
        userSession.userSettings.app.hasRunNotificationPermissionsOnboarding = true
        let server = WitlyWasThisYouServer()
        server.entries = [.invented("r1", of: "B", at: 1)]
        let suite = "tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let wasThisYou = server.makeWasThisYou(userID: "hi@bob", suite: suite)
        wasThisYou.startedFresh(at: Date(timeIntervalSince1970: 2))
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyStartingFresh: WitlyStartFreshStandIn(),
                                                     witlyWasThisYou: wasThisYou,
                                                     witlyShowsBar: true)
        coordinator.start()
        coordinator.witlyStartFreshFlow.resume()
        for _ in 0..<500 where !coordinator.witlyStartFreshFlow.isOpen {
            try await Task.sleep(for: .milliseconds(10))
        }
        let pages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        try #require(pages.rootCoordinator as? WitlyStartFreshScreenCoordinator).model.answer(itWasMe: false)
        
        #expect(tabCoordinator?.fullScreenCoverCoordinator == nil)
        #expect(tabCoordinator?.selectedTab == .witlyYou)
        let youStack = try #require(tabCoordinator?.tabCoordinators.compactMap { ($0 as? WitlyTabCoordinator)?.content as? NavigationStackCoordinator }.last)
        let devices = try #require(youStack.stackCoordinators.last as? WitlyDevicesScreenCoordinator)
        let viewModel = try #require(Mirror(reflecting: devices).descendant("viewModel") as? WitlyDevicesViewModel)
        #expect(viewModel.context.viewState.asksWhatIsUnknown)
    }
    
    /// WITLY SEAM (start-fresh)
    @Test("An interrupted start never opens over a verification, which would be cancelled, and comes once that is gone", arguments: [false, true])
    func noRoomOverAVerification(showsBar: Bool) async {
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyShowsBar: showsBar)
        coordinator.start()
        let verification = NavigationStackCoordinator()
        rootCoordinator.setSheetCoordinator(verification)
        #expect(await !coordinator.witlyMakeRoomForStartFresh())
        #expect(rootCoordinator.sheetCoordinator === verification)
        
        rootCoordinator.setSheetCoordinator(nil)
        #expect(await coordinator.witlyMakeRoomForStartFresh())
    }
    
    /// WITLY SEAM (start-fresh)
    @Test("Nor over an account deletion, which it leaves open", arguments: [false, true])
    func noRoomOverADeletion(showsBar: Bool) async throws {
        let accepted = WitlyAcceptedDeletion(userID: "hi@bob", defaults: UserDefaults(suiteName: "deletion-\(UUID().uuidString)"))
        accepted.remember(.now)
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: rootCoordinator,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyAcceptedDeletion: accepted,
                                                     witlyShowsBar: showsBar)
        coordinator.start()
        let cover = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        #expect(cover.rootCoordinator is WitlyAccountDeletionScreenCoordinator)
        #expect(await !coordinator.witlyMakeRoomForStartFresh())
        #expect(tabCoordinator?.fullScreenCoverCoordinator === cover)
    }
    
    /// WITLY SEAM (account-deletion)
    @Test
    func startingWithoutAnAccountDeletionDoesNotShowOne() {
        // The onboarding may be there, which a deletion holds back.
        let cover = tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator
        #expect(!(cover?.rootCoordinator is WitlyAccountDeletionScreenCoordinator))
        #expect(!userSessionFlowCoordinator.witlyIsDeletingAccountSubject.value)
    }
    
    /// WITLY SEAM (empty page)
    @Test("The side beside the chats is empty while none is open")
    func startingShowsNothingBesideTheChats() throws {
        let split = try #require(chatsSplitCoordinator)
        #expect(split.detailCoordinator == nil)
        let module = try #require(Mirror(reflecting: split).descendant("placeholderModule") as? NavigationModule)
        #expect(module.coordinator is SplashScreenCoordinator)
    }
    
    /// WITLY SEAM (tabs)
    @Test("With Witly's bar the side beside the chats has the mascot, on an iPhone as on an iPad")
    func startingWithTheBarShowsTheMascotBesideTheChats() throws {
        let root = NavigationRootCoordinator()
        let coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: root,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: flowParameters,
                                                     witlyShowsBar: true)
        coordinator.start()
        
        let tabs = try #require(root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>)
        let split = try #require(tabs.tabCoordinators.first as? NavigationSplitCoordinator)
        let module = try #require(Mirror(reflecting: split).descendant("placeholderModule") as? NavigationModule)
        #expect(module.coordinator is WitlyEmptyChatCoordinator)
    }
    
    @Test("The syncing indicator follows the session's loading state while it's reachable")
    func syncingIndicator() async throws {
        // Given a flow in its initial state.
        try await Task.sleep(for: .milliseconds(100))
        #expect(!userIndicatorController.submitIndicatorDelayCalled)
        #expect(retractSyncingIndicatorCallsCount == 0)
        
        // When the session starts loading.
        loadingStateSubject.send(.loading)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then a syncing indicator should be shown.
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == 1)
        #expect(userIndicatorController.submitIndicatorDelayReceivedArguments?.indicator.title == L10n.commonSyncing)
        
        // When the session finishes loading.
        loadingStateSubject.send(.notLoading)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then the syncing indicator should be hidden.
        #expect(retractSyncingIndicatorCallsCount == 1)
        
        // When the homeserver is unreachable and the session starts loading again.
        homeserverReachabilitySubject.send(.unreachable)
        try await Task.sleep(for: .milliseconds(100))
        let submitIndicatorCallsCount = userIndicatorController.submitIndicatorDelayCallsCount
        loadingStateSubject.send(.loading)
        try await Task.sleep(for: .milliseconds(100))
        
        // Then no syncing indicator should be shown.
        #expect(userIndicatorController.submitIndicatorDelayCallsCount == submitIndicatorCallsCount)
    }
    
    // MARK: - Helpers
    
    private func process(route: AppRoute,
                         expectedUserSessionState: UserSessionFlowCoordinator.State? = nil,
                         expectedChatsState: ChatsTabFlowCoordinatorStateMachine.State? = nil) async throws {
        // Keep the previous root coordinator alive while waiting, otherwise a newly presented
        // coordinator could be allocated at the same address and be mistaken for it below.
        let previousDetailRootCoordinator = chatsSplitCoordinator?.detailRootCoordinator
        let previousDetailRootCoordinatorID = previousDetailRootCoordinator.map { ObjectIdentifier($0) }
        
        let deferredUserSession: DeferredFulfillment<UserSessionFlowCoordinator.State>? = if let expectedUserSessionState {
            deferFulfillment(stateMachineFactory.userSessionFlowStatePublisher) { $0 == expectedUserSessionState }
        } else {
            nil
        }
        
        let deferredChatsState: DeferredFulfillment<ChatsTabFlowCoordinatorStateMachine.State>? = if let expectedChatsState {
            deferFulfillment(stateMachineFactory.chatsTabFlowStatePublisher) { $0 == expectedChatsState }
        } else {
            nil
        }
        
        userSessionFlowCoordinator.handleAppRoute(route, animated: true)
        try await deferredUserSession?.fulfill()
        try await deferredChatsState?.fulfill()
        
        // The state machines' states change before the coordinators have updated their stacks,
        // so also wait for the navigation side effects implied by the expected states.
        switch expectedUserSessionState {
        case .settingsScreen:
            let tabCoordinator = try #require(tabCoordinator)
            let deferredSheet = deferFulfillment(tabCoordinator.observe(\.sheetCoordinatorID)) { $0 != nil }
            try await deferredSheet.fulfill()
        case .tabBar:
            let tabCoordinator = try #require(tabCoordinator)
            let deferredSheet = deferFulfillment(tabCoordinator.observe(\.sheetCoordinatorID)) { $0 == nil }
            try await deferredSheet.fulfill()
        default:
            break
        }
        
        switch expectedChatsState {
        case .roomList(detailState: .some(.room)):
            let splitCoordinator = try #require(chatsSplitCoordinator)
            let deferredDetail = deferFulfillment(splitCoordinator.observe(\.detailRootCoordinatorID)) { $0 != nil && $0 != previousDetailRootCoordinatorID }
            try await deferredDetail.fulfill()
        default:
            break
        }
        
        withExtendedLifetime(previousDetailRootCoordinator) { }
    }
    
    /// Other services retract indicators, so this filters based on the reachability ID.
    private var retractReachabilityIndicatorCallsCount: Int {
        userIndicatorController
            .retractIndicatorWithIdReceivedInvocations
            .filter { $0 == "io.element.elementx.reachability.notification" }
            .count
    }
    
    private var retractSyncingIndicatorCallsCount: Int {
        userIndicatorController
            .retractIndicatorWithIdReceivedInvocations
            .filter { $0 == "StaleDataIndicator" }
            .count
    }
}
