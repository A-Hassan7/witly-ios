//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The names, pictures and people of the user's chats, as this device knows them.
protocol WitlyKnowsDirectoryProtocol {
    /// The most recent first.
    var chats: [WitlyKnowsChat] { get }
    func chat(roomID: String) -> WitlyKnowsChat?
    /// Everyone in a chat but the user and the bridge's bot.
    func members(of roomID: String) async -> [WitlyKnowsMember]
}

nonisolated struct WitlyKnowsMember: Equatable, Sendable {
    let id: String
    /// Else the phone number, else "Unknown person". It is shown and read out, so never an ID.
    let name: String
    var avatarURL: URL?
}

struct WitlyKnowsDirectory: WitlyKnowsDirectoryProtocol {
    let clientProxy: ClientProxyProtocol
    
    var chats: [WitlyKnowsChat] {
        clientProxy.staticRoomSummaryProvider.roomListPublisher.value.witlyCustomerRooms
            .filter { $0.joinRequestType == nil && !$0.isSpace && !$0.isTombstoned }
            .map(Self.chat)
    }
    
    func chat(roomID: String) -> WitlyKnowsChat? {
        clientProxy.roomSummaryForIdentifier(roomID).map(Self.chat)
    }
    
    func members(of roomID: String) async -> [WitlyKnowsMember] {
        guard case let .joined(roomProxy) = await clientProxy.roomForIdentifier(roomID) else { return [] }
        await roomProxy.updateMembers()
        return roomProxy.membersPublisher.value
            .filter { member in
                [.join, .invite].contains(member.membership) && member.userID != clientProxy.userID
                    && !member.isServiceMember && !WitlyBridgeIdentity.isBridgeBot(userID: member.userID)
            }
            .map { .init(id: $0.userID, name: UserProfile(userID: $0.userID, displayName: $0.displayName).witlyName, avatarURL: $0.avatarURL) }
    }
    
    private static func chat(_ summary: RoomSummary) -> WitlyKnowsChat {
        // A bridged chat also has the bridge's bot in it.
        let bots = summary.platform == .unknown ? 0 : 1
        return .init(id: summary.id, name: summary.name, avatar: summary.avatar, platform: summary.platform,
                     isGroup: !summary.isDirect, peopleCount: max(0, Int(summary.activeMembersCount) - bots),
                     contactID: summary.isDirect && summary.heroes.count == 1 ? summary.heroes.first?.id : nil)
    }
}
