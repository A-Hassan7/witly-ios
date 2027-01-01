//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// A chat opened at a message that isn't among its newest ones yet, as a source of Ask Witly right after the app has started.
/// What came after it loads within a second or two, if the list asks for it.
final class WitlyMadeUpSourceScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-source"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSourceView())
    }
}

/// The same chat with more songs, in which Priya writes song 80 after ten seconds. Until then there is nothing below that hasn't been seen.
final class WitlyMadeUpSourceNewScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-source-new"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSourceView(songs: 80, newMessageAfter: .seconds(10)))
    }
}

private struct WitlyMadeUpSourceView: View {
    @State private var chat: WitlyMadeUpOpenChat
    
    init(songs count: Int = 50, newMessageAfter delay: Duration? = nil) {
        let chat = WitlyMadeUp.chats[0]
        let roomProxy = chat.roomProxy
        _chat = State(initialValue: WitlyMadeUpOpenChat(chat, roomProxy: roomProxy,
                                                        ownTimelineController: WitlyMadeUp.sourceController(roomProxy: roomProxy, songs: count, newMessageAfter: delay),
                                                        focussedEventID: WitlyMadeUp.songID(34)))
    }
    
    var body: some View {
        chat.screen
    }
}

private extension WitlyMadeUp {
    static func songID(_ number: Int) -> String {
        "$song-\(number)"
    }
    
    /// The app's own controller. The phone has the songs from 42 on, and the page around song 34 ends at song 45.
    static func sourceController(roomProxy: JoinedRoomProxyMock, songs count: Int, newMessageAfter delay: Duration?) -> TimelineController {
        let (live, liveUpdates) = timeline(kind: .live, songs: 42..<count, forward: .endReached)
        // The chat looks there for what is new, whatever it shows.
        roomProxy.timeline = live
        if let delay {
            Task {
                try? await Task.sleep(for: delay)
                liveUpdates.send((songs(42..<count + 1), .init(backward: .endReached, forward: .endReached)))
            }
        }
        let (around, updates) = timeline(kind: .detached, songs: 0..<46, forward: .idle)
        around.paginateForwardsRequestSizeClosure = { @MainActor _ in
            try? await Task.sleep(for: .seconds(1))
            updates.send((songs(0..<count), .init(backward: .endReached, forward: .endReached)))
            // So that the chat knows that this was the end when the answer is there.
            try? await Task.sleep(for: .milliseconds(300))
            return .success(())
        }
        roomProxy.timelineFocusedOnEventEventIDNumberOfEventsReturnValue = .success(around)
        
        let userID = roomProxy.ownUserID
        return TimelineController(roomProxy: roomProxy,
                                  timelineProxy: live,
                                  initialFocussedEventID: songID(34),
                                  timelineItemFactory: RoomTimelineItemFactory(userID: userID,
                                                                               attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                                                                permalinkBuilder: .mock),
                                                                               stateEventStringBuilder: RoomStateEventStringBuilder(userID: userID)),
                                  mediaProvider: MediaProviderMock(.init()),
                                  userSettings: .mock())
    }
    
    private typealias Updates = CurrentValueSubject<([TimelineItemProxy], TimelinePaginationState), Never>
    
    private static func timeline(kind: TimelineKind, songs numbers: Range<Int>, forward: PaginationState) -> (TimelineProxyMock, Updates) {
        let updates = Updates((songs(numbers), .init(backward: .endReached, forward: forward)))
        let provider = TimelineItemProviderMock()
        provider.kind = kind
        provider.itemProxies = updates.value.0
        provider.paginationState = updates.value.1
        provider.updatePublisher = updates.eraseToAnyPublisher()
        return (TimelineProxyMock(.init(timelineItemProvider: provider)), updates)
    }
    
    private static func songs(_ numbers: Range<Int>) -> [TimelineItemProxy] {
        numbers.map { text("Song \($0) for Friday", id: songID($0), from: $0.isMultiple(of: 2) ? priyaOnWhatsApp : me) }
    }
}
#endif
