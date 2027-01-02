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

/// A chat with new messages from song 20 on, which opens at its newest one. The arrow up leads to the line for new messages.
final class WitlyMadeUpUnreadScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-unread"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSourceView(newFrom: 20, liveFrom: 0, opensAtSource: false))
    }
}

/// The same, but the phone hasn't loaded the line yet.
final class WitlyMadeUpUnreadEarlierScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-unread-earlier"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSourceView(newFrom: 20, opensAtSource: false))
    }
}

private struct WitlyMadeUpSourceView: View {
    @State private var chat: WitlyMadeUpOpenChat
    
    /// - Parameters:
    ///   - count: How many songs there are.
    ///   - delay: When one more comes.
    ///   - newFrom: The first song after the line for new messages.
    ///   - liveFrom: The first song that the phone has loaded.
    ///   - opensAtSource: At song 34, in place of the newest one.
    init(songs count: Int = 50, newMessageAfter delay: Duration? = nil, newFrom: Int? = nil, liveFrom: Int = 42, opensAtSource: Bool = true) {
        let chat = WitlyMadeUp.chats[0]
        let roomProxy = chat.roomProxy
        let source = opensAtSource ? WitlyMadeUp.songID(34) : nil
        let controller = WitlyMadeUp.sourceController(roomProxy: roomProxy, source: source, songs: count, newMessageAfter: delay, newFrom: newFrom, liveFrom: liveFrom)
        _chat = State(initialValue: WitlyMadeUpOpenChat(chat, roomProxy: roomProxy, ownTimelineController: controller, focussedEventID: source))
    }
    
    var body: some View {
        chat.screen
    }
}

private extension WitlyMadeUp {
    static func songID(_ number: Int) -> String {
        "$song-\(number)"
    }
    
    /// The app's own controller. The phone has the songs from `liveFrom` on, and the page around an earlier one ends at song 45.
    static func sourceController(roomProxy: JoinedRoomProxyMock, source: String?, songs count: Int, newMessageAfter delay: Duration?,
                                 newFrom: Int?, liveFrom: Int) -> TimelineController {
        let (live, liveUpdates) = timeline(kind: .live, songs: liveFrom..<count, newFrom: newFrom, forward: .endReached)
        // The chat looks there for what is new, whatever it shows.
        roomProxy.timeline = live
        if let delay {
            Task {
                try? await Task.sleep(for: delay)
                liveUpdates.send((songs(liveFrom..<count + 1, newFrom: newFrom), .init(backward: .endReached, forward: .endReached)))
            }
        }
        let (around, updates) = timeline(kind: .detached, songs: 0..<46, newFrom: newFrom, forward: .idle)
        around.paginateForwardsRequestSizeClosure = { @MainActor _ in
            try? await Task.sleep(for: .seconds(1))
            updates.send((songs(0..<count, newFrom: newFrom), .init(backward: .endReached, forward: .endReached)))
            // So that the chat knows that this was the end when the answer is there.
            try? await Task.sleep(for: .milliseconds(300))
            return .success(())
        }
        roomProxy.timelineFocusedOnEventEventIDNumberOfEventsReturnValue = .success(around)
        
        let userID = roomProxy.ownUserID
        return TimelineController(roomProxy: roomProxy,
                                  timelineProxy: live,
                                  initialFocussedEventID: source,
                                  timelineItemFactory: RoomTimelineItemFactory(userID: userID,
                                                                               attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                                                                permalinkBuilder: .mock),
                                                                               stateEventStringBuilder: RoomStateEventStringBuilder(userID: userID)),
                                  mediaProvider: MediaProviderMock(.init()),
                                  userSettings: .mock())
    }
    
    private typealias Updates = CurrentValueSubject<([TimelineItemProxy], TimelinePaginationState), Never>
    
    private static func timeline(kind: TimelineKind, songs numbers: Range<Int>, newFrom: Int?, forward: PaginationState) -> (TimelineProxyMock, Updates) {
        let updates = Updates((songs(numbers, newFrom: newFrom), .init(backward: .endReached, forward: forward)))
        let provider = TimelineItemProviderMock()
        provider.kind = kind
        provider.itemProxies = updates.value.0
        provider.paginationState = updates.value.1
        provider.updatePublisher = updates.eraseToAnyPublisher()
        let timeline = TimelineProxyMock(.init(timelineItemProvider: provider))
        timeline.fullyReadEventID = newFrom.map { songID($0 - 1) }
        return (timeline, updates)
    }
    
    /// With the line for new messages before `newFrom`, if that isn't the first one. The second new message is a longer one.
    private static func songs(_ numbers: Range<Int>, newFrom: Int?) -> [TimelineItemProxy] {
        numbers.flatMap { number -> [TimelineItemProxy] in
            let isNew = number >= newFrom ?? .max
            let isLong = isNew && number == (newFrom ?? 0) + 1
            let words = "Song \(number) for Friday" + (isLong ? ", and the one before it once more at the end, when all of them are on the stage" : "")
            let message = text(words, id: songID(number), from: isNew || number.isMultiple(of: 2) ? priyaOnWhatsApp : me)
            return number == newFrom && number > numbers.lowerBound ? [.virtual(.readMarker, uniqueID: .init("new")), message] : [message]
        }
    }
}
#endif
