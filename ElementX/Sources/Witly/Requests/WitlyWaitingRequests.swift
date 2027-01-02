//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What stands beside the title of Chats while something waits: "2 requests" and the pictures of the newest two.
struct WitlyWaitingRequests: Equatable {
    struct Face: Equatable, Identifiable {
        /// The chat, as somebody can have two that wait.
        let id: String
        /// The person or the group, for the colour behind the letter.
        let colorID: String
        /// Nil if there is only a number or an ID, or nothing.
        let name: String?
        let avatarURL: URL?
        
        /// Shows the sign for a person, which is the same for everybody.
        var isSign: Bool {
            name == nil && avatarURL == nil
        }
    }
    
    let count: Int
    /// Of the newest two, the newest first. Only one if both would be the sign for a person, which would look cut off.
    let faces: [Face]
    /// Whom they are from, if that can be said of all of them.
    let senders: [String]
    
    var title: String {
        UntranslatedL10n.screenWitlyRequestsWaiting(count)
    }
    
    var accessibilityLabel: String {
        senders.isEmpty ? title : UntranslatedL10n.screenWitlyRequestsWaitingFrom(title, senders.formatted(.list(type: .and)))
    }
    
    /// Nil if nothing waits.
    /// - Parameter rooms: requests and invitations, the newest first.
    init?(_ rooms: [HomeScreenRoom], hidesInviteAvatars: Bool = false) {
        guard !rooms.isEmpty else { return nil }
        count = rooms.count
        let newest = rooms.prefix(2).map { Face($0, hidesInviteAvatars: hidesInviteAvatars) }
        faces = newest.allSatisfy(\.isSign) ? Array(newest.prefix(1)) : newest
        let senders = rooms.count > 2 ? [] : rooms.compactMap(Self.sender)
        self.senders = senders.count == rooms.count ? senders : []
    }
    
    /// Who asks, which for an invitation to a group isn't the group.
    private static func sender(of room: HomeScreenRoom) -> String? {
        if let inviter = room.inviter, !room.witlyIsInvitedByBot {
            name(inviter.displayName, of: inviter.id)
        } else if case .invite = room.type {
            nil
        } else {
            Face(room, hidesInviteAvatars: false).name
        }
    }
    
    /// Nil for an ID, for a phone number, and for what a bridge calls somebody without a name.
    /// - Parameter id: of the person where it is known. The ID of a chat doesn't say which app it is from, so its name stays.
    fileprivate static func name(_ name: String?, of id: String) -> String? {
        guard let name = WitlyPersonName.known(name, of: id), let first = name.first, name != id.dropFirst().prefix(while: { $0 != ":" }),
              !"@!#".contains(first), !WitlyPersonName.isNumber(name) else { return nil }
        return name
    }
}

private extension WitlyWaitingRequests.Face {
    init(_ room: HomeScreenRoom, hidesInviteAvatars: Bool) {
        let isInvitation = if case .invite = room.type { true } else { false }
        let (id, name, url): (String, String?, URL?) = switch isInvitation ? room.witlyInvitationAvatar(isHidden: hidesInviteAvatars) : room.avatar {
        case .room(let id, let name, let url), .space(let id, let name, let url): (id, name, url)
        case .heroes(let people): (people.first?.id ?? room.id, people.first?.displayName, people.first?.avatarURL)
        case .tombstoned: (room.id, room.name, nil)
        }
        self.init(id: room.id, colorID: id, name: WitlyWaitingRequests.name(name, of: id), avatarURL: url)
    }
}
