//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

struct WitlyPersonNameTests {
    private let hidden = "@whatsapp_lid-1002:made.up"
    private let robin = "@whatsapp_447700900142:made.up"
    
    @Test("A person has a name or a number, but never an ID",
          arguments: [("@instagram_1001:made.up", "Robin Vale", "Robin Vale"),
                      // On Matrix the first part of the ID may be the name. From another app it is only the ID.
                      ("@robin:made.up", "robin", "robin"),
                      ("@robin:made.up", "@robin:made.up", nil),
                      ("@robin:made.up", nil, nil),
                      ("@instagram_1001:made.up", "instagram_1001", nil),
                      ("@messenger_1001:made.up", "messenger_1001", nil),
                      ("@slack_t1-u2:made.up", "slack_t1-u2", nil),
                      ("@whatsapp_447700900142:made.up", "  ", "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", "", "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", nil, "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", "whatsapp_447700900142", "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", "+447700900142", "+44 7700 900142"),
                      // WhatsApp hides the number: this is no number, and never shown.
                      ("@whatsapp_lid-1002:made.up", nil, nil),
                      ("@whatsapp_lid-1002:made.up", "", nil),
                      ("@whatsapp_lid-1002:made.up", "whatsapp_lid-1002", nil),
                      // It may show a part of the number.
                      ("@whatsapp_lid-1002:made.up", "+4∙∙∙∙∙∙42", "+4∙∙∙∙∙∙42"),
                      ("@instagram_17841400000:made.up", nil, nil),
                      // What a bridge calls somebody without a name. On Matrix it is a name.
                      ("@instagram_17841400000:made.up", "Unknown user", nil),
                      ("@messenger_1001:made.up", " Unknown user ", nil),
                      ("@robin:made.up", "Unknown user", "Unknown user"),
                      ("@instagram_1001:made.up", "Unknown user 2", "Unknown user 2"),
                      // What Witly calls them, when a name comes by again.
                      ("@instagram_1001:made.up", "Unknown person", nil),
                      ("@slack_t1-u2:made.up", "@slack_t1-u2:made.up", nil)] as [(String, String?, String?)])
    func rule(id: String, name: String?, expected: String?) {
        #expect(WitlyPersonName.known(name, of: id) == expected)
        #expect(WitlyPersonName.shown(name, of: id) == expected ?? "Unknown person")
        #expect(WitlyPersonName.shown(WitlyPersonName.shown(name, of: id), of: id) == expected ?? "Unknown person", "A second time changes nothing")
    }
    
    @Test("A number is no name, also with a part of it hidden", arguments: [
        ("Robin Vale", true), ("Robin 2", true), ("🙂", true), ("+44 7700 900142", false), ("+4∙∙∙∙∙∙42", false), ("4∙∙∙∙∙∙42", false),
        ("07700 900142", false), ("Unknown person", false), ("", false), (nil, false)
    ] as [(String?, Bool)])
    func isName(name: String?, expected: Bool) {
        #expect(WitlyPersonName.isName(name, of: hidden) == expected)
    }
    
    // MARK: - Where names come in
    
    @Test("Element's models hold the name that is shown for people from other apps, and leave those on Matrix as they are")
    func models() {
        for (id, name, expected) in [(hidden, nil, "Unknown person"), (hidden, "whatsapp_lid-1002", "Unknown person"), (robin, nil, "+44 7700 900142"),
                                     (robin, "Robin Vale", "Robin Vale"), ("@ines:made.up", nil, nil), ("@ines:made.up", "ines", "ines")] as [(String, String?, String?)] {
            #expect(TimelineItemSender(id: id, displayName: name).displayName == expected)
            #expect(TimelineItemSender(senderID: id, senderProfile: .pending).displayName == (id == "@ines:made.up" ? nil : WitlyPersonName.shown(nil, of: id)))
            #expect(RoomMemberProxy(member: member(id, name)).displayName == expected)
            #expect(UserProfile(rustRoomHero: .init(userId: id, displayName: name, avatarUrl: nil, status: nil, call: nil)).displayName == expected)
        }
        #expect(!UserProfile(userID: hidden).isVerified, "An ID that somebody typed isn't a person yet")
    }
    
