//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import Testing

struct TimelineItemMenuActionProviderTests {
    @Test
    func liveLocationShareIsNotForwardable() throws {
        let item = makeLiveLocationItem(isLive: true)
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(!hasForward)
    }
    
    @Test
    func endedLiveLocationShareIsNotForwardable() throws {
        let item = makeLiveLocationItem(isLive: false)
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(!hasForward)
    }
    
    @Test
    func pollIsNotForwardable() throws {
        let item = PollRoomTimelineItem.mock(poll: .emptyDisclosed)
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(!hasForward)
    }
    
    @Test
    func textMessageIsForwardable() throws {
        let item = TextRoomTimelineItem(id: .randomEvent,
                                        timestamp: .mock,
                                        isOutgoing: false,
                                        isEditable: false,
                                        canBeRepliedTo: true,
                                        sender: .init(id: "@alice:matrix.org"),
                                        content: .init(body: "Hello"))
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(hasForward)
    }
    
    @Test
    func redactedMessageIsNotForwardable() throws {
        let item = RedactedRoomTimelineItem(id: .randomEvent,
                                            body: "Message removed",
                                            timestamp: .mock,
                                            isOutgoing: false,
                                            isEditable: false,
                                            canBeRepliedTo: false,
                                            sender: .init(id: "@alice:matrix.org"))
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(!hasForward)
    }
    
    @Test
    func encryptedMessageIsNotForwardable() throws {
        let item = EncryptedRoomTimelineItem(id: .randomEvent,
                                             body: "",
                                             encryptionType: .unknown,
                                             timestamp: .mock,
                                             isOutgoing: false,
                                             isEditable: false,
                                             canBeRepliedTo: false,
                                             sender: .init(id: "@alice:matrix.org"))
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(!hasForward)
    }
    
    @Test
    func localEchoIsNotForwardable() throws {
        let item = makeTextItem(id: .event(uniqueID: .init("local"), eventOrTransactionID: .transactionID("txn")))
        let actions = try #require(makeActions(for: item))
        
        let hasForward = actions.actions.contains(where: \.isForward)
        #expect(!hasForward)
    }
    
    // MARK: - Suggest a reply
    
    @Test
    func suggestReplyIsOnlyInTheChat() throws {
        #expect(try #require(makeActions(for: makeTextItem())).actions.contains(.suggestReply))
        // The bar with the suggestions is only in the chat itself.
        #expect(try #require(makeActions(for: makeTextItem(), timelineKind: .pinned)).actions.contains(.suggestReply) == false)
        #expect(try #require(makeActions(for: makeTextItem(isOutgoing: true), timelineKind: .pinned)).actions.contains(.suggestReply) == false)
    }
    
    @Test("A message of one's own has it too with the idea card, in the same place. Today's bar has nothing for it")
    func suggestAfterOwnMessage() throws {
        let own = makeTextItem(isOutgoing: true)
        #expect(try #require(makeActions(for: own)).actions.first == .suggestReply)
        #expect(try #require(makeActions(for: makeTextItem())).actions.first == .suggestReply)
        #expect(try #require(makeActions(for: own, followsUpOwn: false)).actions.contains(.suggestReply) == false)
        #expect(try #require(makeActions(for: makeTextItem(), followsUpOwn: false)).actions.contains(.suggestReply))
        #expect(try #require(makeActions(for: own, isOff: true)).actions.contains(.suggestReply) == false)
    }
    
    @Test("Not for one of one's own that is on its way, failed, didn't reach the other app or was deleted")
    func noSuggestAfterWhatWasNotSent() throws {
        func hasSuggest(_ item: RoomTimelineItemProtocol) throws -> Bool {
            try #require(makeActions(for: item)).actions.contains(.suggestReply)
        }
        func undelivered(_ what: WitlyUndelivered.What) -> WitlyUndelivered {
            .init(what: what, failedEventID: "$failed", reason: nil, isCertain: true, mayRetry: true, app: "WhatsApp")
        }
        let localID = TimelineItemIdentifier.event(uniqueID: .init("local"), eventOrTransactionID: .transactionID("txn"))
        #expect(try !hasSuggest(makeTextItem(id: localID, isOutgoing: true)))
        
        var item = makeTextItem(isOutgoing: true)
        item.properties.deliveryStatus = .sendingFailed(.unknown(reason: nil))
        #expect(try !hasSuggest(item))
        item.properties.deliveryStatus = .sent
        #expect(try hasSuggest(item))
        item.properties.witlyUndelivered = undelivered(.message)
        #expect(try !hasSuggest(item))
        // The message itself is there.
        item.properties.witlyUndelivered = undelivered(.edit)
        #expect(try hasSuggest(item))
        
        #expect(try !hasSuggest(RedactedRoomTimelineItem(id: .randomEvent, body: "Message removed", timestamp: .mock, isOutgoing: true, isEditable: false,
                                                         canBeRepliedTo: false, sender: .init(id: "@me:matrix.org"))))
    }
    
    // MARK: - Helpers
    
    private func makeTextItem(id: TimelineItemIdentifier = .randomEvent, isOutgoing: Bool = false) -> TextRoomTimelineItem {
        .init(id: id,
              timestamp: .mock,
              isOutgoing: isOutgoing,
              isEditable: false,
              canBeRepliedTo: true,
              sender: .init(id: "@alice:matrix.org"),
              content: .init(body: "Hello"))
    }
    
    private func makeLiveLocationItem(isLive: Bool) -> LiveLocationRoomTimelineItem {
        .init(id: .randomEvent,
              timestamp: .mock,
              isOutgoing: false,
              isEditable: false,
              canBeRepliedTo: true,
              sender: .init(id: "@alice:matrix.org"),
              content: .init(isLive: isLive, timeoutDate: .mock, lastGeoURI: nil))
    }
    
    private func makeActions(for item: RoomTimelineItemProtocol, timelineKind: TimelineKind = .live, isOff: Bool = false,
                             followsUpOwn: Bool = true) -> TimelineItemMenuActions? {
        TimelineItemMenuActionProvider(timelineItem: item,
                                       canCurrentUserSendMessage: true,
                                       canCurrentUserRedactSelf: true,
                                       canCurrentUserRedactOthers: false,
                                       canCurrentUserPin: true,
                                       pinnedEventIDs: [],
                                       isViewSourceEnabled: true,
                                       areThreadsEnabled: true,
                                       timelineKind: timelineKind,
                                       emojiProvider: EmojiProvider(userSettings: .mock()),
                                       witlyIsOff: isOff,
                                       witlyFollowsUpOwn: followsUpOwn)
            .makeActions()
    }
}

private extension TimelineItemMenuAction {
    var isForward: Bool {
        if case .forward = self {
            return true
        }
        return false
    }
}
