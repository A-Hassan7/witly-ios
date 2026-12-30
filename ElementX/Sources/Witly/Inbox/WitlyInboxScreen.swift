//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import SwiftUI
import SwiftUIIntrospect

extension WitlyRedesign {
    /// Our own inbox in place of Element's. Off in every build. A debug build can be started with `WITLY_INBOX=1`.
    static let showsInbox = isOn("WITLY_INBOX")
    
    /// Where the bottom bar floats, search is a tab of its own.
    static var hasSearchTab: Bool {
        if #available(iOS 26, *) {
            showsBar
        } else {
            false
        }
    }
}

enum WitlyInboxA11yIdentifiers {
    static let apps = "witly-inbox-apps"
    static let addApp = "witly-inbox-add_app"
    static let search = "witly-inbox-search"
    static let showAll = "witly-inbox-show_all"
    static let requests = "witly-inbox-requests"
}

/// Chats: Witly's own list, on the chats, filters and actions of Element's `HomeScreenViewModel`.
struct WitlyInboxScreen: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    @ObservedObject var context: HomeScreenViewModel.Context
    let platformIndex: CurrentValuePublisher<WitlyPlatformIndexSnapshot, Never>
    /// `witlyListUpdates` of the room list.
    let listUpdates: AnyPublisher<Void, Never>
    /// `witlyNews(index:)` of all chats.
    let newsUpdates: AnyPublisher<WitlyInboxNews, Never>
    @ObservedObject var requests: WitlyRequests
    var emptyInbox = WitlyEmptyInbox.inert()
    /// Before iOS 26 the bottom bar has no search, so it is here.
    var hasSearchField = !WitlyRedesign.hasSearchTab
    /// For pictures.
    var opensAppsMenu = false
    var onShowRequests: () -> Void = { }
    var onConnectApp: () -> Void = { }
    
    @State private var platforms: Set<WitlyPlatformIdentity> = []
    @State private var newestPlatforms: [WitlyPlatformIdentity] = []
    /// What the chats in `rooms` were last filtered by.
    @State private var answeredRequest: WitlyInboxRequest?
    @State private var news = WitlyInboxNews.unknown
    @State private var isAppsMenuShown = false
    @State private var isAddingApp = false
    @State private var headerHeight: CGFloat = 0
    @State private var scroll = ScrollViewAdapter()
    @State private var reportAfterScroll: Task<Void, Never>?
    
    private var rooms: [HomeScreenRoom] {
        context.viewState.rooms
    }
    
    /// Requests and invitations are on a page of their own.
    private var rows: [HomeScreenRoom] {
        rooms.witlyInboxRows(requestIDs: requests.requestIDs, isSearching: isSearching)
    }
    
    private var isSearching: Bool {
        context.isSearchFieldFocused
    }
    
    private var request: WitlyInboxRequest {
        .init(selection: context.witlySelection, isSearching: isSearching, index: platformIndex.value)
    }
    
    /// A search looks through the chats of all apps.
    private var title: String {
        (isSearching ? nil : context.witlySelection.app?.displayName) ?? L10n.screenRoomlistMainSpaceTitle
    }
    
    private var isLoading: Bool {
        [.awaitingCachedRooms, .skeletons].contains(context.viewState.roomListMode)
    }
    
    private var apps: [WitlyInboxApp] {
        WitlyInboxApp.list(platforms)
    }
    
    var body: some View {
        list
            .scrollDismissesKeyboard(.immediately)
            .scrollDisabled(isLoading)
            .witlyEmptyInbox(emptyInbox, isEmpty: context.viewState.roomListMode == .empty)
            .animation(.none, value: rooms)
            .animation(.none, value: requests.requestIDs)
            // The title is part of the list, so nothing else would keep the chats from showing behind the clock.
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0).background(WitlyTokens.paper, ignoresSafeAreaEdges: .top)
            }
            .background(WitlyTokens.paper, ignoresSafeAreaEdges: .all)
            .toolbar(.hidden, for: .navigationBar)
            // For the way back from a chat.
            .navigationTitle(title)
            .sheet(isPresented: $isAppsMenuShown, onDismiss: appsMenuClosed) {
                WitlyInboxAppsSheet(app: $context.witlySelection.app, apps: apps) {
                    isAddingApp = true
                    isAppsMenuShown = false
                }
            }
            // The page Requests shows them while it is open: a screen below another can't.
            .alert(item: requests.isPageOpen ? .constant(nil) : $context.alertInfo)
            .track(screen: .Home)
            .onAppear {
                listAnswered()
                if opensAppsMenu {
                    isAppsMenuShown = true
                }
            }
    }
    
    private var list: some View {
        GeometryReader { geometry in
            ScrollView {
                LazyVStack(spacing: 0) {
                    header
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    content(height: geometry.size.height)
                }
            }
            .introspect(.scrollView, on: .supportedVersions) { scrollView in
                guard scrollView != scroll.scrollView else { return }
                scroll.scrollView = scrollView
            }
        }
        .onReceive(scroll.didScroll) { _ in
            if isUserScrolling {
                reportVisibleRows()
            } else {
                // VoiceOver or a keyboard moved it, or the list itself, and then its height may still be the old one.
                reportVisibleRowsAfterScroll()
            }
        }
        .onReceive(scroll.isScrolling.dropFirst()) { _ in reportVisibleRowsSoon() }
        .onChange(of: rooms, initial: true) { roomsChanged() }
        .onChange(of: requests.requestIDs) { roomsChanged() }
        .onReceive(listUpdates) { listAnswered() }
        .task(id: request) {
            // The list doesn't answer when a change makes no difference to it.
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                listAnswered()
            }
        }
        .onReceive(platformIndex) { updatePlatforms($0) }
        .onReceive(newsUpdates) { news = $0 }
    }
    
    // MARK: - Header
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
                .padding(.leading, WitlyTokens.Space.screenEdge + 2)
                .padding(.trailing, WitlyTokens.Space.screenEdge)
                .padding(.top, 6)
                .padding(.bottom, 10)
            
            if context.viewState.roomListMode == .rooms {
                if hasSearchField {
                    WitlyInboxSearchField(text: $context.witlySearch)
                        .padding(.horizontal, WitlyTokens.Space.screenEdge)
                        .padding(.bottom, 16)
                }
                if !isSearching {
                    WitlyInboxFilterBar(selection: $context.witlySelection, apps: apps, newestPlatforms: newestPlatforms) { isAppsMenuShown = true }
                        .padding(.bottom, 10)
                }
            }
            banner
            indexStatus
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private var top: some View {
        // With large text the button goes below the title.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
                .font(WitlyTokens.Fonts.pageTitle)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if context.viewState.roomListMode == .rooms, !isSearching {
                requestsButton
            }
        }
    }
    
    private var requestsButton: some View {
        Button(action: onShowRequests) {
            Text(requests.count > 0 ? UntranslatedL10n.screenWitlyRequestsTitleCount(requests.count) : UntranslatedL10n.screenWitlyRequestsTitle)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(accent.text)
                .lineLimit(1)
                .padding(.horizontal, 15)
                .frame(minHeight: WitlyTokens.tapSize)
                .background(accent.tint, in: .capsule)
                .contentShape(.capsule)
                .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.requests)
    }
    
    /// Element's own, until the redesign has them.
    @ViewBuilder
    private var banner: some View {
        if !isLoading {
            Group {
                if case let .show(state) = context.viewState.securityBannerMode {
                    HomeScreenRecoveryKeyConfirmationBanner(state: state, context: context)
                } else if context.viewState.shouldShowNewSoundBanner {
                    HomeScreenNewSoundBanner { context.send(viewAction: .dismissNewSoundBanner) }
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
            placeholders
                // The saved chats are here in a moment, so nothing flashes up before them.
                .opacity(context.viewState.roomListMode == .awaitingCachedRooms ? 0 : 1)
        case .empty where emptyInbox.state == nil:
            placeholders
        case .empty:
            HomeScreenEmptyStateView(emptyInbox: emptyInbox, onConnectApp: onConnectApp)
                .frame(maxWidth: .infinity, minHeight: max(0, height - headerHeight))
        case .rooms:
            ForEach(rows) { row($0) }
            if !isSearching {
                if !rows.isEmpty || (context.witlySelection.isAll && !rooms.isEmpty) {
                    footnote
                } else if WitlyInboxNoMatch.isLoading(context.witlySelection, news: news) {
                    placeholders
                } else if let reason = WitlyInboxNoMatch.reason(context.witlySelection,
                                                                isAnswered: answeredRequest == request,
                                                                indexStatus: context.viewState.platformIndexStatus,
                                                                news: news,
                                                                requests: requests.count) {
                    WitlyInboxNoMatchView(reason: reason) { context.witlySelection = .init() }
                }
            }
        }
    }
    
    @ViewBuilder
    private func row(_ room: HomeScreenRoom) -> some View {
        switch room.type {
        case .room:
            WitlyInboxRow(room: room, mediaProvider: context.mediaProvider, isSelected: context.viewState.selectedRoomID == room.id) {
                context.send(viewAction: .selectRoom(roomIdentifier: room.id))
            }
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                context.send(viewAction: .detachRoom(roomIdentifier: room.id))
            })
        case .invite:
            HomeScreenInviteCell(room: room, context: context, hideInviteAvatars: context.viewState.hideInviteAvatars)
        case .knock:
            HomeScreenKnockedCell(room: room, context: context)
        case .placeholder:
            WitlyInboxPlaceholderRow()
        }
    }
    
    private var placeholders: some View {
        VStack(spacing: 0) {
            ForEach(0..<10, id: \.self) { _ in
                WitlyInboxPlaceholderRow()
            }
        }
        .shimmer()
        .accessibilityRepresentation { Text(L10n.commonLoading) }
    }
    
    private var footnote: some View {
        Text(UntranslatedL10n.screenWitlyInboxFootnote)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, WitlyTokens.Space.screenEdge + 12)
            .padding(.top, 7)
            .padding(.bottom, 12)
    }
    
    // MARK: - Updates
    
    private func roomsChanged() {
        updatePlatforms(platformIndex.value)
        updateNewestPlatforms()
        // The new rows aren't laid out yet.
        DispatchQueue.main.async { nudge() }
        reportVisibleRowsSoon()
    }
    
    private func listAnswered() {
        answeredRequest = request
        updateNewestPlatforms()
    }
    
    private func updatePlatforms(_ index: WitlyPlatformIndexSnapshot) {
        let new = WitlyInboxApp.platforms(known: platforms, index: index, listed: rooms.map(\.platform))
        if new != platforms {
            platforms = new
        }
    }
    
    /// Only from all chats: a filter leaves out apps with newer ones.
    private func updateNewestPlatforms() {
        guard request == .init(), answeredRequest == request else { return }
        let new = WitlyInboxApp.newest(rooms.map(\.platform))
        if new != newestPlatforms {
            newestPlatforms = new
        }
    }
    
    /// When chats change places, a lazy list can leave gaps or open the chat that was in the place before. Moving it by a
    /// point makes it look again, as Element's inbox does (element-x-ios 2386 and 3026).
    private func nudge() {
        guard !scroll.isScrolling.value, let scrollView = scroll.scrollView else { return }
        let offset = scrollView.contentOffset
        scrollView.setContentOffset(.init(x: offset.x, y: offset.y + 1), animated: false)
        scrollView.setContentOffset(offset, animated: false)
    }
    
    private var isUserScrolling: Bool {
        guard let scrollView = scroll.scrollView else { return false }
        return scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating
    }
    
    /// Once the list stands still.
    private func reportVisibleRowsAfterScroll() {
        reportAfterScroll?.cancel()
        reportAfterScroll = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled, !isUserScrolling {
                reportVisibleRows()
            }
        }
    }
    
    /// Once the list has its new height, which takes a moment, as in Element's inbox.
    private func reportVisibleRowsSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // While the user scrolls, that is reported all the time.
            if !isUserScrolling {
                reportVisibleRows()
            }
        }
    }
    
    /// Also while searching, as more chats can be found than are loaded at once. The room list slows it down.
    private func reportVisibleRows() {
        guard let scrollView = scroll.scrollView else { return }
        let rows = rows
        let visible = WitlyInboxVisibleRows.range(offset: scrollView.contentOffset.y + scrollView.adjustedContentInset.top,
                                                  viewport: scrollView.bounds.height,
                                                  content: scrollView.contentSize.height,
                                                  header: headerHeight,
                                                  count: rows.count)
        // Also when no row is left, further chats have to come.
        let range = rows.isEmpty ? rooms.indices : rooms.witlyRange(of: visible, in: rows)
        if !range.isEmpty {
            context.send(viewAction: .updateVisibleItemRange(range))
        }
    }
    
    private func appsMenuClosed() {
        if isAddingApp {
            isAddingApp = false
            onConnectApp()
        }
    }
}