    /// On Matrix anybody can take another person's name at any moment, and nothing else would show it.
    @Test("Of two people with the same name, only one on Matrix has the ID beside it",
          arguments: [("@whatsapp_447700900142:made.up", false), ("@instagram_1001:made.up", false), ("@messenger_1001:made.up", false),
                      ("@slack_t1-u2:made.up", false), ("@robin:made.up", true), ("@robin:elsewhere.made.up", true)])
    func sameName(id: String, showsID: Bool) {
        let shown = showsID ? "Robin (\(id))" : "Robin"
        let sender = TimelineItemSender(id: id, displayName: "Robin", isDisplayNameAmbiguous: true)
        #expect(sender.disambiguatedDisplayName == shown)
        #expect(sender.isDisplayNameAmbiguous == showsID, "A bubble shows the ID by this")
        #expect(RoomMemberProxy(member: member(id, "Robin", isAmbiguous: true)).disambiguatedDisplayName == shown)
        #expect(RoomMemberProxy(member: member(id, "Robin")).disambiguatedDisplayName == "Robin")
    }
    
    @Test("In a chat from another app nobody has an ID beside the name, not even the user or somebody on Matrix",
          arguments: [(WitlyPlatformIdentity.whatsapp, "Tess"), (.instagram, "Tess"), (.slack, "Tess"), (.unknown, "Tess (@tess:example.com)")])
    func sameNameInAChat(platform: WitlyPlatformIdentity, shown: String) throws {
        let profile = ProfileDetails.ready(displayName: "Tess", displayNameAmbiguous: true, avatarUrl: nil, status: nil, call: nil)
        let message = MessageContent(msgType: .text(content: .init(body: "hi", formatted: nil)), body: "hi", isEdited: false, mentions: nil)
        func event(_ content: TimelineItemContent, isOwn: Bool = false) -> TimelineItemProxy {
            .event(.init(item: .init(configuration: .init(eventID: "$1", sender: "@tess:example.com", senderProfile: profile, isOwn: isOwn, content: content)),
                         uniqueID: .init("1")))
        }
        let quoted = SentReply(.ready(content: .msgLike(content: .init(kind: .message(content: message), inReplyTo: nil, threadRoot: nil, threadSummary: nil)),
                                      sender: "@tess:example.com", senderProfile: profile, timestamp: 0, eventOrTransactionId: .eventId(eventId: "$0")))
        let reply = TimelineItemContent.msgLike(content: .init(kind: .message(content: message), inReplyTo: quoted, threadRoot: nil, threadSummary: nil))
        
        for isOwn in [false, true] {
            let row = try #require(WitlyMadeUp.rows(of: [event(reply, isOwn: isOwn)], in: platform).first as? TextRoomTimelineItem)
            #expect(row.sender.disambiguatedDisplayName == shown)
            #expect(row.sender.isDisplayNameAmbiguous == (platform == .unknown), "A bubble shows the ID by this")
            guard case .loaded(let sender, _, _) = row.properties.replyDetails else {
                Issue.record("The quote is there")
                return
            }
            #expect(sender.disambiguatedDisplayName == shown)
        }
        
        // The lines in the inbox, in the list of threads and of a pinned message.
        let sender = TimelineItemSender(senderID: "@tess:example.com", senderProfile: profile)
        let builder = RoomEventStringBuilder.pinnedEventStringBuilder(userID: "@me:example.com", permalinkBuilder: .mock)
            .witlyPreviewBuilder(isDirect: false, platform: platform)
        let renamed = TimelineItemContent.state(stateKey: "", content: .roomName(name: "Flat 4"))
        #expect(builder.buildAttributedString(for: renamed, sender: sender, isOutgoing: false)?.string == L10n.stateEventRoomNameChanged(shown, "Flat 4"))
        
        // What a search finds.
        var room = WitlyMadeUp.chats[0].summary
        room.platform = platform
        let result = SearchServiceResult(roomID: room.id, eventID: "$1", sender: sender, content: .message(.text(.init(body: "hi"))), timestamp: .mock)
        #expect(SearchScreenMessage(result, roomSummary: room, isOutgoing: false).senderName == shown)
    }
    
