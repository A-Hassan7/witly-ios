//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// The bottom bar with Chats, Ask Witly, You and search, as `WITLY_BAR=1` shows it.
struct WitlyBarTests {
    typealias HomeTab = UserSessionFlowCoordinator.HomeTab
    
    nonisolated enum Tab: CaseIterable, Sendable {
        case chats, ask, you, search
    }
    
    /// Everything that opens a chat from outside the app.
    nonisolated enum Way: CaseIterable, Sendable {
        case notification, link, share
    }
    
    // MARK: The tabs
    
    @Test
    func theBarHasThreeTabsAndSearchWhereItFloats() {
        for hasSearch in [true, false] {
            let session = UserSessionMock(.init(clientProxy: ClientProxyMock(.init())))
            let coordinator = NavigationTabCoordinator<HomeTab>()
            let witlyTabs = WitlyTabs(userSession: session, assistant: .preview(), navigationTabCoordinator: coordinator, hasSearch: hasSearch)
            let tabs = witlyTabs.tabs(chats: .init(coordinator: BlankCoordinator(),
                                                   details: .init(tag: .chats, title: "Chats", icon: \.chat, selectedIcon: \.chatSolid)))
            #expect(tabs.map(\.details.tag) == [.chats, .witlyAsk, .witlyYou] + (hasSearch ? [.search] : []))
            #expect(tabs.map(\.details.title) == ["Chats", "Ask Witly", "You"] + (hasSearch ? ["Search chats"] : []))
            // The message field of Ask Witly is right above the bar.
            #expect(tabs.filter { $0.details.witly?.shrinksBar == false }.map(\.details.tag) == [.witlyAsk])
            #expect(tabs.map(\.details.isSearch) == [false, false, false] + (hasSearch ? [true] : []))
        }
    }
    
    @Test
    func withoutTheBarThereIsOneTabAndSettingsIsASheet() async throws {
        let app = App(showsBar: false)
        #expect(app.tabs.tabCoordinators.count == 1)
        
        app.flow.handleAppRoute(.settings, animated: false)
        try await waitUntil { app.tabs.sheetCoordinator != nil }
        #expect(app.tabs.selectedTab == .chats)
    }
    
    @Test
    func theBarGoesOnAPageInsideATab() {
        let stack = NavigationStackCoordinator()
        stack.setRootCoordinator(BlankCoordinator())
        let details = NavigationTabCoordinator<HomeTab>.TabDetails(tag: .witlyYou, title: "You", icon: \.chat, selectedIcon: \.chat)
        details.witly = WitlyTab { !stack.stackCoordinators.isEmpty }
        #expect(details.barVisibility(in: .compact) == .automatic)
        
        stack.push(BlankCoordinator())
        #expect(details.barVisibility(in: .compact) == .hidden)
        #expect(details.barVisibility(in: .regular) == .automatic)
    }
    
    @Test
    func youShowsTheUsersPicture() async throws {
        let profile = CurrentValueSubject<UserProfile, Never>(.init(userID: "@me:example.com", displayName: "Me"))
        let provider = MediaProviderMock(.init())
        let photo = UIGraphicsImageRenderer(size: .init(width: 80, height: 40)).image { context in
            UIColor.red.setFill()
            context.fill(.init(x: 0, y: 0, width: 80, height: 40))
        }
        provider.loadImageRetryingOnReconnectionSizeClosure = { _, _ in Task { photo } }
        let picture = WitlyTabPicture(profile: profile.asCurrentValuePublisher(), mediaProvider: provider)
        let initial = picture.light
        #expect(initial.size == .init(width: 26, height: 26))
        #expect(initial.renderingMode == .alwaysOriginal)
        
        profile.send(.init(userID: "@me:example.com", displayName: "Me", avatarURL: .mockMXCUserAvatar))
        try await waitUntil { picture.light !== initial }
        #expect(picture.light.size == .init(width: 26, height: 26))
    }
    
