//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

/// The people of a group and the page of one of them. Every person and chat is invented.
struct WitlyGroupTests {
    private let priya = WitlyMadeUp.priya
    private let priyasChat = WitlyMadeUp.chats[0]
    private let group = WitlyMadeUp.chats[1]
    
    private var flow: RoomMembersFlowCoordinator!
    private var stack: NavigationStackCoordinator!
    private var stateMachineFactory: PublishedStateMachineFactory!
    
    // MARK: - Witly in the chat between the two
    
    @Test("Somebody from a group with a private chat leads to that chat, and not to the group")
    func privateChat() {
        let person = makePerson(priya.id, chats: [known(group), known(priyasChat)])
        #expect(person.witly == .privateChat(roomID: priyasChat.id))
        #expect(person.witly.privateRoomID == priyasChat.id)
    }
    
    @Test("Somebody from a group without a private chat leads to Witly in the group, and to no other chat", arguments: [nil, "!flatnodrama:example.com", "!gone:example.com"])
    func noPrivateChat(elementsRoomID: String?) {
        // Priya's chat is somebody else's. Neither the group nor a chat that is gone counts, if Element names it.
        #expect(group.id == "!flatnodrama:example.com")
        let madeUp = WitlyMadeUpGroup()
        madeUp.clientProxy.directRoomForUserIDReturnValue = .success(elementsRoomID)
        let person = makePerson(WitlyMadeUp.jonah.id, in: madeUp, chats: [known(group), known(priyasChat)])
        #expect(person.witly == .groupOnly(roomID: group.id))
        #expect(person.witly.privateRoomID == nil)
    }
    
    @Test("In a group of WhatsApp or Instagram the page neither says that there is no private chat nor leads to Witly in the group; elsewhere it does both", arguments: [
        (WitlyPlatformIdentity.whatsapp, "@whatsapp_447700900142:example.com", false), (.whatsapp, "@whatsapp_lid-1234:example.com", false),
        (.whatsapp, "@jonah:example.com", false), (.instagram, "@instagram_1234:example.com", false), (.instagram, "@jonah:example.com", false), (.slack, "@slack_t01-u1234:example.com", true),
        (.unknown, "@jonah:example.com", true)
    ])
    func noPrivateChatFound(platform: WitlyPlatformIdentity, userID: String, showsLineAndLink: Bool) {
        let person = makePerson(userID, in: makeGroup(platform: platform), chats: [known(group), known(priyasChat)])
        #expect(person.platform == platform)
        #expect(person.witly == .groupOnly(roomID: group.id))
        #expect(person.canRuleOutPrivateChat == showsLineAndLink)
    }
    
    @Test("While it isn't known that a group is from WhatsApp or Instagram, the ID of the person gives it away", arguments: [
        "@whatsapp_447700900142:example.com", "@whatsapp_lid-1234:example.com", "@instagram_1234:example.com"
    ])
    func noPrivateChatFoundWithoutPlatform(userID: String) {
        let person = makePerson(userID, in: makeGroup(platform: .unknown), chats: [known(group)])
        #expect(person.platform == .unknown)
        #expect(person.witly == .groupOnly(roomID: group.id))
        #expect(!person.canRuleOutPrivateChat)
    }
    
    @Test("A private chat that is found in a group of WhatsApp counts, whichever ID the group lists", arguments: [
        "@whatsapp_447700900142:example.com", "@whatsapp_lid-1234:example.com"
    ])
    func privateChatOnWhatsApp(userID: String) {
        let chat = known("!found:example.com", contactID: userID)
        let person = makePerson(userID, in: makeGroup(platform: .whatsapp), chats: [known(group), chat])
        #expect(person.witly == .privateChat(roomID: chat.id))
    }
    
    @Test("Of two private chats with the same person the most recent counts, and it stays the same while the page is open")
    func twoPrivateChats() {
        let older = known("!priya-old:example.com", contactID: priya.id)
        let directory = ChangingDirectory(chats: [known(group), known(priyasChat), older])
        let madeUp = WitlyMadeUpGroup()
        madeUp.clientProxy.directRoomForUserIDReturnValue = .success(older.id)
        let person = makePerson(priya.id, in: madeUp, directory: directory)
        #expect(person.witly == .privateChat(roomID: priyasChat.id), "Element would open the older one")
        
        directory.chats = [older, known(group), known(priyasChat)]
        person.appeared()
        #expect(person.witly == .privateChat(roomID: priyasChat.id), "A new message in the other chat moves nothing")
        #expect(makePerson(priya.id, in: madeUp, directory: directory).witly == .privateChat(roomID: older.id), "The page opened anew does")
    }
    
    @Test("A private chat that was just started is found when the page is in front again")
    func startedPrivateChat() {
        let directory = ChangingDirectory(chats: [known(group)])
        let person = makePerson(WitlyMadeUp.jonah.id, directory: directory)
        #expect(person.witly == .groupOnly(roomID: group.id))
        
        directory.chats.insert(known("!jonah:example.com", contactID: WitlyMadeUp.jonah.id), at: 0)
        person.appeared()
        #expect(person.witly == .privateChat(roomID: "!jonah:example.com"))
    }
    
    @Test("A private chat that the directory doesn't know by its person is found through Element")
    func privateChatFromElement() {
        let unnamed = known("!priya-new:example.com", contactID: nil)
        let madeUp = WitlyMadeUpGroup()
        let person = makePerson(priya.id, in: madeUp, chats: [known(group), unnamed])
        #expect(person.witly == .groupOnly(roomID: group.id))
        
        madeUp.clientProxy.directRoomForUserIDReturnValue = .success(unnamed.id)
        person.appeared()
        #expect(person.witly == .privateChat(roomID: unnamed.id))
    }
    
