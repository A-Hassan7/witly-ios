//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// A notification that the SDK has no answer for, made from what the phone knows about the chat.
nonisolated struct WitlyRoomAlertItem: NotificationItemProxyProtocol {
    /// Nil for a message that couldn't be had.
    var event: NotificationEvent?
    let roomID: String
    let receiverID: String
    var senderID = ""
    var senderDisplayName: String?
    var senderAvatarMediaSource: MediaSourceProxy?
    var roomDisplayName = ""
    var roomAvatarMediaSource: MediaSourceProxy?
    var isRoomPrivate = false
    var isDM = false
    let isRoomSpace = false
    // Of a message that nothing is known about, it is known that the homeserver let it ring.
    let isNoisy = true
    let hasMention = false
    let threadRootEventID: String? = nil
    
    /// The message that couldn't be had in time.
    static func unreadable(roomID: String, receiverID: String, room: Room?) async -> WitlyRoomAlertItem {
        var item = WitlyRoomAlertItem(roomID: roomID, receiverID: receiverID)
        guard let info = try? await room?.roomInfo() else { return item }
        item.show(info)
        return item
    }
    
    /// A message that only says something didn't load. The SDK leaves every `m.notice` out, which is what an older bridge sends then.
    ///
    /// The SDK doesn't say why it left a message out, so this asks for the chat's rule and the blocked people again. Nil if it was right.
    static func notice(_ eventID: String, in room: Room, receiverID: String, client: ClientProtocol) async -> WitlyRoomAlertItem? {
        guard let event = try? await room.loadOrFetchEvent(eventId: eventID),
              case let .messageLike(.roomMessage(message, _)) = try? event.content(), case .notice = message,
              WitlyAlert.counts(message, from: event.senderId(), ownUserID: receiverID),
              let info = try? await room.roomInfo(),
              let blocked = try? await client.ignoredUsers(), !blocked.contains(event.senderId()),
              let rule = try? await client.getNotificationSettings().getRoomNotificationSettings(roomId: room.id(),
                                                                                                 isEncrypted: info.encryptionState == .encrypted,
                                                                                                 isOneToOne: info.activeMembersCount == 2),
              rule.mode == .allMessages else { return nil }
        
        var item = WitlyRoomAlertItem(event: .timeline(event: event), roomID: room.id(), receiverID: receiverID, senderID: event.senderId())
        item.senderDisplayName = try? await room.memberDisplayName(userId: event.senderId())
        item.senderAvatarMediaSource = try? await source(room.memberAvatarUrl(userId: event.senderId()))
        item.show(info)
        return item
    }
    
    private mutating func show(_ info: RoomInfo) {
        roomDisplayName = info.witlyDisplayName ?? ""
        roomAvatarMediaSource = Self.source(info.avatarUrl)
        isDM = info.isDm
        isRoomPrivate = switch info.joinRule {
        case .invite, .knock, .restricted, .knockRestricted: true
        default: false
        }
    }
    
    private static func source(_ address: String?) -> MediaSourceProxy? {
        address.flatMap(URL.init(string:)).flatMap { try? MediaSourceProxy(url: $0, mimeType: nil) }
    }
}
