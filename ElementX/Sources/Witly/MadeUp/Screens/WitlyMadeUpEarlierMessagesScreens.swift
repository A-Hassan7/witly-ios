//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// A chat whose earlier messages come from the phone's memory while its list still works on the newest one.
final class WitlyMadeUpEarlierMessagesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-earlier"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpEarlierMessagesView())
    }
}

private struct WitlyMadeUpEarlierMessagesView: View {
    @State private var chat: WitlyMadeUpOpenChat
    /// Kept, as it loads the earlier messages.
    @State private var history: WitlyMadeUpHistory
    
    init() {
        let chat = WitlyMadeUp.chats[0]
        // In this order the messages are what gets lost if updates are dropped.
        let history = WitlyMadeUpHistory(steps: [.start, .messages])
        let controller = history.makeController(roomProxy: chat.roomProxy)
        history.loadOnFirstUpdate(of: controller)
        _history = State(initialValue: history)
        _chat = State(initialValue: WitlyMadeUpOpenChat(chat, ownTimelineController: controller))
    }
    
    var body: some View {
        chat.screen
    }
}

/// Eight messages of which only the newest is there at first. The rest comes in steps right after each other, as `TimelineItemProvider`
/// publishes them: the messages and whether there are more, each by itself.
final class WitlyMadeUpHistory {
    nonisolated enum Step {
        /// The chat asks for more.
        case asks
        /// The earlier messages are there.
        case messages
        /// Nothing is before them.
        case start
    }
    
    static let texts = ["so. karaoke friday", "i'm listening", "jonah's already told everyone", "he hasn't asked me", "he's told them you said yes",
                        "of course he has", "bohemian rhapsody. the WHOLE thing", "ok but who's telling him"]
    
    let provider = TimelineItemProviderMock()
    private let steps: [Step]
    private let items: CurrentValueSubject<[TimelineItemProxy], Never>
    private let paginationState = CurrentValueSubject<TimelinePaginationState, Never>(.init(backward: .idle, forward: .endReached))
    private var cancellable: AnyCancellable?
    
    init(steps: [Step]) {
        self.steps = steps
        items = CurrentValueSubject(Array(Self.messages.suffix(1)))
        provider.kind = .live
        provider.itemProxies = items.value
        provider.paginationState = paginationState.value
        // As in `TimelineItemProvider`. One subject for both would always keep its newest value and hide what this is for.
        provider.updatePublisher = items.combineLatest(paginationState).eraseToAnyPublisher()
    }
    
    /// The app's own controller on these messages.
    func makeController(roomProxy: JoinedRoomProxyProtocol) -> TimelineController {
        let userID = roomProxy.ownUserID
        return TimelineController(roomProxy: roomProxy,
                                  timelineProxy: TimelineProxyMock(.init(timelineItemProvider: provider)),
                                  initialFocussedEventID: nil,
                                  timelineItemFactory: RoomTimelineItemFactory(userID: userID,
                                                                               attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                                                                permalinkBuilder: .mock),
                                                                               stateEventStringBuilder: RoomStateEventStringBuilder(userID: userID)),
                                  mediaProvider: MediaProviderMock(.init()),
                                  userSettings: .mock())
    }
    
    /// Goes through the steps while the controller hands over its first list, so before it can take the next update.
    func loadOnFirstUpdate(of controller: TimelineController) {
        cancellable = controller.callbacks
            .filter { callback in
                if case .updatedTimelineItems = callback { true } else { false }
            }
            .first()
            .sink { [weak self] _ in self?.load() }
    }
    
    private func load() {
        for step in steps {
            switch step {
            case .asks:
                show(.paginating)
            case .messages:
                provider.itemProxies = Self.messages
                items.send(Self.messages)
            case .start:
                show(.endReached)
            }
        }
    }
    
    private func show(_ backward: PaginationState) {
        let state = TimelinePaginationState(backward: backward, forward: .endReached)
        provider.paginationState = state
        paginationState.send(state)
    }
    
    private static var messages: [TimelineItemProxy] {
        texts.enumerated().map { index, text in
            WitlyMadeUp.text(text, id: "$earlier-\(index)", from: index.isMultiple(of: 2) ? WitlyMadeUp.priyaOnWhatsApp : WitlyMadeUp.me)
        }
    }
}
#endif
