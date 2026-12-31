//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import MatrixRustSDK
import Testing

@MainActor
struct TimelineItemFactoryTests {
    @Test
    func callInvite() throws {
        let ownUserID = "@alice:matrix.org"
        let senderUserID = "@bob:matrix.org"
        
        let factory = RoomTimelineItemFactory(userID: ownUserID,
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                               permalinkBuilder: .mock),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: ownUserID))
        
        let eventTimelineItem = EventTimelineItem.mockCallInvite(sender: senderUserID)
        
        let eventTimelineItemProxy = EventTimelineItemProxy(item: eventTimelineItem, uniqueID: .init("0"))
        
        let item = try #require(factory.buildTimelineItem(for: eventTimelineItemProxy, isDM: false) as? CallInviteRoomTimelineItem,
                                "Incorrect item type")
        
        #expect(item.isReactable == false)
        #expect(item.canBeRepliedTo == false)
        #expect(item.isEditable == false)
        #expect(item.sender == TimelineItemSender(id: senderUserID))
        #expect(item.properties.isEdited == false)
        #expect(item.properties.reactions == [])
        #expect(item.properties.deliveryStatus == nil)
    }
    
    @Test("Events that only Matrix has make no row, and somebody who leaves does")
    func hiddenEvents() {
        let factory = RoomTimelineItemFactory(userID: "@sam:example.com",
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                               permalinkBuilder: .mock),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: "@sam:example.com"))
        func item(_ content: TimelineItemContent, isDM: Bool = false) -> RoomTimelineItemProtocol? {
            let event = EventTimelineItem(configuration: .init(sender: "@whatsapp_1:example.com", content: content))
            return factory.buildTimelineItem(for: EventTimelineItemProxy(item: event, uniqueID: .init("0")), isDM: isDM)
        }
        let joined = TimelineItemContent.roomMembership(userId: "@whatsapp_1:example.com", userDisplayName: "Tess", change: .joined, reason: nil)
        let left = TimelineItemContent.roomMembership(userId: "@whatsapp_1:example.com", userDisplayName: "Tess", change: .left, reason: nil)
        
        #expect(item(.profileChange(displayName: "Tess", prevDisplayName: "T", avatarUrl: nil, prevAvatarUrl: nil)) == nil)
        #expect(item(.failedToParseState(eventType: "m.bridge", stateKey: "", error: "")) == nil)
        #expect(item(.failedToParseMessageLike(eventType: "m.room.message", error: "")) is UnsupportedRoomTimelineItem)
        #expect(item(joined) is StateRoomTimelineItem)
        #expect(item(joined, isDM: true) == nil)
        #expect(item(left) is StateRoomTimelineItem)
        #expect(item(left, isDM: true) is StateRoomTimelineItem)
    }
}
