//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

protocol WitlyAskSourceLoaderProtocol {
    /// Returns nil when the message can't be read on this device.
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview?
    func roomName(for roomID: String) -> String?
}

/// Reads the messages behind an answer from the user's own chats. The backend only sends their IDs.
struct WitlyAskSourceLoader: WitlyAskSourceLoaderProtocol {
    let clientProxy: ClientProxyProtocol
    let userSettings: UserSettings
    
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        guard case let .joined(roomProxy) = await clientProxy.roomForIdentifier(source.roomID),
              case let .success(event) = await roomProxy.loadOrFetchEventDetails(for: source.eventID),
              case let .messageLike(content) = try? event.content(),
              case let .roomMessage(messageType, _) = content else {
            return nil
        }
        
        let senderID = event.senderId()
        let isOwn = senderID == clientProxy.userID
        let member = try? await roomProxy.getMember(userID: senderID).get()
        // A bridge's bot isn't named.
        let isFromBot = WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: clientProxy.userID)
        let senderName = isOwn ? L10n.commonYou : isFromBot ? nil : member?.displayName
        let builder = RoomMessageEventStringBuilder(attributedStringBuilder: AttributedStringBuilder(mentionBuilder: PlainMentionBuilder(),
                                                                                                     permalinkBuilder: PermalinkBuilder(userSettings: userSettings)),
                                                    style: .plain)
        let platform = clientProxy.roomSummaryForIdentifier(source.roomID)?.platform ?? .unknown
        let notice = WitlyNotice(messageType, from: senderID, ownUserID: clientProxy.userID, roomPlatform: platform)
        let text = notice.map { $0.shortText(by: senderName ?? "") ?? L10n.commonMessage }
            ?? String(builder.buildAttributedString(for: messageType, senderDisplayName: senderName ?? "", isOutgoing: isOwn).characters)
        
        let info = roomProxy.infoPublisher.value
        let roomName = info.displayName ?? source.roomID
        return WitlyAskSourcePreview(name: Self.name(sender: senderName, room: roomName, isDirect: info.isDirect, isOwn: isOwn),
                                     avatar: info.avatar,
                                     platform: platform,
                                     date: Date(timeIntervalSince1970: TimeInterval(event.timestamp()) / 1000),
                                     text: text,
                                     // A chat with one person has the name that the user knows.
                                     sender: info.isDirect && !isOwn && !isFromBot ? roomName : senderName)
    }
    
    func roomName(for roomID: String) -> String? {
        clientProxy.roomSummaryForIdentifier(roomID)?.name
    }
    
    static func name(sender: String?, room: String, isDirect: Bool, isOwn: Bool) -> String {
        guard let sender, !isDirect || isOwn else { return room }
        return UntranslatedL10n.screenWitlyAskSourceName(sender, room)
    }
}
