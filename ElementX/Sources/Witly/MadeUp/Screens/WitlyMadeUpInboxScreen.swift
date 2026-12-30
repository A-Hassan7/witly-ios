//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// Our own inbox on the invented chats. It is shown here also with `WITLY_INBOX` off.
class WitlyMadeUpInboxScreen: WitlyMadeUpScreen {
    override class var name: String {
        "inbox"
    }
    
    var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.chats
    }
    
    var selection: WitlyInboxSelection {
        .init()
    }
    
    var opensAppsMenu: Bool {
        false
    }
    
    var hasAllChats: Bool {
        true
    }
    
    /// Requests and invitations.
    var waiting: [RoomSummary] {
        []
    }
    
    /// How the apps are doing. Everything is connected unless a screen says otherwise.
    var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected, .instagram: .connected, .slack: .connected]
    }
    
    var isOffline: Bool {
        false
    }
    
    /// Whether Witly can take reports.
    var canReport: Bool {
        true
    }
    
    /// What a finger has opened.
    var opened: WitlyInboxOpened? {
        nil
    }
    
    /// What is typed into the field at the top.
    var search: String {
        ""
    }
    
    /// Answers what is done to a chat.
    var actionsProxy: ClientProxyMock {
        WitlyMadeUp.clientProxy
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer(bridges))]) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpInboxView(chats: chats, waiting: waiting, selection: selection, opensAppsMenu: opensAppsMenu, hasAllChats: hasAllChats,
                                     search: search, isOffline: isOffline, canReport: canReport, opened: opened, actionsProxy: actionsProxy,
                                     emptyInbox: .init(service: AGChatAPIClient(session: WitlySession()))))
    }
}

final class WitlyMadeUpInboxAppsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_apps"
    }
    
    override var opensAppsMenu: Bool {
        true
    }
}

/// "Show chats from" with twelve apps.
final class WitlyMadeUpInboxManyAppsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "inbox_many_apps"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
            WitlyInboxAppsSheet(app: .constant(nil), apps: WitlyMadeUpInboxView.manyApps) { }
        })
    }
}

/// One app and one filter.
final class WitlyMadeUpInboxGroupsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_groups"
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.rooms], app: .whatsapp)
    }
}

final class WitlyMadeUpInboxFavouritesScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_favourites"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { !$0.isFavourite }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.favourites])
    }
}

class WitlyMadeUpInboxAllReadScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_all_read"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.unread == 0 }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.unreads])
    }
}

/// Unread on, and new messages only in a muted chat.
class WitlyMadeUpInboxOnlyMutedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_only_muted"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.unread == 0 || $0.isMuted }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.unreads])
    }
}

/// Two requests and an invitation, which are not among the chats.
final class WitlyMadeUpInboxRequestsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

/// Unread on, every chat read, and three that wait.
final class WitlyMadeUpInboxOnlyRequestsScreen: WitlyMadeUpInboxAllReadScreen {
    override class var name: String {
        "inbox_only_requests"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

/// The same with new messages in a muted chat.
final class WitlyMadeUpInboxOnlyRequestsAndMutedScreen: WitlyMadeUpInboxOnlyMutedScreen {
    override class var name: String {
        "inbox_only_requests_muted"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

/// Unread on right after the start, before all chats are there.
final class WitlyMadeUpInboxUnreadLoadingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_unread_loading"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.unread == 0 }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.unreads])
    }
    
    override var hasAllChats: Bool {
        false
    }
}

final class WitlyMadeUpInboxManyChatsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_many_chats"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(1000)
    }
}

// MARK: - How the apps are doing

/// No app is connected yet: the first that a new user sees.
class WitlyMadeUpInboxFirstScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_first"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        []
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [:]
    }
}

final class WitlyMadeUpInboxStoppedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_stopped"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .instagram: .connected, .slack: .connected]
    }
}

final class WitlyMadeUpInboxTwoStoppedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_stopped_two"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .instagram: .connected, .slack: .stopped]
    }
}

final class WitlyMadeUpInboxAllStoppedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_stopped_three"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .instagram: .stopped, .slack: .stopped]
    }
}

final class WitlyMadeUpInboxNotWorkingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_not_working"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .notWorking, .instagram: .connected, .slack: .connected]
    }
}

/// Two that don't work, and one that stopped.
final class WitlyMadeUpInboxTwoNotWorkingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_not_working_two"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .notWorking, .instagram: .stopped, .slack: .notWorking]
    }
}

/// Long enough to scroll.
final class WitlyMadeUpInboxOfflineManyChatsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_offline_many_chats"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(100)
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpInboxOfflineScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpInboxEmptyStoppedScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_stopped"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped]
    }
}

final class WitlyMadeUpInboxEmptyTwoStoppedScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_stopped_two"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .slack: .stopped]
    }
}

final class WitlyMadeUpInboxEmptyNotWorkingScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_not_working"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .notWorking]
    }
}

final class WitlyMadeUpInboxEmptySetupScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_setup"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.instagram: .unfinished]
    }
}

/// Slack is never set up again from the app.
class WitlyMadeUpInboxEmptySetupStuckScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_setup_stuck"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.slack: .unfinished]
    }
}

/// The same where Witly can't take reports.
final class WitlyMadeUpInboxEmptySetupStuckNoReportScreen: WitlyMadeUpInboxEmptySetupStuckScreen {
    override class var name: String {
        "inbox_empty_setup_stuck_no_report"
    }
    
    override var canReport: Bool {
        false
    }
}

final class WitlyMadeUpInboxEmptyReconnectingScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_reconnecting"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .reconnecting]
    }
}

final class WitlyMadeUpInboxEmptyBringingInScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_bringing_in"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .bringingIn]
    }
}

/// Connected, and nobody has written yet.
final class WitlyMadeUpInboxEmptyConnectedScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_connected"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected]
    }
}

/// The server doesn't say how the apps are doing.
final class WitlyMadeUpInboxEmptyUnknownScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_unknown"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init("{}", status: 503)]) { $1 }
    }
}

/// Only Slack, which is connected and has no chats yet.
class WitlyMadeUpInboxNewAppScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_new_app"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.platform != .slack }
    }
    
    override var selection: WitlyInboxSelection {
        .init(app: .slack)
    }
}

final class WitlyMadeUpInboxNewAppBringingInScreen: WitlyMadeUpInboxNewAppScreen {
    override class var name: String {
        "inbox_new_app_bringing_in"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected, .instagram: .connected, .slack: .bringingIn]
    }
}

// MARK: - Swipe and hold

class WitlyMadeUpInboxSwipedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_swiped"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .buttons, name: "Kofi")
    }
}

/// A favourite, so the first button takes that back.
final class WitlyMadeUpInboxSwipedFavouriteScreen: WitlyMadeUpInboxSwipedScreen {
    override class var name: String {
        "inbox_swiped_favourite"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .buttons, name: "Priya")
    }
}

/// Muted, and with a long name.
final class WitlyMadeUpInboxSwipedMutedScreen: WitlyMadeUpInboxSwipedScreen {
    override class var name: String {
        "inbox_swiped_muted"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .buttons, name: "Flat 4 (no drama)")
    }
}

/// To the right, with the finger still down.
final class WitlyMadeUpInboxSwipedReadScreen: WitlyMadeUpInboxSwipedScreen {
    override class var name: String {
        "inbox_swiped_read"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .read, name: "Kofi")
    }
}

class WitlyMadeUpInboxHeldScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_held"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .menu, name: "Kofi")
    }
}

/// Unread and muted.
final class WitlyMadeUpInboxHeldMutedScreen: WitlyMadeUpInboxHeldScreen {
    override class var name: String {
        "inbox_held_muted"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .menu, name: "Flat 4 (no drama)")
    }
}

/// A chat can be muted, and nothing else works: not "Undo" either.
final class WitlyMadeUpInboxFailingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_failing"
    }
    
    override var actionsProxy: ClientProxyMock {
        let settings = NotificationSettingsProxyMock(with: .init())
        settings.getUserDefinedRoomNotificationModeRoomIdReturnValue = nil
        settings.restoreDefaultNotificationModeRoomIdThrowableError = RoomProxyError.eventNotFound
        let clientProxy = super.actionsProxy
        clientProxy.notificationSettings = settings
        clientProxy.roomForIdentifierClosure = { _ in nil }
        return clientProxy
    }
}

// MARK: - Search

/// Nothing found, with the field at the top of Chats, as before iOS 26.
final class WitlyMadeUpInboxNoHitsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_no_hits"
    }
    
    override var search: String {
        "karoke"
    }
}

private struct WitlyMadeUpInboxView: View {
    static let manyApps = WitlyInboxApp.list(Set(WitlyPlatformIdentity.selectable)) + (4...12).map {
        WitlyInboxApp(platform: WitlyPlatformIdentity.selectable[$0 % 3], name: "App \($0)")
    }
    
    @State private var viewModel: HomeScreenViewModel
    private let index: WitlyPlatformIndex
    private let listUpdates: AnyPublisher<Void, Never>
    private let newsUpdates: AnyPublisher<WitlyInboxNews, Never>
    private let requests: WitlyRequests
    private let opensAppsMenu: Bool
    private let userSession: UserSessionMock
    private let search: String
    private let canReport: Bool
    private let opened: WitlyInboxOpened?
    @State private var chatActions: WitlyChatActions
    private let isOfflineUpdates: AnyPublisher<Bool, Never>
    @State private var emptyInbox: WitlyEmptyInbox
    @State private var bar: WitlyMadeUpInboxBar?
    
