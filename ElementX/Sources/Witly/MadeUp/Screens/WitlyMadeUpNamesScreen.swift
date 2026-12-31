//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// A group from WhatsApp with people whose name isn't known, as the bridge gives them: by an ID, by a number, by a number that is
/// hidden in part, and two with the same name. Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new look.
final class WitlyMadeUpNamesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNamesView())
    }
}

private struct WitlyMadeUpNamesView: View {
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[1], items: WitlyMadeUp.messagesOfTheNameless)
    
    var body: some View {
        chat.screen
    }
}

private extension WitlyMadeUp {
    static var messagesOfTheNameless: [RoomTimelineItemProtocol] {
        [
            SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init("today")), timestamp: .now),
            message(1, .init(id: "@whatsapp_447700900001:example.com", displayName: "Tess", isDisplayNameAmbiguous: true), "bins are out", "18:02"),
            message(2, .init(id: "@whatsapp_447700900002:example.com", displayName: "Tess", isDisplayNameAmbiguous: true), "the other tess here, hi", "18:03"),
            message(3, .init(id: "@whatsapp_447700900142:example.com", displayName: "+447700900142"), "new number, it's kofi", "18:10"),
            message(4, .init(id: "@whatsapp_lid-1001:example.com", displayName: "+4∙∙∙∙∙∙42"), "is there parking?", "18:12"),
            message(5, .init(id: "@whatsapp_lid-1002:example.com", displayName: "whatsapp_lid-1002"), "round the back", "18:14"),
            message(6, .init(id: "@whatsapp_lid-1003:example.com"), "thanks", "18:15")
        ]
    }
    
    private static func message(_ number: Int, _ sender: TimelineItemSender, _ text: String, _ time: String) -> RoomTimelineItemProtocol {
        TextRoomTimelineItem(id: .event(uniqueID: .init("names-\(number)"), eventOrTransactionID: .eventID("$names-\(number)")),
                             timestamp: Message(id: "", sender: nil, text: "", time: time).date,
                             isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: sender, content: .init(body: text))
    }
}
#endif
