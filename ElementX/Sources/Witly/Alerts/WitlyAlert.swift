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
    
    /// - Parameters:
    ///   - showsText: The switch "Show message text".
    ///   - isInstagramLine: Whether Instagram itself wrote the text, see below.
    init(of item: NotificationItemProxyProtocol, text: String?, showsText: Bool, isInstagramLine: Bool = false) {
        // The bridge's bot isn't named, as in the chat list.
        let name = item.senderID.isEmpty || Self.isFromBot(item) ? "" : WitlyPersonName.shown(item.senderDisplayName, of: item.senderID)
        let chat = item.isDM && !name.isEmpty ? name : item.roomDisplayName
        title = chat.isBlank ? InfoPlistReader(bundle: .app).bundleDisplayName : chat
        
        guard !isInstagramLine else {
            // It names the person itself, and with the switch off nobody is named.
            let words = showsText ? text : nil
            body = words.flatMap { $0.isBlank ? nil : $0 } ?? UntranslatedL10n.screenWitlyNoticeOther(WitlyPlatformIdentity.instagram.displayName ?? "")
            return
        }
        guard let text, !text.isBlank else {
            body = Self.newMessage
            return
        }
        let shown = showsText ? text : Self.newMessage
        body = item.isDM || name.isEmpty ? shown : "\(name): \(shown)"
    }
    
    /// Whether the bot of one of the user's own bridges sent it.
    static func isFromBot(_ item: NotificationItemProxyProtocol) -> Bool {
        WitlyBridgeIdentity.isOwnBridgeBot(item.senderID, ownUserID: item.receiverID)
    }
    
    static func isSilent(sentAt date: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(date) > soundLimit
    }
    
    /// The words of the chat list for what a bridge writes itself, such as "Photo" for one that didn't load. Nil for what a person sent.
    static func noticeText(of message: MessageType, from item: NotificationItemProxyProtocol) -> String? {
        guard let notice = WitlyNotice(message, from: item.senderID, ownUserID: item.receiverID, roomPlatform: .unknown) else { return nil }
        return notice.shortText(by: WitlyPersonName.shown(item.senderDisplayName, of: item.senderID), isUnread: true) ?? newMessage
    }
    
    /// Whether this is a line of Instagram's own about a call or a poll, such as "Tess started a video chat". The bridge can't tell these
    /// from messages, so they wake the phone, and without Apple's permission to hide a notification the pusher's "New message" might show.
    /// So they show in their own words, without a sound.
    static func isInstagramLine(_ message: MessageType, from senderID: String, ownUserID: String) -> Bool {
        guard WitlyBridgeIdentity.platform(ofGhost: senderID) == .instagram, WitlyBridgeIdentity.isOnOwnServer(senderID, ownUserID: ownUserID) else {
            return false
        }
        if let notice = WitlyNotice(message, from: senderID, ownUserID: ownUserID, roomPlatform: .unknown) {
            return notice.kind == .call
        }
        // Everything else that the bridge says itself is a sentence that `WitlyNotice` knows.
        guard case .notice = message else { return false }
        return true
    }
    
    /// Whether this alerts: what stands for something that somebody sent, and Instagram's lines. The small lines in the middle of a chat don't, such as "Pinned a message".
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
        case .notice: !WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID)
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
        case .mediaFailed, .viewOnce, .passcode, .waiting, .unsupported, .restricted, .liveLocation, .call, .huddle, .error, .locked, .other: true
        case .huddleEnded, .pinned, .unpinned, .kept, .unkept, .timer, .historyShared, .statusMention, .securityCode, .notBridged,
             .album, .notDelivered: false
        }
    }
}
