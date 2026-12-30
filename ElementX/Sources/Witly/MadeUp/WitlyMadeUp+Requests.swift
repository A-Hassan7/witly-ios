//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation
import MatrixRustSDKMocks

extension WitlyMadeUp {
    static let nina = Person(name: "Nina")
    
    /// What waits for an answer: two requests on Instagram and an invitation.
    static var waiting: [RoomSummary] {
        [request(from: "Ines", saying: "Hey! Saw you at the gig.", at: "18:50"), request(from: "Theo", saying: "Is this still for sale?", at: "18:12"),
         invitation(to: "Park run", from: nina)]
    }
    
    /// The app's own, with a bridge that takes the two for requests, or without an answer.
    static func requests(in chats: [RoomSummary], isAnswered: Bool = true) -> WitlyRequests {
        WitlyRequests(chats: CurrentValueSubject(chats)) { ids in
            !isAnswered ? [:] : Dictionary(uniqueKeysWithValues: ids.map { ($0, WitlyBridgeNote(isRequest: $0.hasPrefix("!request-"))) })
        }
    }
    
    static func invitation(to name: String, from inviter: Person, isDirect: Bool = false) -> RoomSummary {
        let member = RoomMemberProxyMock(with: .init(userID: inviter.id, displayName: inviter.name, membership: .join))
        return RoomSummary(room: RoomSDKMock(),
                           id: "!invitation-\(name.lowercased().filter(\.isLetter)):example.com",
                           joinRequestType: .invite(inviter: member),
                           isJoined: false,
                           name: name,
                           isDirect: isDirect,
                           isSpace: false,
                           avatarURL: nil,
                           heroes: [],
                           activeMembersCount: 5,
                           lastMessage: nil,
                           lastMessageDate: nil,
                           lastMessageState: nil,
                           unreadMessagesCount: 0,
                           unreadMentionsCount: 0,
                           unreadNotificationsCount: 0,
                           notificationMode: nil,
                           canonicalAlias: nil,
                           alternativeAliases: [],
                           hasOngoingCall: false,
                           activeCallIntent: nil,
                           isMarkedUnread: false,
                           isFavourite: false,
                           isTombstoned: false)
    }
    
    static func request(from name: String, saying text: String, at time: String) -> RoomSummary {
        let person = Person(name: name)
        return Chat(id: "!request-\(name.lowercased()):example.com", name: name, platform: .instagram, people: [person],
                    messages: [.init(id: "$request-\(name.lowercased())", sender: person, text: text, time: time)], unread: 1).summary
    }
}
#endif
