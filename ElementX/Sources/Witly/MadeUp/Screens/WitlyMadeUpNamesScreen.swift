//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI
import WysiwygComposer

/// A group from WhatsApp with people whose name isn't known, as the bridge gives them: by an ID, by a number, by a number that is
/// hidden in part, and two with the same name. Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new look.
final class WitlyMadeUpNamesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNamesView())
    }
}

/// The list of who reacted in the same group, among them two people with the same name, and the user.
final class WitlyMadeUpNamesReactionsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names-reactions"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNamesReactionsView())
    }
}

/// The list after "@" there. Of the two with the same name one has a number.
final class WitlyMadeUpNamesMentionScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names-mention"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNamesMentionView())
    }
}

/// The same group while its people are still loading: a message that mentions two of them, one with a number, and one who is typing.
final class WitlyMadeUpNamesLoadingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names-loading"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNamesLoadingView())
    }
}

/// Element's page of an invitation from somebody on WhatsApp. Start it with `WITLY_INBOX=1`.
final class WitlyMadeUpInvitedByScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names-invited"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { WitlyMadeUpInvitedByView() })
    }
}

/// The banner in a group of Witly's own for somebody who asks to join. Start it with `WITLY_CHAT_INFO=1`.
final class WitlyMadeUpJoinBannerScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-names-join"
    }
    
    override var view: AnyView {
        AnyView(VStack(spacing: 24) {
            banner([("@ines:example.com", "Ines")])
            banner([("@omar:example.com", nil)])
            banner([("@omar:example.com", nil), ("@ines:example.com", "Ines")])
            Spacer()
        })
    }
    
    private func banner(_ people: [(id: String, name: String?)]) -> some View {
        KnockRequestsBannerView(requests: people.map { .init(displayName: $0.name, avatarURL: nil, userID: $0.id, reason: nil, eventID: "$\($0.id)") },
                                onDismiss: { }, onAccept: { _ in }, onViewAll: { })
    }
}

private struct WitlyMadeUpNamesLoadingView: View {
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.namelessGroup, items: [WitlyMadeUp.messageWithMentions],
                                                  typing: [WitlyPersonName.inChat(nil, of: "@whatsapp_lid-1008:example.com", isLoaded: false, platform: .whatsapp)])
    
    var body: some View {
        chat.screen
    }
}

private struct WitlyMadeUpInvitedByView: View {
    @State private var viewModel: JoinRoomScreenViewModel
    
    init() {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomPreviewForIdentifierViaReturnValue = .success(RoomPreviewProxyMock.invited())
        let inviter = RoomMemberProxyMock(with: .init(userID: "@whatsapp_447700900001:example.com", displayName: "Tess", membership: .join))
        clientProxy.roomForIdentifierClosure = { _ in .invited(InvitedRoomProxyMock(.init(name: "Flat 4 (no drama)", inviter: inviter))) }
        _viewModel = State(initialValue: JoinRoomScreenViewModel(source: .generic(roomID: "!nameless:example.com", via: []),
                                                                 userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                 userIndicatorController: UserIndicatorControllerMock()))
    }
    
    var body: some View {
        JoinRoomScreen(context: viewModel.context)
    }
}

private struct WitlyMadeUpNamesReactionsView: View {
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.namelessGroup, items: [WitlyMadeUp.messageWithReactions])
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                // While the chat still slides in, nothing can be shown over it.
                try? await Task.sleep(for: .seconds(1))
                chat.showReactions(of: WitlyMadeUp.messageWithReactions.id, key: "👍")
            }
    }
}

private struct WitlyMadeUpNamesMentionView: View {
    @State private var chat: WitlyMadeUpOpenChat
    @State private var suggestions: CompletionSuggestionService
    
    init() {
        let roomProxy = WitlyMadeUp.namelessGroup.roomProxy
        let suggestions = CompletionSuggestionService(roomProxy: roomProxy, roomListPublisher: Just([]).eraseToAnyPublisher())
        let composer = ComposerToolbarViewModel(roomProxy: roomProxy,
                                                wysiwygViewModel: WysiwygComposerViewModel(),
                                                completionSuggestionService: suggestions,
                                                mediaProvider: MediaProviderMock(.init()),
                                                mentionDisplayHelper: ComposerMentionDisplayHelper.mock,
                                                userSettings: .mock(),
                                                analyticsService: AnalyticsServiceMock(.init()),
                                                composerDraftService: ComposerDraftServiceMock(.init()))
        composer.state.bindings.plainComposerText = NSAttributedString(string: "@")
        _suggestions = State(initialValue: suggestions)
        _chat = State(initialValue: WitlyMadeUpOpenChat(WitlyMadeUp.namelessGroup, items: WitlyMadeUp.messagesOfTheNameless, composer: composer))
    }
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                suggestions.setSuggestionTrigger(.init(type: .user, text: "", range: .init(location: 0, length: 1)))
            }
    }
}

