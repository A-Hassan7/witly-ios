//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension WitlyRedesign {
    /// The bar floats from iOS 26, and only then it has a button for search. Before that, search is at the top of Chats.
    static var barHasSearch: Bool {
        if #available(iOS 26, *) {
            true
        } else {
            false
        }
    }
}

/// The tabs of Witly's bottom bar beside Chats: Ask Witly, You and, where the bar floats, search.
///
/// `UserSessionFlowCoordinator` owns them while `WitlyRedesign.showsBar` is on. You holds what Settings has as a sheet
/// while it is off.
final class WitlyTabs {
    typealias HomeTab = UserSessionFlowCoordinator.HomeTab
    
    let youStack = NavigationStackCoordinator()
    /// Shows the first page of You as if it had just been opened.
    var restartYou: () -> Void = { }
    /// The tab that a page of You was opened from, such as the AI credits from Ask Witly. Nil once You starts over or its tab is tapped.
    private var visitedFrom: HomeTab?
    /// How long the first page of You shows before another page opens in place of one that was open. A sheet over that one closes meanwhile.
    private let pause: Duration
    private let lateTaps: WitlyLateTaps
    /// Whether anything is open over the bar, also a sheet that a page shows by itself.
    var isPageCovered: () -> Bool = { false }
    
    /// The inbox, which knows the requests.
    private var inbox: () -> HomeScreenCoordinator? = { nil }
    
    private let navigationTabCoordinator: NavigationTabCoordinator<HomeTab>
    private let assistant: WitlyAssistant
    private let ask: WitlyAskTabCoordinator
    private let picture: WitlyTabPicture
    private let searchStack: NavigationStackCoordinator?
    private var search: WitlyChatSearch?
    /// The chat that was opened from the search.
    private(set) var foundChat: WitlyFoundChatFlowCoordinator?
    
    init(userSession: UserSessionProtocol, assistant: WitlyAssistant, navigationTabCoordinator: NavigationTabCoordinator<HomeTab>,
         hasSearch: Bool = WitlyRedesign.barHasSearch, pause: Duration = .milliseconds(600), lateTaps: WitlyLateTaps = .shared) {
        self.navigationTabCoordinator = navigationTabCoordinator
        self.assistant = assistant
        self.pause = pause
        self.lateTaps = lateTaps
        ask = WitlyAskTabCoordinator(assistant: assistant, mediaProvider: userSession.mediaProvider)
        picture = WitlyTabPicture(profile: userSession.clientProxy.userProfilePublisher, mediaProvider: userSession.mediaProvider)
        searchStack = hasSearch ? NavigationStackCoordinator() : nil
        ask.backToSearch = { [weak self] in
            guard let self, isAskFromSearch else { return nil }
            return { [weak self] in self?.returnToSearch() }
        }
        
        guard let searchStack else { return }
        let coordinator = WitlyChatSearchCoordinator(roomSummaryProvider: userSession.clientProxy.globalSearchSummaryProvider,
                                                     invitations: userSession.clientProxy.staticRoomSummaryProvider.roomListPublisher,
                                                     hidesInviteAvatars: { userSession.clientProxy.hideInviteAvatarsPublisher.value },
                                                     requests: { [weak self] in self?.inbox()?.witlyRequests },
                                                     isChatOpen: { [weak self] in self?.isFoundChatOpen == true },
                                                     isAskOpen: { [weak self] in self?.isAskFromSearch == true },
                                                     isSelected: { [weak navigationTabCoordinator] in navigationTabCoordinator?.selectedTab == .search },
                                                     invitationAnswers: { [weak self] in self?.invitationAnswers },
                                                     mediaProvider: userSession.mediaProvider,
                                                     onOpen: { [weak self] in self?.foundChat?.open(roomID: $0) },
                                                     onAskWitly: { [assistant] in assistant.ask($0) },
                                                     onCancel: { [weak self] in self?.leaveSearch() })
        search = coordinator.search
        searchStack.setRootCoordinator(coordinator)
    }
    
    /// Lets the search open chats.
    func startSearch(flowParameters: CommonFlowParameters, verifyUser: @escaping (_ userID: String) -> Void, openInChats: @escaping (AppRoute) -> Void,
                     closeInChats: @escaping (_ roomID: String) -> Void) {
        guard let searchStack else { return }
        foundChat = .init(stack: searchStack, flowParameters: flowParameters, verifyUser: verifyUser, openInChats: openInChats,
                          closeInChats: closeInChats) { [weak search = self.search] in
            search?.chatClosed()
        }
    }
    
