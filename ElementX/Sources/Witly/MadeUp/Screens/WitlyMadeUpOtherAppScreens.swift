//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

// MARK: - Chat info

/// Of a chat between two whose app isn't on the phone. With the app it is `chatInfo`.
final class WitlyMadeUpChatInfoNoAppScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoNoApp"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, opener: WitlyMadeUp.appOpener(installed: []))
    }
}

/// The same for a group. With the app it is `chatInfoGroup`.
final class WitlyMadeUpChatInfoGroupNoAppScreen: WitlyMadeUpChatInfoGroupScreen {
    override class var name: String {
        "chatInfoGroupNoApp"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, isAdmin: true, opener: WitlyMadeUp.appOpener(installed: []))
    }
}

final class WitlyMadeUpChatInfoInstagramScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoInstagram"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[2]
    }
}

final class WitlyMadeUpChatInfoSlackScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoSlack"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[5]
    }
}

// MARK: - The page of a person

/// Element's page of somebody in a group, with whom there is a chat too. Start it with `WITLY_CHAT_INFO=1`: without it the
/// page has today's buttons to call.
final class WitlyMadeUpPersonInGroupScreen: WitlyMadeUpScreen {
    override class var name: String {
        "personInGroup"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { WitlyMadeUpPersonInGroupView() })
    }
}

/// Element's page of somebody who was found by their profile. Start it with `WITLY_CHAT_INFO=1` too.
final class WitlyMadeUpPersonProfileScreen: WitlyMadeUpScreen {
    override class var name: String {
        "personProfile"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { WitlyMadeUpPersonView() })
    }
}

private struct WitlyMadeUpPersonInGroupView: View {
    @State private var viewModel = WitlyMadeUp.personInGroup
    
    var body: some View {
        RoomMemberDetailsScreen(context: viewModel.context)
    }
}

private struct WitlyMadeUpPersonView: View {
    @State private var viewModel = UserProfileScreenViewModel(userID: WitlyMadeUp.priyaOnWhatsApp.id,
                                                              isPresentedModally: false,
                                                              userSession: WitlyMadeUp.sessionWithPriya,
                                                              analytics: AnalyticsServiceMock(.init()),
                                                              userIndicatorController: UserIndicatorControllerMock())
    
    var body: some View {
        UserProfileScreen(context: viewModel.context)
    }
}

extension WitlyMadeUp {
    /// Priya with an ID as WhatsApp's bridge gives it, for pages that go by the ID: with the usual one she uses Matrix and can be verified.
    static let priyaOnWhatsApp = Person(name: priya.name, id: "@whatsapp_447700900123:example.com")
    
    static var personInGroup: RoomMemberDetailsScreenViewModel {
        let group = chats[1]
        let people = group.people.map { $0 == priya ? priyaOnWhatsApp : $0 }
        let chat = Chat(id: group.id, name: group.name, platform: group.platform, people: people, messages: group.messages)
        return .init(userID: priyaOnWhatsApp.id, roomProxy: chat.roomProxy, userSession: sessionWithPriya, analytics: AnalyticsServiceMock(.init()),
                     userIndicatorController: UserIndicatorControllerMock())
    }
    
    /// Knows that the first chat is the one with Priya.
    static var sessionWithPriya: UserSessionMock {
        let clientProxy = clientProxy
        clientProxy.profileForClosure = { userID in .success(.init(userID: userID, displayName: priya.name)) }
        clientProxy.directRoomForUserIDReturnValue = .success(chats[0].id)
        clientProxy.roomSummaryForIdentifierClosure = { id in chats.first { $0.id == id }?.summary }
        return UserSessionMock(.init(clientProxy: clientProxy))
    }
}

// MARK: - A running call

/// A chat in which a call runs, so that its top bar has "Join". `WITLY_CHAT=group` is a group. With `WITLY_LOOK=1` and
/// `WITLY_IDEA_CARD=1` it has the redesign's top bar, and without them today's.
final class WitlyMadeUpChatCallScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-call"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpChatCallView(chat: WitlyMadeUp.chats[ProcessInfo.witlySetting("WITLY_CHAT") == "group" ? 1 : 0]))
    }
}

private struct WitlyMadeUpChatCallView: View {
    @State private var openChat: WitlyMadeUpOpenChat
    
    init(chat: WitlyMadeUp.Chat) {
        _openChat = State(initialValue: WitlyMadeUpOpenChat(chat, hasCall: true))
    }
    
    var body: some View {
        openChat.screen
    }
}
#endif