private struct WitlyMadeUpNamesView: View {
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[1], items: WitlyMadeUp.messagesOfTheNameless)
    
    var body: some View {
        chat.screen
    }
}

private extension WitlyMadeUp {
    static let namelessGroup = Chat(id: "!nameless:example.com", name: "Flat 4 (no drama)", platform: .whatsapp,
                                    people: [.init(name: "Tess", id: "@whatsapp_447700900001:example.com"),
                                             .init(name: "Tess", id: "@whatsapp_lid-1004:example.com"),
                                             .init(name: "+447700900142", id: "@whatsapp_447700900142:example.com"),
                                             .init(name: "whatsapp_lid-1002", id: "@whatsapp_lid-1002:example.com")],
                                    messages: [])
    
    static var messageWithReactions: RoomTimelineItemProtocol {
        let senders = ([me] + namelessGroup.people).map { ReactionSender(id: $0.id, timestamp: Message(id: "", sender: nil, text: "", time: "18:20").date) }
        return TextRoomTimelineItem(id: .event(uniqueID: .init("reactions"), eventOrTransactionID: .eventID("$reactions")),
                                    timestamp: Message(id: "", sender: nil, text: "", time: "18:19").date,
                                    isOutgoing: true, isEditable: false, canBeRepliedTo: true, sender: .init(id: me.id, displayName: me.name),
                                    content: .init(body: "hot water is back"),
                                    properties: .init(reactions: [.init(accountOwnerID: me.id, key: "👍", senders: senders)]))
    }
    
    static var messageWithMentions: RoomTimelineItemProtocol {
        let builder = AttributedStringBuilder(cacheKey: "madeUpNames", mentionBuilder: MentionBuilder(), permalinkBuilder: .mock)
        let mention = { (id: String) in "<a href=\"https://matrix.to/#/\(id)\">\(id)</a>" }
        let text = builder.fromHTML("\(mention("@whatsapp_lid-1009:example.com")) and \(mention("@whatsapp_447700900009:example.com")), whose bike is in the hall?")
        return TextRoomTimelineItem(id: .event(uniqueID: .init("mentions"), eventOrTransactionID: .eventID("$mentions")),
                                    timestamp: Message(id: "", sender: nil, text: "", time: "18:19").date,
                                    isOutgoing: false, isEditable: false, canBeRepliedTo: true,
                                    sender: .init(id: "@whatsapp_447700900001:example.com", displayName: "Tess"),
                                    content: .init(body: "whose bike is in the hall?", formattedBody: text))
    }
    
    static var messagesOfTheNameless: [RoomTimelineItemProtocol] {
        [
            SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init("today")), timestamp: .now),
            message(1, .init(id: "@whatsapp_447700900001:example.com", displayName: "Tess", isDisplayNameAmbiguous: true), "bins are out", "18:02"),
            message(2, .init(id: "@whatsapp_447700900002:example.com", displayName: "Tess", isDisplayNameAmbiguous: true), "the other tess here, hi", "18:03"),
            message(3, .init(id: "@whatsapp_447700900142:example.com", displayName: "+447700900142"), "new number, it's kofi", "18:10"),
            message(4, .init(id: "@whatsapp_lid-1001:example.com", displayName: "+4∙∙∙∙∙∙42"), "is there parking?", "18:12"),
            message(5, .init(id: "@whatsapp_lid-1002:example.com", displayName: "whatsapp_lid-1002"), "round the back", "18:14"),
            message(6, .init(id: "@whatsapp_lid-1003:example.com"), "thanks", "18:15")
        ]
    }
    
    private static func message(_ number: Int, _ sender: TimelineItemSender, _ text: String, _ time: String) -> RoomTimelineItemProtocol {
        TextRoomTimelineItem(id: .event(uniqueID: .init("names-\(number)"), eventOrTransactionID: .eventID("$names-\(number)")),
                             timestamp: Message(id: "", sender: nil, text: "", time: time).date,
                             isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: sender, content: .init(body: text))
    }
}
#endif