    var hasSearch: Bool {
        searchStack != nil
    }
    
    /// Chats, Ask Witly, You, and search at the end.
    func tabs(chats: NavigationTabCoordinator<HomeTab>.Tab) -> [NavigationTabCoordinator<HomeTab>.Tab] {
        let chatsSplitCoordinator = chats.details.navigationSplitCoordinator
        chats.details.witly = WitlyTab(hasGapBelowBar: true) { [weak chatsSplitCoordinator] in
            Self.hasPushedPages(chatsSplitCoordinator?.sidebarCoordinator as? NavigationStackCoordinator)
        }
        
        inbox = { [weak chatsSplitCoordinator] in
            let stack = chatsSplitCoordinator?.sidebarCoordinator as? NavigationStackCoordinator
            return stack?.rootCoordinator as? HomeScreenCoordinator
        }
        
        let askDetails = NavigationTabCoordinator<HomeTab>.TabDetails(tag: .witlyAsk, title: UntranslatedL10n.screenWitlyAskTitle,
                                                                      icon: \.chat, selectedIcon: \.chatSolid,
                                                                      accessibilityIdentifier: WitlyTabsA11yIdentifiers.ask)
        // The message field is right above the bar.
        askDetails.witly = WitlyTab(icon: .dub, shrinksBar: false) { [weak visit = ask.visit] in visit?.hasPushedPage == true }
        
        let youDetails = NavigationTabCoordinator<HomeTab>.TabDetails(tag: .witlyYou, title: L10n.commonYou,
                                                                      icon: \.userProfile, selectedIcon: \.userProfileSolid,
                                                                      accessibilityIdentifier: WitlyTabsA11yIdentifiers.you)
        youDetails.witly = WitlyTab(icon: .picture(picture)) { [weak youStack] in Self.hasPushedPages(youStack) }
        // On an iPad the bar is there on every page, and iOS closes the credits for a tap on You.
        youDetails.witly?.onTap = { [weak self] in self?.visitedFrom = nil }
        
        var tabs = [chats, .init(coordinator: ask, details: askDetails), .init(coordinator: WitlyTabCoordinator(youStack), details: youDetails)]
        if let searchStack {
            let details = NavigationTabCoordinator<HomeTab>.TabDetails(tag: .search, title: UntranslatedL10n.screenRoomlistSearchPrompt,
                                                                       icon: \.search, selectedIcon: \.search, isSearch: true,
                                                                       accessibilityIdentifier: WitlyTabsA11yIdentifiers.search)
            // Find a chat has Back, and "Ask Witly instead" at the bottom, so on an iPhone there is no bar.
            details.witly = WitlyTab { true }
            tabs.append(.init(coordinator: searchStack, details: details))
        }
        return tabs
    }
    
    /// Selects You with its first page, wherever the user was in it.
    /// - Parameter open: opens another page of it then, a moment later if a page of You was open.
    func showYou(_ open: @escaping () -> Void = { }) {
        closeFoundChat()
        let hadPages = Self.hasPushedPages(youStack)
        selectYou()
        openPage(waits: hadPages, open)
    }
    
    /// Whether You is in front and no coordinator has anything open over it, so that a page can open on top of the one that shows.
    ///
    /// **Never start You over and open a page in the same moment while one of its pages shows.** SwiftUI then sees one page in the place of
    /// another, and the new one can stay empty but for its title.
    var isYouInFront: Bool {
        navigationTabCoordinator.selectedTab == .witlyYou
            && navigationTabCoordinator.sheetCoordinator == nil && navigationTabCoordinator.fullScreenCoverCoordinator == nil
            && youStack.sheetCoordinator == nil && youStack.fullScreenCoverCoordinator == nil
    }
    
