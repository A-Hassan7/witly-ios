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
            // The list of chats has a button right below the bar of an iPad.
            #expect(tabs.filter { $0.details.witly?.hasGapBelowBar == true }.map(\.details.tag) == [.chats])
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
    
    /// The new page brings a stack of its own, which the tab can't see.
    @Test
    func theBarGoesOnThePastQuestionsOfAskWitly() throws {
        let app = App()
        let witlyTabs = WitlyTabs(userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init()))), assistant: .preview(), navigationTabCoordinator: app.tabs)
        let tabs = witlyTabs.tabs(chats: .init(coordinator: BlankCoordinator(),
                                               details: .init(tag: .chats, title: "Chats", icon: \.chat, selectedIcon: \.chatSolid)))
        let tab = try #require(tabs.first { $0.details.tag == .witlyAsk })
        let ask = try #require(tab.coordinator as? WitlyAskTabCoordinator)
        #expect(tab.details.barVisibility(in: .compact) == .automatic)
        
        ask.visit.hasPushedPage = true
        #expect(tab.details.barVisibility(in: .compact) == .hidden)
        #expect(tab.details.barVisibility(in: .regular) == .automatic)
        
        ask.renew()
        #expect(tab.details.barVisibility(in: .compact) == .automatic)
    }
    
    /// "Show my code" in the question before a log-out: a second tap hit "Your devices" below it.
    @Test("From the answer to an alert until its page is open the page below takes no tap")
    func nothingBelowIsTappedWhileAPageOpens() async throws {
        let lateTaps = WitlyLateTaps { [] }
        let witlyTabs = WitlyTabs(userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init()))), assistant: .preview(),
                                  navigationTabCoordinator: App().tabs, lateTaps: lateTaps)
        var (isAlertThere, isOpen) = (true, false)
        witlyTabs.isPageCovered = { isAlertThere }
        #expect(!lateTaps.stopsTap(at: .zero))
        
        witlyTabs.afterAlert { isOpen = true }
        #expect(lateTaps.stopsTap(at: .zero))
        try await Task.sleep(for: .milliseconds(200))
        isAlertThere = false
        try await waitUntil { isOpen }
        #expect(lateTaps.stopsTap(at: .zero), "The page is on its way in")
        #expect(!lateTaps.stopsTap(at: .zero, begunAt: .now + WitlyRestTime.page))
    }
    
    @Test("A page of You that is opened from another tab stops taps too", arguments: [true, false])
    func nothingInYouIsTappedWhileItsPageOpens(isVisit: Bool) {
        let lateTaps = WitlyLateTaps { [] }
        let witlyTabs = WitlyTabs(userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init()))), assistant: .preview(),
                                  navigationTabCoordinator: App().tabs, lateTaps: lateTaps)
        var isOpen = false
        if isVisit {
            witlyTabs.visitYou { isOpen = true }
        } else {
            witlyTabs.showYou { isOpen = true }
        }
        #expect(isOpen)
        #expect(lateTaps.stopsTap(at: .zero))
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
        let window = try await app.show()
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
        // It looks at the backup once more first.
        try await waitUntil { isLoggedOut }
    }
    
    @Test
    func switchingTheAccountFromYouIsAskedForOnce() throws {
        let app = App()
        // You starts over each time.
        app.flow.handleAppRoute(.settings, animated: false)
        app.flow.handleAppRoute(.settings, animated: false)
        var switches: [String] = []
        let cancellable = app.flow.actionsPublisher.sink { action in
            if case .switchAccount(let userID, _) = action {
                switches.append(userID)
            }
        }
        defer { cancellable.cancel() }
        
        try app.settingsViewModel().context.send(viewAction: .switchAccount(userID: "@other:example.com"))
        
        #expect(switches == ["@other:example.com"])
    }
    
    // MARK: Deleting the account
    
    @Test
    func deletingTheAccountCoversTheBar() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        try app.settingsViewModel().context.send(viewAction: .witlyAccountManagement)
        try await waitUntil { app.you.stackCoordinators.last is WitlyAccountManagementScreenCoordinator }
        let page = try #require(app.you.stackCoordinators.last)
        let viewModel = try #require(Mirror(reflecting: page).descendant("viewModel") as? WitlyAccountManagementScreenViewModel)
        
        viewModel.context.send(viewAction: .deleteAccount)
        
        #expect(app.deletion != nil)
        #expect(app.you.stackCoordinators.count == 1)
    }
    
    /// Also after it is deleted, until the user has read that.
    @Test
    func nothingLeavesADeletionThatIsUnderWay() throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.flow.witlyShowAccountDeletion()
        let deletion = try #require(app.deletion)
        app.flow.witlyIsDeletingAccountSubject.send(true)
        
        for way in Way.allCases {
            app.flow.handleAppRoute(route(way), animated: false)
        }
        for other in [AppRoute.settings, .chatBackupSettings, .search] {
            app.flow.handleAppRoute(other, animated: false)
        }
        app.flow.clearRoute(animated: false)
        app.assistant.actions.send(.showConversation(.inbox))
        app.assistant.actions.send(.showCreation("1"))
        
        #expect(app.deletion === deletion)
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.tabs.sheetCoordinator == nil)
        #expect(app.chat == nil)
    }
    
    @Test(arguments: Way.allCases)
    func aChatStillOpensBeforeTheDeletionIsSent(way: Way) async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.flow.witlyShowAccountDeletion()
        
        app.flow.handleAppRoute(route(way), animated: false)
        
        #expect(app.deletion == nil)
        #expect(app.tabs.selectedTab == .chats)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
    }
    
    /// The root flow holds what comes from outside the app while the session is covered.
    @Test
    func onlyADeletionThatIsUnderWayHoldsWhatIsOpened() {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        #expect(!app.flow.witlyIsCovered)
        app.flow.witlyShowAccountDeletion()
        #expect(!app.flow.witlyIsCovered)
        app.flow.witlyIsDeletingAccountSubject.send(true)
        #expect(app.flow.witlyIsCovered)
        
        // It failed, and the page still says so.
        app.flow.witlyIsDeletingAccountSubject.send(false)
        #expect(app.deletion != nil)
        #expect(!app.flow.witlyIsCovered)
        
        // For the chat picker, which another flow shows.
        #expect(app.flow.witlyMakeRoom(animated: false))
        #expect(app.deletion == nil)
        #expect(!app.flow.witlyMakeRoom(animated: false))
    }
    
    @Test
    func settingsClosesADeletionThatIsNotSent() {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.flow.witlyShowAccountDeletion()
        
        app.flow.handleAppRoute(.settings, animated: false)
        
        #expect(app.deletion == nil)
        #expect(app.tabs.selectedTab == .witlyYou)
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
    func settingsClosesWhatAskWitlyHasOpen() {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        let visit = app.ask.visit.id
        
        app.flow.handleAppRoute(.settings, animated: true)
        
        #expect(app.ask.visit.id != visit)
        #expect(app.tabs.selectedTab == .witlyYou)
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func searchClosesWhatIsOpen() {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.setSheetCoordinator(BlankCoordinator())
        app.flow.handleAppRoute(.search, animated: false)
        #expect(app.you.sheetCoordinator == nil)
        #expect(app.tabs.selectedTab == .search)
        
        app.tabs.selectedTab = .witlyAsk
        let visit = app.ask.visit.id
        app.flow.handleAppRoute(.search, animated: false)
        #expect(app.ask.visit.id != visit)
        #expect(app.tabs.selectedTab == .search)
    }
    
    /// The page is made when the app starts, maybe without a network.
    @Test
    func youAsksAgainWhetherThereIsAStatus() async throws {
        let app = App(hasStatus: false)
        let context = try app.settingsViewModel().context
        try await waitUntil { app.clientProxy.isUserStatusSupportedCallsCount > 0 }
        #expect(!context.viewState.showUserStatusInput)
        
        app.clientProxy.isUserStatusSupportedReturnValue = .success(true)
        context.send(viewAction: .witlyAppeared)
        try await waitUntil { context.viewState.showUserStatusInput }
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
    
    /// The new page names the chat, and has the way back to it.
    @Test
    func aChatsConversationKnowsItsChat() throws {
        let app = App()
        let chat = try #require([RoomSummary].mockRooms.first)
        app.clientProxy.roomSummaryForIdentifierClosure = { $0 == chat.id ? chat : nil }
        
        app.assistant.actions.send(.showConversation(.room(id: chat.id)))
        
        let coordinator = try #require(app.tabs.sheetCoordinator as? WitlyAssistantSheetCoordinator)
        #expect(coordinator.sheet.room == .init(id: chat.id, name: chat.name, isDirect: chat.isDirect))
        coordinator.sheet.onClose()
        #expect(app.tabs.sheetCoordinator == nil)
    }
    
    /// On an iPad the user can leave the tab while the past questions are open, and choose one of them under AI credits.
    @Test
    func thePastQuestionsMakeRoomForTheConversation() {
        let app = App()
        app.ask.visit.hasPushedPage = true
        app.tabs.selectedTab = .witlyYou
        let visit = app.ask.visit.id
        
        app.assistant.actions.send(.showConversation(.inbox))
        
        #expect(app.tabs.selectedTab == .witlyAsk)
        #expect(app.ask.visit.id != visit)
        #expect(!app.ask.visit.hasPushedPage)
        
        // Otherwise the page stays as the user left it.
        let latest = app.ask.visit.id
        app.assistant.actions.send(.showConversation(.inbox))
        #expect(app.ask.visit.id == latest)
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
    
    /// "See credits" is in Create too, which the page shows by itself.
    @Test
    func theCreditsCloseWhatAskWitlyHasOpen() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        let window = try await app.showCovered()
        defer { window.isHidden = true }
        let visit = app.ask.visit.id
        
        app.assistant.actions.send(.showCredits)
        
        #expect(app.ask.visit.id != visit)
        try await waitUntil { app.tabs.selectedTab == .witlyYou }
        #expect(app.you.stackCoordinators.count == 1)
    }
    
    /// Such as from the message that a picture is ready.
    @Test
    func whatWasMadeShowsInPlaceOfWhatAskWitlyHasOpen() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        let window = try await app.showCovered()
        defer { window.isHidden = true }
        let visit = app.ask.visit.id
        
        app.assistant.actions.send(.showCreation("1"))
        
        #expect(app.ask.visit.id != visit)
        try await waitUntil { app.tabs.sheetCoordinator is WitlyAssistantSheetCoordinator }
        #expect(app.tabs.selectedTab == .witlyAsk)
    }
    
    @Test
    func aSheetThatAPageOfYouShowsByItselfIsLeftAlone() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        let window = try await app.showCovered()
        defer { window.isHidden = true }
        
        app.assistant.actions.send(.showConversation(.inbox))
        app.assistant.actions.send(.showCreation("1"))
        
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.tabs.sheetCoordinator == nil)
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
    
    /// From "Flirting", a page that the Board pushes in You.
    @Test
    func theIdeasOfAChatOpenFromAPageInsideYou() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        
        app.assistant.showIdeas(in: "1")
        
        #expect(app.tabs.selectedTab == .chats)
        #expect(app.you.stackCoordinators.isEmpty)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
    }
    
    /// "Send to another chat". The chat picker is a sheet of the root flow, so nothing here may be open then.
    @Test(arguments: Tab.allCases)
    func aCreationWithoutAChatAsksTheRootFlowForThePicker(tab: Tab) async throws {
        let app = App()
        app.tabs.selectedTab = homeTab(tab)
        var shared: [ShareExtensionPayload] = []
        let subscription = app.flow.actionsPublisher.sink { action in
            guard case .witlyShareWithoutRoom(let payload) = action else { return }
            shared.append(payload)
        }
        defer { subscription.cancel() }
        
        let file = URL(filePath: "/moon.jpg")
        app.assistant.actions.send(.send(file: file, roomID: nil))
        
        try await waitUntil { !shared.isEmpty }
        #expect(shared == [.mediaFiles(roomID: nil, mediaFiles: [.init(url: file, suggestedName: nil)])])
        #expect(app.tabs.selectedTab == homeTab(tab))
        #expect(!app.flow.witlyMakeRoom(animated: false))
    }
    
    /// Such as "Your creations" on the page about credits.
    @Test
    func aSheetOfThePageItselfMakesRoomForTheChatPicker() async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .witlyYou
        let viewModel = try app.settingsViewModel()
        try await waitUntil { app.tabs.selectedTab == .witlyYou && viewModel.context.viewState.userProfile.id == "@me:example.com" }
        try await Task.sleep(for: .milliseconds(500))
        viewModel.context.isPresentingStatusPicker = true
        try await waitUntil { window.rootViewController?.presentedViewController != nil }
        
        #expect(app.flow.witlyMakeRoom(animated: true))
        
        try await waitUntil { window.rootViewController?.presentedViewController == nil }
        #expect(!app.flow.witlyMakeRoom(animated: true))
    }
    
    // MARK: Search
    
    @Test
    func searchLooksThroughChatsByNameAndForgetsItWhenLeft() async throws {
        let provider = RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))
        let search = WitlyChatSearch(roomSummaryProvider: provider)
        try await Task.sleep(for: .milliseconds(50))
        #expect(search.chats.isEmpty)
        
        search.appeared()
        #expect(provider.setFilterReceivedFilter == .all(filters: []))
        try await waitUntil { !search.chats.isEmpty }
        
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
        
        // swiftlint:disable:next trailing_closure - It would be taken for the first closure, hidesInviteAvatars.
        let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(chats))), requests: { requests })
        search.appeared()
        try await waitUntil { !search.chats.isEmpty }
        #expect(!search.chats.map(\.id).contains(waiting))
        
        search.query = chats[0].name
        try await waitUntil { search.chats.map(\.id).contains(waiting) }
    }
    
    @Test
    func theSearchStaysAsItIsBehindAChat() async throws {
        var isChatOpen = false
        var isSelected = true
        let provider = RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))
        let search = WitlyChatSearch(roomSummaryProvider: provider, isChatOpen: { isChatOpen }, isSelected: { isSelected })
        search.appeared()
        try await waitUntil { !search.chats.isEmpty }
        search.query = "Foundation"
        
        isChatOpen = true
        search.disappeared()
        isChatOpen = false
        search.chatClosed()
        
        #expect(search.wasCovered)
        #expect(search.isShown)
        #expect(search.query == "Foundation")
        #expect(provider.setFilterReceivedFilter == .search(query: "Foundation"))
        #expect(!search.chats.isEmpty)
        
        isSelected = false
        search.disappeared()
        #expect(search.query.isEmpty)
        #expect(!search.isShown)
    }
    
    @Test("SwiftUI can say that the page is gone while it is in front")
    func theSearchStaysWhileItsTabIsShown() async throws {
        var isSelected = true
        // swiftlint:disable:next trailing_closure - It would be taken for the first closure, hidesInviteAvatars.
        let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))), isSelected: { isSelected })
        search.appeared()
        try await waitUntil { !search.chats.isEmpty }
        search.query = "Foundation"
        
        search.disappeared()
        #expect(search.isShown)
        #expect(search.query == "Foundation")
        #expect(!search.chats.isEmpty)
        #expect(!search.wasCovered)
        
        isSelected = false
        search.disappeared()
        #expect(!search.isShown)
        #expect(search.query.isEmpty)
        #expect(search.chats.isEmpty)
    }
    
    /// Opened from the search, with its words, so that Back leads here.
    @Test
    func theSearchStaysAsItIsBehindAskWitly() async throws {
        var isAskOpen = false
        var isSelected = true
        let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))),
                                     isAskOpen: { isAskOpen }, isSelected: { isSelected })
        search.appeared()
        search.query = "Foundation"
        search.origin = .chats
        try await waitUntil { !search.chats.isEmpty }
        
        isAskOpen = true
        isSelected = false
        #expect(!search.isLeft)
        search.disappeared()
        #expect(search.wasCovered)
        #expect(search.query == "Foundation")
        #expect(!search.chats.isEmpty)
        
        isAskOpen = false
        #expect(search.isLeft)
        search.forget()
        #expect(search.query.isEmpty)
        #expect(search.origin == nil)
    }
    
    #if DEBUG
    @Test
    func whatIsTypedInAMadeUpChatIsSaved() async throws {
        let roomProxy = try #require(WitlyMadeUp.chats.first).roomProxy
        let draft = ComposerDraftProxy(plainText: "Hello", htmlText: nil, draftType: .newMessage)
        let result = await roomProxy.saveDraft(draft.toRust, threadRootEventID: nil)
        #expect(throws: Never.self) { try result.get() }
    }
    #endif
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func backFromAFoundChatLeadsToTheSearch() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "Room"
        try await app.openFoundChat("1")
        search.disappeared() // As the page does behind the chat.
        
        #expect(app.tabs.selectedTab == .search)
        #expect(app.chat == nil)
        #expect(app.flow.isDisplayingRoomScreen(withRoomID: "1"))
        #expect(!app.flow.isDisplayingRoomScreen(withRoomID: "2"))
        
        // Not while the chat is there.
        try app.searchCoordinator().onCancel()
        app.searchStack?.pop()
        #expect(app.tabs.selectedTab == .search)
        #expect(search.query == "Room")
        #expect(search.isShown)
        #expect(!app.flow.isDisplayingRoomScreen(withRoomID: "1"))
        
        // The next one opens too.
        try await app.openFoundChat("2")
        #expect(app.flow.isDisplayingRoomScreen(withRoomID: "2"))
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test(arguments: Way.allCases)
    func anotherChatOpensFromAFoundChat(way: Way) async throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "Room"
        try await app.openFoundChat("2")
        
        app.flow.handleAppRoute(route(way), animated: false)
        
        #expect(app.tabs.selectedTab == .chats)
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
        #expect(search.query.isEmpty)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        #expect(app.flow.isDisplayingRoomScreen(withRoomID: "1"))
    }
    
    /// The chat picker of a share opens over the tabs. A search that starts anew behind it would bring the keyboard over it.
    @available(iOS 26, *) // There is no such tab before.
    @Test(arguments: [Tab.chats, .ask, .you])
    func clearingTheRouteEndsTheSearchBehindAFoundChat(tab: Tab) async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = homeTab(tab)
        app.tabs.selectedTab = .search
        let search = try app.search()
        try await waitUntil { search.isShown }
        try await app.openFoundChat("1")
        
        app.flow.clearRoute(animated: true)
        
        #expect(app.tabs.selectedTab == homeTab(tab))
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
        // The page behind the chat could still appear for a moment.
        try await Task.sleep(for: .seconds(1))
        #expect(!search.isShown)
        #expect(app.tabs.selectedTab == homeTab(tab))
        
        // It opens as always the next time.
        app.tabs.selectedTab = .search
        try await waitUntil { search.isShown }
    }
    
    /// SwiftUI doesn't call `onAppear` again when the page wasn't taken away yet.
    @available(iOS 26, *) // There is no such tab before.
    @Test("A search that is opened again at once has its chats", arguments: [0, 20, 50])
    func searchOpenedAgainAtOnce(milliseconds: Int) async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .search
        let search = try app.search()
        try await waitUntil { search.isShown }
        try await app.openFoundChat("1")
        
        app.flow.clearRoute(animated: true)
        // The page behind the chat can still appear for a moment.
        try await waitUntil { !search.isShown }
        if milliseconds > 0 {
            try await Task.sleep(for: .milliseconds(milliseconds))
        }
        app.tabs.selectedTab = .search
        
        try await waitUntil { search.isShown }
        // What is still to come from the first time doesn't end it.
        try await Task.sleep(for: .seconds(1))
        #expect(search.isShown)
        #expect(app.tabs.selectedTab == .search)
    }
    
    /// Such as on an iPad, where the bar stays on every page.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func theTabBehindAFoundChatStaysAsItWasLeft() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        app.flow.clearRoute(animated: true)
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.you.stackCoordinators.count == 1)
        
        app.tabs.selectedTab = .witlyAsk
        let visit = app.ask.visit.id
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        app.flow.clearRoute(animated: true)
        #expect(app.tabs.selectedTab == .witlyAsk)
        #expect(app.ask.visit.id == visit)
    }
    
    /// First the sheet goes, then the root flow asks again, and the chat goes once the picker opens.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func aSheetOverAFoundChatMakesRoomForTheChatPicker() async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        app.tabs.selectedTab = .search
        let search = try app.search()
        try await waitUntil { search.isShown }
        try await app.openFoundChat("1")
        app.assistant.actions.send(.showConversation(.room(id: "1")))
        #expect(app.tabs.sheetCoordinator is WitlyAssistantSheetCoordinator)
        
        #expect(app.flow.witlyMakeRoom(animated: true))
        #expect(app.tabs.sheetCoordinator == nil)
        #expect(app.flow.isDisplayingRoomScreen(withRoomID: "1"))
        try await Task.sleep(for: .milliseconds(600))
        #expect(!app.flow.witlyMakeRoom(animated: true))
        
        app.flow.clearRoute(animated: true)
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.you.stackCoordinators.count == 1)
        // The page behind the chat could still appear for a moment.
        try await Task.sleep(for: .seconds(1))
        #expect(!search.isShown)
        #expect(app.tabs.selectedTab == .witlyYou)
    }
    
    /// Nothing tells the search yet that it is covered.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func clearingTheRouteEndsTheSearchWhileItsChatLoads() throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "Room"
        try app.searchCoordinator().onOpen("1")
        
        app.flow.clearRoute(animated: true)
        
        #expect(app.tabs.selectedTab == .chats)
        #expect(!search.isShown)
        #expect(search.query.isEmpty)
    }
    
    /// A chat only goes onto the stack once it has loaded.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func aFoundChatThatIsStillLoadingDoesNotOpenLater() async throws {
        let app = App()
        let rooms = app.clientProxy.roomForIdentifierClosure
        var hasLoaded = false
        app.clientProxy.roomForIdentifierClosure = { id in
            if id == "2" {
                try? await Task.sleep(for: .milliseconds(300))
                hasLoaded = true
            }
            return await rooms?(id)
        }
        app.tabs.selectedTab = .search
        try app.searchCoordinator().onOpen("2")
        try app.searchCoordinator().onCancel()
        #expect(app.tabs.selectedTab == .search)
        
        app.flow.handleAppRoute(route(.notification), animated: false)
        
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator && hasLoaded }
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
        #expect(app.tabs.selectedTab == .chats)
        
        // The search still opens chats.
        app.tabs.selectedTab = .search
        try await app.openFoundChat("3")
        #expect(app.flow.isDisplayingRoomScreen(withRoomID: "3"))
    }
    
    /// Each has a message field of its own, and the last to close would decide what is kept of it.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func theSameChatIsNeverOpenInChatsAndInTheSearch() async throws {
        let app = App()
        app.flow.handleAppRoute(.room(roomID: "1", via: []), animated: false)
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        #expect(app.chat == nil)
        
        // From the list in Chats, which an iPad's bar leads to with a chat open.
        app.tabs.selectedTab = .chats
        try app.openFromTheList("1")
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
        
        // Another one is left alone.
        app.tabs.selectedTab = .search
        try await app.openFoundChat("2")
        #expect(app.chat?.rootCoordinator is RoomScreenCoordinator)
        
        // Its notification, while Chats is shown.
        app.tabs.selectedTab = .chats
        app.flow.handleAppRoute(.event(eventID: "1", roomID: "2", via: []), animated: false)
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func aLinkInAFoundChatOpensOnTopOfIt() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        
        app.flow.handleAppRoute(.childRoom(roomID: "2", via: []), animated: false)
        
        try await waitUntil { app.searchStack?.stackCoordinators.count == 2 }
        #expect(app.tabs.selectedTab == .search)
        #expect(app.chat == nil)
    }
    
    /// Such as from an answer of Ask Witly about this chat.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func aMessageOfAFoundChatOpensInIt() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        let chat = try #require(app.searchStack?.stackCoordinators.last)
        app.searchStack?.push(BlankCoordinator())
        
        app.assistant.actions.send(.openMessage(roomID: "1", eventID: "1"))
        
        try await waitUntil { app.searchStack?.stackCoordinators.last === chat }
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.searchStack?.stackCoordinators.count == 1)
        #expect(app.tabs.selectedTab == .search)
        #expect(app.chat == nil)
        
        // One of another chat opens in Chats.
        app.assistant.actions.send(.openMessage(roomID: "2", eventID: "1"))
        try await waitUntil { app.tabs.selectedTab == .chats }
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
    }
    
    /// From "Flirting" in You, which an iPad's bar leads to with a found chat open.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func theIdeasOfAFoundChatOpenInIt() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        let chat = try #require(app.searchStack?.stackCoordinators.last)
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        
        app.assistant.showIdeas(in: "1")
        
        #expect(app.tabs.selectedTab == .search)
        #expect(app.you.stackCoordinators.isEmpty)
        // The chat knows that they are wanted.
        #expect(!app.assistant.takeIdeasRequest(for: "1"))
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.searchStack?.stackCoordinators.count == 1)
        #expect(app.searchStack?.stackCoordinators.last === chat)
        #expect(app.chat == nil)
        
        // Those of another chat open in Chats.
        app.tabs.selectedTab = .witlyYou
        app.assistant.showIdeas(in: "2")
        #expect(app.tabs.selectedTab == .chats)
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func leavingAGroupThatWasFoundLeadsToTheSearch() async throws {
        let app = App()
        let group = JoinedRoomProxyMock(.init(id: "1", name: "Group"))
        let info = CurrentValueSubject<RoomInfoProxyProtocol, Never>(group.infoPublisher.value)
        group.infoPublisher = info.asCurrentValuePublisher()
        app.clientProxy.roomForIdentifierClosure = { _ in .joined(group) }
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        
        info.send(JoinedRoomProxyMock(.init(id: "1", name: "Group", membership: .left)).infoPublisher.value)
        
        try await waitUntil { app.searchStack?.stackCoordinators.isEmpty == true }
        #expect(app.tabs.selectedTab == .search)
        #expect(!app.flow.isDisplayingRoomScreen(withRoomID: "1"))
    }
    
    /// The provider for searching has no invitations.
    @Test
    func anInvitationShowsOnlyOnceItsNameIsTyped() async throws {
        let invites = [RoomSummary].mockInvites
        let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))),
                                     invitations: CurrentValueSubject([RoomSummary].mockRooms + invites))
        search.appeared()
        try await waitUntil { !search.chats.isEmpty }
        try await Task.sleep(for: .milliseconds(50))
        #expect(Set(search.chats.map(\.id)).isDisjoint(with: invites.map(\.id)))
        
        // A group has its name, and a chat between two the name of who invites.
        search.query = "first ROOM"
        try await waitUntil { search.chats.first?.id == invites[0].id }
        #expect(search.chats.first?.lastMessage == "Charlie invited you")
        #expect(search.chats.first?.inviter != nil, "A tap asks about it")
        search.query = "charlie"
        #expect(search.chats.first?.id == invites[1].id)
        #expect(search.chats.first?.name == "Charlie")
        #expect(search.chats.first?.lastMessage == "Invited you to chat")
        
        search.disappeared()
        #expect(search.chats.isEmpty)
    }
    
    @Test
    func theSearchSaysWhenNoChatHasTheName() async throws {
        let invites = [RoomSummary].mockInvites
        let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))),
                                     invitations: CurrentValueSubject(invites))
        search.appeared()
        #expect(!search.answer.isNothing(search.chats, for: search.query))
        
        search.query = "karoke"
        // Those from before say nothing about this word.
        #expect(!search.answer.isNothing([], for: search.query))
        try await waitUntil { search.answer.isNothing([], for: search.query) }
        try await waitUntil { search.answer.isNothing(search.chats, for: search.query) }
        
        // Only an invitation has this one.
        search.query = "charlie"
        try await waitUntil { search.answer.name == "charlie" }
        #expect(search.chats.first?.id == invites[1].id)
        #expect(!search.answer.isNothing(search.chats, for: search.query))
        
        search.query = ""
        #expect(!search.answer.isNothing([], for: search.query))
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func askWitlyInsteadLeadsFromTheSearchToItsTab() throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "karoke"
        
        try app.searchCoordinator().onAskWitly("karoke")
        search.disappeared() // As the page does when the tab is left.
        try app.searchCoordinator().onCancel()
        
        #expect(app.tabs.selectedTab == .witlyAsk)
        #expect(app.assistant.conversation(for: .inbox).text == "karoke")
        #expect(app.assistant.conversation(for: .inbox).entries.isEmpty)
        
        // Back leads to the search as it was, and Back there to where it was opened.
        let back = try #require(app.ask.backToSearch())
        back()
        #expect(app.tabs.selectedTab == .search)
        #expect(search.query == "karoke")
        #expect(search.isShown)
        #expect(app.ask.backToSearch() == nil)
        try app.searchCoordinator().onCancel()
        #expect(app.tabs.selectedTab == .chats)
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func theSearchEndsOnceTheUserGoesElsewhereFromAskWitly() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "karoke"
        try app.searchCoordinator().onAskWitly("karoke")
        try await Task.sleep(for: .milliseconds(200))
        #expect(search.query == "karoke")
        
        app.tabs.selectedTab = .chats
        try await waitUntil { !search.isShown }
        #expect(search.query.isEmpty)
        // From the bar it has no Back.
        app.tabs.selectedTab = .witlyAsk
        #expect(app.ask.backToSearch() == nil)
    }
    
    /// Before iOS 26 the search is in Chats. Back is only there after a search, and gone after another tab.
    @Test
    func backFromAskWitlyLeadsToASearchInChats() async throws {
        let app = App()
        app.assistant.actions.send(.showConversation(.inbox))
        #expect(app.tabs.selectedTab == .witlyAsk)
        #expect(app.ask.backToSearch() == nil)
        
        app.tabs.selectedTab = .chats
        app.assistant.ask("karoke")
        let back = try #require(app.ask.backToSearch())
        back()
        #expect(app.tabs.selectedTab == .chats)
        
        app.assistant.ask("karoke")
        app.tabs.selectedTab = .chats
        try await waitUntil { app.ask.visit.searchTab == nil }
        app.tabs.selectedTab = .witlyAsk
        #expect(app.ask.backToSearch() == nil)
    }
    
    /// Leaving Ask Witly ends "Undo", so Back brings the draft first.
    @Test
    func backFromAskWitlyBringsBackAReplacedDraft() throws {
        let app = App()
        let conversation = app.assistant.conversation(for: .inbox)
        conversation.text = "Who owes me money?"
        app.assistant.ask("karoke")
        #expect(conversation.text == "karoke")
        var back = try #require(app.ask.backToSearch())
        back()
        #expect(app.tabs.selectedTab == .chats)
        #expect(conversation.text == "Who owes me money?")
        
        // Not once the words were changed.
        app.assistant.ask("karoke")
        conversation.text = "karoke tonight"
        back = try #require(app.ask.backToSearch())
        back()
        #expect(conversation.text == "karoke tonight")
    }
    
    @Test
    func theSecondTapOnAskWitlyInsteadSendsNothing() {
        let app = App()
        let conversation = app.assistant.conversation(for: .inbox)
        conversation.text = "karoke"
        conversation.openedFromSearch()
        conversation.send()
        conversation.ask("Who is waiting for me?")
        #expect(conversation.entries.isEmpty)
        #expect(conversation.text == "karoke")
        
        conversation.openedFromSearch(now: .now - 1.1)
        conversation.send()
        #expect(!conversation.entries.isEmpty)
        #expect(conversation.text.isEmpty)
    }
    
    /// Also without words, where a draft is in the field.
    @Test
    func aDraftIsNotSentByTheSecondTapEither() {
        let app = App()
        let conversation = app.assistant.conversation(for: .inbox)
        conversation.text = "Who owes me money?"
        app.assistant.ask("")
        conversation.send()
        #expect(conversation.entries.isEmpty)
        #expect(conversation.text == "Who owes me money?")
    }
    
    @Test
    func aSearchWithoutWordsLeavesTheDraft() {
        let app = App()
        let conversation = app.assistant.conversation(for: .inbox)
        conversation.text = "Who owes me money?"
        app.assistant.ask("")
        #expect(app.tabs.selectedTab == .witlyAsk)
        #expect(conversation.text == "Who owes me money?")
        #expect(conversation.replacedDraft == nil)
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

/// "See credits" opens a page of You, and Back goes to where it was tapped.
struct WitlyCreditsVisitTests {
    @Test
    func backFromTheCreditsLeadsToWhereTheyWereAskedFor() async throws {
        let app = App()
        for tab in [UserSessionFlowCoordinator.HomeTab.witlyAsk, .chats] {
            app.tabs.selectedTab = tab
            app.assistant.actions.send(.showCredits)
            try await waitUntil { app.tabs.selectedTab == .witlyYou }
            #expect(app.you.stackCoordinators.count == 1)
            
            app.you.pop()
            #expect(app.tabs.selectedTab == tab)
        }
        
        // Later You is as always.
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        app.you.pop()
        #expect(app.tabs.selectedTab == .witlyYou)
    }
    
    /// Such as by a second quick tap.
    @Test
    func creditsAskedForTwiceKnowTheWayBackToo() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        app.assistant.actions.send(.showCredits)
        let page = try #require(app.you.stackCoordinators.last)
        app.assistant.actions.send(.showCredits)
        // Longer than it waits for sheets, and before it opens a page in place of another.
        try await Task.sleep(for: .seconds(2))
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.you.stackCoordinators.count == 1)
        #expect(app.you.stackCoordinators.last === page)
        
        app.you.pop()
        #expect(app.tabs.selectedTab == .witlyAsk)
    }
    
    /// "See credits" in a sheet that the page of the credits shows by itself, such as "Your creations". The sheet only goes with that page,
    /// and You shows its first page in between: in the place of another page the new one can stay empty.
    @Test
    func creditsAskedForInASheetOverThemOpenAMomentLater() async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .witlyAsk
        app.assistant.actions.send(.showCredits)
        try await waitUntil { app.you.stackCoordinators.count == 1 }
        let page = try #require(app.you.stackCoordinators.last)
        window.rootViewController?.present(UIViewController(), animated: false)
        try await waitUntil { window.rootViewController?.presentedViewController != nil }
        
        app.assistant.actions.send(.showCredits)
        try await waitUntil { app.you.stackCoordinators.isEmpty }
        #expect(app.tabs.selectedTab == .witlyYou)
        try await waitUntil { !app.you.stackCoordinators.isEmpty }
        #expect(app.you.stackCoordinators.count == 1)
        #expect(app.you.stackCoordinators.last !== page)
        
        app.you.pop()
        #expect(app.tabs.selectedTab == .witlyAsk)
    }
    
    /// On an iPad, where the bar stays.
    @Test
    func backFromTheCreditsStaysInYouIfTheUserWasElsewhereSince() {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        app.assistant.actions.send(.showCredits)
        app.tabs.selectedTab = .chats
        app.tabs.selectedTab = .witlyYou
        
        app.you.pop()
        #expect(app.tabs.selectedTab == .witlyYou)
    }
    
    /// On an iPad, where the bar stays: iOS closes the pages of a tab that is tapped once more, before or after it says so.
    @Test(arguments: [true, false])
    func aTapOnYouLeadsToItsFirstPageAndNotAway(closesFirst: Bool) {
        for origin in [UserSessionFlowCoordinator.HomeTab.witlyAsk, .chats] {
            let app = App()
            app.tabs.selectedTab = origin
            app.assistant.actions.send(.showCredits)
            
            if closesFirst {
                app.you.pop()
            }
            app.tabs.witlyBarSelection = .witlyYou
            if !closesFirst {
                app.you.pop()
            }
            #expect(app.tabs.selectedTab == .witlyYou)
            #expect(app.you.stackCoordinators.isEmpty)
        }
    }
    
    /// Such as from a notification.
    @Test
    func aChatThatOpensOverTheCreditsStaysInFront() {
        let app = App()
        app.tabs.selectedTab = .witlyAsk
        app.assistant.actions.send(.showCredits)
        
        app.flow.handleAppRoute(.room(roomID: "1", via: []), animated: false)
        #expect(app.tabs.selectedTab == .chats)
        #expect(app.you.stackCoordinators.isEmpty)
    }
    
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func backFromTheCreditsLeadsToTheChatThatWasFound() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        try await app.openFoundChat("1")
        app.assistant.actions.send(.showCredits)
        try await waitUntil { app.tabs.selectedTab == .witlyYou }
        
        app.you.pop()
        #expect(app.tabs.selectedTab == .search)
        #expect(app.searchStack?.stackCoordinators.last is RoomScreenCoordinator)
    }
}

