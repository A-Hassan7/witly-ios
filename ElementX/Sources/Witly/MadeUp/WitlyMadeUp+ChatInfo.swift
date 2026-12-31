//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks

/// What a chat's info and its pages show. The pictures are Element's own for its previews.
extension WitlyMadeUp {
    /// Of every group, and longer than the three lines that show at first.
    static let topic = """
    Bins go out on Tuesday night. Whoever finishes the milk buys the milk.
    Quiet after eleven, unless everybody is in the kitchen, and then it doesn't count. The spare key is with Tess, \
    the good pan is not for eggs, and nobody touches the thermostat without a vote.
    """
    
    private static let photoURLs: [URL] = [.mockMXCImage, .mockMXCVideo, .mockMXCAvatar]
    
    /// As the SDK gives them, so that chat info reads them like those of a real chat.
    static var photoMessages: [TimelineItemProxy] {
        photoURLs.enumerated().compactMap { index, url in
            guard let source = try? MediaSource.fromUrl(url: url.absoluteString) else { return nil }
            let name = "karaoke-\(index).jpg"
            let image = MessageType.image(content: .init(filename: name, caption: nil, formattedCaption: nil, source: source, info: nil))
            let content = TimelineItemContent.msgLike(content: .init(kind: .message(content: .init(msgType: image, body: name, isEdited: false, mentions: nil)),
                                                                     inReplyTo: nil, threadRoot: nil, threadSummary: nil))
            return .event(EventTimelineItemProxy(item: EventTimelineItem(configuration: .init(sender: priya.id, isOwn: false, content: content)),
                                                 uniqueID: .init("photo-message-\(index)")))
        }
    }
    
    static var pollMessage: TimelineItemProxy {
        let poll = MsgLikeKind.poll(question: "Pizza or pasta?", kind: .disclosed, maxSelections: 1, answers: [], votes: [:], endTime: nil, hasBeenEdited: false)
        let content = TimelineItemContent.msgLike(content: .init(kind: poll, inReplyTo: nil, threadRoot: nil, threadSummary: nil))
        return .event(EventTimelineItemProxy(item: EventTimelineItem(configuration: .init(sender: priya.id, isOwn: false, content: content)),
                                             uniqueID: .init("poll-message")))
    }
    
    static var mediaItems: [RoomTimelineItemProtocol] {
        var items: [RoomTimelineItemProtocol] = [separator("media-old", daysAgo: 40)]
        items.append(contentsOf: (0..<4).map { photo($0, daysAgo: 40) })
        items.append(separator("media-new", daysAgo: 0))
        items.append(contentsOf: (4..<11).map { photo($0, daysAgo: 0) })
        items.append(video)
        return items
    }
    
    static var fileItems: [RoomTimelineItemProtocol] {
        [separator("files", daysAgo: 0),
         file("Rehearsal notes.txt", size: 4000), file("Band expenses.csv", size: 18000), file("Friday set list.pdf", size: 312_000),
         voice("files-voice", seconds: 42)]
    }
    
    /// Longer than the two lines that a file name takes in a bubble.
    static let longFileName = "Friday_karaoke_set_list_with_everybodys_songs_and_who_starts_final_version_2.pdf"
    
    /// Priya's chat, which ends with a file and a voice message on both sides, and a file with a long name and an address below it.
    static var messagesWithFiles: [RoomTimelineItemProtocol] {
        let date = Message(id: "", sender: nil, text: "", time: "18:50").date
        return chats[0].timelineItems + [file("Friday set list.pdf", size: 312_000, date: date), voice("voice", seconds: 42, date: date),
                                         file("Tickets.pdf", size: 88000, date: date, isOutgoing: true),
                                         voice("own-voice", seconds: 8, date: date, isOutgoing: true),
                                         file(longFileName, size: 96000, caption: "please send it to karaoke.friday@example.com", date: date)]
    }
    
    /// Three messages of the chat.
    static func pinnedItems(in chat: Chat) -> [RoomTimelineItemProtocol] {
        Array(chat.timelineItems.prefix(4))
    }
    