    init(chats: [WitlyMadeUp.Chat], waiting: [RoomSummary] = [], selection: WitlyInboxSelection = .init(), opensAppsMenu: Bool = false,
         hasAllChats: Bool = true, search: String = "", isOffline: Bool = false, canReport: Bool = true, opened: WitlyInboxOpened? = nil,
         actionsProxy: ClientProxyMock = WitlyMadeUp.clientProxy, emptyInbox: WitlyEmptyInbox = .inert()) {
        let summaries = waiting + chats.map(\.summary)
        index = hasAllChats ? WitlyMadeUp.platformIndex(summaries) : .inert()
        self.opensAppsMenu = opensAppsMenu
        self.search = search
        self.canReport = canReport
        self.opened = opened
        _chatActions = .init(initialValue: .init(clientProxy: actionsProxy))
        isOfflineUpdates = Just(isOffline).eraseToAnyPublisher()
        _emptyInbox = .init(initialValue: emptyInbox)
        
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.staticRoomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.platformIndex = index
        listUpdates = clientProxy.roomSummaryProvider.witlyListUpdates
        requests = WitlyMadeUp.requests(in: summaries)
        newsUpdates = clientProxy.staticRoomSummaryProvider.witlyNews(index: index.snapshotPublisher, requestIDs: requests.$requestIDs)
        userSession = UserSessionMock(.init(clientProxy: clientProxy))
        let viewModel = HomeScreenViewModel(userSession: userSession,
                                            availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                            selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                            analyticsService: AnalyticsServiceMock(.init()),
                                            bugReportService: BugReportServiceMock(.init()),
                                            userIndicatorController: UserIndicatorControllerMock())
        viewModel.context.witlySelection = selection
        if !search.isEmpty {
            viewModel.context.witlySearch = search
        }
        _viewModel = .init(initialValue: viewModel)
    }
    
    var body: some View {
        if WitlyRedesign.showsBar {
            // Not a group, which doesn't appear while it is empty.
            ZStack {
                if let bar {
                    bar.navigationTabCoordinator.toPresentable()
                }
            }
            .onAppear {
                if bar == nil {
                    bar = .init(inbox: AnyView(inbox), userSession: userSession, assistant: WitlyMadeUp.assistant(clientProxy: userSession.clientProxy))
                }
            }
        } else {
            inbox
        }
    }
    
    private var inbox: some View {
        ElementNavigationStack {
            WitlyInboxScreen(context: viewModel.context,
                             platformIndex: index.snapshotPublisher,
                             listUpdates: listUpdates,
                             newsUpdates: newsUpdates,
                             requests: requests,
                             emptyInbox: emptyInbox,
                             chatActions: chatActions,
                             isOfflineUpdates: isOfflineUpdates,
                             hasSearchField: !search.isEmpty || !WitlyRedesign.hasSearchTab,
                             opensAppsMenu: opensAppsMenu,
                             opened: opened,
                             onReportProblem: canReport ? { } : nil)
        }
    }
}

/// The inbox by itself in the real bar, with `WITLY_BAR=1`. You is empty, as only the whole app has it.
private final class WitlyMadeUpInboxBar {
    private final class Page: CoordinatorProtocol {
        private let page: AnyView
        
        init(_ page: AnyView) {
            self.page = page
        }
        
        func toPresentable() -> AnyView {
            page
        }
    }
    
    let navigationTabCoordinator = NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>()
    // periphery:ignore - retaining purpose
    private let tabs: WitlyTabs
    
    init(inbox: AnyView, userSession: UserSessionProtocol, assistant: WitlyAssistant) {
        tabs = WitlyTabs(userSession: userSession, assistant: assistant, navigationTabCoordinator: navigationTabCoordinator)
        navigationTabCoordinator.setTabs(tabs.tabs(chats: .init(coordinator: Page(inbox),
                                                                details: .init(tag: .chats, title: L10n.screenHomeTabChats,
                                                                               icon: \.chat, selectedIcon: \.chatSolid))))
    }
}

struct WitlyInboxScreen_Previews: PreviewProvider {
    static var previews: some View {
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats).previewDisplayName("Chats")
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats).preferredColorScheme(.dark).previewDisplayName("Chats, dark")
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats).dynamicTypeSize(.accessibility5).previewDisplayName("Chats, largest text")
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats, opensAppsMenu: true).previewDisplayName("Apps")
        WitlyMadeUpInboxView(chats: [WitlyMadeUp.chats[1]], selection: .init(filters: [.favourites])).previewDisplayName("No favourites")
        WitlyMadeUpInboxView(chats: [WitlyMadeUp.chats[3]], selection: .init(filters: [.unreads])).previewDisplayName("All read")
        WitlyInboxAppsSheet(app: .constant(nil), apps: WitlyMadeUpInboxView.manyApps) { }.previewDisplayName("Twelve apps")
    }
}
#endif
