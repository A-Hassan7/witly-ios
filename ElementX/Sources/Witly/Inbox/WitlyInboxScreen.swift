//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import SwiftUI

extension WitlyRedesign {
    /// Our own inbox in place of Element's. Off in the normal app. A debug build can be started with `WITLY_INBOX=1`.
    static let showsInbox = isOn("WITLY_INBOX")
    
    /// Where the bottom bar floats, search is a tab of its own.
    static var hasSearchTab: Bool {
        showsBar && barHasSearch
    }
}

enum WitlyInboxA11yIdentifiers {
    static let apps = "witly-inbox-apps"
    static let addApp = "witly-inbox-add_app"
    static let search = "witly-inbox-search"
    static let showAll = "witly-inbox-show_all"
    static let requests = "witly-inbox-requests"
    static let requestsWaiting = "witly-inbox-requests_waiting"
    static let requestsSign = "witly-inbox-requests_sign"
    static let requestsOnly = "witly-inbox-requests_only"
    static let noSignal = "witly-inbox-no_signal"
    static let phoneWait = "witly-inbox-phone_wait"
    static let importing = "witly-inbox-importing"
    static let stopped = "witly-inbox-stopped"
    static let wayBack = "witly-inbox-way_back"
    static let wasThisYou = "witly-inbox-was_this_you"
    static let notWorking = "witly-inbox-not_working"
    static let appsAction = "witly-inbox-apps_action"
    static let cancelSearch = "witly-inbox-cancel_search"
    static let askInstead = "witly-inbox-ask_instead"
    static let clearSearch = "witly-inbox-clear_search"
    static let connectApp = "witly-inbox-connect_app"
    static let swipeFavourite = "witly-inbox-swipe_favourite"
    static let swipeRead = "witly-inbox-swipe_read"
    static let swipeMute = "witly-inbox-swipe_mute"
    static let heldChat = "witly-inbox-held_chat"
    static let heldRow = "witly-inbox-held_row"
}

/// For pictures: what a finger would have opened, and on which chat.
struct WitlyInboxOpened {
    enum Part {
        case buttons, read, menu
    }
    
    let part: Part
    let name: String
}

