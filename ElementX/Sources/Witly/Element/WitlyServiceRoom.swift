//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The kind of Matrix infrastructure room a customer should never see as a conversation.
nonisolated enum WitlyServiceRoomKind: String, Equatable, Sendable {
    /// The homeserver's own administration room (created by the server user, aliased `#admins:<server>`).
    case homeserverAdmin
    /// A mautrix bridge management room: created by the bridge bot with `is_direct`, invites the user, and (unlike a
    /// portal) carries no `io.element.functional_members` marker.
    case bridgeManagement
    /// A room whose only other members are bridge bots, e.g. a direct chat opened with a bot or the backend's
    /// `delete-all-portals` chat.
    case bridgeBotConversation
}

/// Decides, from local room metadata only, whether a room is infrastructure rather than a customer conversation.
///
/// Fail-open by design: a room is only classified as a service room on positive evidence from a same-homeserver bot
/// or server user, and any proof that it is a bridged conversation (a portal, a bot in `serviceMembers`, a bridge
/// ghost among the members) keeps it visible. Missing or partial metadata therefore never hides a conversation.
/// Names and display names are never consulted.
nonisolated enum WitlyServiceRoom {
    /// Tuwunel's default `admin.server_user_localpart`. The alias check below covers deployments that change it.
    private static let serverUserLocalpart = "conduit"
    
    /// - Parameters:
    ///   - creators: `m.room.create` creators.
    ///   - serviceMembers: `io.element.functional_members`, which mautrix sets on every portal it creates.
    ///   - memberIDs: the room's other members as the SDK reports them (heroes; service members are excluded).
    static func classify(creators: [String],
                         serviceMembers: [String],
                         memberIDs: [String],
                         canonicalAlias: String?,
                         isSpace: Bool,
                         ownUserID: String) -> WitlyServiceRoomKind? {
        guard !isSpace, let server = WitlyPlatformIdentity.server(of: ownUserID) else { return nil }
        
        func isBridgeBot(_ userID: String) -> Bool {
            WitlyPlatformIdentity.server(of: userID) == server && WitlyBridgeIdentity.isBridgeBot(userID: userID)
        }
        
        // A portal lists its bot as a functional member; such a room is never a service room, whatever else is missing.
        if serviceMembers.contains(where: isBridgeBot) {
            return nil
        }
        
        if creators.contains("@\(serverUserLocalpart):\(server)") || canonicalAlias == "#admins:\(server)" {
            return .homeserverAdmin
        }
        
        let others = memberIDs.filter { $0 != ownUserID }
        guard !others.contains(where: { WitlyBridgeIdentity.isBridgeGhost(userID: $0) }) else { return nil }
        
        if creators.contains(where: isBridgeBot), others.allSatisfy(isBridgeBot) {
            return .bridgeManagement
        }
        
        if !others.isEmpty, others.allSatisfy(isBridgeBot) {
            return .bridgeBotConversation
        }
        
        return nil
    }
}

nonisolated extension RoomSummary {
    /// False for homeserver and bridge infrastructure rooms. Every customer-facing room list goes through this.
    var isWitlyCustomerVisible: Bool {
        serviceRoom == nil
    }
}

nonisolated extension Sequence<RoomSummary> {
    /// The rooms a customer should see: everything except service rooms.
    var witlyCustomerRooms: [RoomSummary] {
        witlyCustomerRooms(showsCalls: WitlyDevOnly.showsCalls)
    }
    
    /// Without calls, no chat in a list has the sign of one that runs.
    func witlyCustomerRooms(showsCalls: Bool) -> [RoomSummary] {
        filter(\.isWitlyCustomerVisible).map { showsCalls || !$0.hasOngoingCall ? $0 : $0.witlyWithoutCall }
    }
}

nonisolated extension [RoomSummary] {
    /// Every room of the account has loaded and all of them are infrastructure, so the inbox is empty, not blank.
    func witlyHasOnlyServiceRooms(totalNumberOfRooms: UInt?) -> Bool {
        !isEmpty && count == Int(totalNumberOfRooms ?? 0) && witlyCustomerRooms.isEmpty
    }
}