    @Test("Somebody opened from the chat between the two leads to that very chat, also if there is a more recent one")
    func chatBetweenTheTwo() {
        let newer = known("!priya-new:example.com", contactID: priya.id)
        let person = makePerson(priya.id, in: .init(chat: priyasChat), chats: [newer, known(priyasChat)])
        #expect(person.witly == .thisChat(roomID: priyasChat.id))
        #expect(person.isBetweenTwo, "Message would lead back to the chat")
        #expect(!makePerson(priya.id).isBetweenTwo)
    }
    
    @Test("The app's own directory knows whose chat is whose")
    func appsDirectory() {
        #expect(makePerson(priya.id).witly == .privateChat(roomID: priyasChat.id))
        #expect(makePerson(WitlyMadeUp.kofi.id).witly == .privateChat(roomID: WitlyMadeUp.chats[2].id))
        #expect(makePerson(WitlyMadeUp.jonah.id).witly == .groupOnly(roomID: group.id))
    }
    
    // MARK: - The app that the person is from
    
    @Test("A person's page opens the app that they are from, also from the chat between the two", arguments: [
        (WitlyPlatformIdentity.whatsapp, "Open WhatsApp", "Opens WhatsApp, not this chat."), (.instagram, "Open Instagram", "Opens Instagram, not this chat."),
        (.slack, "Open Slack", "Opens Slack, not this chat.")
    ])
    func opensTheApp(platform: WitlyPlatformIdentity, title: String, note: String) throws {
        let opener = WitlyMadeUp.appOpener(installed: [platform])
        let otherApp = try #require(makePerson(priya.id, in: makeGroup(platform: platform), opener: opener).otherApp)
        #expect(otherApp.title == title)
        #expect(otherApp.note == note)
        
        let between = makePerson(priya.id, in: makeGroup(platform: platform, chat: priyasChat), opener: opener)
        #expect(between.isBetweenTwo)
        #expect(between.otherApp?.title == title)
    }
    
    @Test("Without the app on the phone, or in a group of Witly's own, there is nothing to open")
    func opensNoApp() {
        let others = WitlyMadeUp.appOpener(installed: [.instagram, .slack])
        #expect(makePerson(priya.id, in: makeGroup(platform: .whatsapp), opener: others).otherApp == nil)
        let all = WitlyMadeUp.appOpener(installed: Set(WitlyPlatformIdentity.selectable))
        #expect(makePerson(priya.id, in: makeGroup(platform: .unknown), opener: all).otherApp == nil)
    }
    
    // MARK: - Removing and banning
    
    @Test("Removing asks today's question, removes only after the yes, and then closes the page")
    func remove() async throws {
        let group = WitlyMadeUpGroup(isAdmin: true)
        let closed = PassthroughSubject<Void, Never>()
        let person = makePerson(priya.id, in: group) { closed.send() }
        #expect(person.manage == nil)
        try await person.loadManage(details(priya.id, in: group))
        let manage = try #require(person.manage)
        #expect(manage.state.witlyCanRemove)
        #expect(manage.state.witlyCanBan)
        #expect(!manage.state.witlyCanUnban)
        
        manage.context.send(viewAction: .kick)
        let question = try #require(manage.state.bindings.alertInfo)
        #expect(question.title == "Are you sure you want to remove this member?")
        #expect(question.message == "They will be able to join this chat again if invited.")
        #expect(question.secondaryButton?.title == "Remove")
        #expect(question.secondaryButton?.role == nil)
        #expect(question.witlyRed.secondaryButton?.role == .destructive)
        #expect(question.witlyRed.primaryButton.role == .cancel)
        #expect(!group.roomProxy.kickUserReasonCalled)
        
        let deferred = deferFulfillment(closed) { true }
        question.secondaryButton?.action?()
        try await deferred.fulfill()
        #expect(group.roomProxy.kickUserReasonReceivedArguments?.userID == priya.id)
        #expect(!group.roomProxy.banUserReasonCalled)
    }
    
    @Test("Banning asks today's question, and a ban that failed leaves the page open")
    func banFailure() async throws {
        let group = WitlyMadeUpGroup(isAdmin: true)
        group.roomProxy.banUserReasonReturnValue = .failure(.eventNotFound)
        let closed = PassthroughSubject<Void, Never>()
        let person = makePerson(priya.id, in: group) { closed.send() }
        try await person.loadManage(details(priya.id, in: group))
        let manage = try #require(person.manage)
        
        manage.context.send(viewAction: .ban)
        let question = try #require(manage.state.bindings.alertInfo)
        #expect(question.title == "Are you sure you want to ban this member?")
        #expect(question.message == "They won’t be able to join again if invited.")
        #expect(question.secondaryButton?.title == "Ban")
        #expect(!group.roomProxy.banUserReasonCalled)
        
        let deferred = deferFailure(closed, timeout: .milliseconds(500), message: "The page closed") { true }
        question.secondaryButton?.action?()
        try await deferred.fulfill()
        #expect(group.roomProxy.banUserReasonReceivedArguments?.userID == priya.id)
    }
    
    @Test("Somebody banned can only be unbanned")
    func banned() async throws {
        let group = WitlyMadeUpGroup(isAdmin: true)
        let person = makePerson(WitlyMadeUpGroup.banned.id, in: group)
        try await person.loadManage(details(WitlyMadeUpGroup.banned.id, in: group))
        let state = try #require(person.manage).state
        #expect(state.witlyCanUnban)
        #expect(!state.witlyCanRemove)
        #expect(!state.witlyCanBan)
    }
    
