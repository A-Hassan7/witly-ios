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

// MARK: - In the app, not for merging

/// The whole app with the songs in the chat with Priya, for `WITLY_VOICEOVER=app`. The phone has those from 42 on.
class WitlyMadeUpSongsAppScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "app-songs"
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let chat = WitlyMadeUp.chats[0]
        let roomProxy = chat.roomProxy
        addPins(to: roomProxy)
        let otherRoom = clientProxy.roomForIdentifierClosure
        clientProxy.roomForIdentifierClosure = { id in
            guard id == chat.id else { return await otherRoom?(id) }
            return .joined(roomProxy)
        }
        return clientProxy
    }
    
    override var timelineControllerFactory: TimelineControllerFactoryMock {
        let factory = super.timelineControllerFactory
        let other = factory.buildTimelineControllerRoomProxyInitialFocussedEventIDTimelineItemFactoryMediaProviderClosure
        factory.buildTimelineControllerRoomProxyInitialFocussedEventIDTimelineItemFactoryMediaProviderClosure = { roomProxy, eventID, itemFactory, mediaProvider in
            guard roomProxy.id == WitlyMadeUp.chats[0].id, let songs = roomProxy as? JoinedRoomProxyMock else {
                return other?(roomProxy, eventID, itemFactory, mediaProvider) ?? TimelineControllerMock(.init())
            }
            return WitlyMadeUp.sourceController(roomProxy: songs, source: eventID, songs: 50, newMessageAfter: nil, newFrom: nil, liveFrom: 42)
        }
        return factory
    }
    
    func addPins(to roomProxy: JoinedRoomProxyMock) { }
}

/// Ask Witly with an answer from song 34. A double tap on that source pushes the chat. Start it with `WITLY_BAR=1`.
/// With `WITLY_ASK=1` as well, the source is behind "Sources", in a sheet that closes before the chat is pushed.
final class WitlyMadeUpSourcePushedScreen: WitlyMadeUpSongsAppScreen {
    override class var name: String {
        "app-source"
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showConversation(.inbox)
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let source: [String: Any] = ["number": 1, "room_id": WitlyMadeUp.chats[0].id, "event_id": WitlyMadeUp.songID(34)]
        let answer = WitlyMadeUp.json(["text": "Priya picked one [1].", "found": true, "sources": [source]] as [String: Any])
        return super.answers.merging(["GET /ai/stream/made-up": .init("event: answer\ndata: \(answer)\n\n")]) { $1 }
    }
    
    override func didStart(_ assistant: WitlyAssistant) {
        _ = WitlyVoiceOverTrial.current
        let conversation = assistant.conversation(for: .inbox)
        conversation.text = "Which song is for Friday?"
        conversation.send()
        // So that the source shows without another tap.
        Task {
            for _ in 0..<200 {
                try? await Task.sleep(for: .milliseconds(100))
                for entry in conversation.entries {
                    if case .answer = entry.content {
                        conversation.references[entry.id] = .all
                        return
                    }
                }
            }
        }
    }
}

/// The chat at its newest song, with song 34 pinned. "View All" opens the sheet with the pinned messages. That closes by itself after six seconds
/// and goes to the song at once, as VoiceOver's double tap isn't taken there in the simulator.
final class WitlyMadeUpPinAfterSheetScreen: WitlyMadeUpSongsAppScreen {
    override class var name: String {
        "app-pin"
    }
    
    override var route: AppRoute? {
        .room(roomID: WitlyMadeUp.chats[0].id, via: [])
    }
    
    override var timelineControllerFactory: TimelineControllerFactoryMock {
        let factory = super.timelineControllerFactory
        factory.buildPinnedEventsTimelineControllerRoomProxyTimelineItemFactoryMediaProviderClosure = { roomProxy, _, _ in
            let id = WitlyMadeUp.songID(34)
            let song = TextRoomTimelineItem(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID(id)), timestamp: .mock, isOutgoing: false,
                                            isEditable: false, canBeRepliedTo: true, sender: .init(id: WitlyMadeUp.priya.id, displayName: WitlyMadeUp.priya.name),
                                            content: .init(body: WitlyMadeUp.song(id) ?? ""))
            return .success(WitlyMadeUp.timelineController(kind: .pinned, items: [song], roomProxy: roomProxy))
        }
        return factory
    }
    
    override func addPins(to roomProxy: JoinedRoomProxyMock) {
        let id = WitlyMadeUp.songID(34)
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.pinnedEventIDs = [id]
        let pins = SignallingTimelineItemProviderMock(itemProxies: [WitlyMadeUp.text(WitlyMadeUp.song(id) ?? "", id: id, from: WitlyMadeUp.priyaOnWhatsApp)])
        roomProxy.pinnedEventsTimelineReturnValue = .success(TimelineProxyMock(.init(timelineItemProvider: pins)))
    }
    
    override func didStart(_ assistant: WitlyAssistant) {
        _ = WitlyVoiceOverTrial.current
    }
}

extension WitlyMadeUp {
    /// The words of one of the songs, nil for any other message.
    static func song(_ eventID: String) -> String? {
        eventID.hasPrefix("$song-") ? "Song \(eventID.dropFirst(6)) for Friday" : nil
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
