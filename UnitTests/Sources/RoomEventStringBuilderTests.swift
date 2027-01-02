//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import MatrixRustSDK
import Testing

struct RoomEventStringBuilderTests {
    private let ownUserID: String
    private let stringBuilder: RoomEventStringBuilder
    
    init() {
        ownUserID = "@alice:matrix.org"
        let stateEventStringBuilder = RoomStateEventStringBuilder(userID: ownUserID)
        let attributedStringBuilder = AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock)
        
        stringBuilder = RoomEventStringBuilder(stateEventStringBuilder: stateEventStringBuilder,
                                               messageEventStringBuilder: RoomMessageEventStringBuilder(attributedStringBuilder: attributedStringBuilder,
                                                                                                        style: .senderPrefixed),
                                               shouldPrefixSenderName: true)
    }
    
    @Test
    func senderPrefix() {
        let ownMessageString = stringBuilder.buildAttributedString(for: makeMessageItem(senderID: ownUserID, senderDisplayName: "Alice"))
        #expect(ownMessageString?.string == "You: Hello, World!", "Your own messages should be prefixed with 'You'")
        
        let otherMessageString = stringBuilder.buildAttributedString(for: makeMessageItem(senderID: "@bob:matrix.org", senderDisplayName: "Bob"))
        #expect(otherMessageString?.string == "Bob: Hello, World!", "Everyone else's messages should be prefixed with their display name.")
        
        let ambiguousMessageString = stringBuilder.buildAttributedString(for: makeMessageItem(senderID: "@charlie:matrix.org",
                                                                                              senderDisplayName: "Charlie",
                                                                                              senderDisplayNameAmbiguous: true))
        #expect(ambiguousMessageString?.string == "Charlie (@charlie:matrix.org): Hello, World!",
                "Messages from senders with ambiguous display names should include their user ID in the prefix.")
        
        let ownEmoteString = stringBuilder.buildAttributedString(for: makeMessageItem(senderID: ownUserID,
                                                                                      senderDisplayName: "Alice",
                                                                                      type: .emote,
                                                                                      message: "laughs"))
        #expect(ownEmoteString?.string == "* Alice laughs", "Your own emotes shouldn't contain 'You'")
        
        let otherEmoteString = stringBuilder.buildAttributedString(for: makeMessageItem(senderID: "@bob:matrix.org",
                                                                                        senderDisplayName: "Bob",
                                                                                        type: .emote,
                                                                                        message: "sighs"))
        #expect(otherEmoteString?.string == "* Bob sighs", "Everyone else's emotes should contain their display name.")
        
        let ownPollString = stringBuilder.buildAttributedString(for: makePollItem(senderID: ownUserID, senderDisplayName: "Alice"))
        #expect(ownPollString?.string == "You: Poll: Which is better?", "Your own polls should be prefixed with 'You'")
        
        let otherPollString = stringBuilder.buildAttributedString(for: makePollItem(senderID: "@bob:matrix.org", senderDisplayName: "Bob"))
        #expect(otherPollString?.string == "Bob: Poll: Which is better?", "Everyone else's polls should be prefixed with their display name.")
    }
    
    @Test("A bridge's notice is said in Witly's words, and one line stands without a name before it")
    func bridgeNotices() {
        let stateEventStringBuilder = RoomStateEventStringBuilder(userID: WitlyMadeUp.me.id)
        let group = RoomEventStringBuilder(stateEventStringBuilder: stateEventStringBuilder, messageEventStringBuilder: stringBuilder.messageEventStringBuilder,
                                           shouldPrefixSenderName: true)
            .witlyPreviewBuilder(isDirect: false, platform: .instagram)
        func text(_ kind: String, from sender: WitlyMadeUp.Person, body: String = "", by builder: RoomEventStringBuilder) -> String? {
            guard case .event(let event) = WitlyMadeUp.notice(kind, id: "$notice", from: sender, body: body) else { return nil }
            return builder.buildAttributedString(for: event)?.string
        }
        let priya = WitlyMadeUp.priyaOnWhatsApp
        #expect(text("media_failed.photo", from: priya, by: group) == "Priya: Photo")
        #expect(text("media_failed.photo", from: priya, body: "our dog", by: group) == "Priya: our dog")
        #expect(text("media_failed.file", from: WitlyMadeUp.me, by: group) == "You: Attachment", "The room says which app it is")
        #expect(text("pinned", from: priya, by: group) == "Priya pinned a message in WhatsApp")
        #expect(text("album", from: priya, by: group) == nil)
        #expect(text("not_delivered", from: WitlyMadeUp.whatsAppBot, by: group) == nil)
        #expect(text("unsupported", from: priya, by: group.witlyPreviewBuilder(isDirect: true, platform: .whatsapp)) == "New message")
    }
    
    /// For the user of the made-up chats, as only people on their own server are from one of their bridges.
    private var madeUpPreviewBuilder: RoomEventStringBuilder {
        RoomEventStringBuilder(stateEventStringBuilder: .init(userID: WitlyMadeUp.me.id), messageEventStringBuilder: stringBuilder.messageEventStringBuilder,
                               shouldPrefixSenderName: true).witlyPreviewBuilder(isDirect: true, platform: .whatsapp)
    }
    
    @Test("A bridge's own sentence has the same preview as its kind, and what a person writes stays")
    func bridgeSentences() {
        let direct = madeUpPreviewBuilder
        func text(_ event: TimelineItemProxy) -> String? {
            guard case .event(let event) = event else { return nil }
            return direct.buildAttributedString(for: event)?.string
        }
        let priya = WitlyMadeUp.priyaOnWhatsApp
        let words = "Failed to bridge photo, please view it on the WhatsApp app"
        #expect(text(WitlyMadeUp.sentence(words, id: "$1", from: priya)) == "Photo")
        #expect(text(WitlyMadeUp.sentence(words + "\n\nour dog", id: "$2", from: priya)) == "our dog")
        #expect(text(WitlyMadeUp.sentence("Pinned a message", id: "$3", from: priya)) == "Priya pinned a message in WhatsApp")
        #expect(text(WitlyMadeUp.sentence("Sent an album with 2 images:", id: "$4", from: priya)) == nil)
        #expect(text(WitlyMadeUp.text(words, id: "$5", from: priya)) == words)
        #expect(text(WitlyMadeUp.sentence("Your security code with Priya changed.", id: "$6", from: priya)) == "Priya’s WhatsApp security code changed")
        #expect(text(WitlyMadeUp.call("Incoming voice call. Use the WhatsApp app to answer.", id: "$7", from: priya)) == "WhatsApp call")
        
        let bot = WitlyMadeUp.whatsAppBot
        #expect(text(WitlyMadeUp.sentence("⚠️ Your message was not bridged: not logged in", id: "$8", from: bot)) == "Message not sent")
        #expect(text(WitlyMadeUp.sentence("⚠️ Your message may not have been bridged: remote echo timed out", id: "$9", from: bot)) == "Message might not have sent")
        #expect(text(WitlyMadeUp.sentence("⚠️ Your reaction was not bridged: not logged in", id: "$10", from: bot)) == "Reaction not sent")
    }
    
    @Test("The preview of media that the phone didn't have any more says what it was, if that is known")
    func missingMedia() {
        let words = "Failed to bridge media after re-requesting it from your phone: media no longer available on phone"
        guard case .event(let event) = WitlyMadeUp.sentence(words, id: "$1", from: WitlyMadeUp.priyaOnWhatsApp) else { return }
        var direct = madeUpPreviewBuilder
        #expect(direct.buildAttributedString(for: event)?.string == "File")
        direct.witlyMedium = .photo
        #expect(direct.buildAttributedString(for: event)?.string == "Photo")
    }
    
    @Test
    func witlyDirectRoomPreviewHasNoSenderPrefixButGroupKeepsIt() {
        let bobMessage = makeMessageItem(senderID: "@bob:matrix.org", senderDisplayName: "Bob")
        let bobPoll = makePollItem(senderID: "@bob:matrix.org", senderDisplayName: "Bob")
        
        let directBuilder = stringBuilder.witlyPreviewBuilder(isDirect: true)
        #expect(directBuilder.buildAttributedString(for: bobMessage)?.string == "Hello, World!")
        #expect(directBuilder.buildAttributedString(for: makeMessageItem(senderID: ownUserID, senderDisplayName: "Alice"))?.string == "Hello, World!")
        #expect(directBuilder.buildAttributedString(for: bobPoll)?.string == "Poll: Which is better?")
        
        let groupBuilder = stringBuilder.witlyPreviewBuilder(isDirect: false)
        #expect(groupBuilder.buildAttributedString(for: bobMessage)?.string == "Bob: Hello, World!")
        #expect(groupBuilder.buildAttributedString(for: makeMessageItem(senderID: ownUserID, senderDisplayName: "Alice"))?.string == "You: Hello, World!")
        
        // A message that merely looks like a prefix is left alone: nothing is stripped from strings.
        let lookalike = makeMessageItem(senderID: "@bob:matrix.org", senderDisplayName: "Bob", message: "Note: bring snacks")
        #expect(directBuilder.buildAttributedString(for: lookalike)?.string == "Note: bring snacks")
    }
    
    @Test("The preview in the inbox leaves out what the chat doesn't show")
    func hiddenEvents() {
        let bob = TimelineItemSender(id: "@bob:matrix.org", displayName: "Bob")
        let alice = TimelineItemSender(id: ownUserID, displayName: "Alice")
        func membership(_ change: MembershipChange, of sender: TimelineItemSender) -> TimelineItemContent {
            .roomMembership(userId: sender.id, userDisplayName: sender.displayName, change: change, reason: nil)
        }
        
        #expect(stringBuilder.buildAttributedString(for: membership(.joined, of: alice), sender: alice, isOutgoing: true) == nil)
        #expect(stringBuilder.buildAttributedString(for: .state(stateKey: "", content: .roomCreate(federate: true)), sender: bob, isOutgoing: false) == nil)
        #expect(stringBuilder.buildAttributedString(for: membership(.left, of: bob), sender: bob, isOutgoing: false) != nil)
    }
    
    // MARK: - The bridge's bot
    
    @Test("What a bridge's bot writes stands in the inbox without a name, in a group and in a chat with one person", arguments: [false, true])
    func botHasNoName(isDirect: Bool) {
        let words = "Something the app has no words for"
        let text = TextMessageContent(body: words, formatted: nil)
        let notice = NoticeMessageContent(body: words, formatted: nil)
        let emote = EmoteMessageContent(body: words, formatted: nil)
        #expect(botPreview(message(.text(content: text)), isDirect: isDirect) == words)
        #expect(botPreview(message(.notice(content: notice)), isDirect: isDirect) == "Something new in WhatsApp", "The bridge's own words never show")
        #expect(botPreview(message(.emote(content: emote)), isDirect: isDirect) == words)
        let location = LiveLocationContent(isLive: true, ts: 0, description: nil, timeoutMs: 1000, assetType: .sender, locations: [])
        #expect(botPreview(msgLike(.liveLocation(content: location)), isDirect: isDirect) == L10n.commonSharedLiveLocation)
        #expect(botPreview(msgLike(.unableToDecrypt(msg: .unknown)), isDirect: isDirect) == L10n.commonWaitingForDecryptionKey)
        #expect(botPreview(.callInvite, isDirect: isDirect) == L10n.commonUnsupportedCall)
        #expect(botPreview(.failedToParseMessageLike(eventType: "m.room.message", error: ""), isDirect: isDirect) == L10n.commonUnsupportedEvent)
    }
    
    @Test("The bot has no name before the people of the chat are loaded either")
    func botWithoutProfile() {
        let text = message(.text(content: .init(body: "Hello", formatted: nil)))
        #expect(botPreview(text, name: nil) == "Hello")
        #expect(botPreview(text, id: "@whatsappbot-1a2b3c4d:example.com", name: nil) == "Hello")
    }
    
    @Test("A notice of the bot that matters is said in Witly's words without a name")
    func botNotices() {
        func sentence(_ words: String) -> TimelineItemContent {
            message(.notice(content: .init(body: words, formatted: nil)))
        }
        func kind(_ name: String) -> TimelineItemContent {
            message(.other(msgtype: WitlyNotice.typePrefix + name, body: ""))
        }
        #expect(botPreview(sentence("⚠️ Your message was not bridged: not logged in")) == "Message not sent")
        #expect(botPreview(sentence("An error occurred while processing an incoming message")) == "New message")
        #expect(botPreview(kind("media_failed.photo")) == "Photo")
        #expect(botPreview(kind("pinned")) == "A message was pinned in WhatsApp")
        #expect(botPreview(kind("unpinned")) == "A message was unpinned in WhatsApp")
        #expect(botPreview(kind("kept")) == "A message was kept")
        #expect(botPreview(kind("unkept")) == "A message is no longer kept")
        #expect(botPreview(kind("status_mention")) == "This chat was mentioned in a status")
    }
    
    @Test("What the chat doesn't show from the bot isn't the preview, and nor is what it changes about the chat")
    func botEventsWithoutPreview() {
        #expect(botPreview(msgLike(.redacted)) == nil)
        #expect(botPreview(message(.other(msgtype: "com.example.status", body: "connected"))) == nil)
        #expect(botPreview(.roomMembership(userId: WitlyMadeUp.priyaOnWhatsApp.id, userDisplayName: "Priya", change: .invited, reason: nil)) == nil,
                "One event doesn't say whether the chat is only being brought in")
        #expect(botPreview(.state(stateKey: "", content: .roomPinnedEvents(change: .added))) == nil)
        #expect(botPreview(.profileChange(displayName: "Bridge", prevDisplayName: "Bot", avatarUrl: nil, prevAvatarUrl: nil)) == nil)
    }
    
    @Test("Whom the bot took out of a group is the preview in the same words, but not in a chat with one person")
    func botRemovesSomebody() {
        let removal = TimelineItemContent.roomMembership(userId: WitlyMadeUp.priyaOnWhatsApp.id, userDisplayName: "Priya", change: .kicked, reason: nil)
        #expect(botPreview(removal) == "Priya is no longer in the group")
        #expect(botPreview(removal, isDirect: true) == nil)
    }
    
    @Test("A person who has a bot's name on another server keeps it, so that nobody can write without a name")
    func botNameOnAnotherServer() {
        let text = message(.text(content: .init(body: "Hello", formatted: nil)))
        #expect(botPreview(text, id: "@whatsappbot:elsewhere.com", name: "Bridge") == "Bridge: Hello")
        #expect(botPreview(text, id: WitlyMadeUp.priyaOnWhatsApp.id, name: "Priya") == "Priya: Hello")
    }
    
    // MARK: - Helpers
    
    private func botPreview(_ content: TimelineItemContent, id: String = WitlyMadeUp.whatsAppBot.id, name: String? = WitlyMadeUp.whatsAppBot.name,
                            isDirect: Bool = false) -> String? {
        RoomEventStringBuilder(stateEventStringBuilder: .init(userID: WitlyMadeUp.me.id), messageEventStringBuilder: stringBuilder.messageEventStringBuilder,
                               shouldPrefixSenderName: true)
            .witlyPreviewBuilder(isDirect: isDirect, platform: .whatsapp)
            .buildAttributedString(for: content, sender: .init(id: id, displayName: name), isOutgoing: false)?.string
    }
    
    private func message(_ type: MessageType) -> TimelineItemContent {
        msgLike(.message(content: .init(msgType: type, body: "", isEdited: false, mentions: nil)))
    }
    
    private func msgLike(_ kind: MsgLikeKind) -> TimelineItemContent {
        .msgLike(content: .init(kind: kind, inReplyTo: nil, threadRoot: nil, threadSummary: nil))
    }
    
    private enum MockMessageType { case textMessage, emote }
    
    private func makeMessageItem(senderID: String,
                                 senderDisplayName: String? = nil,
                                 senderDisplayNameAmbiguous: Bool = false,
                                 type: MockMessageType = .textMessage,
                                 message: String = "Hello, World!") -> EventTimelineItemProxy {
        let content = switch type {
        case .textMessage: makeTextContent(message: message)
        case .emote: makeEmoteContent(message: message)
        }
        
        return .init(item: .init(configuration: .init(eventID: "1234",
                                                      sender: senderID,
                                                      senderProfile: .ready(displayName: senderDisplayName,
                                                                            displayNameAmbiguous: senderDisplayNameAmbiguous,
                                                                            avatarUrl: nil,
                                                                            status: nil,
                                                                            call: nil),
                                                      isOwn: senderID == ownUserID,
                                                      content: .msgLike(content: .init(kind: .message(content: .init(msgType: content,
                                                                                                                     body: message,
                                                                                                                     isEdited: false,
                                                                                                                     mentions: nil)),
                                                                                       inReplyTo: nil,
                                                                                       threadRoot: nil,
                                                                                       threadSummary: nil)))),
                     uniqueID: .init("0"))
    }
    
    private func makeTextContent(message: String) -> MessageType {
        .text(content: .init(body: message, formatted: nil))
    }
    
    private func makeEmoteContent(message: String) -> MessageType {
        .emote(content: .init(body: message, formatted: nil))
    }
    
    private func makePollItem(senderID: String,
                              senderDisplayName: String? = nil,
                              senderDisplayNameAmbiguous: Bool = false,
                              question: String = "Which is better?") -> EventTimelineItemProxy {
        .init(item: .init(configuration: .init(eventID: "1234",
                                               sender: senderID,
                                               senderProfile: .ready(displayName: senderDisplayName,
                                                                     displayNameAmbiguous: senderDisplayNameAmbiguous,
                                                                     avatarUrl: nil,
                                                                     status: nil,
                                                                     call: nil),
                                               isOwn: senderID == ownUserID,
                                               content: .msgLike(content: .init(kind: .poll(question: question,
                                                                                            kind: .disclosed,
                                                                                            maxSelections: 1,
                                                                                            answers: [],
                                                                                            votes: [:],
                                                                                            endTime: nil,
                                                                                            hasBeenEdited: false),
                                                                                inReplyTo: nil,
                                                                                threadRoot: nil,
                                                                                threadSummary: nil)))),
              uniqueID: .init("0"))
    }
}