// MARK: - A page of You while another is open

extension WitlyBarTests {
    /// The page Account stays under it. In its place the new page once stayed empty.
    @Test
    func theRecoveryCodeOpensOnTopOfTheLogOut() async throws {
        let app = App()
        app.clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
        app.tabs.selectedTab = .witlyYou
        let account = BlankCoordinator()
        app.you.push(account)
        await app.flow.runLogoutFlow()
        let button = try #require(app.root.alertInfo?.verticalButtons?.first)
        #expect(button.title == "Get a recovery code")
        button.action?()
        
        try await waitUntil { app.you.stackCoordinators.count == 2 }
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.you.stackCoordinators.first === account)
        #expect(app.you.stackCoordinators.last is SecureBackupScreenCoordinator)
        
        app.you.pop()
        #expect(app.you.stackCoordinators.last === account)
    }
    
    /// The button's action can run before the alert is gone, and a page that opens in that moment can stay empty.
    @Test
    func theRecoveryCodeWaitsUntilTheAlertIsGone() async throws {
        let app = App()
        app.clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        await app.flow.runLogoutFlow()
        let button = try #require(app.root.alertInfo?.verticalButtons?.first)
        try await waitUntil { window.rootViewController?.presentedViewController != nil }
        
        button.action?()
        try await Task.sleep(for: .milliseconds(500))
        #expect(app.you.stackCoordinators.count == 1)
        
        app.root.alertInfo = nil
        try await waitUntil { app.you.stackCoordinators.count == 2 }
        #expect(window.rootViewController?.presentedViewController == nil)
        #expect(app.you.stackCoordinators.last is SecureBackupScreenCoordinator)
    }
    
    /// On an iPad the bar can be tapped before the page opens.
    @Test
    func theRecoveryCodeStaysAwayIfTheUserIsElsewhere() async throws {
        let app = App()
        app.clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
        app.tabs.selectedTab = .witlyYou
        await app.flow.runLogoutFlow()
        try #require(app.root.alertInfo?.verticalButtons?.first).action?()
        app.tabs.selectedTab = .chats
        
        try await Task.sleep(for: .seconds(1))
        #expect(app.tabs.selectedTab == .chats)
        #expect(app.you.stackCoordinators.isEmpty)
    }
    
    /// On an iPad a page of You can still be open behind another tab. You shows its first page before the new one opens.
    @Test
    func theRecoveryCodeNeverTakesThePlaceOfAnotherPage() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        app.tabs.selectedTab = .chats
        
        app.flow.handleAppRoute(.chatBackupSettings, animated: true)
        #expect(app.tabs.selectedTab == .witlyYou)
        #expect(app.you.stackCoordinators.isEmpty)
        try await waitUntil { !app.you.stackCoordinators.isEmpty }
        #expect(app.you.stackCoordinators.count == 1)
        #expect(app.you.stackCoordinators.last is SecureBackupScreenCoordinator)
    }
    
    /// While You waits to open a page, the user is faster.
    @Test
    func aPageThatWaitsDoesNotOpenOverAnother() async throws {
        let app = App()
        app.tabs.selectedTab = .witlyYou
        app.you.push(BlankCoordinator())
        app.flow.handleAppRoute(.chatBackupSettings, animated: true)
        let page = BlankCoordinator()
        app.you.push(page)
        
        try await Task.sleep(for: .seconds(1))
        #expect(app.you.stackCoordinators.count == 1)
        #expect(app.you.stackCoordinators.last === page)
    }
}