    /// For the button of an alert over the tabs that opens a page. Its action runs while the alert may still be closing, and a page that opens
    /// in that moment can stay empty as well. Nothing opens if the user went to another tab meanwhile. The page below can be seen by then, and takes
    /// no tap: a page of one of its rows would open first, and end up under the other.
    func afterAlert(_ open: @escaping () -> Void) {
        let tab = navigationTabCoordinator.selectedTab
        lateTaps.stop(for: WitlyRestTime.page)
        Task { [weak self, lateTaps] in
            // Not for ever, as something else may be open there.
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(50))
                guard self?.isPageCovered() == true else { break }
            }
            lateTaps.stop(for: WitlyRestTime.page)
            // SwiftUI may notice a little later than UIKit.
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, navigationTabCoordinator.selectedTab == tab else { return }
            lateTaps.stop(for: WitlyRestTime.page)
            open()
        }
    }
    
    /// Selects You for one page of it. Back goes to where the user came from, see `visitEnded`, so a chat that is open over the search stays.
    /// - Parameter open: opens the page, a moment later if a page of You was open.
    func visitYou(_ open: @escaping () -> Void) {
        // Asked for once more, such as by a second quick tap.
        guard !isVisitInFront else { return }
        let selectedTab = navigationTabCoordinator.selectedTab
        let origin = selectedTab == .witlyYou ? visitedFrom : selectedTab
        let hadPages = Self.hasPushedPages(youStack)
        selectYou()
        visitedFrom = origin
        openPage(waits: hadPages, open)
    }
    
    /// The page that was opened with `visitYou` is closed, by the user or because You starts over.
    func visitEnded() {
        guard let origin = visitedFrom else { return }
        visitedFrom = nil
        // On an iPad the bar stays, so the user may have been elsewhere since.
        guard navigationTabCoordinator.selectedTab == .witlyYou, navigationTabCoordinator.previousTab == origin,
              !Self.hasPushedPages(youStack) else { return }
        navigationTabCoordinator.selectedTab = origin
    }
    
    /// Makes room for something else that was asked for, such as a chat from a notification. What is open over the tab
    /// goes with the page that opened it, as it did when that page was a sheet itself.
    func closePresented() {
        // Also behind another tab, as the same chat may be what was asked for.
        closeFoundChat()
        closePages()
    }
    
    /// Shows the chat that is open over the search from another tab, for something that belongs to it. False if that is another chat.
    func showFoundChat(_ roomID: String) -> Bool {
        guard foundChat?.isShowing(roomID: roomID) == true else { return false }
        navigationTabCoordinator.setSheetCoordinator(nil)
        closePages()
        navigationTabCoordinator.selectedTab = .search
        return true
    }
    
    /// Closes the chat that was opened from the search, and the search with it.
    func closeFoundChat() {
        // The search notices by itself when it is left, but not behind a chat.
        let isUnnoticed = Self.hasPushedPages(searchStack) || navigationTabCoordinator.selectedTab != .search
        foundChat?.close(animated: false)
        if isUnnoticed {
            search?.forget()
        }
    }
    
    /// Whether the search is shown with a chat over it, also while that is still loading.
    var isFoundChatInFront: Bool {
        navigationTabCoordinator.selectedTab == .search && isFoundChatOpen
    }
    
    /// For something that is shown over the tabs, such as the chat picker of a share. Once its chat is gone, the search would start
    /// anew behind that, with the keyboard over it. So it ends where the user came from, and that page stays as it was left.
    func endSearch() {
        returnFromSearch()
        search?.forget()
    }
    
    /// For the ways to Ask Witly from the rest of the app.
    var askTab: WitlyAskTab {
        .init { [weak self] in
            self?.navigationTabCoordinator.selectedTab == .witlyAsk
        } isFree: { [weak self] in
            self?.canLeave ?? false
        } show: { [weak self] in
            guard let self else { return }
            // The past questions would be in front of the conversation. On an iPad they can be left open, as the bar stays there.
            if ask.visit.hasPushedPage {
                ask.renew()
            }
            let isFromSearch = assistant.takeSearchRequest()
            ask.visit.searchTab = isFromSearch ? navigationTabCoordinator.selectedTab : nil
            if isFromSearch, navigationTabCoordinator.selectedTab == .search, let search, search.origin == nil {
                search.origin = navigationTabCoordinator.previousTab
            }
            navigationTabCoordinator.selectedTab = .witlyAsk
            if isFromSearch {
                forgetSearchTabWhenLeft()
            }
        } closeSheets: { [weak self] in
            guard let self, navigationTabCoordinator.selectedTab == .witlyAsk, navigationTabCoordinator.sheetCoordinator == nil,
                  isPageCovered() else { return false }
            ask.renew()
            return true
        }
    }
    
    // MARK: - Private
    
    /// Whether Ask Witly is in front, opened from a search that is still behind it. Not once the user was elsewhere.
    private var isAskFromSearch: Bool {
        guard let searchTab = ask.visit.searchTab else { return false }
        return navigationTabCoordinator.selectedTab == .witlyAsk && navigationTabCoordinator.previousTab == searchTab
    }
    
    /// The next visit of Ask Witly is one from the bar.
    private func forgetSearchTabWhenLeft() {
        withObservationTracking {
            _ = navigationTabCoordinator.selectedTab
        } onChange: { [weak self] in
            // Called right before the change.
            Task { @MainActor [weak self] in
                guard let self else { return }
                if navigationTabCoordinator.selectedTab == .witlyAsk {
                    forgetSearchTabWhenLeft()
                } else {
                    ask.visit.searchTab = nil
                }
            }
        }
    }
    
    /// From Ask Witly, with the words and what was found.
    private func returnToSearch() {
        guard isAskFromSearch else { return }
        // Leaving the page ends "Undo", and the user's own draft would be lost with it.
        assistant.conversation(for: .inbox).bringBackDraft()
        navigationTabCoordinator.selectedTab = ask.visit.searchTab
        ask.visit.searchTab = nil
    }
    
    /// Chats is behind another tab, so the chat opens here, and a notice says what failed.
    private var invitationAnswers: WitlyInvitationAnswers? {
        guard var answers = inbox()?.witlyInvitationAnswers else { return nil }
        answers.accept = { [weak self] invitation in
            Task { [weak self] in
                guard let self, await self.foundChat?.join(roomID: invitation.id) == true else { return }
                self.search?.open { [weak self] in self?.foundChat?.open(roomID: invitation.id) }
            }
        }
        answers.decline = { [makeAnswer = answers.makeAnswer] invitation in
            guard let inviter = invitation.inviter else { return }
            Task { await makeAnswer(inviter.id, invitation.id).declineOnly() }
        }
        return answers
    }
    
    private var isFoundChatOpen: Bool {
        foundChat?.isOpen == true || Self.hasPushedPages(searchStack)
    }
    
    /// Whether the page that was opened with `visitYou` shows, with nothing over it.
    private var isVisitInFront: Bool {
        visitedFrom != nil && isYouInFront && youStack.stackCoordinators.count == 1 && !isPageCovered()
    }
    
    /// Whatever You has over it is left alone, like Settings when that is a sheet.
    private var canLeave: Bool {
        guard navigationTabCoordinator.fullScreenCoverCoordinator == nil,
              youStack.sheetCoordinator == nil, youStack.fullScreenCoverCoordinator == nil else { return false }
        return navigationTabCoordinator.selectedTab != .witlyYou || navigationTabCoordinator.sheetCoordinator != nil || !isPageCovered()
    }
    
    private static func hasPushedPages(_ stack: NavigationStackCoordinator?) -> Bool {
        stack?.stackCoordinators.isEmpty == false
    }
    
    /// What the tab in front has open over it or inside it.
    private func closePages() {
        switch navigationTabCoordinator.selectedTab {
        case .witlyAsk:
            ask.renew()
        case .witlyYou:
            startYouOver()
        case .chats, .spaces, .search, nil:
            break
        }
    }
    
    private func selectYou() {
        navigationTabCoordinator.setSheetCoordinator(nil)
        closePages()
        if navigationTabCoordinator.selectedTab != .witlyYou {
            startYouOver()
        }
        navigationTabCoordinator.selectedTab = .witlyYou
    }
    
    /// After You was started over.
    private func openPage(waits: Bool, _ open: @escaping () -> Void) {
        lateTaps.stop(for: WitlyRestTime.page)
        guard waits else { return open() }
        lateTaps.stop(for: pause)
        Task { [weak self, pause] in
            try? await Task.sleep(for: pause)
            // The user, or another request, may have opened something else.
            guard let self, isYouInFront, !Self.hasPushedPages(youStack) else { return }
            lateTaps.stop(for: WitlyRestTime.page)
            open()
        }
    }
    
    private func startYouOver() {
        visitedFrom = nil
        closeSheetsOfYou()
        restartYou()
    }
    
    private func closeSheetsOfYou() {
        youStack.setSheetCoordinator(nil)
        youStack.setFullScreenCoverCoordinator(nil)
    }
    
    /// Back on Find a chat.
    private func leaveSearch() {
        guard navigationTabCoordinator.selectedTab == .search, !isFoundChatOpen else { return }
        returnFromSearch()
    }
    
    /// Goes back to where the user came from.
    private func returnFromSearch() {
        // Back from Ask Witly, that was the last tab, and not where the search was opened.
        let previous = search?.origin ?? navigationTabCoordinator.previousTab
        navigationTabCoordinator.selectedTab = previous == .search ? .chats : previous ?? .chats
    }
}

enum WitlyTabsA11yIdentifiers {
    static let ask = "witly-tabs-ask"
    static let you = "witly-tabs-you"
    static let search = "witly-tabs-search"
}
