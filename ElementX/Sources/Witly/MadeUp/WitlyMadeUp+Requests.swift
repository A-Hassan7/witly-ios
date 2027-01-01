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
    
    /// Somebody whom Witly knows only by a number, and somebody without a name.
    static var waitingWithoutNames: [RoomSummary] {
        [invitation(to: "+44 7700 900123", from: .init(name: "+44 7700 900123"), isDirect: true),
         invitation(to: "Empty room", from: .init(name: ""), isDirect: true)]
    }
    
    /// The app's own, with a bridge that takes the two for requests, or without an answer.
    /// - Parameter later: all chats after some time, to see how requests come and go. `WITLY_LATER` says after how many seconds.
    static func requests(in chats: [RoomSummary], later: [RoomSummary]? = nil, isAnswered: Bool = true) -> WitlyRequests {
        requests(in: Just(chats).append(Just(later).compactMap(\.self).delay(for: .seconds(laterDelay), scheduler: DispatchQueue.main)), isAnswered: isAnswered)
    }
    
    /// The same with a list that changes.
    static func requests(in chats: some Publisher<[RoomSummary], Never>, isAnswered: Bool = true) -> WitlyRequests {
        WitlyRequests(chats: chats) { ids in
            !isAnswered ? [:] : Dictionary(uniqueKeysWithValues: ids.map { ($0, WitlyBridgeNote(isRequest: $0.hasPrefix("!request-"))) })
        }
    }
    
    static var laterDelay: Double {
        ProcessInfo.witlySetting("WITLY_LATER").flatMap(Double.init) ?? 6
    }
    
    static func invitation(to name: String, from inviter: Person, isDirect: Bool = false) -> RoomSummary {
        let member = RoomMemberProxyMock(with: .init(userID: inviter.id, displayName: inviter.name, membership: .join))
        return RoomSummary(room: RoomSDKMock(.init(membership: .invited)),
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
    
    /// The chat that an accepted invitation becomes.
    fileprivate static func chat(from invitation: RoomSummary) -> Chat {
        Chat(id: invitation.id, name: invitation.name, platform: .unknown, people: invitation.isDirect ? [nina] : [nina, jonah], messages: [])
    }
}

extension ClientProxyMock {
    /// Gives it the invitations among these chats. As in the app, a declined one leaves the list, and an accepted one is a chat then.
    func answerInvitations(in chats: CurrentValueSubject<[RoomSummary], Never>) {
        let list = RoomSummaryProviderMock(.init(state: .loaded(chats.value)))
        list.roomListPublisher = chats.asCurrentValuePublisher()
        staticRoomSummaryProvider = list
        
        var accepted: [String: WitlyMadeUp.Chat] = [:]
        let otherRoom = roomForIdentifierClosure
        roomForIdentifierClosure = { id in
            if let chat = accepted[id] {
                return .joined(chat.roomProxy)
            }
            guard let invitation = chats.value.first(where: { $0.id == id }), case .invite(let inviter) = invitation.joinRequestType else {
                return await otherRoom?(id)
            }
            let room = InvitedRoomProxyMock(.init(id: id, name: invitation.name))
            room.inviter = inviter
            room.rejectInvitationClosure = {
                chats.value.removeAll { $0.id == id }
                return .success(())
            }
            return .invited(room)
        }
        joinRoomViaClosure = { id, _ in
            if let index = chats.value.firstIndex(where: { $0.id == id }), chats.value[index].joinRequestType != nil {
                let chat = WitlyMadeUp.chat(from: chats.value[index])
                accepted[id] = chat
                chats.value[index] = chat.summary
            }
            return .success(())
        }
        // Element's page then shows what the invitation itself says.
        roomPreviewForIdentifierViaReturnValue = .failure(.roomPreviewIsPrivate)
        reportRoomForIdentifierReasonReturnValue = .success(())
    }
}
#endif