    static func timelineViewModel(kind: TimelineKind, items: [RoomTimelineItemProtocol], roomProxy: JoinedRoomProxyProtocol) -> TimelineViewModel {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        // There is nothing to hear: after a tap on play, a voice message loads for ever.
        let voiceMessages = VoiceMessageMediaManagerMock()
        voiceMessages.loadVoiceMessageFromSourceBodyClosure = { _, _ in
            try await Task.sleep(for: .seconds(3600))
            throw CancellationError()
        }
        userSession.voiceMessageMediaManager = voiceMessages
        return TimelineViewModel(roomProxy: roomProxy,
                                 timelineController: timelineController(kind: kind, items: items, roomProxy: roomProxy),
                                 userSession: userSession,
                                 mediaPlayerProvider: MediaPlayerProvider(),
                                 userIndicatorController: UserIndicatorControllerMock(),
                                 appMediator: AppMediatorMock(.init()),
                                 analyticsService: AnalyticsServiceMock(.init()),
                                 emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
    }
    
    static func timelineController(kind: TimelineKind, items: [RoomTimelineItemProtocol], roomProxy: JoinedRoomProxyProtocol) -> TimelineControllerMock {
        TimelineControllerMock(.init(roomProxy: roomProxy, timelineKind: kind, timelineItems: items,
                                     paginationState: .init(backward: .endReached, forward: .endReached)))
    }
    
    private static var video: VideoRoomTimelineItem {
        .init(id: .event(uniqueID: .init("video"), eventOrTransactionID: .eventID("$video")), timestamp: .now,
              isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: priya.id, displayName: priya.name),
              content: .init(filename: "karaoke.mp4", videoInfo: .mockVideo, thumbnailSource: .mockVideoThumbnail, thumbnailInfo: .mockVideoThumbnail))
    }
    
    private static func photo(_ index: Int, daysAgo: Int) -> ImageRoomTimelineItem {
        let url = photoURLs[index % photoURLs.count]
        guard let source = try? MediaSourceProxy(url: url, mimeType: "image/jpeg") else { fatalError("Not the address of a picture: \(url)") }
        return .init(id: .event(uniqueID: .init("photo-\(index)"), eventOrTransactionID: .eventID("$photo-\(index)")), timestamp: day(daysAgo),
                     isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: priya.id, displayName: priya.name),
                     content: .init(filename: "karaoke-\(index).jpg", source: source, imageInfo: .mockImage(withThumbnail: false)))
    }
    
    private static func file(_ name: String, size: UInt, caption: String? = nil, date: Date = .now, isOutgoing: Bool = false) -> FileRoomTimelineItem {
        let sender = isOutgoing ? me : priya
        return .init(id: .event(uniqueID: .init(name), eventOrTransactionID: .eventID("$\(name)")), timestamp: date,
                     isOutgoing: isOutgoing, isEditable: false, canBeRepliedTo: true, sender: .init(id: sender.id, displayName: sender.name),
                     content: .init(filename: name, caption: caption, source: try? .init(url: .mockMXCFile, mimeType: nil), fileSize: size, thumbnailSource: nil, contentType: nil))
    }
    
    private static func voice(_ id: String, seconds: TimeInterval, date: Date = .now, isOutgoing: Bool = false) -> VoiceMessageRoomTimelineItem {
        let sender = isOutgoing ? me : priya
        return .init(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID("$\(id)")), timestamp: date,
                     isOutgoing: isOutgoing, isEditable: false, canBeRepliedTo: true, sender: .init(id: sender.id, displayName: sender.name),
                     content: .init(filename: "voice.ogg", duration: seconds, waveform: .mockWaveform,
                                    source: try? .init(url: .mockMXCAudio, mimeType: nil), fileSize: nil, contentType: nil))
    }
    
    private static func separator(_ id: String, daysAgo: Int) -> SeparatorRoomTimelineItem {
        .init(id: .virtual(uniqueID: .init(id)), timestamp: day(daysAgo))
    }
    
    private static func day(_ daysAgo: Int) -> Date {
        .now.addingTimeInterval(-86400 * Double(daysAgo))
    }
}
#endif
