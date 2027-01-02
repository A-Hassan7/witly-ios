//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// What the last message of a chat is, which puts the chat in its place in the inbox.
nonisolated enum WitlyLastMessage {
    /// How many requests the SDK may make for one chat, for as long as the app runs, to find its last message among older ones.
    /// One request brings 30 messages. It makes none for a chat whose last message is known.
    static let requestLimit: UInt32 = 5
    
    /// Some messages in a chat are notices that a bridge writes. Their type (`msgtype`) starts with this, and what follows is the kind.
    static let noticePrefix = "com.witly.notice."
    
    /// The kinds of notices that count like a message, mostly as they stand for something somebody sent: they move the chat up and make it
    /// unread. A kind includes everything below it, so `media_failed` includes `media_failed.photo`, but `huddle` not `huddle_ended`.
    static let countedNotices = ["media_failed", "view_once", "passcode", "waiting", "unsupported", "restricted", "live_location",
                                 "call", "huddle", "error", "other"]
    
    // No other kind counts, also one that isn't known here yet. So far these are `huddle_ended`, `pinned`, `unpinned`, `kept`, `unkept`,
    // `album`, `timer`, `history_shared`, `status_mention` and `not_delivered`.
    //
    // A plain `m.notice` counts unless the bot of the bridge sent it.
    
    /// For a message whose words can't be shown. It is only new while something in the chat is unread.
    static func unknownText(isOwn: Bool, isUnread: Bool) -> String {
        isUnread && !isOwn ? UntranslatedL10n.screenWitlyNoticeNewMessage : L10n.commonMessage
    }
}

nonisolated extension RoomInfo {
    /// Whether the chat has something unread, or the user marked it so. False until the SDK has counted.
    var witlyIsUnread: Bool {
        isMarkedUnread || numUnreadMessages > 0 || numUnreadNotifications > 0 || numUnreadMentions > 0
    }
}

nonisolated extension ClientBuilder {
    /// Tells the SDK which notices count as a message.
    func witlyNotices() -> ClientBuilder {
        restrictedMessageTypes(prefix: WitlyLastMessage.noticePrefix, counted: WitlyLastMessage.countedNotices)
    }
}

nonisolated extension TimelineItemContent {
    /// What a row in Chats says for a message that can't be decrypted, or not yet, and nil for any other.
    /// It has no name in front, also in a group.
    func witlyUnreadableText(isOwn: Bool, isUnread: Bool) -> AttributedString? {
        guard case .msgLike(let content) = self, case .unableToDecrypt = content.kind else { return nil }
        return AttributedString(WitlyLastMessage.unknownText(isOwn: isOwn, isUnread: isUnread))
    }
}
