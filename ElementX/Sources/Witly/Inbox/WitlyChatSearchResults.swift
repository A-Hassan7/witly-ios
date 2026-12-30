//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// The chats that were found by name, or that there are none. Goes into the lazy stack of the page that searches.
struct WitlyChatSearchResults: View {
    let chats: [HomeScreenRoom]
    /// As it stands in the field.
    let query: String
    let answer: WitlyChatSearchAnswer
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (_ roomID: String) -> Void
    /// The last chat is on the screen, so the next ones are needed.
    let onReachedEnd: () -> Void
    /// Opens Ask Witly with these words, see `WitlyAssistant.ask(_:)`.
    let onAskWitly: (_ question: String) -> Void
    let onClear: () -> Void
    
    var body: some View {
        ForEach(chats) { chat in
            WitlyInboxRow(room: chat, mediaProvider: mediaProvider) { onOpen(chat.id) }
                .onAppear {
                    if chat.id == chats.last?.id {
                        onReachedEnd()
                    }
                }
        }
        if answer.isNothing(chats, for: query) {
            WitlyInboxNoHitsView(query: query, onAskWitly: onAskWitly, onClear: onClear)
        }
    }
}

/// Tells "nothing found" from "no answer yet". A room list answers a moment after its filter was set, and until then it has
/// the chats from before.
@Observable
final class WitlyChatSearchAnswer {
    /// The name that the chats in the list were found by. Nil while the answer is on its way.
    private(set) var name: String?
    
    @ObservationIgnored private var askedName: String?
    @ObservationIgnored private var cancellable: AnyCancellable?
    @ObservationIgnored private var fallback: Task<Void, Never>?
    private let patience: Duration
    
    /// - Parameters:
    ///   - listUpdates: `witlyListUpdates` of the room list that searches.
    ///   - patience: the list doesn't answer when a name makes no difference to it, so after this its chats count as the answer.
    init(listUpdates: AnyPublisher<Void, Never>, patience: Duration = .seconds(2)) {
        self.patience = patience
        cancellable = listUpdates.sink { [weak self] in self?.arrived() }
    }
    
    /// Call it right before the filter is set.
    func ask(for query: String) {
        let name = Self.name(in: query)
        guard name != askedName else { return }
        askedName = name
        self.name = nil
        fallback?.cancel()
        fallback = Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            if !Task.isCancelled {
                self?.arrived()
            }
        }
    }
    
    /// Without a name there is nothing to find.
    func isNothing(_ chats: [HomeScreenRoom], for query: String) -> Bool {
        let name = Self.name(in: query)
        return chats.isEmpty && !name.isEmpty && name == self.name
    }
    
    private func arrived() {
        if name != askedName {
            name = askedName
        }
    }
    
    private static func name(in query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
