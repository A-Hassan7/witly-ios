//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import MatrixRustSDK
import SwiftUI

/// "People" of a group, one of them known by the number only and one not at all.
class WitlyMadeUpPeopleScreen: WitlyMadeUpScreen {
    override class var name: String {
        "people"
    }
    
    /// Of the running app, so that what is shown above the page is there too.
    private(set) var userIndicatorController: UserIndicatorControllerProtocol = UserIndicatorControllerMock()
    
    var group: WitlyMadeUpGroup {
        .init()
    }
    
    var page: AnyView {
        AnyView(group.people())
    }
    
    override var view: AnyView {
        WitlyMadeUpChatInfoScreen.page(page)
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        WitlyMadeUp.scrollIfAsked()
        userIndicatorController = context.userIndicatorController
        return super.start(in: context)
    }
}

/// For somebody who may invite and ban, with an invited and a banned person.
class WitlyMadeUpPeopleAdminScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "peopleAdmin"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true)
    }
}

final class WitlyMadeUpPeopleSearchScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "peopleSearch"
    }
    
    override var page: AnyView {
        AnyView(group.people(query: "ko"))
    }
}

final class WitlyMadeUpPeopleNobodyScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "peopleNobody"
    }
    
    override var page: AnyView {
        AnyView(group.people(query: "example"))
    }
}

/// Element's page for inviting people, with those that a user can meet there: all from other apps, and so without an ID.
final class WitlyMadeUpInvitePeopleScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "invitePeople"
    }
    
    override var page: AnyView {
        AnyView(group.invite())
    }
}

/// The same after two were chosen, one from WhatsApp and one from Slack.
final class WitlyMadeUpInvitePeopleChosenScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "invitePeopleChosen"
    }
    
    override var page: AnyView {
        AnyView(group.invite(chosen: [WitlyMadeUpGroup.suggested[0], WitlyMadeUpGroup.suggested[4]]))
    }
}

/// The same with somebody on Matrix chosen, who has the ID under the name. A user has to type the whole ID to find them.
final class WitlyMadeUpInvitePeopleMatrixScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "invitePeopleMatrix"
    }
    
    override var page: AnyView {
        AnyView(group.invite(chosen: [WitlyMadeUpGroup.suggested[0], .init(userID: "@ines:example.com", displayName: "Ines")]))
    }
}

// MARK: - A person

/// Opened from a group, with a chat between the two and something new in What Witly knows.
class WitlyMadeUpPersonScreen: WitlyMadeUpPeopleScreen {
    override class var name: String {
        "person"
    }
    
    var userID: String {
        WitlyMadeUp.priya.id
    }
    
    override var page: AnyView {
        AnyView(group.person(userID, userIndicatorController: userIndicatorController))
    }
}

/// Without a chat between the two that is found. On WhatsApp the page says nothing about it, and nothing about Witly.
final class WitlyMadeUpPersonGroupOnlyScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personGroupOnly"
    }
    
    override var userID: String {
        WitlyMadeUp.jonah.id
    }
}

/// Without a chat between the two. On Slack the page says so and leads to Witly in the group.
final class WitlyMadeUpPersonGroupOnlySlackScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personGroupOnlySlack"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(chat: WitlyMadeUp.chats[5])
    }
    
    override var userID: String {
        WitlyMadeUp.maya.id
    }
}

/// Somebody who uses Witly too, in a group of its own, so that the user can verify them.
final class WitlyMadeUpPersonOwnScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personOwn"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true, isFromAnotherApp: false)
    }
    
    override var userID: String {
        WitlyMadeUp.jonah.id
    }
}

/// Whom the user can remove and ban.
final class WitlyMadeUpPersonAdminScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personAdmin"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true)
    }
}

final class WitlyMadeUpPersonBannedScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personBanned"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true)
    }
    
    override var userID: String {
        WitlyMadeUpGroup.banned.id
    }
}