    @Test("A message of a bridge's bot that a search finds has no name before it")
    func foundMessageOfTheBot() {
        let bot = TimelineItemSender(id: WitlyMadeUp.whatsAppBot.id, displayName: WitlyMadeUp.whatsAppBot.name)
        let result = SearchServiceResult(roomID: "!room:example.com", eventID: "$1", sender: bot, content: .message(.text(.init(body: "hi"))), timestamp: .mock)
        #expect(SearchScreenMessage(result, roomSummary: nil, isOutgoing: false, isFromBot: true).preview == "hi")
    }
    
    @Test("A list has an ID under the name only between people on Matrix, and only if two have the same name", arguments: [
        .init(id: "@whatsapp_447700900142:made.up", name: "Robin", platform: .whatsapp, expected: ["Robin", nil, "+44 7700 900142"]),
        .init(id: "@whatsapp_447700900142:made.up", name: nil, platform: .whatsapp, expected: ["+44 7700 900142", nil, nil]),
        .init(id: "@whatsapp_lid-1002:made.up", name: "Robin", platform: .whatsapp, expected: ["Robin", nil, nil]),
        .init(id: "@instagram_1001:made.up", name: nil, platform: .instagram, expected: ["Unknown person", nil, nil]),
        .init(id: "@slack_t1-u2:made.up", name: "Robin", platform: .slack, expected: ["Robin", nil, nil]),
        .init(id: "@robin:made.up", name: "Robin", platform: .slack, expected: ["Robin", nil, nil]),
        .init(id: "@robin:made.up", name: nil, platform: .whatsapp, expected: ["Unknown person", nil, nil]),
        .init(id: "@instagram_1001:made.up", name: "Robin", platform: .unknown, expected: ["Robin", nil, nil]),
        // The number belongs to a chat from WhatsApp.
        .init(id: "@whatsapp_447700900142:made.up", name: "Robin", platform: .unknown, expected: ["Robin", nil, nil]),
        .init(id: "@whatsapp_447700900142:made.up", name: "Robin", platform: .slack, expected: ["Robin", nil, nil]),
        .init(id: "@robin:made.up", name: "Robin", platform: .unknown, expected: ["Robin", "@robin:made.up", "@robin:made.up"]),
        .init(id: "@robin:made.up", name: nil, platform: .unknown, expected: ["@robin:made.up", nil, nil])
    ] as [Listed])
    func listedPerson(_ listed: Listed) {
        let person = WitlyListedPerson(id: listed.id, name: listed.name, hasSameName: true, platform: listed.platform)
        #expect([person.name, person.address, person.distinction] == listed.expected, "The name, the line for who reacted, and the line after @")
        
        let only = WitlyListedPerson(id: listed.id, name: listed.name, hasSameName: false, platform: listed.platform)
        #expect(only.name == person.name)
        #expect(only.address == nil)
        #expect(only.distinction == nil)
    }
    
    @Test("Somebody whose entry hasn't loaded has a number or \"Unknown person\", and an ID only on Matrix once it is sure that there is no name", arguments: [
        .init(id: "@whatsapp_lid-1002:made.up", name: nil, platform: .whatsapp, expected: ["Unknown person", "Unknown person"]),
        .init(id: "@whatsapp_447700900142:made.up", name: nil, platform: .whatsapp, expected: ["+44 7700 900142", "+44 7700 900142"]),
        .init(id: "@robin:made.up", name: nil, platform: .slack, expected: ["Unknown person", "Unknown person"]),
        .init(id: "@instagram_1001:made.up", name: nil, platform: .unknown, expected: ["Unknown person", "Unknown person"]),
        .init(id: "@robin:made.up", name: nil, platform: .unknown, expected: ["Unknown person", "@robin:made.up"]),
        .init(id: "@robin:made.up", name: "Robin", platform: .unknown, expected: ["Robin", "Robin"])
    ] as [Listed])
    func inAnOpenChat(_ listed: Listed) {
        let names: [String?] = [false, true].map { WitlyPersonName.inChat(listed.name, of: listed.id, isLoaded: $0, platform: listed.platform) }
        #expect(names == listed.expected, "While it loads, and after")
    }
    