    @Test("Neither removing nor banning is offered without the permission, for oneself, or between two")
    func nothingToManage() async throws {
        let member = WitlyMadeUpGroup()
        let priyaForMember = makePerson(priya.id, in: member)
        try await priyaForMember.loadManage(details(priya.id, in: member))
        let state = try #require(priyaForMember.manage).state
        #expect(!state.witlyCanRemove)
        #expect(!state.witlyCanBan)
        #expect(!state.witlyCanUnban)
        
        let admin = WitlyMadeUpGroup(isAdmin: true)
        let myself = makePerson(WitlyMadeUp.me.id, in: admin)
        try await myself.loadManage(details(WitlyMadeUp.me.id, in: admin))
        #expect(myself.manage == nil)
        
        let betweenTwo = WitlyMadeUpGroup(chat: priyasChat, isAdmin: true)
        let priyaBetweenTwo = makePerson(priya.id, in: betweenTwo)
        try await priyaBetweenTwo.loadManage(details(priya.id, in: betweenTwo))
        #expect(priyaBetweenTwo.manage == nil)
    }
    
    // MARK: - The people of a group
    
    @Test("People go by their name, else by their number, and never by an ID")
    func names() {
        let people = makeList().joined
        #expect(people.map(\.witlyName) == ["Sam", "Tess", "Jonah", "Kofi", "Leila", "Maya", "Priya", "+44 7700 900142", "Unknown person"])
        // An ID can also be where the name should be.
        #expect(UserProfile(userID: "@ines:example.com", displayName: "@ines:example.com").witlyName == "Unknown person")
        #expect(UserProfile(userID: "@ines:example.com", displayName: " ").witlyName == "Unknown person")
        #expect(UserProfile(userID: "@instagram_1001:example.com", displayName: "Unknown user").witlyName == "Unknown person")
        #expect(KnockRequestProxyMock(.init(eventID: "$1", userID: "@ines:example.com")).witlyName == "Unknown person")
    }
    
    @Test("Who sent a photo or file goes by the name alone, else by the number, and never by an ID",
          arguments: [("@whatsapp_447700900142:example.com", "Maya", "Maya"), ("@whatsapp_447700900142:example.com", nil, "+44 7700 900142"),
                      ("@instagram_1001:example.com", "Unknown user", "Unknown person"), ("@ines:example.com", nil, "Unknown person")] as [(String, String?, String)])
    func nameOfASender(id: String, displayName: String?, shown: String) {
        // Element puts the ID beside a name that two people have.
        for isAmbiguous in [false, true] {
            #expect(TimelineItemSender(id: id, displayName: displayName, isDisplayNameAmbiguous: isAmbiguous).witlyName == shown)
        }
    }
    
    @Test("Only a name gives a letter for the picture; a number and somebody unknown get the sign for a person", arguments: [
        ("Priya", "@priya:example.com", true), ("Unknown", "@instagram_1001:example.com", true),
        ("+44 7700 900142", "@whatsapp_447700900142:example.com", false), ("Unknown person", "@ines:example.com", false),
        ("Unknown user", "@instagram_1001:example.com", false), ("Unknown user", "@ines:example.com", true)
    ])
    func pictureWithoutName(name: String, userID: String, hasLetter: Bool) {
        #expect(WitlyPersonPicture.hasLetter(name, of: userID) == hasLetter)
    }
    
    @Test("In the new look every picture of somebody without a name is the sign for a person, and today's app keeps the letter")
    func pictureOfTheNameless() {
        let nameless = "@instagram_1001:example.com"
        #expect(WitlyNamelessPicture.stands(for: "Unknown user", of: nameless, showsLook: true))
        #expect(WitlyNamelessPicture.stands(for: "Unknown user", of: "@messenger_1001:example.com", showsLook: true))
        #expect(!WitlyNamelessPicture.stands(for: "Unknown user", of: nameless, showsLook: false))
        // Element's models say so in place of the bridge's words.
        #expect(WitlyNamelessPicture.stands(for: "Unknown person", of: nameless, showsLook: true))
        for number in ["+44 7700 900142", "+4∙∙∙∙∙∙42"] {
            #expect(WitlyNamelessPicture.stands(for: number, of: "@whatsapp_447700900142:example.com", showsLook: true), "As in the list of people")
            #expect(!WitlyNamelessPicture.stands(for: number, of: "@whatsapp_447700900142:example.com", showsLook: false))
        }
        // Also once the bridge has learned the name.
        #expect(!WitlyNamelessPicture.stands(for: "Priya", of: nameless, showsLook: true))
        #expect(!WitlyNamelessPicture.stands(for: nil, of: nameless, showsLook: true))
        // Somebody on Matrix who asks to join.
        #expect(WitlyNamelessPicture.stands(for: "Unknown person", of: "@omar:example.com", showsLook: true))
        #expect(!WitlyNamelessPicture.stands(for: "Unknown person", of: "!chat:example.com", showsLook: true))
    }
    
    @Test("A picture goes by the name beside it where people are invited, and today's app keeps its own")
    func pictureOfTheInvited() {
        let number = UserProfile(userID: "@whatsapp_447700900142:example.com")
        #expect(number.witlyPictureName(isNewLook: true) == number.witlyName)
        #expect(number.witlyPictureName(isNewLook: false) == nil)
        #expect(UserProfile(userID: "@ines:example.com").witlyPictureName(isNewLook: true) == nil, "The letter of the address that shows")
        
        let request = KnockRequestInfo(displayName: nil, avatarURL: nil, userID: "@omar:example.com", reason: nil, eventID: "1")
        #expect(request.witlyPictureName(isNewLook: true) == "Unknown person")
        #expect(request.witlyPictureName(isNewLook: false) == nil)
    }
    