// MARK: - Leaving the search

extension WitlyBarTests {
    /// The app's lock covers everything, so SwiftUI says that the page is gone. Behind it a notification opens another tab.
    @available(iOS 26, *) // There is no such tab before.
    @Test(arguments: Way.allCases)
    func aSearchThatIsLeftBehindTheLockEnds(way: Way) async throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "Foundation"
        search.disappeared()
        // Unlocked again without a notification, everything is as it was.
        try await Task.sleep(for: .milliseconds(200))
        #expect(search.isShown)
        #expect(search.query == "Foundation")
        
        app.flow.handleAppRoute(route(way), animated: false)
        
        #expect(app.tabs.selectedTab == .chats)
        try await waitUntil { !search.isShown }
        #expect(search.query.isEmpty)
    }
    
    /// Behind a chat the words stay, whichever tab is in front. Such as on an iPad, where the bar stays on every page.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func theSearchBehindAChatStaysWhenItsTabIsLeft() async throws {
        let app = App()
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "Room"
        try await app.openFoundChat("1")
        
        app.tabs.selectedTab = .witlyYou
        try await Task.sleep(for: .milliseconds(200))
        #expect(search.isShown)
        #expect(search.query == "Room")
    }
    
    /// Such as after leaving a group on another device, while another tab is in front. No page appears or disappears then.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func aSearchThatWasLeftBehindAChatEndsWithTheChat() async throws {
        let app = App()
        let group = JoinedRoomProxyMock(.init(id: "1", name: "Group"))
        let info = CurrentValueSubject<RoomInfoProxyProtocol, Never>(group.infoPublisher.value)
        group.infoPublisher = info.asCurrentValuePublisher()
        app.clientProxy.roomForIdentifierClosure = { _ in .joined(group) }
        app.tabs.selectedTab = .search
        let search = try app.search()
        search.appeared()
        search.query = "Group"
        try await app.openFoundChat("1")
        search.disappeared() // As the page does behind the chat.
        app.tabs.selectedTab = .witlyYou
        try await Task.sleep(for: .milliseconds(200))
        #expect(search.isShown)
        
        info.send(JoinedRoomProxyMock(.init(id: "1", name: "Group", membership: .left)).infoPublisher.value)
        
        try await waitUntil { !search.isShown }
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
        #expect(search.query.isEmpty)
        #expect(app.tabs.selectedTab == .witlyYou)
    }
    
    /// Such as after the sign-out.
    @Test
    func watchingTheSearchDoesNotKeepIt() {
        weak var weakSearch: WitlyChatSearch?
        do {
            // swiftlint:disable:next trailing_closure - It would be taken for the first closure, hidesInviteAvatars.
            let search = WitlyChatSearch(roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))), isSelected: { true })
            search.endWhenLeft()
            weakSearch = search
        }
        #expect(weakSearch == nil)
    }
}