/// Without a name or a number.
final class WitlyMadeUpPersonUnknownScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personUnknown"
    }
    
    override var userID: String {
        WitlyMadeUpGroup.unknownID
    }
}

final class WitlyMadeUpPersonSelfScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personSelf"
    }
    
    override var userID: String {
        WitlyMadeUp.me.id
    }
}

/// Opened from the chat between the two.
final class WitlyMadeUpPersonBetweenTwoScreen: WitlyMadeUpPersonScreen {
    override class var name: String {
        "personBetweenTwo"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(chat: WitlyMadeUp.chats[0])
    }
}

// MARK: - The group

class WitlyMadeUpGroupRolesScreen: WitlyMadeUpPeopleAdminScreen {
    override class var name: String {
        "groupRoles"
    }
    
    override var page: AnyView {
        AnyView(group.roles)
    }
}

/// Of a group of Witly's own, from no other app.
final class WitlyMadeUpGroupRolesOwnScreen: WitlyMadeUpGroupRolesScreen {
    override class var name: String {
        "groupRolesOwn"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true, isFromAnotherApp: false)
    }
}

class WitlyMadeUpGroupDetailsScreen: WitlyMadeUpPeopleAdminScreen {
    override class var name: String {
        "groupDetails"
    }
    
    override var page: AnyView {
        AnyView(group.details)
    }
}

/// Without a description yet.
final class WitlyMadeUpGroupDetailsEmptyScreen: WitlyMadeUpGroupDetailsScreen {
    override class var name: String {
        "groupDetailsEmpty"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true, topic: nil)
    }
}

/// A channel has no picture. This one has no topic yet.
final class WitlyMadeUpGroupDetailsSlackScreen: WitlyMadeUpGroupDetailsScreen {
    override class var name: String {
        "groupDetailsSlack"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(chat: WitlyMadeUp.chats[5], isAdmin: true, topic: nil)
    }
}

class WitlyMadeUpJoinRequestsScreen: WitlyMadeUpPeopleAdminScreen {
    override class var name: String {
        "joinRequests"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true, isFromAnotherApp: false, hasRequests: true)
    }
    
    override var page: AnyView {
        AnyView(group.requests)
    }
}

final class WitlyMadeUpJoinRequestsEmptyScreen: WitlyMadeUpJoinRequestsScreen {
    override class var name: String {
        "joinRequestsEmpty"
    }
    
    override var group: WitlyMadeUpGroup {
        .init(isAdmin: true, isFromAnotherApp: false)
    }
}

// MARK: - In the app

/// The whole app on the info of the group, to open its people, roles, details and requests. Needs `WITLY_CHAT_INFO=1`.
final class WitlyMadeUpGroupAppScreen: WitlyMadeUpChatInfoAppScreen {
    override class var name: String {
        "groupApp"
    }
    
    override var route: AppRoute? {
        .roomDetails(roomID: WitlyMadeUp.chats[1].id)
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let group = WitlyMadeUpGroup(isAdmin: true, hasRequests: true)
        clientProxy.roomForIdentifierClosure = { id in
            id == group.chat.id ? .joined(group.roomProxy) : WitlyMadeUp.chats.first { $0.id == id }.map { .joined($0.roomProxy) }
        }
        clientProxy.directRoomForUserIDReturnValue = .success(nil)
        clientProxy.userIdentityForFallBackToServerReturnValue = .success(nil)
        return clientProxy
    }
}

// MARK: - What they are made of