    // MARK: Opening a chat
    
    @Test(arguments: Tab.allCases, Way.allCases)
    func aNotificationALinkAndAShareOpenTheChatFromEveryTab(tab: Tab, way: Way) async throws {
        let app = App()
        app.tabs.selectedTab = homeTab(tab)
        
        app.flow.handleAppRoute(route(way), animated: false)
        
        #expect(app.tabs.selectedTab == .chats)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        #expect(app.flow.isDisplayingRoomScreen(withRoomID: "1"))
        
        // It isn't on the screen any more, so its notifications show again.
        app.tabs.selectedTab = .witlyAsk
        #expect(!app.flow.isDisplayingRoomScreen(withRoomID: "1"))
    }
    
    @Test(arguments: Way.allCases)
    func whatIsOpenOverYouGoes(way: Way) async throws {
        let app = App()
        let settings = try #require(app.settings)
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        app.you.setSheetCoordinator(BlankCoordinator())
        app.you.setFullScreenCoverCoordinator(BlankCoordinator())
        
        app.flow.handleAppRoute(route(way), animated: false)
        
        #expect(app.you.sheetCoordinator == nil)
        #expect(app.you.fullScreenCoverCoordinator == nil)
        #expect(app.you.stackCoordinators.isEmpty)
        #expect(app.settings !== settings)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
    }
    
    /// Sheets that a page shows by itself aren't known to any coordinator, so this looks at what is on the screen.
    @Test
    func aSheetOfThePageItselfGoes() async throws {
        let app = App()
        let window = try app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .witlyYou
        let viewModel = try app.settingsViewModel()
        try await waitUntil { app.tabs.selectedTab == .witlyYou && viewModel.context.viewState.userProfile.id == "@me:example.com" }
        try await Task.sleep(for: .milliseconds(500))
        viewModel.context.isPresentingStatusPicker = true
        try await waitUntil { window.rootViewController?.presentedViewController != nil }
        
        app.flow.handleAppRoute(route(.notification), animated: true)
        
        try await waitUntil { window.rootViewController?.presentedViewController == nil }
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        #expect(app.tabs.selectedTab == .chats)
        
        // It doesn't come back with You.
        app.tabs.selectedTab = .witlyYou
        try await Task.sleep(for: .milliseconds(500))
        #expect(window.rootViewController?.presentedViewController == nil)
    }
    
    @Test
    func switchingTabsByHandKeepsThePlaceInYou() {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        
        app.tabs.selectedTab = .chats
        app.tabs.selectedTab = .witlyYou
        #expect(app.you.stackCoordinators.count == 1)
    }
    
    // MARK: Lock, verification and log out
    
    /// Element clears the route before it shows the screen that confirms a device.
    @Test(arguments: Tab.allCases)
    func clearingTheRouteClosesSheetsButNotTheVerification(tab: Tab) {
        let app = App()
        app.tabs.selectedTab = homeTab(tab)
        let verification = BlankCoordinator()
        app.tabs.setFullScreenCoverCoordinator(verification)
        if tab == .you {
            app.you.setSheetCoordinator(BlankCoordinator())
        }
        
        app.flow.clearRoute(animated: false)
        
        #expect(app.you.sheetCoordinator == nil)
        #expect(app.tabs.fullScreenCoverCoordinator === verification)
        #expect(app.tabs.selectedTab == homeTab(tab))
    }
    
    @Test
    func loggingOutFromYouAsksFirst() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        var isLoggedOut = false
        let cancellable = app.flow.actionsPublisher.sink { action in
            if case .logout = action {
                isLoggedOut = true
            }
        }
        defer { cancellable.cancel() }
        
        try app.settingsViewModel().context.send(viewAction: .logout)
        