// MARK: - A quick tap in the search

extension WitlyBarTests {
    /// While the page still opens. iOS 27.0 lost the chat then, and later ones too.
    @available(iOS 26, *) // There is no such tab before.
    @Test(arguments: [0, 100, 200, 400])
    func aChatThatIsTappedWhileTheSearchOpensShows(milliseconds: Int) async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .search
        let search = try app.search()
        try await waitUntil { search.isShown && window.rootViewController.map(showsSearchField) == true }
        try await Task.sleep(for: .milliseconds(milliseconds))
        
        try app.searchCoordinator().open("1") { }
        
        try await waitUntil { app.searchStack?.stackCoordinators.last is RoomScreenCoordinator }
        try await waitUntil { window.rootViewController.map(pageCount) == 2 }
        // It stays.
        try await Task.sleep(for: .seconds(1))
        #expect(window.rootViewController.map(pageCount) == 2)
        #expect(search.isShown)
    }
    
    /// Such as for a notification in the same moment as the tap.
    @available(iOS 26, *) // There is no such tab before.
    @Test
    func aChatDoesNotOpenOnceTheSearchWasLeft() async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .search
        let search = try app.search()
        try await waitUntil { search.isShown && window.rootViewController.map(showsSearchField) == true }
        // Once the field stands, so that the chat wouldn't wait for it until the search has ended.
        await withCheckedContinuation { continuation in
            search.motion.whenOver { continuation.resume() }
        }
        app.tabs.selectedTab = .chats
        // The search ends a moment after its tab was left.
        #expect(search.isLeft)
        
        var hasOpened = false
        try app.searchCoordinator().open("1") { hasOpened = true }
        
        try await Task.sleep(for: .seconds(1))
        #expect(!hasOpened)
        #expect(app.searchStack?.stackCoordinators.isEmpty == true)
    }
    
    /// SwiftUI says that the page has appeared a moment before it is on the screen. Nobody can tap in it until then.
    private func showsSearchField(in controller: UIViewController) -> Bool {
        if let page = (controller as? UINavigationController)?.topViewController?.viewIfLoaded, page.window != nil {
            return hasTextField(page)
        }
        let children = (controller as? UITabBarController)?.selectedViewController.map { [$0] } ?? controller.children
        return children.contains(where: showsSearchField)
    }
    
    private func hasTextField(_ view: UIView) -> Bool {
        view is UITextField || view.subviews.contains(where: hasTextField)
    }
    
    /// How many pages lie on top of each other on the screen, whatever the app thinks is open.
    private func pageCount(in controller: UIViewController) -> Int {
        let children = (controller as? UITabBarController)?.selectedViewController.map { [$0] } ?? controller.children
        return max((controller as? UINavigationController)?.viewControllers.count ?? 0, children.map(pageCount).max() ?? 0)
    }
}