    @Test("An address in a chip has places where a line can end without a hyphen, and none of them shows")
    func addressInAChip() {
        let chip = SelectedItemsCarousel.Item.witlyLines(of: "@priyanka-from-the-choir:example.com")
        #expect(chip != "@priyanka-from-the-choir:example.com")
        #expect(chip.replacingOccurrences(of: "\u{200B}", with: "") == "@priyanka-from-the-choir:example.com")
        #expect(chip.split(separator: "\u{200B}").allSatisfy { $0.count <= 8 })
    }
    
    @Test("Somebody who chose the name \"Unknown user\" keeps the letter, and so does a chat whose own ID is all there is", arguments: [
        "@ines:example.com", "@whatsapp_447700900142:example.com", "@slack_t01-u1234:example.com", "!instagram_1001:example.com"
    ])
    func pictureOfSomebodyWithThatName(contentID: String) {
        #expect(!WitlyNamelessPicture.stands(for: "Unknown user", of: contentID, showsLook: true))
    }
    
    @Test("A chat with somebody without a name has their ID for its picture, so that the rule finds it")
    func pictureOfAChatWithTheNameless() throws {
        let chat = try #require(WitlyMadeUpInboxUnknownUserScreen().chats.first)
        guard case .heroes(let people) = chat.summary.avatar, let person = people.first else {
            Issue.record("The chat has a picture of its own")
            return
        }
        #expect(WitlyNamelessPicture.stands(for: person.displayName, of: person.id, showsLook: true))
    }
    
    // MARK: - A name that comes later
    
    @Test("A name that the bridge learns later shows at once among the people and on the open page of the person")
    func nameThatComesLater() async throws {
        let userID = "@instagram_1001:example.com"
        let member = { (name: String?, membership: MembershipState) -> [RoomMemberProxyProtocol] in
            [RoomMemberProxyMock(with: .init(userID: userID, displayName: name, membership: membership))]
        }
        let members = CurrentValueSubject<[RoomMemberProxyProtocol], Never>(member("Unknown user", .join))
        let group = WitlyMadeUpGroup()
        group.roomProxy.membersPublisher = members.asCurrentValuePublisher()
        
        let person = makePerson(userID, in: group)
        // What Element's page has from its opening, with the block that the list of members doesn't have yet.
        var loaded = try details(userID, in: group)
        loaded.isIgnored = true
        #expect(person.shown(loaded).witlyName == "Unknown person")
        
        let list = RoomMembersListScreenViewModel(userSession: UserSessionMock(.init(clientProxy: group.clientProxy)), roomProxy: group.roomProxy,
                                                  userIndicatorController: UserIndicatorControllerMock(), analytics: AnalyticsServiceMock(.init()))
        let names = { (state: RoomMembersListScreenViewState) in WitlyPeopleList(state: state, query: "").joined.map(\.witlyName) }
        try await deferFulfillment(list.context.$viewState) { names($0) == ["Unknown person"] }.fulfill()
        
        let renamed = deferFulfillment(list.context.$viewState) { names($0) == ["Robin Vale"] }
        members.send(member("Robin Vale", .join))
        try await renamed.fulfill()
        try await wait { person.newest?.name == "Robin Vale" }
        #expect(person.shown(loaded).witlyName == "Robin Vale")
        #expect(person.shown(loaded).isIgnored)
        
        // An entry without the name doesn't take it away again, neither the one that came later nor the one from the opening.
        members.send(member("Unknown person", .ban))
        try await wait { person.newest?.isBanned == true }
        #expect(person.shown(loaded).witlyName == "Robin Vale")
        members.send(member(nil, .leave))
        try await wait { person.newest?.isBanned == false }
        #expect(person.shown(loaded).witlyName == "Robin Vale")
        let reopened = makePerson(userID, in: group)
        try await wait { reopened.newest != nil }
        #expect(try reopened.shown(#require(person.newest)).witlyName == "Robin Vale")
    }
    
    @Test("Seen by goes by the members as they are now")
    func seenByAfterTheNameCame() {
        let userID = "@instagram_1001:example.com"
        let members = { (name: String) in [userID: RoomMemberState(displayName: name, avatarURL: nil, status: .init())] }
        #expect(WitlySeenBySheet.name(of: userID, in: members("Unknown user")) == "Unknown person")
        #expect(WitlySeenBySheet.name(of: userID, in: members("Robin Vale")) == "Robin Vale")
    }
    
    @Test("Where people are invited, those from other apps have no ID", arguments: [
        ("@whatsapp_447700900123:example.com", "Priya", "Priya"), ("@slack_t01-u1234:example.com", "Maya", "Maya"),
        ("@whatsapp_447700900123:example.com", nil, "+44 7700 900123"), ("@whatsapp_lid-1234:example.com", nil, "Unknown person"),
        ("@instagram_1001:example.com", "Unknown user", "Unknown person"), ("@messenger_1001:example.com", "Lena", "Lena")
    ] as [(String, String?, String)])
    func invitedFromAnotherApp(userID: String, name: String?, shownName: String) {
        let user = UserProfile(userID: userID, displayName: name)
        let row = UserProfileListRow(user: user, membership: nil, mediaProvider: nil, kind: .label)
        #expect(row.title == shownName)
        #expect(row.subtitle == nil)
        #expect(!row.isUnknownProfile)
        #expect(UserProfileListRow(user: user, membership: .join, mediaProvider: nil, kind: .label).subtitle == L10n.screenInviteUsersAlreadyAMember)
        
        #expect(chosen(user)?.title == shownName)
        #expect(chosen(user)?.witlyID == nil)
        #expect(question(user).witlyPerson == shownName)
    }
    
