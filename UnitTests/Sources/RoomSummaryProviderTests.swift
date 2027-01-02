//
// Copyright 2025 Element Creations Ltd.
// Copyright 2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

@MainActor
final class RoomSummaryProviderTests {
    private let baseFilters: [RoomListEntriesDynamicFilterKind] = [.any(filters: [.all(filters: [.nonSpace, .nonLeft]),
                                                                                  .all(filters: [.space, .invite])]),
                                                                   .deduplicateVersions]
    
    var userSettings: UserSettings!
    var roomList: RoomListSDKMock!
    var dynamicEntriesController: RoomListDynamicEntriesControllerSDKMock!
    var roomSummaryProvider: RoomSummaryProvider!
    
    enum TestError: Error {
        case missingRoomInfo
    }
    
    @Test
    func defaultRustFilters() async {
        // Given a new room provider.
        setup()
        await Task.yield()
        
        // Then it should have the default Rust filters enabled.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 1)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: baseFilters))
        
        // When setting one our user filters.
        roomSummaryProvider.setFilter(.all(filters: [.favourites]))
        await Task.yield()
        
        // Then that filter should be added to the default Rust filters.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 2)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: [.all(filters: [.favourite, .joined])] + baseFilters))
    }
    
    @Test
    func joinedRoomsOnlyRustFilters() async {
        // Given a new room provider that only includes joined rooms.
        setup(includesOnlyJoinedRooms: true)
        await Task.yield()
        
        // Then the joined filter should be added to the default Rust filters.
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: baseFilters + [.joined]))
        
        // When searching.
        roomSummaryProvider.setFilter(.search(query: "Foundation"))
        await Task.yield()
        
        // Then the search should be restricted to joined rooms too.
        // WITLY SEAM: fuzzy search is on by default.
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: [.fuzzyMatchRoomName(pattern: "Foundation")] + baseFilters + [.joined]))
    }
    
    @Test
    func filterSetBeforeTheRoomListIsKept() async {
        // Given a new room provider that is filtered before it has a room list.
        setup(setsRoomList: false)
        roomSummaryProvider.setFilter(.search(query: "Foundation"))
        
        // When setting its room list.
        roomSummaryProvider.setRoomList(roomList)
        await Task.yield()
        
        // Then the filter should be applied instead of the default one.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 1)
        // WITLY SEAM: fuzzy search is on by default.
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: [.fuzzyMatchRoomName(pattern: "Foundation")] + baseFilters))
    }
    
    @Test
    func lowPriorityRustFilters() async {
        // Given a new room provider with the low priority filter enabled.
        setup(isLowPriorityFilterEnabled: true)
        await Task.yield()
        
        // Then the default Rust filters should include the non-low priority filter,
        // so that low priority rooms are hidden from the top of the room list.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 1)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: baseFilters + [.nonLowPriority]))
        
        // When setting the low priority filter.
        roomSummaryProvider.setFilter(.all(filters: [.lowPriority]))
        await Task.yield()
        
        // Then the non-low priority filter should be replaced with the low priority filter.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 2)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: [.all(filters: [.lowPriority, .joined])] + baseFilters))
        
        // When setting another one of our filters.
        roomSummaryProvider.setFilter(.all(filters: [.rooms]))
        await Task.yield()
        
        // Then the filter should be combined with the non-low priority filter.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 3)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: [.all(filters: [.category(expect: .group), .joined])] + baseFilters + [.nonLowPriority]))
    }
    
    @Test
    func roomIdentifierFilters() async {
        setup()
        await Task.yield()
        
        // Then it should have the default Rust filters enabled.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 1)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: baseFilters))
        
        // When setting one our user filters.
        roomSummaryProvider.setFilter(.rooms(roomsIDs: ["SomeRoom"], filters: [.favourites]))
        await Task.yield()
        
        // Then that filter should be added to the default Rust filters.
        #expect(dynamicEntriesController.setFilterKindCallsCount == 2)
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == .all(filters: [.all(filters: [.favourite, .joined])] + baseFilters + [.identifiers(identifiers: ["SomeRoom"])]))
    }
    
    @Test
    func emptyRoomIdentifierSetMatchesNothing() async {
        setup()
        await Task.yield()
        
        roomSummaryProvider.setFilter(.rooms(roomsIDs: [], filters: []))
        await Task.yield()
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == RoomListEntriesDynamicFilterKind.none)
        
        roomSummaryProvider.setFilter(.searchInRooms(query: "Alice", roomsIDs: []))
        await Task.yield()
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last == RoomListEntriesDynamicFilterKind.none)
    }
    
    @Test
    func searchInRoomsKeepsFuzzySearchAndIdentifiers() async {
        setup()
        await Task.yield()
        
        roomSummaryProvider.setFilter(.searchInRooms(query: "Alice", roomsIDs: ["SomeRoom"]))
        await Task.yield()
        
        #expect(dynamicEntriesController.setFilterKindReceivedInvocations.last ==
            .all(filters: [.fuzzyMatchRoomName(pattern: "Alice"), .identifiers(identifiers: ["SomeRoom"])] + baseFilters))
    }
    
    // MARK: - Witly: no rooms left
    
    // The homeserver leaves a list without rooms out of its answer, so the SDK never hears of a count of 0.
    
    @Test
    func theLastRoomGoes() async throws {
        var hasListableRooms = true
        setup(state: .loaded(maximumNumberOfRooms: 1)) { hasListableRooms }
        sendState(.loaded(maximumNumberOfRooms: 1))
        try await sendRooms([.reset(values: [makeRoom()])], count: 1)
        #expect(totalNumberOfRooms == 1)
        
        hasListableRooms = false
        let empty = deferFulfillment(roomSummaryProvider.statePublisher) { $0.totalNumberOfRooms == 0 }
        try await sendRooms([.clear], count: 0)
        try await empty.fulfill()
        
        // A new room brings the count back, though the SDK has nothing new to say about it.
        hasListableRooms = true
        let loaded = deferFulfillment(roomSummaryProvider.statePublisher) { $0.totalNumberOfRooms == 1 }
        try await sendRooms([.reset(values: [makeRoom()])], count: 1)
        try await loaded.fulfill()
    }
    
    @Test
    func restartAfterTheLastRoomWent() async throws {
        // The count is the one from the last launch.
        setup(state: .loaded(maximumNumberOfRooms: 1)) { false }
        #expect(totalNumberOfRooms == 1, "Rooms may still come with the first sync.")
        
        // The same count again, after the first sync.
        let empty = deferFulfillment(roomSummaryProvider.statePublisher) { $0.totalNumberOfRooms == 0 }
        sendState(.loaded(maximumNumberOfRooms: 1))
        try await empty.fulfill()
    }
    
    @Test
    func roomsThatAreFilteredOutOrNotPublishedYetStillCount() async throws {
        setup { true }
        let loaded = deferFulfillment(roomSummaryProvider.statePublisher) { $0.isLoaded }
        sendState(.loaded(maximumNumberOfRooms: 8))
        try await loaded.fulfill()
        #expect(totalNumberOfRooms == 8)
        
        try await sendRooms([.reset(values: [makeRoom()])], count: 1)
        try await sendRooms([.clear], count: 0)
        #expect(totalNumberOfRooms == 8)
    }
    
    @Test(arguments: [(Membership.joined, false, true), (.joined, true, false), (.invited, true, true), (.knocked, false, true),
                      (.left, false, false), (.banned, false, false)])
    func listableRooms(membership: Membership, isSpace: Bool, isListable: Bool) {
        let room = RoomSDKMock()
        room.membershipReturnValue = membership
        room.isSpaceReturnValue = isSpace
        let client = ClientSDKMock()
        client.roomsReturnValue = [room]
        #expect(client.witlyHasListableRooms == isListable)
    }
    
    @Test
    func unreadableLastMessageHasATimeAndSaysMessage() async throws {
        setup()
        let unreadable = makeRoom(id: "!unreadable:example.com", lastMessage: .unableToDecrypt(msg: .unknown))
        let removed = makeRoom(id: "!removed:example.com", lastMessage: .redacted)
        
        try await sendRooms([.append(values: [unreadable, removed])], count: 2)
        
        let summaries = roomSummaryProvider.roomListPublisher.value
        #expect(summaries.map(\.lastMessageDate) == [Date(timeIntervalSince1970: 1000), Date(timeIntervalSince1970: 1000)])
        #expect(summaries.first?.lastMessage?.string == "Message", "Nothing is unread")
        #expect(summaries.last?.lastMessage != nil)
    }
    
    @Test("A message that the phone can't open yet stands without a name, in a group and with one person, until its words are there", arguments: [
        (false, false, "New message", "Alice: Hello"), (false, true, "New message", "Hello"),
        (true, false, "Message", "You: Hello"), (true, true, "Message", "Hello")
    ])
    func unreadableLastMessageUntilItOpens(isOwn: Bool, isDirect: Bool, unreadable: String, opened: String) async throws {
        setup()
        func room(_ kind: MsgLikeKind) -> RoomSDKMock {
            let room = makeRoom(id: "!locked:example.com", lastMessage: kind)
            let sender = isOwn ? "@me:example.com" : "@alice:example.com"
            let profile = ProfileDetails.ready(displayName: "Alice", displayNameAmbiguous: false, avatarUrl: nil, status: nil, call: nil)
            room.latestEventReturnValue = .remote(timestamp: 1_000_000, sender: sender, isOwn: isOwn, profile: profile,
                                                  content: .msgLike(content: .init(kind: kind, inReplyTo: nil, threadRoot: nil, threadSummary: nil)))
            var info = RoomInfo.mock(id: "!locked:example.com")
            info.isDirect = isDirect
            info.numUnreadMessages = 2
            room.roomInfoReturnValue = info
            return room
        }
        
        try await sendRooms([.append(values: [room(.unableToDecrypt(msg: .unknown))])], count: 1)
        let before = try #require(roomSummaryProvider.roomListPublisher.value.first)
        #expect(before.lastMessage?.string == unreadable)
        #expect(before.lastMessageDate == Date(timeIntervalSince1970: 1000))
        #expect(before.unreadMessagesCount == 2)
        
        let text = MsgLikeKind.message(content: .init(msgType: .text(content: .init(body: "Hello", formatted: nil)), body: "Hello", isEdited: false, mentions: nil))
        try await sendRooms([.set(index: 0, value: room(text))], count: 1)
        let after = try #require(roomSummaryProvider.roomListPublisher.value.first)
        #expect(after.lastMessage?.string == opened)
        #expect(after.lastMessageDate == before.lastMessageDate)
        #expect(after.unreadMessagesCount == 2)
    }
    
    @Test("After a new start the row of an older message says that it is locked, also if the phone hears of the start later")
    func lockedLastMessage() async throws {
        let userID = "@sam-\(UUID().uuidString.lowercased()):example.com"
        defer { WitlyNewStart.forget(userID: userID, defaults: .standard) }
        setup(userID: userID)
        let older = makeRoom(id: "!older:example.com", lastMessage: .unableToDecrypt(msg: .megolmV1AesSha2(sessionId: "invented", cause: .unknown)))
        let newer = makeRoom(id: "!newer:example.com", lastMessage: .unableToDecrypt(msg: .megolmV1AesSha2(sessionId: "invented", cause: .unknown)))
        for room in [older, newer] {
            room.ownUserIdReturnValue = userID
        }
        newer.latestEventReturnValue = .remote(timestamp: 3_000_000, sender: "@alice:example.com", isOwn: false, profile: .pending,
                                               content: .msgLike(content: .init(kind: .unableToDecrypt(msg: .megolmV1AesSha2(sessionId: "invented", cause: .unknown)),
                                                                                inReplyTo: nil, threadRoot: nil, threadSummary: nil)))
        try await sendRooms([.append(values: [newer, older])], count: 2)
        #expect(roomSummaryProvider.roomListPublisher.value.map { $0.lastMessage?.string } == ["Message", "Message"])
        
        let changed = deferFulfillment(roomSummaryProvider.roomListPublisher) { $0.last?.lastMessage?.string == "Locked message" }
        WitlyNewStart(userID: userID).begin(at: 2_000_000)
        try await changed.fulfill()
        #expect(roomSummaryProvider.roomListPublisher.value.first?.lastMessage?.string == "Message")
    }
    
    @Test("It is a new message only while something is unread, and the row changes with that", arguments: [false, true])
    func newMessageOnlyWhileUnread(isNotice: Bool) async throws {
        setup()
        let notice = MsgLikeKind.message(content: .init(msgType: .other(msgtype: WitlyNotice.typePrefix + "unsupported", body: ""),
                                                        body: "", isEdited: false, mentions: nil))
        func row(_ update: (RoomSDKMock) -> RoomListEntriesUpdate, _ change: (inout RoomInfo) -> Void) async throws -> String? {
            let room = makeRoom(id: "!new:example.com", lastMessage: isNotice ? notice : .unableToDecrypt(msg: .unknown), from: "@whatsapp_447700900001:matrix.org")
            var info = RoomInfo.mock(id: "!new:example.com", isDirect: true)
            change(&info)
            room.roomInfoReturnValue = info
            try await sendRooms([update(room)], count: 1)
            return roomSummaryProvider.roomListPublisher.value.first?.lastMessage?.string
        }
        
        #expect(try await row({ .append(values: [$0]) }, { $0.numUnreadMessages = 1 }) == "New message")
        #expect(try await row({ .set(index: 0, value: $0) }, { _ in }) == "Message", "It was read")
        #expect(try await row({ .set(index: 0, value: $0) }, { $0.isMarkedUnread = true }) == "New message")
        #expect(try await row({ .set(index: 0, value: $0) }, { $0.numUnreadNotifications = 1 }) == "New message")
    }
    
    @Test("A chat whose newest message comes from the bridge's bot names nobody, and keeps its time and its count")
    func lastMessageFromTheBot() async throws {
        setup()
        let text = MsgLikeKind.message(content: .init(msgType: .text(content: .init(body: "Hello", formatted: nil)), body: "Hello", isEdited: false, mentions: nil))
        let room = makeRoom(id: "!bot:example.com", lastMessage: text, from: "@whatsappbot:matrix.org")
        var info = RoomInfo.mock(id: "!bot:example.com")
        info.numUnreadMessages = 3
        room.roomInfoReturnValue = info
        
        try await sendRooms([.append(values: [room])], count: 1)
        
        let summary = try #require(roomSummaryProvider.roomListPublisher.value.first)
        #expect(summary.lastMessage?.string == "Hello")
        #expect(summary.lastMessageDate == Date(timeIntervalSince1970: 1000))
        #expect(summary.unreadMessagesCount == 3)
    }
    
    @Test("An invitation from the bridge's bot doesn't say who invited the user, and one from a person does", arguments: [
        ("@whatsappbot:example.com", true), ("@whatsappbot:elsewhere.com", false), ("@whatsapp_447700900001:example.com", false)
    ])
    func invitationFromTheBot(inviterID: String, isBot: Bool) async throws {
        setup()
        let room = makeRoom(id: "!invitation:example.com", lastMessage: .redacted)
        room.latestEventReturnValue = .remoteInvite(inviter: inviterID, inviterProfile: .ready(displayName: "Somebody", displayNameAmbiguous: false, avatarUrl: nil,
                                                                                               status: nil, call: nil))
        
        try await sendRooms([.append(values: [room])], count: 1)
        
        #expect(roomSummaryProvider.roomListPublisher.value.first?.lastMessage?.string == (isBot ? nil : L10n.stateEventRoomInviteYou("Somebody")))
    }
    
    @Test("The list shows before it is known what the last message was missing, and that row changes later")
    func missingMediaDoesNotHoldBackTheList() async throws {
        setup()
        let (room, release) = makeRoomMissingPhoto()
        try await sendRooms([.append(values: [room])], count: 1)
        #expect(roomSummaryProvider.roomListPublisher.value.first?.lastMessage?.string.hasSuffix("File") == true)
        
        let changed = deferFulfillment(roomSummaryProvider.roomListPublisher) { $0.first?.lastMessage?.string.hasSuffix("Photo") == true }
        release.finish()
        try await changed.fulfill()
    }
    
    @Test("That row is still the right one if another chat came on top before the answer")
    func missingMediaOfARowThatMoved() async throws {
        setup()
        let (room, release) = makeRoomMissingPhoto()
        try await sendRooms([.append(values: [room])], count: 1)
        try await sendRooms([.pushFront(value: makeRoom(id: "!top:example.com", lastMessage: .redacted))], count: 2)
        let top = roomSummaryProvider.roomListPublisher.value.first?.lastMessage
        #expect(roomSummaryProvider.roomListPublisher.value.last?.lastMessage?.string.hasSuffix("File") == true)
        
        let changed = deferFulfillment(roomSummaryProvider.roomListPublisher) { $0.last?.lastMessage?.string.hasSuffix("Photo") == true }
        release.finish()
        let summaries = try await changed.fulfill()
        #expect(summaries.map(\.id) == ["!top:example.com", room.id()])
        #expect(summaries.first?.lastMessage == top)
    }
    
    @Test
    func reachingTheBottomAddsAPage() async throws {
        // Given a provider showing its first page of rooms.
        setup(roomListPageSize: 10)
        try await loadRooms(count: 10)
        
        // When a picker reports reaching the bottom with an empty range at the end of the list.
        roomSummaryProvider.updateVisibleRange(10..<10)
        
        // Then the next page should be requested.
        #expect(dynamicEntriesController.addOnePageCallsCount == 1)
        
        // When reaching the bottom again before that page has loaded.
        roomSummaryProvider.updateVisibleRange(10..<10)
        
        // Then the request shouldn't be repeated.
        #expect(dynamicEntriesController.addOnePageCallsCount == 1)
    }
    
    @Test
    func scrollingNearTheBottomPrefetchesAPage() async throws {
        // Given a provider showing its first page of rooms.
        setup(roomListPageSize: 10)
        try await loadRooms(count: 10)
        
        // When scrolling to more than half a page away from the bottom.
        roomSummaryProvider.updateVisibleRange(0..<4)
        
        // Then no page should be requested yet.
        #expect(dynamicEntriesController.addOnePageCallsCount == 0)
        
        // When scrolling to half a page away from the bottom.
        roomSummaryProvider.updateVisibleRange(1..<5)
        
        // Then the next page should be requested.
        #expect(dynamicEntriesController.addOnePageCallsCount == 1)
    }
    
    @Test
    func reachingTheTopDoesNotAddAPage() async throws {
        // Given a provider with fewer rooms than half a page.
        setup(roomListPageSize: 10)
        try await loadRooms(count: 4)
        
        // When a picker reports reaching the top with an empty range at the start of the list.
        roomSummaryProvider.updateVisibleRange(0..<0)
        
        // Then no page should be requested.
        #expect(dynamicEntriesController.addOnePageCallsCount == 0)
    }
    
    // MARK: - Helpers
    
    private var totalNumberOfRooms: UInt? {
        roomSummaryProvider.statePublisher.value.totalNumberOfRooms
    }
    
    /// Its summary is a placeholder, which is enough to count.
    private func makeRoom() -> RoomSDKMock {
        let room = RoomSDKMock(.init())
        room.idReturnValue = "!room:example.com"
        room.latestEventReturnValue = LatestEventValue.none
        room.roomInfoThrowableError = ClientProxyMockError.generic
        return room
    }
    
    private func makeRoom(id: String, lastMessage: MsgLikeKind, from sender: String = "@alice:example.com") -> RoomSDKMock {
        let room = RoomSDKMock(.init())
        room.idReturnValue = id
        room.ownUserIdReturnValue = "@me:example.com"
        room.roomInfoReturnValue = .mock(id: id)
        room.latestEventReturnValue = .remote(timestamp: 1_000_000, sender: sender, isOwn: false, profile: .pending,
                                              content: .msgLike(content: .init(kind: lastMessage, inReplyTo: nil, threadRoot: nil, threadSummary: nil)))
        return room
    }
    
    /// Its last message is a photo that the phone didn't have any more, which only its timeline says. That comes once the stream ends.
    private func makeRoomMissingPhoto() -> (RoomSDKMock, AsyncStream<Void>.Continuation) {
        // The lookup is shared and knows each message only once, also if a test runs again.
        let timestamp = UInt64(Date.now.timeIntervalSince1970 * 1000) + UInt64.random(in: 0..<1_000_000_000)
        let priya = WitlyMadeUp.Person(name: "Priya", id: "@whatsapp_447700900001:matrix.org")
        let words = "Failed to bridge media after re-requesting it from your phone: media no longer available on phone"
        guard case .event(let event) = WitlyMadeUp.sentence(words, id: "$last\(timestamp)", from: priya,
                                                            original: ["fi.mau.whatsapp.failed_media": ["type_description": "photo"]]) else { fatalError("Made up as an event") }
        let item = TimelineItemSDKMock()
        item.asEventReturnValue = event.item
        let timeline = TimelineSDKMock()
        timeline.addListenerListenerClosure = { listener in
            listener.onUpdate(diff: [.reset(values: [item])])
            return TaskHandleSDKMock()
        }
        let (answer, release) = AsyncStream<Void>.makeStream()
        let room = makeRoom(id: "!missing\(timestamp):example.com", lastMessage: .redacted)
        room.latestEventReturnValue = .remote(timestamp: timestamp, sender: priya.id, isOwn: false, profile: .pending, content: event.content)
        room.timelineClosure = {
            for await _ in answer { }
            return timeline
        }
        return (room, release)
    }
    
    private func sendState(_ state: RoomListLoadingState) {
        roomList.loadingStateListenerReceivedListener?.onUpdate(state: state)
    }
    
    private func sendRooms(_ updates: [RoomListEntriesUpdate], count: Int) async throws {
        let published = deferFulfillment(roomSummaryProvider.roomListPublisher.dropFirst()) { $0.count == count }
        roomList.entriesWithDynamicAdaptersPageSizeListenerReceivedArguments?.listener.onUpdate(roomEntriesUpdate: updates)
        try await published.fulfill()
    }
    
    private func setup(userID: String = "@me:matrix.org",
                       isLowPriorityFilterEnabled: Bool = false,
                       includesOnlyJoinedRooms: Bool = false,
                       roomListPageSize: UInt32 = 100,
                       setsRoomList: Bool = true,
                       state: RoomListLoadingState = .notLoaded,
                       hasListableRooms: @escaping () -> Bool = { true }) {
        userSettings = UserSettings.mock()
        userSettings.app.lowPriorityFilterEnabled = isLowPriorityFilterEnabled
        
        let stateEventStringBuilder = RoomStateEventStringBuilder(userID: userID)
        let attributedStringBuilder = AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock)
        let eventStringBuilder = RoomEventStringBuilder(stateEventStringBuilder: stateEventStringBuilder,
                                                        messageEventStringBuilder: RoomMessageEventStringBuilder(attributedStringBuilder: attributedStringBuilder,
                                                                                                                 style: .senderPrefixed),
                                                        shouldPrefixSenderName: true)
        
        roomSummaryProvider = RoomSummaryProvider(roomListService: RoomListServiceSDKMock(),
                                                  eventStringBuilder: eventStringBuilder,
                                                  name: "Test",
                                                  includesOnlyJoinedRooms: includesOnlyJoinedRooms,
                                                  roomListPageSize: roomListPageSize,
                                                  notificationSettings: NotificationSettingsProxyMock(with: .init()),
                                                  userSettings: userSettings,
                                                  hasListableRooms: hasListableRooms)
        
        dynamicEntriesController = RoomListDynamicEntriesControllerSDKMock()
        dynamicEntriesController.setFilterKindReturnValue = true
        let dynamicAdaptersResult = RoomListEntriesWithDynamicAdaptersResultSDKMock()
        dynamicAdaptersResult.controllerReturnValue = dynamicEntriesController
        roomList = RoomListSDKMock()
        roomList.entriesWithDynamicAdaptersPageSizeListenerReturnValue = dynamicAdaptersResult
        roomList.loadingStateListenerReturnValue = .some(.init(state: state, stateStream: TaskHandleSDKMock()))
        
        if setsRoomList {
            roomSummaryProvider.setRoomList(roomList)
        }
    }
    
    private func loadRooms(count: Int) async throws {
        let listener = try #require(roomList.entriesWithDynamicAdaptersPageSizeListenerReceivedArguments?.listener)
        let rooms = (0..<count).map { index in
            let room = RoomSDKMock()
            room.idReturnValue = "!room\(index):matrix.org"
            room.latestEventReturnValue = LatestEventValue.none
            // Only the room count matters, so placeholder summaries avoid mocking a whole RoomInfo.
            room.roomInfoThrowableError = TestError.missingRoomInfo
            return room
        }
        
        let deferred = deferFulfillment(roomSummaryProvider.roomListPublisher) { $0.count == count }
        listener.onUpdate(roomEntriesUpdate: [.append(values: rooms)])
        try await deferred.fulfill()
    }
}