extension WitlyBarTests {
    /// A new screen under Witly's sheets, which are still closing then, stayed empty.
    @Test(arguments: [false, true])
    func aMessageOfTheChatThatIsOpenShowsOnTheSameScreen(isAskInFront: Bool) async throws {
        let app = App()
        try app.openFromTheList("1")
        try await waitUntil { app.chat?.rootCoordinator is RoomScreenCoordinator }
        let stack = try #require(app.chat)
        let screen = try #require(stack.rootCoordinator)
        stack.push(BlankCoordinator())
        app.tabs.selectedTab = isAskInFront ? .witlyAsk : .chats
        
        app.assistant.open(.init(number: 1, roomID: "1", eventID: "1"), from: .inbox)
        
        try await waitUntil { app.tabs.selectedTab == .chats && stack.stackCoordinators.isEmpty }
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.chat === stack)
        #expect(stack.rootCoordinator === screen)
        #expect(app.assistant.openedSource?.isInOpenChat == true)
        
        // One of another chat opens that.
        app.assistant.open(.init(number: 1, roomID: "2", eventID: "1"), from: .inbox)
        try await waitUntil { app.chat !== stack && app.chat?.rootCoordinator is RoomScreenCoordinator }
        #expect(app.assistant.openedSource == .init(scope: .inbox, roomID: "2"))
    }
}

