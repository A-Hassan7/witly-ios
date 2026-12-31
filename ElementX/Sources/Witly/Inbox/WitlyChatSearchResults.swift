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
    /// A chat is on the screen.
    let onShown: (_ chat: HomeScreenRoom) -> Void
    /// The last chat is on the screen, so the next ones are needed.
    let onReachedEnd: () -> Void
    /// The room for the words when nothing was found.
    let height: CGFloat
    let onClear: () -> Void
    
    var body: some View {
        ForEach(chats) { chat in
            WitlyInboxRow(room: chat, mediaProvider: mediaProvider) { onOpen(chat.id) }
                .onAppear {
                    onShown(chat)
                    if chat.id == chats.last?.id {
                        onReachedEnd()
                    }
                }
        }
        if answer.isNothing(chats, for: query) {
            WitlyInboxNoHitsView(query: query, onClear: onClear)
                .frame(minHeight: height)
        }
    }
}

/// Tells "nothing found" from "no answer yet". A room list answers a moment after its filter was set. Until then it has the
/// chats from before, and what it still says about them looks like an answer. So an answer only counts after a short pause.
@Observable
final class WitlyChatSearchAnswer {
    /// The name that the chats in the list were found by. Nil while the answer is on its way.
    private(set) var name: String?
    
    @ObservationIgnored private var askedName: String?
    /// However often the list changes, a search ends.
    @ObservationIgnored private var deadline = ContinuousClock.now
    @ObservationIgnored private var cancellable: AnyCancellable?
    @ObservationIgnored private var wait: Task<Void, Never>?
    private let pause: Duration
    private let patience: Duration
    
    /// - Parameters:
    ///   - listUpdates: `witlyListUpdates` of the room list that searches. Without it, call `listUpdated()`.
    ///   - pause: how long the list has to be quiet after an answer.
    ///   - patience: after this its chats count as the answer. The list doesn't answer when a name makes no difference to it,
    ///     and may never be quiet while chats are coming in.
    init(listUpdates: AnyPublisher<Void, Never> = Empty().eraseToAnyPublisher(),
         pause: Duration = .milliseconds(300),
         patience: Duration = .seconds(2)) {
        self.pause = pause
        self.patience = patience
        cancellable = listUpdates.sink { [weak self] in self?.listUpdated() }
    }
    
    /// Call it right before the filter is set.
    func ask(for query: String) {
        let name = Self.name(in: query)
        guard name != askedName else { return }
        askedName = name
        self.name = nil
        deadline = ContinuousClock.now + patience
        answer(at: deadline)
    }
    
    func listUpdated() {
        guard name != askedName else { return }
        let now = ContinuousClock.now
        if now < deadline {
            answer(at: min(now + pause, deadline))
        } else {
            wait?.cancel()
            name = askedName
        }
    }
    
    /// Without a name there is nothing to find.
    func isNothing(_ chats: [HomeScreenRoom], for query: String) -> Bool {
        let name = Self.name(in: query)
        return chats.isEmpty && !name.isEmpty && name == self.name
    }
    
    private func answer(at time: ContinuousClock.Instant) {
        wait?.cancel()
        wait = Task { [weak self] in
            try? await Task.sleep(until: time, clock: .continuous)
            guard let self, !Task.isCancelled else { return }
            name = askedName
        }
    }
    
    private static func name(in query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