/// Element's view models and Witly's own, for one invented group.
struct WitlyMadeUpGroup {
    static let invited = WitlyMadeUp.Person(name: "Noor")
    static let banned = WitlyMadeUp.Person(name: "Theo")
    /// A number that is kept for films and books.
    static let numberID = "@whatsapp_447700900142:example.com"
    static let unknownID = "@whatsapp_lid-1234:example.com"
    static let botID = "@whatsappbot:example.com"
    /// Who the page for inviting people suggests. In the app these are the people of the user's latest private chats, so nobody on Matrix.
    static let suggested: [UserProfile] = [
        .init(userID: WitlyMadeUp.priyaOnWhatsApp.id, displayName: WitlyMadeUp.priyaOnWhatsApp.name),
        .init(userID: numberID),
        .init(userID: unknownID),
        .init(userID: "@instagram_1001:example.com", displayName: "Robin Vale"),
        .init(userID: "@slack_t01-u1234:example.com", displayName: "Ines")
    ]
    
    let chat: WitlyMadeUp.Chat
    let roomProxy: JoinedRoomProxyMock
    let clientProxy: ClientProxyMock
    
    /// - Parameters:
    ///   - isAdmin: whether the user may change the group, which anyone can ask to join.
    ///   - isFromAnotherApp: whether it comes from the chat's app, and not from Witly itself.
    init(chat: WitlyMadeUp.Chat = WitlyMadeUp.chats[1], isAdmin: Bool = false, isFromAnotherApp: Bool = true, topic: String? = WitlyMadeUp.topic,
         hasRequests: Bool = false) {
        self.chat = chat
        
        let member = { (id: String, name: String?, membership: MembershipState, level: Int) -> RoomMemberProxyMock in
            let member = RoomMemberProxyMock(with: .init(userID: id, displayName: name, membership: membership, powerLevel: .init(value: level)))
            member.isServiceMember = id == Self.botID
            return member
        }
        var members = [member(WitlyMadeUp.me.id, WitlyMadeUp.me.name, .join, isAdmin ? 100 : 0)]
        // The bridges give an admin of a group 50.
        members += chat.people.enumerated().map { member($0.element.id, $0.element.name, .join, chat.isGroup && isFromAnotherApp && $0.offset == 0 ? 50 : 0) }
        if isFromAnotherApp {
            members.append(member(Self.botID, "WhatsApp bridge bot", .join, 100))
        }
        if chat.isGroup, isFromAnotherApp {
            members += [member(Self.numberID, nil, .join, 0), member(Self.unknownID, nil, .join, 0)]
        }
        if isAdmin {
            members += [member(Self.invited.id, Self.invited.name, .invite, 0), member(Self.banned.id, Self.banned.name, .ban, 0)]
        }
        
        let requests = hasRequests ? [
            KnockRequestProxyMock(.init(eventID: "$request-1", userID: "@ines:example.com", displayName: "Ines", timestamp: "18:20",
                                        reason: "Tess said I could have the box room until June. I bring a waffle iron.")),
            KnockRequestProxyMock(.init(eventID: "$request-2", userID: "@omar:example.com", timestamp: "17:02"))
        ] : []
        roomProxy = JoinedRoomProxyMock(.init(id: chat.id, name: chat.name, topic: chat.isGroup ? topic : nil, isDirect: !chat.isGroup, hasOngoingCall: false,
                                              members: members, heroes: chat.isGroup ? [] : [members[1]], knockRequestsState: .loaded(requests),
                                              ownUserID: WitlyMadeUp.me.id, joinRule: .knock))
        roomProxy.answerChatInfo()
        
        clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryForIdentifierClosure = { id in
            var summary = WitlyMadeUp.chats.first { $0.id == id }?.summary
            if !isFromAnotherApp, id == chat.id {
                summary?.platform = .unknown
            }
            return summary
        }
        clientProxy.directRoomForUserIDReturnValue = .success(nil)
        if isFromAnotherApp {
            // Only somebody who uses Witly or another Matrix app has one, and can be verified.
            clientProxy.userIdentityForFallBackToServerReturnValue = .success(nil)
        }
    }
    
    private var userSession: UserSessionMock {
        .init(.init(clientProxy: clientProxy))
    }
    