extension WitlyBarTests {
    @Test
    func aSecondTapOnLogOutAsksOnce() async throws {
        let app = App()
        var isAnswered = false
        app.clientProxy.witlyUnsentMessageCountClosure = {
            while !isAnswered {
                try? await Task.sleep(for: .milliseconds(10))
            }
            return 0
        }
        app.tabs.selectedTab = .witlyYou
        try app.settingsViewModel().context.send(viewAction: .witlyAccountManagement)
        try await waitUntil { app.you.stackCoordinators.last is WitlyAccountManagementScreenCoordinator }
        let page = try #require(app.you.stackCoordinators.last)
        let context = try #require(Mirror(reflecting: page).descendant("viewModel") as? WitlyAccountManagementScreenViewModel).context
        #expect(!context.viewState.isCheckingLogout)
        
        // Before the check has begun, and while it runs.
        context.send(viewAction: .logout)
        #expect(context.viewState.isCheckingLogout)
        context.send(viewAction: .logout)
        try await waitUntil { app.clientProxy.witlyUnsentMessageCountCallsCount == 1 }
        context.send(viewAction: .logout)
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.root.alertInfo == nil)
        #expect(context.viewState.isCheckingLogout)
        
        isAnswered = true
        try await waitUntil { app.root.alertInfo != nil && !context.viewState.isCheckingLogout }
        let question = try #require(app.root.alertInfo)
        #expect(question.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.root.alertInfo?.id == question.id)
        #expect(app.clientProxy.isOnlyDeviceLeftCallsCount == 1)
        #expect(app.clientProxy.witlyUnsentMessageCountCallsCount == 1)
        