    @Test("A mention and VoiceOver's words for who has read a message have no ID while the people load, and then the name. Today's look keeps the ID")
    func whileThePeopleLoad() throws {
        let kofi = "@whatsapp_lid-1002:example.com"
        var state = try timeline(members: [], creators: ["@whatsappbot:example.com"]).state
        state.witlyHasNewLook = false
        #expect(state.witlyMention(of: kofi) == nil, "Element's own text")
        #expect(state.witlyReader(kofi) == kofi)
        
        state.witlyHasNewLook = true
        #expect(state.witlyMention(of: kofi) == "@Unknown person")
        #expect(state.witlyReader(kofi) == "Unknown person")
        #expect(state.witlyMention(of: "@me:example.com") == "@You")
        
        state.members[kofi] = .init(displayName: "Kofi", avatarURL: nil, status: .init())
        #expect(state.witlyMention(of: kofi) == "@Kofi")
        #expect(state.witlyReader(kofi) == "Kofi")
    }
    
    @Test("Somebody who isn't in a chat between people on Matrix keeps the ID in a mention, once everybody has loaded")
    func mentionOfSomebodyOutside() throws {
        let tess = RoomMemberProxyMock(with: .init(userID: "@tess:example.com", displayName: "Tess", membership: .join))
        var state = try timeline(members: [tess], creators: ["@tess:example.com"]).state
        state.witlyHasNewLook = true
        #expect(state.witlyKnowsEverybody)
        #expect(state.witlyMention(of: "@omar:example.com") == "@omar:example.com")
        
        state.witlyKnowsEverybody = false
        #expect(state.witlyMention(of: "@omar:example.com") == "@Unknown person")
    }
    
    @Test("The page of an invitation has no ID for somebody from another app, and keeps it for somebody on Matrix and in today's look", arguments: [
        ("@whatsapp_447700900142:made.up", true, false),
        ("@whatsapp_447700900142:made.up", false, true),
        ("@robin:made.up", true, true)
    ])
    func invitedBy(id: String, isNewLook: Bool, showsID: Bool) {
        let inviter = RoomMemberProxyMock(with: .init(userID: id, displayName: "Robin", membership: .join))
        var state = JoinRoomScreenViewState(roomID: "!flat:made.up")
        state.witlyHasNewLook = isNewLook
        state.mode = .invited(isDM: true)
        state.roomDetails = .init(name: nil, topic: nil, canonicalAlias: nil, avatar: nil, memberCount: nil, heroes: [], inviter: .init(member: inviter),
                                  isDirect: true, isSpace: false, childrenCount: nil, spaceVisibility: nil)
        #expect(state.title == "Robin")
        #expect(state.witlyInviterID == (showsID ? id : nil))
        #expect(state.subtitle == (showsID ? id : nil))
    }
    
    @Test("The banner for somebody who asks to join has the name alone in the new look, as the page behind it")
    func askingToJoin() {
        let ines = KnockRequestInfo(displayName: "Ines", avatarURL: nil, userID: "@ines:made.up", reason: nil, eventID: "$1")
        #expect(ines.witlyShownName(isNewLook: true) == "Ines")
        #expect(ines.witlyShownID(isNewLook: true) == nil)
        #expect(ines.witlyShownID(isNewLook: false) == "@ines:made.up")
        
        let omar = KnockRequestInfo(displayName: nil, avatarURL: nil, userID: "@omar:made.up", reason: nil, eventID: "$2")
        #expect(omar.witlyShownName(isNewLook: true) == "Unknown person")
        #expect(omar.witlyShownName(isNewLook: false) == "@omar:made.up")
        #expect(omar.witlyShownID(isNewLook: false) == nil)
    }
    
    @Test("A name in the text of a mention can't be read as HTML", arguments: [
        ("Tess", "Tess"), ("<b>Tess</b>", "bTess/b"), ("&lt;b&gt;", "& lt;b& gt;"), ("Tom & Jerry", "Tom & Jerry"), ("Tess\nVale", "Tess Vale"), ("<>", "Unknown person")
    ])
    func mentionText(name: String, text: String) {
        #expect(WitlyMentionText.text(name) == text)
    }
    
