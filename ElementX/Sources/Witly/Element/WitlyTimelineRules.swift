//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Which events of Matrix a chat doesn't show, as no other chat app has them. The timeline and the preview in the inbox ask the same.
///
/// Only events are ever hidden, never a message or a bridge's notice. What somebody must see always stays: a person who leaves or is
/// removed, and encryption that is switched on.
nonisolated struct WitlyTimelineRules {
    /// Rows that stay until the owner decides otherwise. To hide one, add it to `alsoHidden`.
    enum OpenRow {
        case encryption
        /// Somebody joins, is added, or accepts an invitation.
        case personJoins
        /// Somebody leaves by themselves.
        case personLeaves
    }
    
    let ownUserID: String
    var alsoHidden: Set<OpenRow> = []
    
    /// - Parameter isDM: false where it isn't known, which only shows more.
    func hides(_ content: TimelineItemContent, from senderID: String, isDM: Bool = false) -> Bool {
        switch content {
        case .state(_, let state):
            hides(state, from: senderID)
        case .roomMembership(let memberID, _, let change, _):
            hides(change, of: memberID, from: senderID, isDM: isDM)
        case .profileChange:
            true
        case .failedToParseState:
            // Its row only says "Unsupported event".
            true
        case .msgLike, .failedToParseMessageLike, .callInvite, .rtcNotification:
            false
        }
    }
    
    /// Leaves out a day without a row, and the line for new messages when nothing comes after it.
    static func withoutEmptyDays(_ items: [RoomTimelineItemProtocol]) -> [RoomTimelineItemProtocol] {
        var kept = [RoomTimelineItemProtocol]()
        var dayHasRows = false
        for item in items.reversed() {
            switch item {
            case is SeparatorRoomTimelineItem:
                if dayHasRows {
                    kept.append(item)
                }
                dayHasRows = false
            case is ReadMarkerRoomTimelineItem:
                if !kept.isEmpty {
                    kept.append(item)
                }
            default:
                kept.append(item)
                dayHasRows = true
            }
        }
        return kept.reversed()
    }
    
    // MARK: - Private
    
    private func hides(_ state: OtherState, from senderID: String) -> Bool {
        switch state {
        case .roomCreate:
            true
        case .roomEncryption:
            alsoHidden.contains(.encryption)
        case .roomName, .roomAvatar, .roomTopic:
            // The bridge sets them up. When a person changes one, it is from that person.
            isOwnBridgeBot(senderID)
        default:
            false
        }
    }
    
    private func hides(_ change: MembershipChange?, of memberID: String, from senderID: String, isDM: Bool) -> Bool {
        switch change {
        case .joined, .invited, .invitationAccepted:
            // The bot invites everybody that it brings in, and then they join, which is a row of its own.
            memberID == ownUserID
                || isOwnBridgeBot(memberID)
                || isOwnBridgeBot(senderID)
                || isDM && isOnOwnServer(memberID) && WitlyBridgeIdentity.isBridgeGhost(userID: memberID)
                || alsoHidden.contains(.personJoins)
        case .left:
            alsoHidden.contains(.personLeaves)
        default:
            false
        }
    }
    
    /// Only a bot on the user's own server is one of theirs. Anybody can take such a name on another server, and must not join unseen.
    private func isOwnBridgeBot(_ userID: String) -> Bool {
        isOnOwnServer(userID) && WitlyBridgeIdentity.isBridgeBot(userID: userID)
    }
    
    private func isOnOwnServer(_ userID: String) -> Bool {
        guard let server = WitlyPlatformIdentity.server(of: ownUserID) else { return false }
        return WitlyPlatformIdentity.server(of: userID) == server
    }
}