        try await waitUntil { app.root.alertInfo != nil }
        #expect(app.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(!isLoggedOut)
        app.root.alertInfo?.primaryButton.action?()
        #expect(isLoggedOut)
    }
    
    // MARK: Ways to You
    
    @Test
    func settingsOpensYouAtItsFirstPage() {
        let app = App()
        app.you.push(BlankCoordinator())
        
        app.flow.handleAppRoute(.settings, animated: true)
        
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.tabs.sheetCoordinator == nil)
        #expect(app.settings != nil)
        #expect(app.you.stackCoordinators.isEmpty)
    }
    
    @Test
    func theRecoveryCodeOpensInYou() async throws {
        let app = App()
        app.flow.handleAppRoute(.chatBackupSettings, animated: true)
        
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.tabs.sheetCoordinator == nil)
        try await waitUntil { app.you.stackCoordinators.count == 1 }
    }
    
    // MARK: Ways to and from Ask Witly
    
    @Test
    func askWitlyIsATabAndAChatsConversationASheet() {
        let app = App()
        app.assistant.actions.send(.showConversation(.inbox))
        #expect(app.tabs.selectedTab == .witlyAsk)
        #expect(app.tabs.sheetCoordinator == nil)
        
        app.assistant.actions.send(.showConversation(.room(id: "1")))
        #expect(app.tabs.sheetCoordinator is WitlyAssistantSheetCoordinator)
        
        app.assistant.actions.send(.showConversation(.inbox))
        #expect(app.tabs.sheetCoordinator == nil)
    }
    
    @Test
    func askWitlyLeavesASheetOfYouAlone() {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.setSheetCoordinator(BlankCoordinator())
        
        app.assistant.actions.send(.showConversation(.inbox))
        app.assistant.actions.send(.showCreation("1"))
        
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.tabs.sheetCoordinator == nil)
        #expect(app.you.sheetCoordinator != nil)
    }
    
    @Test
    func aMessageBehindAnAnswerAndTheCreditsOpenAtOnce() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        app.assistant.actions.send(.openMessage(roomID: "1", eventID: "1"))
        #expect(app.tabs.selectedTab == .chats)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        
        app.tabs.selectedTab = .witlyAsk
        app.assistant.actions.send(.showCredits)
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.you.stackCoordinators.count == 1)
    }
    
    // MARK: Search
    
    @Test
    func searchLooksThroughChatsByNameAndForgetsItWhenLeft() async throws {
        let provider = RoomSummaryProviderMock(.init(state: .loaded([RoomSummary].mockRooms + [RoomSummary].mockInvites)))
        let search = WitlyChatSearch(roomSummaryProvider: provider)
        try await Task.sleep(for: .milliseconds(50))
        #expect(search.chats.isEmpty)
        
        search.appeared()
        #expect(provider.setFilterReceivedFilter == .all(filters: []))
        try await waitUntil { !search.chats.isEmpty }
        let invites = Set([RoomSummary].mockInvites.map(\.id))
        #expect(search.chats.allSatisfy { !invites.contains($0.id) })
        
        search.query = " Foundation "
        #expect(provider.setFilterReceivedFilter == .search(query: "Foundation"))
        
        search.disappeared()
        #expect(provider.setFilterReceivedFilter == .excludeAll)
        #expect(search.query.isEmpty)
        try await Task.sleep(for: .milliseconds(50))
        #expect(search.chats.isEmpty)
    }
    
    @Test
    func aRequestOnInstagramShowsOnlyOnceSomethingIsTyped() async throws {
        var chats = Array([RoomSummary].mockRooms.prefix(2))
        chats[0].platform = .instagram
        let waiting = chats[0].id
        let requests = WitlyRequests(chats: CurrentValueSubject(chats)) { ids in
            Dictionary(uniqueKeysWithValues: ids.map { ($0, WitlyBridgeNote(isRequest: true)) })
        }
        try await waitUntil { requests.requestIDs == [waiting] }
        
        let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(chats)))) { requests }
        search.appeared()
        try await waitUntil { !search.chats.isEmpty }
        #expect(!search.chats.map(\.id).contains(waiting))
        
        search.query = chats[0].name
        try await waitUntil { search.chats.map(\.id).contains(waiting) }
    }
    
    /// The inbox and the search know the same requests.
    @Test
    func theInboxIsFoundForItsRequests() {
        let app = App()
        let stack = (app.tabs.tabCoordinators.first as? NavigationSplitCoordinator)?.sidebarCoordinator as? NavigationStackCoordinator
        #expect(stack?.rootCoordinator is HomeScreenCoordinator)
    }
    
    // MARK: - Helpers
    
    private func homeTab(_ tab: Tab) -> HomeTab {
        switch tab {
        case .chats: .chats
        case .ask: .witlyAsk
        case .you: .witlyYou
        case .search: .search
        }
    }
    
    private func route(_ way: Way) -> AppRoute {
        switch way {
        case .notification: .event(eventID: "1", roomID: "1", via: [])
        case .link: .room(roomID: "1", via: [])
        case .share: .share(.text(roomID: "1", text: "Hello"))
        }
    }
    
    private func waitUntil(_ condition: () throws -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<500 {
            if try condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("It took too long", sourceLocation: sourceLocation)
    }
}

