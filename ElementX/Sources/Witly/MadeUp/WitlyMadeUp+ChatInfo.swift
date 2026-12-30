//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// What a chat's info and its pages show. The pictures are Element's own for its previews.
extension WitlyMadeUp {
    /// Of every group, and longer than the three lines that show at first.
    static let topic = """
    Bins go out on Tuesday night. Whoever finishes the milk buys the milk.
    Quiet after eleven, unless everybody is in the kitchen, and then it doesn't count. The spare key is with Tess, \
    the good pan is not for eggs, and nobody touches the thermostat without a vote.
    """
    
    static let photos: [WitlyChatPhoto] = [URL.mockMXCImage, .mockMXCVideo, .mockMXCAvatar].enumerated().compactMap { index, url in
        (try? MediaSourceProxy(url: url, mimeType: "image/jpeg")).map { .init(id: "photo-\(index)", source: $0) }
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
         file("Rehearsal notes.txt", size: 4000), file("Band expenses.csv", size: 18000), file("Friday set list.pdf", size: 312_000)]
    }
    
    /// Three messages of the chat.
    static func pinnedItems(in chat: Chat) -> [RoomTimelineItemProtocol] {
        Array(chat.timelineItems.prefix(4))
    }
    
    static func timelineViewModel(kind: TimelineKind, items: [RoomTimelineItemProtocol], roomProxy: JoinedRoomProxyProtocol) -> TimelineViewModel {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        return TimelineViewModel(roomProxy: roomProxy,
                                 timelineController: timelineController(kind: kind, items: items, roomProxy: roomProxy),
                                 userSession: userSession,
                                 mediaPlayerProvider: MediaPlayerProviderMock(),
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
        let photo = photos[index % photos.count]
        return .init(id: .event(uniqueID: .init("photo-\(index)"), eventOrTransactionID: .eventID("$photo-\(index)")), timestamp: day(daysAgo),
                     isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: priya.id, displayName: priya.name),
                     content: .init(filename: "karaoke-\(index).jpg", source: photo.source, imageInfo: .mockImage(withThumbnail: false)))
    }
    
    private static func file(_ name: String, size: UInt) -> FileRoomTimelineItem {
        .init(id: .event(uniqueID: .init(name), eventOrTransactionID: .eventID("$\(name)")), timestamp: .now,
              isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: priya.id, displayName: priya.name),
              content: .init(filename: name, source: try? .init(url: .mockMXCFile, mimeType: nil), fileSize: size, thumbnailSource: nil, contentType: nil))
    }
    
    private static func separator(_ id: String, daysAgo: Int) -> SeparatorRoomTimelineItem {
        .init(id: .virtual(uniqueID: .init(id)), timestamp: day(daysAgo))
    }
    
    private static func day(_ daysAgo: Int) -> Date {
        .now.addingTimeInterval(-86400 * Double(daysAgo))
    }
}
#endif