    @Test("A message with a mention by name can be edited in the plain field without losing the mention", arguments: [
        ("Tess is here, ask Tess", #"Tess is here, ask <a href="https://matrix.to/#/@tess:made.up">Tess</a>"#, "Tess is here, ask [Tess](https://matrix.to/#/@tess:made.up)"),
        ("R& D: Tess", #"R&amp; D: <a href="matrix:u/tess:made.up">Tess</a>"#, "R& D: [Tess](matrix:u/tess:made.up)"),
        ("[Tess](https://matrix.to/#/@tess:made.up)", #"<a href="https://matrix.to/#/@tess:made.up">Tess</a>"#, "[Tess](https://matrix.to/#/@tess:made.up)"),
        ("@tess:made.up", #"<a href="https://matrix.to/#/@tess:made.up">@tess:made.up</a>"#, "[@tess:made.up](https://matrix.to/#/@tess:made.up)"),
        ("Ask @ndrew", #"Ask <a href="https://matrix.to/#/@andrew:made.up">@ndrew</a>"#, "Ask [@ndrew](https://matrix.to/#/@andrew:made.up)"),
        ("Tess", #"<a href="https://made.up">Tess</a>"#, "Tess")
    ])
    func editedMention(plainText: String, html: String, expected: String) {
        #expect(WitlyMentionText.restoringMentions(in: plainText, from: html) == expected)
        #expect(WitlyMentionText.restoringMentions(in: plainText, from: nil) == plainText)
    }
    
    @Test("Only the ID of the link counts as an ID in the text of a mention", arguments: [
        ("@tess:made.up", "https://matrix.to/#/@tess:made.up", true), ("@tess:made.up", "https://matrix.to/#/%40tess%3Amade.up", true),
        ("@tess:made.up", "matrix:u/tess:made.up", true), ("@tess:made.up", "https://matrix.to/#/@tess:made.up.example", false),
        ("@ndrew", "https://matrix.to/#/@andrew:made.up", false), ("Tess", "https://matrix.to/#/@tess:made.up", false)
    ])
    func idInAMention(text: String, link: String, isID: Bool) throws {
        #expect(try WitlyMentionText.isID(text, in: #require(URL(string: link))) == isID)
    }
    
    @Test("VoiceOver says no ID for who a message or a quote is from, also on Matrix. Today's look keeps it", arguments: [
        .init(id: "@robin:made.up", name: nil, platform: .unknown, expected: ["Unknown person", "You", "@robin:made.up"]),
        .init(id: "@robin:made.up", name: "@robin:made.up", platform: .unknown, expected: ["Unknown person", "You", "@robin:made.up"]),
        .init(id: "@robin:made.up", name: "Robin", platform: .unknown, expected: ["Robin", "Robin", "Robin"]),
        .init(id: "@whatsapp_447700900142:made.up", name: nil, platform: .whatsapp, expected: ["+44 7700 900142", "+44 7700 900142", "@whatsapp_447700900142:made.up"])
    ] as [Listed])
    func spoken(_ listed: Listed) {
        let words: [String?] = [
            WitlyPersonName.spoken(listed.name, of: listed.id, isOwn: false, isNewLook: true),
            WitlyPersonName.spoken(listed.name, of: listed.id, isOwn: true, isNewLook: true),
            WitlyPersonName.spoken(listed.name, of: listed.id, isOwn: false, isNewLook: false)
        ]
        #expect(words == listed.expected, "Somebody else's, the user's own, and today's look")
    }
    
    @Test("The list of who reacted knows the app of the chat, and whose name somebody else has too")
    func membersOfTheTimeline() throws {
        let tess = RoomMemberProxyMock(with: .init(userID: "@tess:example.com", displayName: "Tess", isNameAmbiguous: true, membership: .join))
        let kofi = RoomMemberProxyMock(with: .init(userID: "@kofi:example.com", displayName: "Kofi", membership: .join))
        let viewModel = try timeline(members: [tess, kofi], creators: ["@slackbot:example.com"])
        #expect(viewModel.state.witlyPlatform == .slack)
        #expect(viewModel.state.members["@tess:example.com"]?.witlyHasSameName == true)
        #expect(viewModel.state.members["@kofi:example.com"]?.witlyHasSameName == false)
    }
    
    @Test("Somebody who leaves is called by the same rule")
    func memberWhoLeaves() {
        let text = RoomStateEventStringBuilder(userID: "@me:made.up").buildString(for: .left, reason: nil, memberUserID: hidden, memberDisplayName: "whatsapp_lid-1002",
                                                                                  sender: .init(id: hidden), isOutgoing: false)
        #expect(text == L10n.stateEventRoomLeave("Unknown person"))
    }
    
    // MARK: - Chats
    
    @Test("A chat with one person goes by that person, by the best name there is", arguments: [
        (nil, nil, "Unknown person"), ("whatsapp_lid-1002", nil, "Unknown person"), ("", "", "Unknown person"),
        ("whatsapp_lid-1002", "Robin Vale", "Robin Vale"), ("+447700900142", "Robin Vale", "Robin Vale"), ("+447700900142", nil, "+44 7700 900142"),
        ("Robin from work", "Robin Vale", "Robin from work")
    ] as [(String?, String?, String)])
    func directChat(rawName: String?, personName: String?, expected: String) {
        #expect(WitlyPersonName.chatName(rawName ?? "whatsapp_lid-1002", rawName: rawName, isDirect: true, people: [(hidden, personName)]) == expected)
    }
    
    @Test("A group without a name of its own is called after its people, and the rest of the words stay")
    func groupWithoutName() {
        let longer = "@whatsapp_lid-10021:made.up"
        let people = [(id: hidden, name: nil), (id: longer, name: nil), (id: robin, name: "+447700900142"), (id: "@ines:made.up", name: "Ines")] as [(id: String, name: String?)]
        #expect(WitlyPersonName.chatName("+447700900142, Ines, whatsapp_lid-1002, whatsapp_lid-10021, and 3 others", rawName: nil, isDirect: false, people: people)
            == "+44 7700 900142, Ines, Unknown person, Unknown person, and 3 others")
        #expect(WitlyPersonName.chatName(", ", rawName: "", isDirect: false, people: [(hidden, ""), (longer, "")]) == "Unknown person, Unknown person")
        #expect(WitlyPersonName.chatName("", rawName: nil, isDirect: false, people: [(hidden, "")]) == "Unknown person")
    }
    
    @Test("A name that somebody chose for a group stays, and so does a chat on Matrix")
    func chosenNames() {
        #expect(WitlyPersonName.chatName("Flat 4", rawName: "Flat 4", isDirect: false, people: [(hidden, nil)]) == "Flat 4")
        #expect(WitlyPersonName.chatName("ines", rawName: nil, isDirect: true, people: [("@ines:made.up", "ines")]) == "ines")
        #expect(WitlyPersonName.chatName(nil, rawName: nil, isDirect: false, people: []) == nil)
    }
    
    // MARK: - Helpers
    
    private func member(_ id: String, _ name: String?, isAmbiguous: Bool = false) -> RoomMember {
        RoomMember(userId: id, displayName: name, avatarUrl: nil, status: nil, call: nil, membership: .join, isNameAmbiguous: isAmbiguous,
                   powerLevel: .value(value: 0), isIgnored: false, suggestedRoleForPowerLevel: .user, membershipChangeReason: nil, isServiceMember: false)
    }
    
    private func timeline(members: [RoomMemberProxyMock], creators: [String]) throws -> TimelineViewModel {
        let roomProxy = JoinedRoomProxyMock(.init(name: "Flat 4", members: members, ownUserID: "@me:example.com"))
        try #require(roomProxy.infoPublisher.value as? RoomInfoProxyMock).creators = creators
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@me:example.com"))))
        return TimelineViewModel(roomProxy: roomProxy,
                                 timelineController: TimelineControllerMock(.init()),
                                 userSession: userSession,
                                 mediaPlayerProvider: MediaPlayerProviderMock(),
                                 userIndicatorController: UserIndicatorControllerMock(),
                                 appMediator: AppMediatorMock(.init()),
                                 analyticsService: AnalyticsServiceMock(.init()),
                                 emojiProvider: EmojiProvider(userSettings: .mock()),
                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
    }
    
    /// Somebody in a list, with the name, the line for who reacted, and the line after "@" if somebody else has the name too.
    nonisolated struct Listed {
        let id: String
        let name: String?
        let platform: WitlyPlatformIdentity
        let expected: [String?]
    }
}

/// What a made-up message quotes.
private final nonisolated class SentReply: InReplyToDetails, @unchecked Sendable {
    private let quoted: EmbeddedEventDetails
    
    init(_ quoted: EmbeddedEventDetails) {
        self.quoted = quoted
        super.init(noHandle: .init())
    }
    
    required init(unsafeFromHandle handle: UInt64) {
        fatalError("Only for made-up events")
    }
    
    override func eventId() -> String {
        "$0"
    }
    
    override func event() -> EmbeddedEventDetails {
        quoted
    }
}