/// The signed-in app on invented chats.
private final class App {
    let root = NavigationRootCoordinator()
    let assistant = WitlyAssistant.preview()
    let flow: UserSessionFlowCoordinator
    let tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
    
    init(showsBar: Bool = true) {
        let clientProxy = ClientProxyMock(.init(userID: "@me:example.com", roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))))
        clientProxy.isOnlyDeviceLeftReturnValue = .success(false)
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        clientProxy.secureBackupController = SecureBackupControllerMock(.init())
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        // The onboarding isn't part of this.
        userSession.userSettings.account.hasRunIdentityConfirmationOnboarding = true
        userSession.userSettings.app.hasRunNotificationPermissionsOnboarding = true
        userSession.userSettings.app.analyticsConsentState = .optedOut
        let parameters = CommonFlowParameters(userSession: userSession,
                                              availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                              bugReportService: BugReportServiceMock(.init()),
                                              timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                              emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                              linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                              appMediator: AppMediatorMock(.init()),
                                              analytics: AnalyticsServiceMock(.init()),
                                              userIndicatorController: UserIndicatorControllerMock(),
                                              stateMachineFactory: PublishedStateMachineFactory(),
                                              witlyAssistant: assistant)
        flow = UserSessionFlowCoordinator(isNewLogin: false, navigationRootCoordinator: root,
                                          appLockService: AppLockServiceMock.mock(pinCode: nil),
                                          flowParameters: parameters, witlyShowsBar: showsBar)
        flow.start()
        guard let tabs = root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab> else {
            fatalError("The session shows its tabs")
        }
        self.tabs = tabs
    }
    
    /// The navigation stack of the open chat.
    var chat: NavigationStackCoordinator? {
        (tabs.tabCoordinators.first as? NavigationSplitCoordinator)?.detailCoordinator as? NavigationStackCoordinator
    }
    
    var you: NavigationStackCoordinator {
        guard let stack = tabs.tabCoordinators.compactMap({ ($0 as? WitlyTabCoordinator)?.content as? NavigationStackCoordinator }).first else {
            fatalError("There is no bar")
        }
        return stack
    }
    
    var settings: SettingsScreenCoordinator? {
        you.rootCoordinator as? SettingsScreenCoordinator
    }
    
    func settingsViewModel() throws -> SettingsScreenViewModelProtocol {
        let settings = try #require(settings)
        return try #require(Mirror(reflecting: settings).descendant("viewModel") as? SettingsScreenViewModelProtocol)
    }
    
    func show() throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: root.toPresentable())
        window.isHidden = false
        return window
    }
}

private final class BlankCoordinator: CoordinatorProtocol { }
