//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What the inbox lends to the search tab of the bottom bar, which finds chats by name. Both show the chats of one view model,
/// so the filters of the inbox step aside while the tab is open, and are there again afterwards.
@Observable
final class WitlyFindChat {
    struct Inbox {
        let context: HomeScreenViewModel.Context
        let requests: WitlyRequests
        /// `witlyListUpdates` of the room list.
        let listUpdates: AnyPublisher<Void, Never>
        let onAskWitly: (String) -> Void
    }
    
    private(set) var inbox: Inbox?
    private(set) var isOpen = false
    /// Stays while another tab is open.
    var query: String {
        didSet {
            if isOpen {
                inbox?.context.witlySearch = query
            }
        }
    }
    
    @ObservationIgnored private var selection = WitlyInboxSelection()
    
    init(query: String = "") {
        self.query = query
    }
    
    /// The inbox is there. The same one may say so again.
    func attach(_ inbox: Inbox) {
        guard self.inbox?.context !== inbox.context else { return }
        close()
        self.inbox = inbox
    }
    
    func open() {
        guard let context = inbox?.context, !isOpen else { return }
        isOpen = true
        selection = context.witlySelection
        context.witlySelection = .init()
        context.witlySearch = query
    }
    
    func close() {
        guard let context = inbox?.context, isOpen else { return }
        isOpen = false
        context.witlySearch = ""
        context.witlySelection = selection
    }
}

extension EnvironmentValues {
    /// Nil where no bar has a search tab.
    @Entry var witlyFindChat: WitlyFindChat?
}

/// "Find a chat": all chats, or those with what is typed in their name.
struct WitlyFindChatScreen: View {
    @Bindable var find: WitlyFindChat
    /// Before a chat opens, which it does in Chats.
    let onOpenChat: () -> Void
    
    var body: some View {
        ElementNavigationStack {
            Group {
                if let inbox = find.inbox {
                    WitlyFindChatList(find: find, inbox: inbox, context: inbox.context, requests: inbox.requests, onOpenChat: onOpenChat)
                } else {
                    Color.clear
                }
            }
            .background(WitlyTokens.paper, ignoresSafeAreaEdges: .all)
            .navigationTitle(UntranslatedL10n.screenWitlyInboxFindTitle)
        }
        .searchable(text: $find.query, prompt: UntranslatedL10n.screenWitlyInboxFindPrompt)
        .autocorrectionDisabled()
    }
}

private struct WitlyFindChatList: View {
    let find: WitlyFindChat
    let inbox: WitlyFindChat.Inbox
    @ObservedObject var context: HomeScreenViewModel.Context
    @ObservedObject var requests: WitlyRequests
    let onOpenChat: () -> Void
    
    /// What the chats in the list were last searched for.
    @State private var answeredQuery: String?
    
    private var isSearching: Bool {
        context.isSearchFieldFocused
    }
    
    private var rows: [HomeScreenRoom] {
        context.viewState.rooms.witlyInboxRows(requestIDs: requests.requestIDs, isSearching: isSearching)
    }
    
    var body: some View {
        WitlyInboxList(context: context, rows: rows, requestIDs: requests.requestIDs, isPaused: !find.isOpen) {
            EmptyView()
        } content: { _ in
            if context.viewState.roomListMode == .skeletons {
                WitlyInboxPlaceholders()
            } else {
                ForEach(rows) { WitlyInboxListRow(room: $0, context: context, onOpen: onOpenChat) }
                if rows.isEmpty, isSearching, answeredQuery == find.query {
                    WitlyInboxNoHitsView(query: find.query, onAskWitly: inbox.onAskWitly) { find.query = "" }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .animation(.none, value: context.viewState.rooms)
        .alert(item: find.isOpen ? $context.alertInfo : .constant(nil))
        .onReceive(inbox.listUpdates) { answeredQuery = find.query }
        .task(id: find.query) {
            // The list doesn't answer when the text makes no difference to it.
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                answeredQuery = find.query
            }
        }
    }
}
