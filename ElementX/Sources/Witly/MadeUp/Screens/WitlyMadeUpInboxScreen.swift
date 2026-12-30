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
    
    override var view: AnyView {
        AnyView(WitlyMadeUpInboxView(chats: chats, waiting: waiting, selection: selection, opensAppsMenu: opensAppsMenu, hasAllChats: hasAllChats))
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
    @State private var bar: WitlyMadeUpInboxBar?
    
    init(chats: [WitlyMadeUp.Chat], waiting: [RoomSummary] = [], selection: WitlyInboxSelection = .init(), opensAppsMenu: Bool = false,
         hasAllChats: Bool = true) {
        let summaries = waiting + chats.map(\.summary)
        index = hasAllChats ? WitlyMadeUp.platformIndex(summaries) : .inert()
        self.opensAppsMenu = opensAppsMenu
        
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
                             opensAppsMenu: opensAppsMenu)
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
