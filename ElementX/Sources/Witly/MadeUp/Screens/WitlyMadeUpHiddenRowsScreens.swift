//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import MatrixRustSDK
import SwiftUI

/// A group from WhatsApp in which much happened that only Matrix tells of: the chat was set up, people have new names and pictures.
/// Somebody joins, somebody leaves and somebody is removed, which stays. At the end two of these of which the bridge doesn't know who did it. Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new look.
final class WitlyMadeUpHiddenRowsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-events"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpHiddenRowsView(hidesRows: true))
    }
}

/// The same without `WitlyTimelineRules`, to compare.
final class WitlyMadeUpAllRowsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-events-before"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpHiddenRowsView(hidesRows: false))
    }
}

private struct WitlyMadeUpHiddenRowsView: View {
    @State private var chat: WitlyMadeUpOpenChat
    
    init(hidesRows: Bool) {
        _chat = State(initialValue: WitlyMadeUpOpenChat(WitlyMadeUp.chats[1], items: WitlyMadeUp.rowsOfEveryKind(hidesRows: hidesRows)))
    }
    
    var body: some View {
        chat.screen
    }
}

private extension WitlyMadeUp {
    /// Several in a row are folded, as `TimelineController` does it.
    static func rowsOfEveryKind(hidesRows: Bool) -> [RoomTimelineItemProtocol] {
        let bot = Person(name: "WhatsApp bridge bot", id: "@whatsappbot:example.com")
        let items: [RoomTimelineItemProtocol?] = [
            day("yesterday", .now.addingTimeInterval(-86400)),
            event(1, bot, .state(stateKey: "", content: .roomCreate(federate: true)), "09:00", hidesRows),
            event(2, bot, membership(.joined, of: bot), "09:00", hidesRows),
            hidesRows ? nil : event(3, bot, membership(.invited, of: me), "09:00", hidesRows), // As `hiddenChangesByBot` does it.
            event(4, me, membership(.joined, of: me), "09:00", hidesRows),
            day("today", .now),
            message(5, jonah, "bins are out", "18:02"),
            event(6, tess, .profileChange(displayName: "Tess", prevDisplayName: "T", avatarUrl: nil, prevAvatarUrl: nil), "18:03", hidesRows),
            message(7, nil, "hero", "18:04"),
            event(8, kofi, .profileChange(displayName: nil, prevDisplayName: nil, avatarUrl: "mxc://example.com/kofi", prevAvatarUrl: nil), "18:10", hidesRows),
            message(9, tess, "whoever took my oat milk, i know", "18:30"),
            event(10, leila, membership(.joined, of: leila), "18:31", hidesRows),
            message(11, leila, "it was kofi", "18:32"),
            event(12, kofi, membership(.left, of: kofi), "18:33", hidesRows),
            message(13, nil, "guilty then", "18:34"),
            event(14, jonah, membership(.kicked, of: maya), "18:35", hidesRows),
            message(15, tess, "who let the plumber in", "18:36"),
            event(16, bot, membership(.invited, of: maya), "18:37", hidesRows),
            message(17, maya, "me", "18:38"),
            event(18, bot, membership(.kicked, of: leila), "18:39", hidesRows)
        ]
        let chunks = items.compactMap(\.self).groupBy { $0 is StateRoomTimelineItem }
        let folded = chunks.map { chunk -> RoomTimelineItemProtocol in
            chunk.count == 1 ? chunk[0] : CollapsibleTimelineItem(items: chunk)
        }
        return hidesRows ? WitlyTimelineRules.withoutEmptyDays(folded) : folded
    }
    
    private static func membership(_ change: MembershipChange, of person: Person) -> TimelineItemContent {
        .roomMembership(userId: person.id, userDisplayName: person.name, change: change, reason: nil)
    }
    
    private static func day(_ id: String, _ date: Date) -> RoomTimelineItemProtocol {
        SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init(id)), timestamp: date)
    }
    
    private static func message(_ number: Int, _ sender: Person?, _ text: String, _ time: String) -> RoomTimelineItemProtocol {
        TextRoomTimelineItem(id: id(number), timestamp: date(time), isOutgoing: sender == nil, isEditable: sender == nil, canBeRepliedTo: true,
                             sender: .init(id: (sender ?? me).id, displayName: (sender ?? me).name),
                             content: .init(body: text))
    }
    
    /// Nil if the rules hide it. The words are Element's.
    private static func event(_ number: Int, _ sender: Person, _ content: TimelineItemContent, _ time: String, _ hidesRows: Bool) -> RoomTimelineItemProtocol? {
        if hidesRows, WitlyTimelineRules(ownUserID: me.id).hides(content, from: sender.id) {
            return nil
        }
        let words = RoomStateEventStringBuilder(userID: me.id)
        let from = TimelineItemSender(id: sender.id, displayName: sender.name)
        let isOwn = sender.id == me.id
        let text: String? = switch content {
        case .state(_, let state):
            words.buildString(for: state, sender: from, isOutgoing: isOwn)
        case .roomMembership(let userID, let name, let change, let reason):
            words.buildString(for: change, reason: reason, memberUserID: userID, memberDisplayName: name, sender: from, isOutgoing: isOwn)
        case .profileChange(let name, let previousName, let avatar, let previousAvatar):
            words.buildProfileChangeString(displayName: name, previousDisplayName: previousName, avatarURLString: avatar,
                                           previousAvatarURLString: previousAvatar, memberID: from.id, memberDisplayName: sender.name, memberIsYou: isOwn)
        default:
            nil
        }
        return text.map {
            StateRoomTimelineItem(id: id(number), body: $0, timestamp: date(time), isOutgoing: isOwn, isEditable: false, canBeRepliedTo: false, sender: from)
        }
    }
    
    private static func id(_ number: Int) -> TimelineItemIdentifier {
        .event(uniqueID: .init("events-\(number)"), eventOrTransactionID: .eventID("$events-\(number)"))
    }
    
    private static func date(_ time: String) -> Date {
        Message(id: "", sender: nil, text: "", time: time).date
    }
}
#endif
