//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import SwiftUIIntrospect

/// The list of the inbox. It tells the room list which rows are on the screen, so that it fetches their last messages and loads
/// further chats.
struct WitlyInboxList<Header: View, Content: View>: View {
    @ObservedObject var context: HomeScreenViewModel.Context
    /// The chats that `content` shows.
    let rows: [HomeScreenRoom]
    let requestIDs: Set<String>
    let topPace: WitlyInboxTopPace
    /// The list moves, by a finger or by itself.
    var onScroll: () -> Void = { }
    @ViewBuilder let header: Header
    /// Gets the height that is left below the header.
    @ViewBuilder let content: (CGFloat) -> Content
    
    @State private var headerHeight: CGFloat = 0
    @State private var scroll = ScrollViewAdapter()
    @State private var end = WitlyListEnd()
    @State private var reportAfterScroll: Task<Void, Never>?
    
    private var rooms: [HomeScreenRoom] {
        context.viewState.rooms
    }
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    // Not in the lazy one, which wouldn't lay it out while it is out of view. See `WitlyInboxTopPace`.
                    header
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                    LazyVStack(spacing: 0) {
                        content(max(0, geometry.size.height - headerHeight))
                    }
                }
            }
            // The bottom bar comes and goes without moving the list.
            .onScrollGeometryChange(for: [CGFloat].self) { [$0.containerSize.height, $0.contentInsets.bottom, $0.contentSize.height] } action: { _, _ in
                lookAtEnd()
            }
            .introspect(.scrollView, on: .supportedVersions) { scrollView in
                guard scrollView != scroll.scrollView else { return }
                scroll.scrollView = scrollView
                topPace.scrollView = scrollView
            }
        }
        .onReceive(scroll.didScroll) { _ in
            topPace.listMoved()
            lookAtEnd()
            if isUserScrolling {
                reportVisibleRows()
            } else {
                // VoiceOver or a keyboard moved it, or the list itself, and then its height may still be the old one.
                reportVisibleRowsAfterScroll()
            }
        }
        .onReceive(scroll.isScrolling.dropFirst()) { isScrolling in
            if isScrolling {
                onScroll()
            }
            reportVisibleRowsSoon()
        }
        .onChange(of: rooms, initial: true) { roomsChanged() }
        .onChange(of: requestIDs) { roomsChanged() }
    }
    
    private func lookAtEnd() {
        guard let scrollView = scroll.scrollView else { return }
        end.look(at: scrollView, isUserScrolling: isUserScrolling)
    }
    
    private func roomsChanged() {
        // The new rows aren't laid out yet.
        DispatchQueue.main.async { nudge() }
        reportVisibleRowsSoon()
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
}

/// A chat, an invitation or a place where a chat is loading.
struct WitlyInboxListRow: View {
    let room: HomeScreenRoom
    let context: HomeScreenViewModel.Context
    /// Its buttons take the end of the row.
    var isShort = false
    var onPress: (Bool) -> Void = { _ in }
    /// Returns whether the tap opens the chat.
    var onTap: () -> Bool = { true }
    
    var body: some View {
        switch room.type {
        case .room:
            WitlyInboxRow(room: room, mediaProvider: context.mediaProvider, isSelected: context.viewState.selectedRoomID == room.id, isShort: isShort,
                          onPress: onPress) {
                guard onTap() else { return }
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
}

/// The list while it loads.
struct WitlyInboxPlaceholders: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<10, id: \.self) { _ in
                WitlyInboxPlaceholderRow()
            }
        }
        .shimmer()
        .accessibilityRepresentation { Text(L10n.commonLoading) }
    }
}