        // After Cancel the row works again.
        app.root.alertInfo = nil
        context.send(viewAction: .logout)
        try await waitUntil { app.root.alertInfo != nil }
        #expect(app.clientProxy.witlyUnsentMessageCountCallsCount == 2)
    }
    
    @Test("The sign-in before a sign-out opens over Your devices. Closed without one it leads back there, and nobody is logged out")
    func signInAgainFromDevices() async throws {
        let app = App()
        let window = try await app.show()
        defer { window.isHidden = true }
        app.tabs.selectedTab = .witlyYou
        try app.settingsViewModel().context.send(viewAction: .witlyDevices)
        try await waitUntil { app.you.stackCoordinators.last is WitlyDevicesScreenCoordinator }
        let page = try #require(app.you.stackCoordinators.last)
        let viewModel = try #require(Mirror(reflecting: page).descendant("viewModel") as? WitlyDevicesViewModel)
        #expect(app.you.fullScreenCoverCoordinator == nil)
        let noLogout = deferFailure(app.flow.actionsPublisher, timeout: .seconds(1)) { action in
            switch action {
            case .logout, .forceLogout, .witlySignOut: true
            default: false
            }
        }
        
        let isSignedIn = Task { await viewModel.signInAgain(.allOthers) }
        try await waitUntil { app.you.fullScreenCoverCoordinator != nil }
        #expect((app.you.fullScreenCoverCoordinator as? NavigationStackCoordinator)?.rootCoordinator is WitlySignInAgainCoordinator)
        app.you.setFullScreenCoverCoordinator(nil)
        #expect(await !isSignedIn.value)
        #expect(app.you.stackCoordinators.last === page)
        try await noLogout.fulfill()
    }
}

// MARK: - Deleting an account that nothing can open any more

extension WitlyBarTests {
    @Test("Delete account opens over \"Confirm your digital identity\", and closing it leads back there")
    func deletionOverTheIdentityPage() async throws {
        let app = App(isUnconfirmed: true)
        let onboarding = try await deleteFromTheIdentityPage(app)
        #expect(app.flow.witlyIsCovered, "Nothing opens over these pages.")
        
        // What a route does that only closes what is open.
        app.flow.clearRoute(animated: false)
        
        #expect(onboarding.fullScreenCoverCoordinator == nil)
        #expect(app.tabs.fullScreenCoverCoordinator === onboarding)
        #expect(onboarding.rootCoordinator is IdentityConfirmationScreenCoordinator)
        #expect(app.flow.witlyIsCovered)
    }
    