    @Test("The made-up page for inviting people shows no ID, as a user has only people from other apps there")
    func madeUpInvitePeople() {
        let users = WitlyMadeUpGroup.suggested
        #expect(users.map { UserProfileListRow(user: $0, membership: nil, mediaProvider: nil, kind: .label).title }
            == ["Priya", "+44 7700 900142", "Unknown person", "Robin Vale", "Ines"])
        for user in users {
            #expect(UserProfileListRow(user: user, membership: nil, mediaProvider: nil, kind: .label).subtitle == nil)
            #expect(chosen(user)?.witlyID == nil)
        }
    }
    
    @Test("Where people are invited, those on Matrix keep their ID")
    func invitedOnMatrix() {
        let user = UserProfile(userID: "@ines:example.com", displayName: "Ines")
        let row = UserProfileListRow(user: user, membership: nil, mediaProvider: nil, kind: .label)
        #expect(row.title == "Ines")
        #expect(row.subtitle == "@ines:example.com")
        #expect(chosen(user)?.title == "Ines")
        #expect(chosen(user)?.witlyID == "@ines:example.com")
        #expect(question(user).witlyPerson == "Ines (@ines:example.com)")
        #expect(question(user).subtitle.contains("Ines (@ines:example.com)"))
        // On the page of a person, which may know a newer name.
        #expect(question(user, newestName: "Ines Vale").witlyPerson == "Ines Vale (@ines:example.com)")
    }
    
    @Test("Somebody on Matrix without a name is shown by the ID where people are invited, with today's warning")
    func invitedOnMatrixWithoutAName() {
        let user = UserProfile(userID: "@omar:example.com")
        let row = UserProfileListRow(user: user, membership: nil, mediaProvider: nil, kind: .label)
        #expect(row.title == "@omar:example.com")
        #expect(row.isUnknownProfile)
        #expect(row.subtitle == UntranslatedL10n.screenWitlyChatInviteUnknownProfile)
        #expect(chosen(user)?.title == "@omar:example.com")
        #expect(chosen(user)?.witlyID == nil)
        #expect(question(user).witlyPerson == "@omar:example.com")
    }
    
    private func chosen(_ user: ElementX.UserProfile) -> SelectedItemsCarousel.Item? {
        SelectedItemsCarousel(users: [user], mediaProvider: nil, isRemovable: { _ in true }, removeAction: { _ in }).items.first
    }
    
    private func question(_ user: ElementX.UserProfile, newestName: String? = nil) -> SendInviteConfirmationView {
        .init(userToInvite: .init(user: user, isUnknown: false), mediaProvider: nil, witlyName: newestName) { }
    }
    
    @Test("Somebody from another app can't be verified, somebody who uses Matrix can", arguments: [
        ("@whatsapp_447700900142:example.com", false), ("@instagram_1234:example.com", false), ("@slack_t01-u1234:example.com", false), ("@whatsappbot:example.com", false),
        ("@jonah:example.com", true)
    ])
    func verify(userID: String, isOffered: Bool) {
        let state = RoomMemberDetailsScreenViewState(userID: userID, verificationState: .notVerified, bindings: .init())
        #expect(state.witlyShowsVerify == isOffered)
    }
    
    @Test("A word in large text stays whole, as the text may get smaller, but never smaller than usual")
    func wholeWords() {
        #expect(WitlyWholeWords.words(in: "Unknown person") == ["Unknown", "person"])
        #expect(WitlyWholeWords.words(in: "😭 Anne-Marie") == ["😭", "Anne-", "Marie"])
        #expect(WitlyWholeWords.words(in: "").isEmpty)
        #expect(WitlyWholeWords.sizes(from: .accessibility2) == [.accessibility2, .accessibility1, .xxxLarge, .xxLarge, .xLarge, .large])
        #expect(WitlyWholeWords.sizes(from: .small) == [.small])
    }
    
    @Test("What Witly knows has the people of a group by name, else by number, and never by an ID, which VoiceOver would read out")
    func namesInWhatWitlyKnows() async {
        let madeUp = WitlyMadeUpGroup()
        madeUp.clientProxy.roomForIdentifierClosure = { _ in .joined(madeUp.roomProxy) }
        let members = await WitlyKnowsDirectory(clientProxy: madeUp.clientProxy).members(of: madeUp.chat.id)
        #expect(members.map(\.name).sorted() == ["+44 7700 900142", "Jonah", "Kofi", "Leila", "Maya", "Priya", "Tess", "Unknown person"])
    }
    
    @Test("The bridge's bot is not among the people")
    func bot() {
        let members = WitlyMadeUpGroup().roomProxy.membersPublisher.value
        #expect(members.contains { $0.userID == WitlyMadeUpGroup.botID })
        #expect(!makeList().joined.contains { $0.id == WitlyMadeUpGroup.botID })
        #expect(members.withoutWitlyBots.count == members.count - 1)
        #expect(members.witlyPlatform == .whatsapp)
    }
    
    @Test("The search finds names and numbers, and nothing that only an ID has", arguments: [
        ("ko", ["Kofi"]), (" KOFI ", ["Kofi"]), ("900142", ["+44 7700 900142"]), ("+447700", ["+44 7700 900142"]), ("7700 900", ["+44 7700 900142"]),
        ("example", []), ("whatsapp", []), ("lid", []), ("@", [])
    ] as [(String, [String])])
    func search(query: String, found: [String]) {
        let list = makeList(query: query)
        #expect(list.joined.map(\.witlyName) == found)
        #expect(list.isEmpty == found.isEmpty)
    }
    
    @Test("Only somebody who may ban sees who is banned")
    func bannedInTheList() {
        #expect(makeList(isAdmin: true, canBan: false).banned.isEmpty)
        let list = makeList(isAdmin: true, canBan: true)
        #expect(list.banned.map(\.witlyName) == ["Theo"])
        #expect(list.invited.map(\.witlyName) == ["Noor"])
    }
    
    @Test("An admin of the other app is called Group admin, and a moderator only in a group of Witly's own")
    func roles() throws {
        let people = makeList().joined
        let tess = try #require(people.first { $0.id == WitlyMadeUp.tess.id })
        #expect(tess.witlyRole(isFromAnotherApp: true) == "Group admin")
        #expect(tess.witlyRole(isFromAnotherApp: false) == "Moderator")
        #expect(people.last?.witlyRole(isFromAnotherApp: true) == nil)
        #expect(makeList().isFromAnotherApp)
        #expect(!makeList(isFromAnotherApp: false).isFromAnotherApp)
    }
    
    // MARK: - Roles, permissions and details
    
    @Test("The page of roles says that they count in Witly only, except for a group of Witly's own")
    func rolesLine() {
        #expect(WitlyGroupRolesScreen.onlyInWitly(platform: .whatsapp, isFromAnotherApp: true)
            == "These permissions apply in Witly only. Manage WhatsApp permissions in WhatsApp.")
        #expect(WitlyGroupRolesScreen.onlyInWitly(platform: .unknown, isFromAnotherApp: true) == "These permissions apply in Witly only.")
        #expect(WitlyGroupRolesScreen.onlyInWitly(platform: .unknown, isFromAnotherApp: false) == nil)
    }
    
    @Test("A permission says who has it", arguments: [(0, "Members"), (50, "Moderators"), (100, "Admins")] as [(Int64, String)])
    func whoMay(level: Int64, words: String) {
        #expect(WitlyGroupRolesScreen.whoMay(level: level) == words)
    }
    
    @Test("A picture and a topic can be changed only where the app has them")
    func detailsPerApp() {
        #expect(WitlyPlatformIdentity.whatsapp.witlyHasGroupPictures && WitlyPlatformIdentity.whatsapp.witlyHasTopics)
        #expect(WitlyPlatformIdentity.instagram.witlyHasGroupPictures && !WitlyPlatformIdentity.instagram.witlyHasTopics)
        #expect(!WitlyPlatformIdentity.slack.witlyHasGroupPictures && WitlyPlatformIdentity.slack.witlyHasTopics)
    }
    
    @Test("WhatsApp and Instagram call the topic of a group a description", arguments: [
        (.whatsapp, "Description", "Add description"), (.instagram, "Description", "Add description"),
        (.slack, "Topic", "Add topic"), (.unknown, "Topic", "Add topic")
    ] as [(WitlyPlatformIdentity, String, String)])
    func topicPerApp(platform: WitlyPlatformIdentity, title: String, hint: String) {
        #expect(platform.witlyTopicTitle == title)
        #expect(platform.witlyTopicHint == hint)
    }
    
    @Test("A name that takes several lines has no new line in it: Return changes nothing, and in a pasted text it becomes a space", arguments: [
        ("Flat 4\n", "Flat 4", "Flat 4"), ("Fl\nat 4", "Flat 4", "Flat 4"), ("Flat 4\nno drama", "Flat 4", "Flat 4 no drama"), ("\n", "", ""),
        // With some of it or all of it selected.
        ("Flat \n", "Flat 4", "Flat 4"), ("\n", "Flat 4", "Flat 4"), ("Flat 5\n", "Flat 4", "Flat 5"),
        // A name that already had a new line can still be changed.
        ("Flat\n4", "Flat\n 4", "Flat 4"), ("Flat\n", "Flat\n4", "Flat")
    ])
    func nameOnSeveralLines(text: String, old: String, name: String) {
        #expect(WitlyPageField.oneLine(text, replacing: old) == name)
    }
    
    @Test("The bridge's bot, an admin in Element's eyes, is neither counted among the admins nor listed for a new role")
    func rolesWithoutTheBot() {
        let group = WitlyMadeUpGroup(isAdmin: true)
        let counts = { (hidesBots: Bool) in
            RoomRolesAndPermissionsScreenViewModel(roomProxy: group.roomProxy, userIndicatorController: UserIndicatorControllerMock(),
                                                   analytics: AnalyticsServiceMock(.init()), witlyHidesBots: hidesBots).state.administratorCount
        }
        #expect(counts(false) == 2)
        #expect(counts(true) == 1)
        
        let admins = { (hidesBots: Bool) in
            RoomChangeRolesScreenViewModel(mode: .administrator, roomProxy: group.roomProxy, mediaProvider: MediaProviderMock(.init()),
                                           userIndicatorController: UserIndicatorControllerMock(), analytics: AnalyticsServiceMock(.init()),
                                           witlyHidesBots: hidesBots).state.administrators.map(\.id)
        }
        #expect(Set(admins(false)) == [WitlyMadeUp.me.id, WitlyMadeUpGroup.botID])
        #expect(admins(true) == [WitlyMadeUp.me.id])
    }
    
    // MARK: - Opening pages
    
    @Test("A second quick tap on a row opens nothing, until the page with the rows is back")
    func rowTappedTwice() {
        let oneTap = WitlyOneTap()
        var opened = 0
        oneTap.open { opened += 1 }
        oneTap.open { opened += 1 }
        #expect(opened == 1)
        
        oneTap.appeared()
        oneTap.open { opened += 1 }
        #expect(opened == 2)
    }
    
    @Test("A person leads to What Witly knows, once also after two quick taps, and to Witly in a chat")
    mutating func personsLinks() {
        let assistant = WitlyAssistant.inert()
        setupFlow(assistant: assistant)
        let links = flow.makeWitlyLinks()
        assistant.knows.lock.open()
        #expect(stack.stackCoordinators.isEmpty)
        
        links.openKnows(priyasChat.id)
        links.openKnows(priyasChat.id)
        #expect(stack.stackCoordinators.count == 1)
        stack.pop(animated: false)
        
        #expect(stack.stackCoordinators.isEmpty)
        links.openInChat(priyasChat.id)
        #expect(stack.stackCoordinators.count == 1)
    }
    
    @Test("Witly in a chat, opened from a person, offers reply ideas only where the user can write", arguments: [true, false])
    mutating func personsChatOnlyForReading(canWrite: Bool) async throws {
        let madeUp = WitlyMadeUpGroup()
        madeUp.clientProxy.roomForIdentifierClosure = { [priyasChat] id in
            // The group, below the person, is the other way round.
            .joined(JoinedRoomProxyMock(.init(id: id, powerLevelsConfiguration: .init(canUserSendMessage: (id == priyasChat.id) == canWrite))))
        }
        setupFlow(group: madeUp)
        flow.witlyShowsIdeaCard = true
        let findField = try #require(flow.witlyInChatFlowCoordinator.findField)
        #expect(await findField(priyasChat.id) == canWrite)
        #expect(await findField(group.id) == !canWrite)
    }
    
    @Test("Without the idea card there is nothing to find out, as its row shows in every chat")
    mutating func personsChatWithoutIdeaCard() {
        setupFlow()
        flow.witlyShowsIdeaCard = false
        #expect(flow.witlyInChatFlowCoordinator.findField == nil)
    }
    
    @Test("Two quick taps on people of the list open the page of the first one only")
    mutating func personTappedTwice() async throws {
        setupFlow()
        let list = try await openList()
        #expect(stack.stackCoordinators.count == 1)
        
        try tap(priya, in: list)
        try tap(WitlyMadeUp.jonah, in: list)
        #expect(stack.stackCoordinators.count == 2)
        let person = try #require(stack.stackCoordinators.last as? RoomMemberDetailsScreenCoordinator)
        #expect(person.witlyPerson?.witly == .privateChat(roomID: priyasChat.id))
        
        stack.pop(animated: false)
        try tap(WitlyMadeUp.jonah, in: list)
        #expect(stack.stackCoordinators.count == 2, "The list works again once the page is gone")
    }
    
    @Test("A person tapped while the sheet to invite people comes up isn't opened under it, and can be once it is gone")
    mutating func personTappedAfterInvite() async throws {
        setupFlow()
        let list = try await openList()
        list.viewModel.context.send(viewAction: .invite)
        #expect(stack.sheetCoordinator != nil)
        try tap(priya, in: list)
        #expect(stack.stackCoordinators.count == 1)
        
        stack.setSheetCoordinator(nil, animated: false)
        try tap(priya, in: list)
        #expect(stack.stackCoordinators.count == 2)
    }
    
    @Test("Two quick taps on Message open one chat")
    mutating func messageTappedTwice() async throws {
        setupFlow()
        let list = try await openList()
        try tap(priya, in: list)
        let person = try #require((stack.stackCoordinators.last as? RoomMemberDetailsScreenCoordinator)?.witlyPerson)
        var states = [RoomMembersFlowCoordinator.State]()
        let cancellable = stateMachineFactory.membersFlowStatePublisher.sink { states.append($0) }
        defer { cancellable.cancel() }
        
        person.openChat(priyasChat.id)
        person.openChat(priyasChat.id)
        #expect(states == [.roomFlow(roomID: priyasChat.id, previousState: .roomMemberDetails(userID: priya.id, previousState: .roomMembersList))])
    }
    
    @Test("The page of a person goes once they are removed, but nothing that was opened on top of it does", arguments: [false, true])
    mutating func removedPerson(isCovered: Bool) async throws {
        setupFlow(isAdmin: true)
        let list = try await openList()
        try tap(priya, in: list)
        let coordinator = try #require(stack.stackCoordinators.last as? RoomMemberDetailsScreenCoordinator)
        let person = try #require(coordinator.witlyPerson)
        try await person.loadManage(details(priya.id, in: .init(isAdmin: true)))
        let manage = try #require(person.manage)
        if isCovered {
            person.links.openInChat(priyasChat.id)
        }
        #expect(stack.stackCoordinators.count == (isCovered ? 3 : 2))
        
        let deferred = deferFulfillment(coordinator.actions) { action in
            switch action {
            case .witlyClose: true
            default: false
            }
        }
        manage.context.send(viewAction: .kick)
        manage.state.bindings.alertInfo?.secondaryButton?.action?()
        try await deferred.fulfill()
        #expect(stack.stackCoordinators.count == (isCovered ? 3 : 1))
    }
    
    // MARK: - The switch
    
    @Test("The switch is off, so a group keeps today's pages")
    func switchIsOff() {
        #expect(!WitlyRedesign.showsGroups(in: WitlyMadeUpGroup().roomProxy))
    }
    
    // MARK: - The made-up group
    
    @Test("The made-up app has the photos and pins that chat info asks the group for, as it stops without them")
    func madeUpAppHasChatInfo() async throws {
        let clientProxy = WitlyMadeUpGroupAppScreen().clientProxy
        guard case .joined(let room) = await clientProxy.roomForIdentifier(group.id) else {
            Issue.record("The group isn't there")
            return
        }
        let roomProxy = try #require(room as? JoinedRoomProxyMock)
        #expect(roomProxy.messageFilteredTimelineFocusAllowedMessageTypesPresentationReturnValue != nil)
        guard case .success = await roomProxy.pinnedEventsTimeline() else {
            Issue.record("The number of pins would load forever")
            return
        }
    }
    
    // MARK: - Helpers
    
    private func makeGroup(platform: WitlyPlatformIdentity, chat: WitlyMadeUp.Chat = WitlyMadeUp.chats[1]) -> WitlyMadeUpGroup {
        let madeUp = WitlyMadeUpGroup(chat: chat)
        var summary = madeUp.chat.summary
        summary.platform = platform
        madeUp.clientProxy.roomSummaryForIdentifierClosure = { [summary] _ in summary }
        return madeUp
    }
    
    /// - Parameters:
    ///   - group: the chat that the person is opened from.
    ///   - chats: the chats that the user has, the most recent first. Those of the made-up account if nil.
    ///   - opener: knows which other apps the phone has. None by default.
    ///   - close: closes the page.
    private func makePerson(_ userID: String, in group: WitlyMadeUpGroup = .init(), chats: [WitlyKnowsChat]? = nil,
                            opener: WitlyAppOpener = WitlyMadeUp.appOpener(installed: []), close: @escaping () -> Void = { }) -> WitlyPersonModel {
        makePerson(userID, in: group, directory: chats.map { WitlyPreviewKnowsDirectory(chats: $0) }, opener: opener, close: close)
    }
    
    private func makePerson(_ userID: String, in group: WitlyMadeUpGroup = .init(), directory: WitlyKnowsDirectoryProtocol?,
                            opener: WitlyAppOpener = WitlyMadeUp.appOpener(installed: []), close: @escaping () -> Void = { }) -> WitlyPersonModel {
        .init(parameters: .init(userID: userID, roomProxy: group.roomProxy, userSession: UserSessionMock(.init(clientProxy: group.clientProxy)),
                                analytics: AnalyticsServiceMock(.init()), userIndicatorController: UserIndicatorControllerMock()),
              links: .init(hasNews: { _ in false }, openInChat: { _ in }, openKnows: { _ in }),
              directory: directory, opener: opener, openChat: { _ in }, close: close)
    }
    
    private func makeList(isAdmin: Bool = false, isFromAnotherApp: Bool = true, canBan: Bool = false, query: String = "") -> WitlyPeopleList {
        let members = WitlyMadeUpGroup(isAdmin: isAdmin, isFromAnotherApp: isFromAnotherApp).roomProxy.membersPublisher.value
        let entries = { (membership: MembershipState) in
            members.filter { $0.membership == membership }.map { RoomMemberListScreenEntry(member: .init(withProxy: $0), verificationState: .notVerified) }
        }
        var state = RoomMembersListScreenViewState(joinedMembersCount: members.count, joinedMembers: entries(.join), invitedMembers: entries(.invite),
                                                   bannedMembers: entries(.ban), bindings: .init())
        state.canBanUsers = canBan
        return .init(state: state, query: query)
    }
    
    /// The flow of a group's people with our pages, as with the switch on.
    private mutating func setupFlow(isAdmin: Bool = false, group: WitlyMadeUpGroup? = nil, assistant: WitlyAssistant = .inert()) {
        stack = NavigationStackCoordinator()
        stack.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
        stateMachineFactory = PublishedStateMachineFactory()
        let group = group ?? WitlyMadeUpGroup(isAdmin: isAdmin)
        let userSession = UserSessionMock(.init(clientProxy: group.clientProxy))
        let parameters = CommonFlowParameters(userSession: userSession,
                                              availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                              bugReportService: BugReportServiceMock(.init()),
                                              timelineControllerFactory: WitlyMadeUp.timelineControllerFactory,
                                              emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                              linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                              appMediator: AppMediatorMock(.init()),
                                              analytics: AnalyticsServiceMock(.init()),
                                              userIndicatorController: UserIndicatorControllerMock(),
                                              stateMachineFactory: stateMachineFactory,
                                              witlyAssistant: assistant)
        flow = RoomMembersFlowCoordinator(entryPoint: .roomMembersList, roomProxy: group.roomProxy, navigationStackCoordinator: stack, flowParameters: parameters)
        flow.witlyShowsGroups = true
    }
    
    /// The list once its people are there.
    private func openList() async throws -> RoomMembersListScreenCoordinator {
        flow.start(animated: false)
        let list = try #require(stack.stackCoordinators.last as? RoomMembersListScreenCoordinator)
        try await deferFulfillment(list.viewModel.context.$viewState) { !$0.visibleJoinedMembers.isEmpty }.fulfill()
        return list
    }
    
    /// As a row of `WitlyPeopleScreen` does.
    private func tap(_ person: WitlyMadeUp.Person, in list: RoomMembersListScreenCoordinator) throws {
        let context = list.viewModel.context
        let member = try #require(context.viewState.visibleJoinedMembers.first { $0.member.id == person.id }).member
        context.send(viewAction: .selectMember(member))
        context.manageMemeberViewModel?.context.send(viewAction: .displayDetails)
    }
    
    private func wait(until isRight: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !isRight(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(isRight())
    }
    
    private func details(_ userID: String, in group: WitlyMadeUpGroup) throws -> RoomMemberDetails {
        try .init(withProxy: #require(group.roomProxy.membersPublisher.value.first { $0.userID == userID }))
    }
    
    private func known(_ chat: WitlyMadeUp.Chat) -> WitlyKnowsChat {
        known(chat.id, isGroup: chat.isGroup, contactID: chat.isGroup ? nil : chat.people.first?.id)
    }
    
    private func known(_ id: String, isGroup: Bool = false, contactID: String?) -> WitlyKnowsChat {
        .init(id: id, name: "Chat", avatar: .room(id: id, name: "Chat", avatarURL: nil), isGroup: isGroup, contactID: contactID)
    }
}

/// Whose order changes, as when a message comes in.
private final class ChangingDirectory: WitlyKnowsDirectoryProtocol {
    var chats: [WitlyKnowsChat]
    
    init(chats: [WitlyKnowsChat]) {
        self.chats = chats
    }
    
    func chat(roomID: String) -> WitlyKnowsChat? {
        chats.first { $0.id == roomID }
    }
    
    func members(of roomID: String) async -> [WitlyKnowsMember] {
        []
    }
}
#endif
