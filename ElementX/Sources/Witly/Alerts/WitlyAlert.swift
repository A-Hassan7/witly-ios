//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK
import UserNotifications

/// What a notification on the locked screen says, and whether there is one at all. Decided by UX on 1 January 2027.
/// See `Witly/AGENTS.md`, §8.11.
nonisolated struct WitlyAlert: Equatable {
    /// The person, or the group.
    let title: String
    let body: String
    
    /// A message that was sent longer ago, such as before an outage, makes no sound.
    static let soundLimit: TimeInterval = 15 * 60
    
    /// The text where the message can't be read, or isn't to be shown.
    static var newMessage: String {
        UntranslatedL10n.screenWitlyNoticeNewMessage
    }
    
    /// - Parameter showsText: The switch "Show message text".
    init(of item: NotificationItemProxyProtocol, text: String?, showsText: Bool) {
        let name = item.senderID.isEmpty ? "" : WitlyPersonName.shown(item.senderDisplayName, of: item.senderID)
        let chat = item.isDM && !name.isEmpty ? name : item.roomDisplayName
        title = chat.isBlank ? InfoPlistReader(bundle: .app).bundleDisplayName : chat
        
        guard let text, !text.isBlank else {
            body = Self.newMessage
            return
        }
        let shown = showsText ? text : Self.newMessage
        body = item.isDM || name.isEmpty ? shown : "\(name): \(shown)"
    }
    
    static func isSilent(sentAt date: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(date) > soundLimit
    }
    
    /// The words of the chat list for what a bridge writes itself, such as "Photo" for one that didn't load. Nil for what a person sent.
    static func noticeText(of message: MessageType, from item: NotificationItemProxyProtocol) -> String? {
        guard let notice = WitlyNotice(message, from: item.senderID, ownUserID: item.receiverID, roomPlatform: .unknown) else { return nil }
        return notice.shortText(by: WitlyPersonName.shown(item.senderDisplayName, of: item.senderID)) ?? newMessage
    }
    
    /// Whether this stands for something that somebody sent. The small lines in the middle of a chat don't, such as "Pinned a message".
    static func counts(_ message: MessageType, from senderID: String, ownUserID: String) -> Bool {
        if let notice = WitlyNotice(message, from: senderID, ownUserID: ownUserID, roomPlatform: .unknown) {
            // The name of a kind that this app doesn't know yet may be that of a line.
            if notice.kind == .other, case .other(let type, _) = message, type != WitlyNotice.typePrefix + "other" {
                return false
            }
            return !notice.isFromBot && notice.kind.countsAsMessage
        }
        return switch message {
        case .other: false
        // Instagram's lines about calls and polls start like this. They have no kind of their own.
        case .notice(let content): !WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID) && !content.body.hasPrefix("* ")
        default: true
        }
    }
    
    /// A notification for a message that the extension couldn't get, without anything from the server.
    static func unreadable(_ content: UNNotificationContent) -> UNNotificationContent {
        guard let content = content.mutableCopy() as? UNMutableNotificationContent else { return content }
        content.witlyShowUnreadable()
        return content
    }
}

nonisolated extension UNMutableNotificationContent {
    func witlyShowUnreadable(sound: UNNotificationSound = .default) {
        title = InfoPlistReader(bundle: .app).bundleDisplayName
        subtitle = ""
        body = WitlyAlert.newMessage
        self.sound = sound
    }
}

private nonisolated extension WitlyNotice.Kind {
    /// The same as `WitlyLastMessage.countedNotices`, which the SDK gets as names.
    var countsAsMessage: Bool {
        switch self {
        case .mediaFailed, .viewOnce, .passcode, .waiting, .unsupported, .restricted, .liveLocation, .call, .huddle, .error, .other: true
        case .huddleEnded, .pinned, .unpinned, .kept, .unkept, .timer, .historyShared, .statusMention, .securityCode, .notBridged,
             .album, .notDelivered: false
        }
    }
}