    @Test("Nothing closes it while the account is being deleted, also if the device is confirmed meanwhile")
    func deletionUnderWayOverTheIdentityPage() async throws {
        let app = App(isUnconfirmed: true)
        let onboarding = try await deleteFromTheIdentityPage(app)
        app.flow.witlyIsDeletingAccountSubject.send(true)
        
        app.flow.clearRoute(animated: false)
        app.security.send(.init(verificationState: .verified, recoveryState: .disabled))
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.deletion(over: onboarding) != nil)
        #expect(app.tabs.fullScreenCoverCoordinator === onboarding)
        
        // It failed, so the chats are next.
        app.flow.witlyIsDeletingAccountSubject.send(false)
        app.flow.clearRoute(animated: false)
        #expect(app.tabs.fullScreenCoverCoordinator == nil)
    }
    
    private func deleteFromTheIdentityPage(_ app: App) async throws -> NavigationStackCoordinator {
        try await waitUntil { (app.tabs.fullScreenCoverCoordinator as? NavigationStackCoordinator)?.rootCoordinator is IdentityConfirmationScreenCoordinator }
        let onboarding = try #require(app.tabs.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        let page = try #require(onboarding.rootCoordinator)
        let viewModel = try #require(Mirror(reflecting: page).descendant("viewModel") as? IdentityConfirmationScreenViewModel)
        #expect(app.deletion(over: onboarding) == nil)
        viewModel.state.witlyIsLocked = true
        viewModel.context.send(viewAction: .witlyDeleteAccount)
        #expect(app.deletion(over: onboarding) != nil)
        return onboarding
    }
}

/// The signed-in app on invented chats.
private final class App {
    let root = NavigationRootCoordinator()
    let assistant = WitlyAssistant.preview()
    let clientProxy: ClientProxyMock
    let flow: UserSessionFlowCoordinator
    let tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
    
    let security: CurrentValueSubject<SessionSecurityState, Never>
    
    private let windowManager: WindowManagerMock?
    
    /// - Parameter isUnconfirmed: The device isn't confirmed, and there is nothing to confirm it with.
    init(showsBar: Bool = true, hasStatus: Bool = true, isUnconfirmed: Bool = false) {
        security = .init(.init(verificationState: isUnconfirmed ? .unverified : .verified, recoveryState: isUnconfirmed ? .disabled : .enabled))
        let clientProxy = ClientProxyMock(.init(userID: "@me:example.com", roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))))
        clientProxy.isOnlyDeviceLeftReturnValue = .success(false)
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(!isUnconfirmed)
        clientProxy.secureBackupController = SecureBackupControllerMock(.init())
        clientProxy.isUserStatusSupportedReturnValue = .success(hasStatus)
        self.clientProxy = clientProxy
        let appMediator = AppMediatorMock(.init())
        windowManager = appMediator.windowManager as? WindowManagerMock
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        if isUnconfirmed {
            userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        }
        // The rest of the onboarding isn't part of this.
        userSession.userSettings.account.hasRunIdentityConfirmationOnboarding = true
        userSession.userSettings.app.hasRunNotificationPermissionsOnboarding = true
        userSession.userSettings.app.analyticsConsentState = .optedOut
        let parameters = CommonFlowParameters(userSession: userSession,
                                              availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                              bugReportService: BugReportServiceMock(.init()),
                                              timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                              emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                              linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                              appMediator: appMediator,
                                              analytics: AnalyticsServiceMock(.init()),
                                              userIndicatorController: UserIndicatorControllerMock(),
                                              stateMachineFactory: PublishedStateMachineFactory(),
                                              witlyAssistant: assistant)
        flow = UserSessionFlowCoordinator(isNewLogin: false, navigationRootCoordinator: root,
                                          appLockService: AppLockServiceMock.mock(pinCode: nil),
                                          flowParameters: parameters,
                                          witlyAcceptedDeletion: .init(userID: "@me:example.com", defaults: UserDefaults(suiteName: "bar-\(UUID().uuidString)")),
                                          witlyShowsBar: showsBar)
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
    
    var ask: WitlyAskTabCoordinator {
        guard let ask = tabs.tabCoordinators.compactMap({ $0 as? WitlyAskTabCoordinator }).first else {
            fatalError("There is no bar")
        }
        return ask
    }
    
    /// The page Find a chat with what is open on top of it. Nil before iOS 26.
    var searchStack: NavigationStackCoordinator? {
        tabs.tabCoordinators.compactMap { $0 as? NavigationStackCoordinator }.first { $0.rootCoordinator is WitlyChatSearchCoordinator }
    }
    
    func searchCoordinator() throws -> WitlyChatSearchCoordinator {
        try #require(searchStack?.rootCoordinator as? WitlyChatSearchCoordinator)
    }
    
    func search() throws -> WitlyChatSearch {
        try searchCoordinator().search
    }
    
    /// As a tap in the list of Chats does.
    func openFromTheList(_ roomID: String) throws {
        let list = (tabs.tabCoordinators.first as? NavigationSplitCoordinator)?.sidebarCoordinator as? NavigationStackCoordinator
        let home = try #require(list?.rootCoordinator as? HomeScreenCoordinator)
        let viewModel = try #require(Mirror(reflecting: home).descendant("viewModel") as? HomeScreenViewModelProtocol)
        viewModel.context.send(viewAction: .selectRoom(roomIdentifier: roomID))
    }
    
    /// As a tap in the search does, until the chat is there.
    func openFoundChat(_ roomID: String) async throws {
        try searchCoordinator().onOpen(roomID)
        for _ in 0..<500 where !(searchStack?.stackCoordinators.last is RoomScreenCoordinator) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(searchStack?.stackCoordinators.last is RoomScreenCoordinator)
    }
    
    /// The page that deletes the account, over everything else.
    var deletion: WitlyAccountDeletionScreenCoordinator? {
        (tabs.fullScreenCoverCoordinator as? NavigationStackCoordinator)?.rootCoordinator as? WitlyAccountDeletionScreenCoordinator
    }
    
    /// The same over the first pages after a sign-in.
    func deletion(over onboarding: NavigationStackCoordinator) -> WitlyAccountDeletionScreenCoordinator? {
        (onboarding.fullScreenCoverCoordinator as? NavigationStackCoordinator)?.rootCoordinator as? WitlyAccountDeletionScreenCoordinator
    }
    
    var settings: SettingsScreenCoordinator? {
        you.rootCoordinator as? SettingsScreenCoordinator
    }
    
    func settingsViewModel() throws -> SettingsScreenViewModelProtocol {
        let settings = try #require(settings)
        return try #require(Mirror(reflecting: settings).descendant("viewModel") as? SettingsScreenViewModelProtocol)
    }
    
    /// Returns once the window is there. Until then a page that is opened can be closed again: on iOS 27.3 SwiftUI empties the
    /// path of a navigation stack when the window appears for the first time.
    func show() async throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let controller = AppearanceController(rootView: root.toPresentable())
        window.rootViewController = controller
        window.isHidden = false
        windowManager?.mainWindow = window
        for _ in 0..<500 where !controller.hasAppeared {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(controller.hasAppeared)
        return window
    }
    
    /// With something open that no coordinator knows of.
    func showCovered() async throws -> UIWindow {
        let window = try await show()
        window.rootViewController?.present(UIViewController(), animated: false)
        return window
    }
}

/// Tells when everything in it has appeared too.
final class AppearanceController: UIHostingController<AnyView> {
    private(set) var hasAppeared = false
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.async { self.hasAppeared = true }
    }
}

private final class BlankCoordinator: CoordinatorProtocol { }