    func people(query: String = "") -> some View {
        let viewModel = RoomMembersListScreenViewModel(userSession: userSession, roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(),
                                                       analytics: AnalyticsServiceMock(.init()))
        return WitlyPeopleScreen(context: viewModel.context, ownUserID: roomProxy.ownUserID, query: query)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    func invite(chosen: [UserProfile] = []) -> some View {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.recentConversationCounterpartsReturnValue = Self.suggested
        let viewModel = InviteUsersScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), roomType: .existingRoom(roomProxy: roomProxy),
                                                   isSkippable: false, userDiscoveryService: UserDiscoveryServiceMock(),
                                                   userIndicatorController: UserIndicatorControllerMock())
        chosen.forEach { viewModel.context.send(viewAction: .toggleUser($0)) }
        return InviteUsersScreen(context: viewModel.context)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    func person(_ userID: String, userIndicatorController: UserIndicatorControllerProtocol = UserIndicatorControllerMock()) -> some View {
        let parameters = RoomMemberDetailsScreenCoordinatorParameters(userID: userID, roomProxy: roomProxy, userSession: userSession,
                                                                      analytics: AnalyticsServiceMock(.init()), userIndicatorController: userIndicatorController)
        let viewModel = RoomMemberDetailsScreenViewModel(userID: userID, roomProxy: roomProxy, userSession: parameters.userSession,
                                                         analytics: parameters.analytics, userIndicatorController: parameters.userIndicatorController)
        let model = WitlyPersonModel(parameters: parameters, links: .init(hasNews: { _ in true }, openInChat: { _ in }, openKnows: { _ in }),
                                     openChat: { _ in }, close: { })
        return WitlyPersonScreen(context: viewModel.context, model: model)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    var roles: some View {
        let viewModel = RoomRolesAndPermissionsScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(),
                                                               analytics: AnalyticsServiceMock(.init()))
        return WitlyGroupRolesScreen(context: viewModel.context, members: roomProxy.membersPublisher.value)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    var details: some View {
        let session = userSession
        let viewModel = RoomDetailsEditScreenViewModel(roomProxy: roomProxy, userSession: session,
                                                       mediaUploadingPreprocessor: MediaUploadingPreprocessor(userSettings: session.userSettings),
                                                       appMediator: AppMediatorMock(.init()), userIndicatorController: UserIndicatorControllerMock())
        return WitlyGroupDetailsScreen(context: viewModel.context, platform: chat.platform)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    /// Element's page with `WITLY_CHAT_INFO=0`.
    var requests: some View {
        let viewModel = KnockRequestsListScreenViewModel(roomProxy: roomProxy, mediaProvider: MediaProviderMock(.init()),
                                                         userIndicatorController: UserIndicatorControllerMock())
        let page = ProcessInfo.witlySetting("WITLY_CHAT_INFO") == "0" ? AnyView(KnockRequestsListScreen(context: viewModel.context))
            : AnyView(WitlyJoinRequestsScreen(context: viewModel.context))
        return page
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
}

// MARK: - Previews

/// Without snapshots, as the made-up data is not for the release build's previews.
struct WitlyGroupScreens_Previews: PreviewProvider {
    static var previews: some View {
        WitlyMadeUpPeopleAdminScreen().view.previewDisplayName("People")
        WitlyMadeUpPersonScreen().view.previewDisplayName("Person")
        WitlyMadeUpPersonGroupOnlyScreen().view.previewDisplayName("Without a private chat")
        WitlyMadeUpPersonGroupOnlySlackScreen().view.previewDisplayName("Without a private chat, Slack")
        WitlyMadeUpPersonAdminScreen().view.dynamicTypeSize(.accessibility5).previewDisplayName("Largest text")
        WitlyMadeUpGroupRolesScreen().view.previewDisplayName("Roles")
        WitlyMadeUpGroupDetailsScreen().view.previewDisplayName("Details")
        WitlyMadeUpJoinRequestsScreen().view.previewDisplayName("Requests")
        WitlyMadeUpJoinRequestsEmptyScreen().view.previewDisplayName("No requests")
    }
}
#endif
