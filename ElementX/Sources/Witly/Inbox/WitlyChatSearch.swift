//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Finds chats by their name, among all of them. The provider is Element's own for searching, so the inbox keeps its filter.
@Observable
final class WitlyChatSearch {
    private(set) var chats: [HomeScreenRoom] = []
    var query = "" {
        didSet {
            if query != oldValue {
                search()
            }
        }
    }
    
    @ObservationIgnored private let roomSummaryProvider: RoomSummaryProviderProtocol
    @ObservationIgnored private var isShown = false
    @ObservationIgnored private var cancellable: AnyCancellable?
    
    init(roomSummaryProvider: RoomSummaryProviderProtocol) {
        self.roomSummaryProvider = roomSummaryProvider
        cancellable = roomSummaryProvider.roomListPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.show($0) }
    }
    
    /// All chats show until something is typed.
    func appeared() {
        isShown = true
        search()
        show(roomSummaryProvider.roomListPublisher.value)
    }
    
    func disappeared() {
        isShown = false
        query = ""
        search()
        chats = []
    }
    
    /// Asks for the next page of chats.
    func reachedEnd() {
        let count = roomSummaryProvider.roomListPublisher.value.count
        roomSummaryProvider.updateVisibleRange(count..<count)
    }
    
    // MARK: - Private
    
    private func search() {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        roomSummaryProvider.setFilter(!isShown ? .excludeAll : name.isEmpty ? .all(filters: []) : .search(query: name))
    }
    
    private func show(_ summaries: [RoomSummary]) {
        guard isShown else { return }
        // Invitations have their own place.
        chats = summaries.witlyCustomerRooms
            .filter { $0.joinRequestType == nil && !$0.isSpace }
            .map { HomeScreenRoom(summary: $0) }
    }
}

final class WitlyChatSearchCoordinator: CoordinatorProtocol {
    private let search: WitlyChatSearch
    private let mediaProvider: MediaProviderProtocol?
    private let onOpen: (_ roomID: String) -> Void
    private let onCancel: () -> Void
    
    init(roomSummaryProvider: RoomSummaryProviderProtocol, mediaProvider: MediaProviderProtocol?,
         onOpen: @escaping (_ roomID: String) -> Void, onCancel: @escaping () -> Void) {
        search = WitlyChatSearch(roomSummaryProvider: roomSummaryProvider)
        self.mediaProvider = mediaProvider
        self.onOpen = onOpen
        self.onCancel = onCancel
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyChatSearchScreen(search: search, mediaProvider: mediaProvider, onOpen: onOpen, onCancel: onCancel))
    }
}

/// Find a chat: the page behind the search button of the bottom bar.
struct WitlyChatSearchScreen: View {
    @Bindable var search: WitlyChatSearch
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (_ roomID: String) -> Void
    let onCancel: () -> Void
    
    @FocusState private var isFocused: Bool
    
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Not a navigation title, which goes while the field is focused.
                Text(UntranslatedL10n.screenWitlyInboxFindTitle)
                    .font(WitlyTokens.Fonts.pageTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .padding(.vertical, 8)
                
                ForEach(search.chats) { chat in
                    WitlyInboxRow(room: chat, mediaProvider: mediaProvider) { onOpen(chat.id) }
                        .onAppear {
                            if chat.id == search.chats.last?.id {
                                search.reachedEnd()
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(WitlyTokens.paper)
        .background { WitlySearchFieldObserver(onClose: onCancel) }
        .searchable(text: $search.query, placement: .toolbarPrincipal, prompt: UntranslatedL10n.screenWitlyInboxFindPrompt)
        .searchFocused($isFocused)
        .autocorrectionDisabled()
        // The keyboard's button only puts the keyboard away.
        .onSubmit(of: .search) { isFocused = false }
        // Also called when the tab is selected and left.
        .onAppear {
            search.appeared()
            isFocused = true
        }
        .onDisappear(perform: search.disappeared)
    }
}

/// Notices that the search field was closed, which only a view inside the searchable one is told.
private struct WitlySearchFieldObserver: View {
    @Environment(\.isSearching) private var isSearching
    let onClose: () -> Void
    
    var body: some View {
        Color.clear
            .onChange(of: isSearching) { _, isSearching in
                if !isSearching {
                    onClose()
                }
            }
    }
}