private struct WitlyInboxSearchField: View {
    @Environment(\.witlyAccent) private var accent
    @FocusState private var isFocused: Bool
    
    @Binding var text: String
    
    var body: some View {
        HStack(spacing: 8) {
            CompoundIcon(\.search, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityHidden(true)
            TextField(text: $text, prompt: Text(UntranslatedL10n.screenRoomlistSearchPrompt).foregroundStyle(WitlyTokens.muted)) {
                Text(UntranslatedL10n.screenRoomlistSearchPrompt)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .focused($isFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .frame(minHeight: WitlyTokens.tapSize)
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.search)
            
            if !text.isEmpty {
                Button { text = "" } label: {
                    CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.actionClear)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .background(WitlyTokens.field, in: .capsule)
        .overlay {
            Capsule().strokeBorder(accent.text, lineWidth: isFocused ? 2 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
    }
}

private struct WitlyInboxNoMatchView: View {
    @Environment(\.witlyAccent) private var accent
    
    let reason: WitlyInboxNoMatch
    let onShowAll: () -> Void
    
    var body: some View {
        VStack(spacing: 10) {
            WitlyMascotView(reason.mascot, size: 98, isAnimated: true)
            Text(reason.title)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(reason.message)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
            Button(action: onShowAll) {
                Text(UntranslatedL10n.screenWitlyInboxShowAll)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .foregroundStyle(accent.onFill)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 9)
                    .frame(minHeight: 48)
                    .background(accent.fill, in: .capsule)
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.showAll)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 30)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }
}
