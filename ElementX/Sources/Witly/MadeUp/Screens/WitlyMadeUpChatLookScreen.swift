//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The look of a chat, with what rarely happens in one. Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1`.
/// `WITLY_CHAT=group` is a group, and `WITLY_CHAT=files` a chat with a file and voice messages.
final class WitlyMadeUpChatLookScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-look"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpChatLookView(kind: ProcessInfo.witlySetting("WITLY_CHAT")))
    }
}

private struct WitlyMadeUpChatLookView: View {
    @State private var chat: WitlyMadeUpOpenChat
    
    init(kind: String?) {
        let chat = switch kind {
        case "group": WitlyMadeUpOpenChat(WitlyMadeUp.chats[1], items: WitlyMadeUp.groupMessages)
        case "files": WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], items: WitlyMadeUp.messagesWithFiles)
        default: WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], items: WitlyMadeUp.messagesOfEveryKind)
        }
        _chat = State(initialValue: chat)
    }
    
    var body: some View {
        chat.screen
    }
}

private extension WitlyMadeUp {
    /// Short and long ones, a link on both sides, one that wasn't sent, and one that waits behind it.
    static var messagesOfEveryKind: [RoomTimelineItemProtocol] {
        today + [
            message(1, priya, "so. karaoke friday", "18:31"),
            message(2, nil, "i'm listening", "18:33"),
            message(3, priya, "jonah's already told everyone he's doing bohemian rhapsody. the WHOLE thing", "18:40"),
            message(4, priya, "this is the place https://example.com/karaoke", "18:41"),
            message(5, nil, "booked it: https://example.com/table", "18:44", isEdited: true),
            message(6, nil, "ok", "18:44"),
            message(7, priya, "😭", "18:45"),
            message(8, nil, "i'm telling him you said yes", "18:46", status: .sendingFailed(.unknown(reason: nil))),
            message(9, nil, "too late", "18:47", status: .sending)
        ]
    }
    
    static var groupMessages: [RoomTimelineItemProtocol] {
        today + [
            message(1, jonah, "bins are out", "18:02"),
            message(2, nil, "hero", "18:03"),
            message(3, tess, "whoever took my oat milk, i know", "18:30"),
            message(4, tess, #"<a href="https://matrix.to/#/@jonah:example.com">Jonah</a> look at <a href="https://example.com/milk">this one</a>"#, "18:30"),
            message(5, nil, "wasn't me", "18:32")
        ]
    }
    
    private static var today: [RoomTimelineItemProtocol] {
        [SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init("today")), timestamp: .now)]
    }
    
    private static func message(_ number: Int, _ sender: Person?, _ html: String, _ time: String,
                                isEdited: Bool = false, status: TimelineItemDeliveryStatus? = nil) -> RoomTimelineItemProtocol {
        let builder = AttributedStringBuilder(cacheKey: "WitlyMadeUp", mentionBuilder: MentionBuilder(), permalinkBuilder: .mock)
        let text = builder.fromHTML(html)
        return TextRoomTimelineItem(id: .event(uniqueID: .init("look-\(number)"), eventOrTransactionID: .eventID("$look-\(number)")),
                                    timestamp: Message(id: "", sender: nil, text: "", time: time).date,
                                    isOutgoing: sender == nil,
                                    isEditable: sender == nil,
                                    canBeRepliedTo: true,
                                    sender: .init(id: (sender ?? me).id, displayName: (sender ?? me).name),
                                    content: .init(body: text.map { String($0.characters) } ?? html, formattedBody: text),
                                    properties: .init(isEdited: isEdited, deliveryStatus: status))
    }
}
#endif