/// Chats: Witly's own list, on the chats, filters and actions of Element's `HomeScreenViewModel`.
struct WitlyInboxScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    @ObservedObject var context: HomeScreenViewModel.Context
    let platformIndex: CurrentValuePublisher<WitlyPlatformIndexSnapshot, Never>
    /// `witlyAppsWithChats` of the client.
    let appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never>
    /// `witlyListUpdates` of the room list.
    let listUpdates: AnyPublisher<Void, Never>
    /// `witlyNews(index:)` of all chats.
    let newsUpdates: AnyPublisher<WitlyInboxNews, Never>
    @ObservedObject var requests: WitlyRequests
    var emptyInbox = WitlyEmptyInbox.inert()
    let chatActions: WitlyChatActions
    let phoneWait: WitlyPhoneWait
    let drafts: WitlyDrafts
    /// For the pill about what is being made.
    var assistant: WitlyAssistant?
    /// Whether the iPhone has no connection.
    var isOfflineUpdates: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher()
    /// Before iOS 26 the bottom bar has no search, so it is here.
    var hasSearchField = !WitlyRedesign.hasSearchTab
    /// For pictures.
    var opensAppsMenu = false
    /// For pictures: the row of filters is scrolled to its end.
    var showsEndOfFilters = false
    var opened: WitlyInboxOpened?
    /// Nil while `WITLY_BLOCK` is off. Then an invitation that was found is Element's.
    var invitationAnswers: WitlyInvitationAnswers?
    var onShowRequests: () -> Void = { }
    /// Opens Connected apps, or one step of it at once.
    var onConnectApp: (WitlyConnectedAppsStep?) -> Void = { _ in }
    /// Nil where Witly can't take reports.
    var onReportProblem: (() -> Void)?
    /// Opens Ask Witly with this in its field.
    var onAskWitly: (String) -> Void = { _ in }
    
    @State private var platforms: Set<WitlyPlatformIdentity> = []
    @State private var newestPlatforms: [WitlyPlatformIdentity] = []
    /// What the chats in `rooms` were last filtered by.
    @State private var answeredRequest: WitlyInboxRequest?
    @State private var news = WitlyInboxNews.unknown
    @State private var isAppsMenuShown = false
    @State private var isAddingApp = false
    @State private var isOffline = false
    @State private var topPace = WitlyInboxTopPace()
    /// Of the pill about what is being made, as it was measured.
    @State private var pillSize = CGSize.zero
    @State private var pillPlace = WitlyPillPlace()
    /// Of the line about the phone, measured before it shows.
    @State private var phoneLineHeight: CGFloat = 0
    /// The same of the line about the import.
    @State private var importLineHeight: CGFloat = 0
    /// Of the search field at the top, with the space below it.
    @State private var searchFieldHeight: CGFloat = 60
    @State private var askInsteadHeight: CGFloat = 0
    @State private var isOnScreen = false
    /// Tells this inbox from the one that takes its place when the phone turns.
    @State private var inboxID = UUID()
    @State private var place = WitlyInboxPlace()
    @State private var searchAnswer = WitlyChatSearchAnswer()
    @FocusState private var isSearchFocused: Bool
    @State private var swipe = WitlyChatSwipe()
    /// The chats are looked up here, and the rows of the menu in `menuSlide`.
    @State private var places = WitlyMenuPlaces()
    @State private var finger = WitlyFinger()
    @State private var menuSlide = WitlyMenuSlide()
    @State private var heldChat: WitlyHeldChat?
    @State private var hasShownOpened = false
    /// Chosen in the menu of a held chat. It waits until the menu is gone, as some of it opens a page.
    @State private var chosen: (action: WitlyChatAction, roomID: String)?
    /// Of the chat that the user is asked about.
    @State private var removal: WitlyChatRemoval?
    /// About an invitation that was found.
    @State private var question: WitlyRequestsScreen.Question?
    
    private var rooms: [HomeScreenRoom] {
        context.viewState.rooms
    }
    
    /// Requests and invitations are on a page of their own.
    private var rows: [HomeScreenRoom] {
        drafts.shown(chatActions.shown(rooms.witlyInboxRows(requestIDs: requests.requestIDs, isSearching: isSearching)),
                     openRoomID: context.viewState.selectedRoomID)
    }
    
    private var isCovered: Bool {
        isAppsMenuShown || heldChat != nil || question != nil || WitlyNoSignal.areChatsCovered()
    }
    
    private var isSearching: Bool {
        context.isSearchFieldFocused
    }
    
    /// Whether the search field at the top is in use. It has "Cancel" then, and "Ask Witly instead" below.
    private var isSearchOpen: Bool {
        hasSearchField && (isSearchFocused || isSearching)
    }
    
    /// During a search the field stays in view while the results scroll. Not with the largest text or on an iPhone on its side: the top
    /// would leave no room for what was found.
    private var isSearchFieldPinned: Bool {
        isSearchOpen && !dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact
    }
    
    private var showsSearchField: Bool {
        hasSearchField && context.viewState.roomListMode == .rooms
    }
    
    /// Beside the title, which has "Cancel" during a search.
    private var waiting: WitlyWaitingRequests? {
        isSearchOpen ? nil : topPace.content.waiting
    }
    
    private var request: WitlyInboxRequest {
        .init(selection: context.witlySelection, search: isSearching ? context.witlySearch : nil, index: platformIndex.value)
    }
    
    /// A search looks through the chats of all apps.
    private var title: String {
        (isSearching ? nil : context.witlySelection.app?.displayName) ?? L10n.screenRoomlistMainSpaceTitle
    }
    
    private var isLoading: Bool {
        [.awaitingCachedRooms, .skeletons].contains(context.viewState.roomListMode)
    }
    
    /// Not if WhatsApp is certainly not signed in any more: what the bridge wrote can outlive it.
    private var isWaitingForPhone: Bool {
        phoneWait.isWaiting && emptyInbox.report?.canBringIn(.whatsapp) != false
    }
    
    /// Nil while there are chats, or nothing is known about the apps.
    private var emptyPage: WitlyEmptyInboxPage? {
        guard context.viewState.roomListMode == .empty else { return nil }
        return emptyInbox.report.map { .init($0, isWaitingForPhone: isWaitingForPhone) }
    }
    
    /// Why the list has no rows. Nil also while that isn't known yet.
    private var noMatch: WitlyInboxNoMatch? {
        guard context.viewState.roomListMode == .rooms, !isSearching, rows.isEmpty,
              !WitlyInboxNoMatch.isLoading(context.witlySelection, news: news, requests: requests.count) else { return nil }
        let app = context.witlySelection.app
        return .reason(context.witlySelection,
                       isAnswered: answeredRequest == request,
                       indexStatus: context.viewState.platformIndexStatus,
                       news: news,
                       requests: requests.count,
                       appStatus: app == .whatsapp && isWaitingForPhone ? .connectedImportingHistory : app.flatMap { emptyInbox.report?.status(of: $0) })
    }
    
    /// Whether a page may say it. Without a connection it has its usual words. "Syncing" is short, and the text would change back and forth.
    private var canPageSayPhoneWait: Bool {
        isWaitingForPhone && !isOffline && phoneWait.trouble?.isOutage != true
    }
    
    /// With only WhatsApp chosen and none of its chats there, the list itself says that they are being brought in.
    private var saysPhoneWaitInList: Bool {
        canPageSayPhoneWait && context.witlySelection.app == .whatsapp && noMatch == .bringingInChatsOfApp
    }
    
    /// Under the title. What is wrong with the connection goes first, also before the list may move.
    private var showsPhoneLine: Bool {
        topPace.content.isWaitingForPhone && canShowLine
    }
    
    private var canShowLine: Bool {
        phoneWait.trouble == nil && !isOffline && !isSearchOpen
    }
    
    private var saysPhoneWait: Bool {
        !isCovered && (showsPhoneLine || saysPhoneWaitInList || emptyPage == .bringingIn && canPageSayPhoneWait)
    }
    
    private var apps: [WitlyInboxApp] {
        WitlyInboxApp.list(platforms.union(emptyInbox.report?.connectedApps ?? []))
    }
    
    var body: some View {
        list
            .scrollDismissesKeyboard(.immediately)
            // The finger that holds a chat goes on to the menu.
            .scrollDisabled(isLoading || heldChat != nil)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isSearchOpen {
                    WitlyAskInsteadBar(query: context.witlySearch, onAskWitly: onAskWitly)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { askInsteadHeight = $0 }
                }
            }
            .witlyEmptyInbox(emptyInbox, isEmpty: context.viewState.roomListMode == .empty, isAlwaysCurrent: true)
            .animation(.none, value: rooms)
            .onChange(of: rooms) { _, rooms in chatActions.listChanged(rooms) }
            .animation(.none, value: requests.requestIDs)
            .overlay(alignment: .top) { bar }
            // Nothing else would keep the chats, and the search field, from showing behind the clock.
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0)
                    .background(WitlyTokens.paper, ignoresSafeAreaEdges: .top)
            }
            .background { WitlyInboxPlaceView(place: place) }
            .background { WitlyFingerMoveWatch(finger: finger) }
            .modifier(WitlyInboxTopPacing(pace: topPace, wanted: topContent))
            .background(WitlyTokens.paper, ignoresSafeAreaEdges: .all)
            .toolbar(.hidden, for: .navigationBar)
            .witlyFindsWindowButtons()
            // For the way back from a chat.
            .navigationTitle(title)
            .sheet(isPresented: $isAppsMenuShown, onDismiss: appsMenuClosed) {
                WitlyInboxAppsSheet(app: $context.witlySelection.app, apps: apps) {
                    isAddingApp = true
                    isAppsMenuShown = false
                }
            }
            .fullScreenCover(item: $heldChat, onDismiss: actOnChosen) { held in
                WitlyHeldChatMenu(held: held, mediaProvider: context.mediaProvider, canReport: context.viewState.reportRoomEnabled,
                                  slide: menuSlide) { action in
                    // Only the first: the menu can still be tapped while it goes.
                    guard chosen == nil, heldChat != nil else { return }
                    chosen = (action, held.id)
                    hold(nil)
                } onClose: {
                    hold(nil)
                }
            }
            .onChange(of: heldChat != nil) { _, isMenuShown in swipe.isMenuShown = isMenuShown }
            .overlay(alignment: .bottom) { notice }
            .sensoryFeedback(.impact(weight: .light), trigger: swipe.ticks)
            // The page Requests shows them while it is open: a screen that isn't on top can't.
            .alert(item: requests.isPageOpen ? .constant(nil) : $context.alertInfo)
            .modifier(WitlyInboxRemoveQuestion(context: context, removal: removal))
            .modifier(WitlyFoundInvitationSheet(question: $question, answers: invitationAnswers, words: context.witlySearch) { id in
                rooms.contains { $0.id == id }
            })
            .track(screen: .Home)
            .onAppear {
                isOnScreen = true
                chatActions.inboxAppeared(inboxID)
                updateNoSignal()
                listAnswered()
                if opensAppsMenu {
                    isAppsMenuShown = true
                }
            }
            .onDisappear {
                isOnScreen = false
                chatActions.inboxDisappeared(inboxID)
                WitlyNoSignal.inboxes.remove(inboxID)
            }
            .onChange(of: isCovered) {
                if isOnScreen {
                    updateNoSignal()
                }
            }
    }
    
    private var list: some View {
        WitlyInboxList(context: context, rows: rows, requestIDs: requests.requestIDs, topPace: topPace, onScroll: closeButtons) {
            header
        } content: { height in
            content(height: height)
        }
        .onChange(of: rooms, initial: true) {
            updateNewestPlatforms()
            showOpened()
        }
        .onChange(of: context.witlySelection) {
            closeButtons()
            topPace.goToTop(isAnimated: false)
        }
        .onChange(of: context.witlySearch, initial: true) { old, new in
            searchAnswer.ask(for: new)
            // Other chats are found, and the best one is the first.
            if old != new {
                topPace.goToTop(isAnimated: false)
            }
        }
        .onChange(of: isSearchOpen) {
            if isSearchOpen {
                topPace.goToTop(isAnimated: false)
            }
        }
        .onReceive(listUpdates) {
            listAnswered()
            searchAnswer.listUpdated()
        }
        .task(id: request) {
            // The list doesn't answer when a change makes no difference to it.
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                listAnswered()
            }
        }
        .onReceive(appsWithChats) { platforms = $0 }
        .onReceive(newsUpdates) { news = $0 }
        .onReceive(isOfflineUpdates) { isOfflineNow in
            if isOffline, !isOfflineNow {
                Task { await emptyInbox.load() }
            }
            isOffline = isOfflineNow
        }
    }
    
    // MARK: - Header
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The place of what `bar` shows over it.
            top.witlyKeepsPlace()
            
            if context.viewState.roomListMode == .rooms {
                if showsSearchField {
                    Color.clear.frame(height: searchFieldHeight)
                }
                if !isSearching {
                    Color.clear.frame(height: WitlyInboxBarLayout.rowHeight)
                    notices
                }
            }
            if !isLoading, !isSearching {
                WitlyWayBackNoticeView()
                WitlyWasThisYouNoticeView()
            }
            banner
            indexStatus
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    /// In the list. It keeps the place of the one in `bar`.
    private var top: some View {
        VStack(spacing: 0) {
            WitlyInboxTop(title: title,
                          waiting: waiting,
                          noSignal: noSignalPlace,
                          hasSmall: hasSmallMaking,
                          mediaProvider: context.mediaProvider,
                          onTitleHeight: { topPace.titleHeight = $0 },
                          onCancelSearch: searchCancellation,
                          onShowRequests: onShowRequests)
            Color.clear.frame(height: phoneLineRoom)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topPace.heightChanged(to: $0) }
    }
    
    /// The title, what waits, "No signal", the pill, the search field and the filters, over the list, which keeps the same place for them.
    private var bar: some View {
        WitlyInboxBar(topPace: topPace,
                      waiting: waiting,
                      hasFilters: hasFilters,
                      phoneLine: phoneLineRoom,
                      gap: showsSearchField ? searchFieldHeight : 0,
                      isFieldPinned: isSearchFieldPinned,
                      hasNoSignal: isOffline,
                      hasCancel: isSearchOpen,
                      hasSmall: hasSmallMaking,
                      pillSize: pillSize,
                      onShowRequests: onShowRequests) { shrunk, onTitleFrame in
            shownTop(shrunk: shrunk, onTitleFrame: onTitleFrame)
        } phoneWait: {
            phoneLine
        } pill: {
            pill
        } small: {
            smallMaking
        } field: {
            searchField
        } filters: {
            filterBar
        }
        .background {
            // Its height is known before the list moves for it.
            if phoneWait.isWaiting {
                WitlyPhoneWaitLine()
                    .witlyKeepsPlace()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { phoneLineHeight = $0 }
            }
            if phoneWait.isImporting {
                WitlyPhoneWaitLine(isImporting: true)
                    .witlyKeepsPlace()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { importLineHeight = $0 }
            }
        }
        .modifier(WitlyPhoneWaitUpdates(phoneWait: phoneWait, inboxID: inboxID, isSaid: saysPhoneWait))
    }
    
    private func shownTop(shrunk: CGFloat, onTitleFrame: @escaping (CGRect) -> Void) -> some View {
        WitlyInboxTop(title: title,
                      waiting: waiting,
                      noSignal: isOffline ? WitlyInboxTop.NoSignal.shown : noSignalPlace,
                      hasSmall: hasSmallMaking,
                      mediaProvider: context.mediaProvider,
                      shrunk: shrunk,
                      onTitleFrame: onTitleFrame,
                      onTapTitle: { topPace.goToTop(isAnimated: true) },
                      onCancelSearch: searchCancellation,
                      onShowRequests: onShowRequests)
    }
    
    /// The room that the line about the phone has under the title. It comes and goes with `topPace.content`, so that the list slides with it.
    private var phoneLineRoom: CGFloat {
        topPace.content.isWaitingForPhone ? phoneLineHeight : topPace.content.isImporting ? importLineHeight : 0
    }
    
    private var hasSmallMaking: Bool {
        assistant?.making.isSmall == true
    }
    
    private var phoneLine: some View {
        VStack(spacing: 0) {
            if topPace.content.isWaitingForPhone {
                if showsPhoneLine {
                    WitlyPhoneWaitLine()
                } else {
                    WitlyPhoneWaitLine().witlyKeepsPlace()
                }
            } else if topPace.content.isImporting {
                if canShowLine {
                    WitlyPhoneWaitLine(isImporting: true)
                } else {
                    WitlyPhoneWaitLine(isImporting: true).witlyKeepsPlace()
                }
            }
        }
    }
    
    @ViewBuilder
    private var pill: some View {
        if let assistant, WitlyRedesign.showsCreations {
            WitlyMakingPillContainer(assistant: assistant, pillPlace: pillPlace, paddingTop: 0, isTrailing: true, measuredSize: $pillSize)
        }
    }
    
    @ViewBuilder
    private var smallMaking: some View {
        if let assistant {
            WitlyMakingSmall(assistant: assistant, pillPlace: pillPlace)
        }
    }
    
    private var searchField: some View {
        WitlyChatSearchField(text: $context.witlySearch, prompt: UntranslatedL10n.screenRoomlistSearchPrompt, isFocused: $isSearchFocused)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, WitlyInboxBarLayout.belowField)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchFieldHeight = $0 }
    }
    
    private var filterBar: some View {
        WitlyInboxFilterBar(selection: $context.witlySelection, apps: apps, newestPlatforms: newestPlatforms,
                            startsAtEnd: showsEndOfFilters, onShowApps: { isAppsMenuShown = true }, onShowRequests: onShowRequests)
    }
    
    private var hasFilters: Bool {
        context.viewState.roomListMode == .rooms && !isSearching
    }
    
    private var noSignalPlace: WitlyInboxTop.NoSignal {
        topPace.content.isOffline ? .place : .none
    }
    
    /// With a type of its own. As `isSearchOpen ? cancelSearch : nil` in the views the build failed without a reason.
    private var searchCancellation: (() -> Void)? {
        guard isSearchOpen else { return nil }
        return { cancelSearch() }
    }
    
    private func cancelSearch() {
        context.witlySearch = ""
        isSearchFocused = false
        topPace.goToTop(isAnimated: false)
    }
    
    /// What the top is to show, once it may change.
    private var topContent: WitlyInboxTopPace.Content {
        // Also on the pages without any chat, which don't have the row of filters with the other way to Requests.
        let hasButton = !isLoading && !isSearching
        return .init(waiting: hasButton ? .init(requests.waiting, hidesInviteAvatars: context.viewState.hideInviteAvatars) : nil,
                     isOffline: isOffline, isWaitingForPhone: wantsPhoneLine,
                     isImporting: wantsImportLine)
    }
    
    /// Only one line at a time: what is wrong with the connection goes first.
    private var wantsPhoneLine: Bool {
        isWaitingForPhone && canWantLine && !saysPhoneWaitInList
    }
    
    /// Chats are there, and more are still coming. Not where the list itself says so, or after WhatsApp was signed out.
    private var wantsImportLine: Bool {
        guard phoneWait.isImporting, !isWaitingForPhone, emptyInbox.report?.canBringIn(.whatsapp) != false else { return false }
        return canWantLine && noMatch != .bringingInChatsOfApp
    }
    
    private var canWantLine: Bool {
        context.viewState.roomListMode == .rooms && !isSearching && canShowLine
    }
    
    @ViewBuilder
    private var notices: some View {
        if let stopped = emptyInbox.stoppedApps(appsWithChats: platforms) {
            WitlyStoppedAppsNotice(stopped: stopped, onAction: act)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.bottom, 8)
        }
        if let notWorking = emptyInbox.report?.appsNotWorking {
            WitlyAppsNotWorkingNotice(notWorking: notWorking)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.bottom, 8)
        }
    }
    
    private var hasNotices: Bool {
        emptyInbox.stoppedApps(appsWithChats: platforms) != nil || emptyInbox.report?.appsNotWorking != nil
    }
    
    /// Element's own, until the redesign has them.
    @ViewBuilder
    private var banner: some View {
        if !isLoading {
            Group {
                if case let .show(state) = context.viewState.securityBannerMode {
                    HomeScreenRecoveryKeyConfirmationBanner(state: state, context: context)
                } else if context.viewState.witlyShowsCodeReminder, !hasNotices {
                    HomeScreenRecoveryKeyConfirmationBanner(state: context.viewState.witlyHasUnseenCode ? .witlyUnseenCode : .witlyKeepCode, context: context)
                }
            }
            // The banners have no side margins of their own.
            .padding(.horizontal, 16)
        }
    }
    
    /// Says that chats of the chosen app may be missing.
    @ViewBuilder
    private var indexStatus: some View {
        if !isSearching, context.witlySelection.app != nil, context.viewState.platformIndexStatus != .ready {
            WitlyPlatformIndexStatusView(status: context.viewState.platformIndexStatus)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.bottom, 8)
        }
    }
    
    // MARK: - Chats
    
    @ViewBuilder
    private func content(height: CGFloat) -> some View {
        switch context.viewState.roomListMode {
        case .awaitingCachedRooms, .skeletons:
            WitlyInboxPlaceholders()
                // The saved chats are here in a moment, so nothing flashes up before them.
                .opacity(context.viewState.roomListMode == .awaitingCachedRooms ? 0 : 1)
        case .empty:
            if let emptyPage {
                WitlyEmptyInboxPageView(page: emptyPage, isWaitingForPhone: canPageSayPhoneWait, isRetrying: emptyInbox.isRetrying,
                                        canReport: onReportProblem != nil, onAction: act)
                    .frame(maxWidth: .infinity, minHeight: height)
            } else {
                WitlyInboxPlaceholders()
            }
        case .rooms:
            ForEach(rows) { room in
                Group {
                    // As drawn, a chat that was found can only be opened.
                    if room.type == .room, !isSearching {
                        WitlySwipeableChatRow(room: room, context: context, swipe: swipe, places: places) { act($0, on: room.id) } onHold: { hold(room) }
                    } else if invitationAnswers != nil, room.inviter != nil {
                        WitlyInboxRow(room: WitlyInvitation(room: room).row(hidesAvatar: context.viewState.hideInviteAvatars),
                                      mediaProvider: context.mediaProvider) { question = .join(room) }
                    } else {
                        WitlyInboxListRow(room: room, context: context)
                    }
                }
                // Moves the row as one while the list slides. Else its time was ahead of the rest.
                .geometryGroup()
                .onAppear { drafts.look(in: room) }
            }
            if isSearching {
                // Also while chats are still coming in, which can take minutes. One that fits shows once it is there.
                if searchAnswer.isNothing(rows, for: context.witlySearch) {
                    WitlyInboxNoHitsView(query: context.witlySearch) { context.witlySearch = "" }
                        .frame(minHeight: height)
                }
            } else if !rows.isEmpty || (context.witlySelection.isAll && !rooms.isEmpty && requests.count == 0) {
                listEnd
            } else if WitlyInboxNoMatch.isLoading(context.witlySelection, news: news, requests: requests.count) {
                WitlyInboxPlaceholders()
            } else if let noMatch {
                WitlyInboxNoMatchView(reason: noMatch, isWaitingForPhone: saysPhoneWaitInList,
                                      onShowAll: { context.witlySelection = .init() }, onShowRequests: onShowRequests)
            }
        }
    }
    
    @ViewBuilder
    private var listEnd: some View {
        if let listEnd = emptyInbox.listEnd(appsWithChats: platforms) {
            Group {
                switch listEnd {
                case .newChat:
                    Text(UntranslatedL10n.screenWitlyInboxFootnote)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                        .padding(.top, 7)
                case .connectApp:
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyInboxConnectApp, isSmall: true) { act(.connect) }
                        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.connectApp)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, WitlyTokens.Space.screenEdge + 12)
            .padding(.bottom, 12)
        }
    }
    
    private var notice: some View {
        ZStack {
            // `WitlyChatActions` takes it away again.
            if isOnScreen, let notice = chatActions.notice {
                Group {
                    switch notice {
                    case .muted:
                        WitlyUndoNotice(text: UntranslatedL10n.screenWitlyInboxMuted) { Task { await chatActions.undoMute() } }
                    case .failed:
                        WitlyUndoNotice(text: UntranslatedL10n.screenWitlyInboxActionFailed)
                    }
                }
                .padding(.bottom, WitlyFoot.room + (isSearchOpen ? askInsteadHeight : 0))
                .id(notice.id)
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: chatActions.notice)
        .witlyTakesTapsAfterNotice(undoID)
    }
    
    /// Of the notice with "Undo".
    private var undoID: UUID? {
        guard isOnScreen, case .muted(let muted) = chatActions.notice else { return nil }
        return muted.id
    }
    
    // MARK: - One chat
    
    private func act(_ action: WitlyChatAction, on roomID: String) {
        switch action {
        case .showInfo: context.send(viewAction: .showRoomDetails(roomIdentifier: roomID))
        case .report: context.send(viewAction: .reportRoom(roomIdentifier: roomID))
        case .remove(let removal):
            self.removal = removal
            context.send(viewAction: .leaveRoom(roomIdentifier: roomID))
        case .markAsRead, .markAsUnread, .favourite, .mute: Task { await chatActions.perform(action, roomID: roomID) }
        }
    }
    
    /// The menu comes and goes in place, not from below.
    private func hold(_ room: HomeScreenRoom?) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            heldChat = room.map { .init(room: $0, frame: places.frame(of: $0.id), background: places.picture(around: $0.id)) }
        }
        if room != nil, finger.holds() {
            finger.follow(menuSlide)
        }
    }
    
    private func actOnChosen() {
        guard let chosen else { return }
        self.chosen = nil
        act(chosen.action, on: chosen.roomID)
    }
    
    private func showOpened() {
        guard let opened, !hasShownOpened, let room = rows.first(where: { $0.name == opened.name }) else { return }
        hasShownOpened = true
        switch opened.part {
        case .buttons: swipe.open(room.id)
        case .read: swipe.openStart(room.id)
        case .menu:
            Task {
                // Until the chat has its place.
                try? await Task.sleep(for: .milliseconds(500))
                hold(room)
            }
        }
    }
    
    private func closeButtons() {
        withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { swipe.close() }
    }
    
    // MARK: - Updates
    
    private func updateNoSignal() {
        if isCovered {
            WitlyNoSignal.inboxes.remove(inboxID)
        } else {
            WitlyNoSignal.inboxes.add(inboxID, at: place)
        }
    }
    
    private func listAnswered() {
        answeredRequest = request
        updateNewestPlatforms()
    }
    
    /// Only from all chats: a filter leaves out apps with newer ones.
    private func updateNewestPlatforms() {
        guard request == .init(), answeredRequest == request else { return }
        let new = WitlyInboxApp.newest(rooms.map(\.platform))
        if new != newestPlatforms {
            newestPlatforms = new
        }
    }
    
    private func act(_ action: WitlyAppsAction) {
        switch action {
        case .connect, .openConnectedApps: onConnectApp(nil)
        case .reconnect(let app): onConnectApp(.reconnect(app))
        case .retrySetup(let app): onConnectApp(.retrySetup(app))
        case .reportProblem: onReportProblem?()
        case .tryAgain: Task { await emptyInbox.retry() }
        }
    }
    
    private func appsMenuClosed() {
        if isAddingApp {
            isAddingApp = false
            onConnectApp(nil)
        }
    }
}

/// Element's view model asks before a chat goes, here in the words of chat info.
private struct WitlyInboxRemoveQuestion: ViewModifier {
    @ObservedObject var context: HomeScreenViewModel.Context
    let removal: WitlyChatRemoval?
    
    private var question: Binding<WitlyLeaveQuestion?> {
        Binding(get: { context.leaveRoomAlertItem.map { WitlyLeaveQuestion($0, removal: removal) } },
                set: { question in
                    if question == nil {
                        context.leaveRoomAlertItem = nil
                    }
                })
    }
    
    func body(content: Content) -> some View {
        content
            .alert(item: question) { question in
                Button(L10n.actionCancel, role: .cancel) { }
                    .keyboardShortcut(.defaultAction)
                Button(question.confirmTitle, role: .destructive) {
                    context.send(viewAction: .confirmLeaveRoom(roomIdentifier: question.roomID, witlyRemoval: question.removal))
                }
            } message: { question in
                Text(question.message)
            }
    }
}
