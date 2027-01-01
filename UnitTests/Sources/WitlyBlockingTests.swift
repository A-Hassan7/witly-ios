//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// Every bridge here is a stand-in, and every person is invented: nothing is sent to anybody.
@MainActor
@Suite(.serialized)
struct WitlyBlockingTests {
    private static let whatsApp = chat("whatsapp", .whatsapp, "@whatsapp_447700900142:example.com")
    private static let instagram = chat("instagram", .instagram, "@instagram_1001:example.com")
    private static let slack = chat("slack", .slack, "@slack_t1-u2:example.com")
    private static let matrix = chat("matrix", .unknown, "@vera:example.com")
    
    init() {
        for roomID in [Self.whatsApp, Self.instagram, Self.slack, Self.matrix].map(\.id) {
            WitlyOpenBlocks.setBlock(roomID, isOpen: false)
            WitlyOpenBlocks.setUnblock(roomID, isOpen: false)
        }
    }
    
    // MARK: - What is sent
    
    @Test(arguments: [(true, #"{"block":true}"#), (false, #"{"block":false}"#)])
    func theRequestGoesToThatChatOnce(isBlocked: Bool, content: String) async {
        let rooms = [RoomSDKMock(), RoomSDKMock()]
        for room in rooms {
            room.sendRawEventTypeContentRequestConfigOverrideReturnValue = "$event"
        }
        let clientProxy = ClientProxyMock(.init(userID: "@user:example.com"))
        let ids = [Self.whatsApp.id, Self.instagram.id]
        clientProxy.roomSummaryForIdentifierClosure = { id in ids.firstIndex(of: id).map { Self.summary(id, rooms[$0]) } }
        
        #expect(await WitlyBlockBridge.current(clientProxy).send(Self.whatsApp.id, isBlocked))
        
        let sent = rooms[0].sendRawEventTypeContentRequestConfigOverrideReceivedInvocations
        #expect(sent.map { $0.eventType } == ["com.beeper.block_user"])
        #expect(sent.map { $0.content } == [content])
        #expect(sent.first?.requestConfigOverride?.retryLimit == 0)
        #expect(sent.first?.requestConfigOverride?.timeout == 5000, "Witly's own block waits for it.")
        #expect(!rooms[1].sendRawEventTypeContentRequestConfigOverrideCalled)
    }
    
    @Test
    func aRequestWithoutAnAnswerMayHaveArrived() async {
        let room = RoomSDKMock()
        let clientProxy = ClientProxyMock(.init(userID: "@user:example.com"))
        clientProxy.roomSummaryForIdentifierClosure = { Self.summary($0, room) }
        
        room.sendRawEventTypeContentRequestConfigOverrideThrowableError = URLError(.timedOut)
        #expect(await WitlyBlockBridge.current(clientProxy).send(Self.whatsApp.id, true))
        
        room.sendRawEventTypeContentRequestConfigOverrideThrowableError = ClientError.MatrixApi(kind: .forbidden, code: "M_FORBIDDEN", msg: "", details: nil)
        #expect(await !WitlyBlockBridge.current(clientProxy).send(Self.whatsApp.id, true))
    }
    
    @Test
    func offlineNothingIsSent() async {
        let room = RoomSDKMock()
        let clientProxy = ClientProxyMock(.init(userID: "@user:example.com"))
        clientProxy.homeserverReachabilityPublisher = .init(.unreachable)
        clientProxy.roomSummaryForIdentifierClosure = { Self.summary($0, room) }
        
        #expect(await !WitlyBlockBridge.current(clientProxy).send(Self.whatsApp.id, true))
        #expect(!room.sendRawEventTypeContentRequestConfigOverrideCalled)
    }
    
    // MARK: - Which chats
    
    @Test
    func onlyAChatBetweenTwoOnWhatsAppOrInstagramConcernsTheOtherApp() {
        let blocking = Self.blocking([Self.whatsApp, Self.instagram, Self.slack, Self.matrix], StandInBridge())
        #expect(blocking.chat(Self.whatsApp.id, with: Self.person(Self.whatsApp))?.appName == "WhatsApp")
        #expect(blocking.chat(Self.instagram.id, with: Self.person(Self.instagram))?.appName == "Instagram")
        #expect(blocking.chat(Self.slack.id, with: Self.person(Self.slack)) == nil)
        #expect(blocking.chat(Self.matrix.id, with: Self.person(Self.matrix)) == nil)
        #expect(blocking.chat(Self.whatsApp.id, with: Self.person(Self.instagram)) == nil, "Somebody else")
        #expect(blocking.chat("!unknown:example.com", with: Self.person(Self.whatsApp)) == nil)
    }
    
    @Test
    func aGroupConcernsNoOtherApp() {
        let group = WitlyMadeUp.chats[1]
        #expect(group.platform == .whatsapp && group.isGroup)
        let blocking = Self.blocking([group], StandInBridge())
        #expect(group.people.allSatisfy { blocking.chat(group.id, with: $0.id) == nil })
    }
    
    @Test
    func forGroupsSlackAndMatrixPeopleTheBridgeIsNotAsked() async throws {
        let group = WitlyMadeUp.chats[1]
        for (chat, userID) in [(group, group.people[0].id), (Self.slack, Self.person(Self.slack)), (Self.matrix, Self.person(Self.matrix))] {
            let bridge = StandInBridge()
            let clientProxy = Self.clientProxy([chat])
            let blocking = Self.blocking(clientProxy, bridge)
            
            #expect(try await blocking.block(userID, in: blocking.chat(chat.id, with: userID)).get() == .blocked(.init(userID: userID)))
            #expect(try await blocking.unblock(userID, in: blocking.chat(chat.id, with: userID)).get() == .done)
            
            #expect(bridge.sent.isEmpty)
            #expect(clientProxy.ignoreUserReceivedInvocations == [userID])
            #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
        }
    }
    
    @Test
    func withTheSwitchOffItIsAsToday() async throws {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        var blocking = Self.blocking(clientProxy, bridge)
        blocking.isOn = false
        let userID = Self.person(Self.whatsApp)
        
        #expect(blocking.chat(Self.whatsApp.id, with: userID) == nil)
        #expect(try await blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID)).get() == .done)
        #expect(await blocking.place(of: userID, in: nil) == nil)
        #expect(await !blocking.people(blockedInWitly: [userID]).isRead)
        #expect(bridge.sent.isEmpty && bridge.looks == 0)
        #expect(!WitlyRedesign.blocksInOtherApps, "Off in the normal app")
    }
    
    // MARK: - Block
    
    @Test(arguments: [WitlyPlatformIdentity.whatsapp, .instagram])
    func theBridgeIsAskedBeforeWitlysOwnBlock(platform: WitlyPlatformIdentity) async throws {
        let chat = platform == .instagram ? Self.instagram : Self.whatsApp
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([chat])
        var sentBefore: [StandInBridge.Request]?
        var wasConfirmed = false
        clientProxy.ignoreUserClosure = { _ in
            sentBefore = bridge.sent
            wasConfirmed = bridge.blocked.contains(chat.id)
            return .success(())
        }
        let blocking = Self.blocking(clientProxy, bridge)
        
        let inApp = blocking.chat(chat.id, with: Self.person(chat))
        
        #expect(try await blocking.block(Self.person(chat), in: inApp).get()
            == .blocked(.init(userID: Self.person(chat), chat: inApp, isNewInOtherApp: true)))
        
        #expect(sentBefore == [.init(roomID: chat.id, isBlocked: true)])
        #expect(wasConfirmed)
        #expect(bridge.sent.count == 1)
        #expect(clientProxy.ignoreUserReceivedInvocations == [Self.person(chat)])
        #expect(!WitlyOpenBlocks.blocks.contains(chat.id))
    }
    
    /// The app may be closed during the wait. Only the person is ignored, never the bot whose note is read.
    @Test
    func witlysOwnBlockIsThereBeforeTheBridgeAnswers() async throws {
        let bridge = StandInBridge(.waits)
        let clientProxy = Self.clientProxy([Self.instagram])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.instagram)
        let chat = blocking.chat(Self.instagram.id, with: userID)
        
        let block = Task { await blocking.block(userID, in: chat) }
        for _ in 0..<1000 where !clientProxy.ignoreUserCalled || bridge.looks == 0 {
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(clientProxy.ignoreUserReceivedInvocations == [userID], "It is there while the bridge is still asked.")
        #expect(!WitlyBridgeIdentity.isBridgeBot(userID: userID))
        #expect(bridge.looks == 1)
        #expect(bridge.sent == [.init(roomID: Self.instagram.id, isBlocked: true)])
        
        // Its answer still counts afterwards.
        bridge.blocked = [Self.instagram.id]
        bridge.behaviour = .confirms
        #expect(try await block.value.get() == .blocked(.init(userID: userID, chat: chat, isNewInOtherApp: true)))
    }
    
    @Test(arguments: [StandInBridge.Behaviour.refuses, .silent, .unreachable])
    func withoutAConfirmationTheyAreBlockedOnlyInWitly(behaviour: StandInBridge.Behaviour) async throws {
        let bridge = StandInBridge(behaviour)
        let clientProxy = Self.clientProxy([Self.instagram])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.instagram)
        
        #expect(try await blocking.block(userID, in: blocking.chat(Self.instagram.id, with: userID)).get() == .onlyInWitly(appName: "Instagram"))
        
        #expect(bridge.sent.count == 1, "It isn't tried again.")
        #expect(clientProxy.ignoreUserReceivedInvocations == [userID])
    }
    
    /// The place changes by itself.
    @Test
    func aLateConfirmationCountsWhenItIsThere() async throws {
        let bridge = StandInBridge(.refuses)
        let blocking = Self.blocking([Self.whatsApp], bridge)
        let userID = Self.person(Self.whatsApp)
        let chat = try #require(blocking.chat(Self.whatsApp.id, with: userID))
        
        #expect(try await blocking.block(userID, in: chat).get() == .onlyInWitly(appName: "WhatsApp"))
        #expect(await blocking.place(of: userID, in: chat) == .onlyInWitly)
        #expect(await blocking.people(blockedInWitly: [userID]).places == [userID: .onlyInWitly])
        
        bridge.blocked = [chat.roomID]
        
        #expect(await blocking.place(of: userID, in: chat) == .alsoOnWhatsApp)
        #expect(await blocking.people(blockedInWitly: [userID]).places == [userID: .alsoOnWhatsApp])
        #expect(bridge.sent.count == 1)
    }
    
    @Test
    func aConfirmationWithinTheWaitCounts() async throws {
        let bridge = StandInBridge(.confirmsAtLook(3))
        let blocking = Self.blocking([Self.instagram], bridge)
        let userID = Self.person(Self.instagram)
        let chat = blocking.chat(Self.instagram.id, with: userID)
        #expect(try await blocking.block(userID, in: chat).get() == .blocked(.init(userID: userID, chat: chat, isNewInOtherApp: true)))
        #expect(bridge.looks == 3)
    }
    
    @Test
    func aFailureOfWitlysOwnBlockIsAFailure() async {
        let clientProxy = Self.clientProxy([Self.whatsApp])
        clientProxy.ignoreUserClosure = { _ in .failure(.sdkError(ClientProxyMockError.generic)) }
        let blocking = Self.blocking(clientProxy, StandInBridge())
        let userID = Self.person(Self.whatsApp)
        let result = await blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID))
        #expect((try? result.get()) == nil)
    }
    
    // MARK: - Undo
    
    @Test(arguments: [WitlyPlatformIdentity.whatsapp, .instagram])
    func undoTakesBackBoth(platform: WitlyPlatformIdentity) async throws {
        let chat = platform == .instagram ? Self.instagram : Self.whatsApp
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([chat])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(chat)
        
        let change = try await Self.change(blocking.block(userID, in: blocking.chat(chat.id, with: userID)))
        #expect(bridge.blocked == [chat.id])
        #expect(!clientProxy.unignoreUserCalled)
        
        #expect(try await blocking.undo(change).get() == .done)
        #expect(bridge.sent.map(\.isBlocked) == [true, false])
        #expect(bridge.blocked.isEmpty)
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
    }
    
    @Test
    func undoLeavesABlockThatWasInWhatsAppBefore() async throws {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.whatsApp)
        
        let change = try await Self.change(blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID)))
        #expect(change.isNewInWitly && !change.isNewInOtherApp)
        
        #expect(try await blocking.undo(change).get() == .done)
        #expect(bridge.sent.map(\.isBlocked) == [true])
        #expect(bridge.blocked == [Self.whatsApp.id])
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
    }
    
    @Test
    func undoLeavesWhatsAppAloneIfItsNoteCouldNotBeRead() async throws {
        let bridge = StandInBridge(.silentAtLook(1), blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.whatsApp)
        
        let change = try await Self.change(blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID)))
        #expect(change.isNewInWitly && !change.isNewInOtherApp)
        
        #expect(try await blocking.undo(change).get() == .onlyInWitly(appName: "WhatsApp"))
        #expect(bridge.sent.map(\.isBlocked) == [true])
        #expect(bridge.blocked == [Self.whatsApp.id])
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
    }
    
    @Test
    func undoLeavesABlockThatWasInWitlyBefore() async throws {
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let userID = Self.person(Self.whatsApp)
        clientProxy.ignoredUsersPublisher = .init([userID])
        let blocking = Self.blocking(clientProxy, bridge)
        
        let change = try await Self.change(blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID)))
        #expect(!change.isNewInWitly && change.isNewInOtherApp)
        
        #expect(try await blocking.undo(change).get() == .done)
        #expect(bridge.blocked.isEmpty)
        #expect(!clientProxy.unignoreUserCalled)
    }
    
    @Test
    func aBlockThatChangesNothingHasNoUndo() async throws {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let userID = Self.person(Self.whatsApp)
        clientProxy.ignoredUsersPublisher = .init([userID])
        let blocking = Self.blocking(clientProxy, bridge)
        
        #expect(try await blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID)).get() == .done)
        #expect(try await blocking.block(userID, in: nil).get() == .done)
    }
    
    /// Where no page is left to say it.
    @Test
    func anUndoThatIsNotConfirmedIsSaidInAToast() async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let blocking = Self.blocking(clientProxy, bridge)
        let indicators = UserIndicatorControllerMock()
        let userID = Self.person(Self.whatsApp)
        let change = try await Self.change(blocking.block(userID, in: blocking.chat(Self.whatsApp.id, with: userID)))
        
        blocking.showNotice(change, bottomPadding: 24, in: indicators)
        let notice = try #require(indicators.submitIndicatorDelayReceivedArguments?.indicator)
        #expect(notice.witlyUndo?.text == "Blocked in Witly and WhatsApp")
        #expect(notice.witlyStay == .seconds(5))
        #expect(!clientProxy.unignoreUserCalled, "Only a tap takes it back.")
        
        bridge.behaviour = .refuses
        notice.witlyUndo?.onUndo?()
        #expect(indicators.retractIndicatorWithIdReceivedId == notice.id)
        try await Self.wait { indicators.submitIndicatorDelayCallsCount == 2 }
        #expect(indicators.submitIndicatorDelayReceivedArguments?.indicator.title == "Unblocked only in Witly")
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
    }
    
    // MARK: - Unblock
    
    @Test
    func unblockUndoesBoth() async throws {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.whatsApp)
        
        #expect(try await blocking.unblock(userID, in: blocking.chat(Self.whatsApp.id, with: userID)).get() == .done)
        
        #expect(bridge.sent == [.init(roomID: Self.whatsApp.id, isBlocked: false)])
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
        #expect(await blocking.people(blockedInWitly: []).places.isEmpty)
    }
    
    /// Else it could undo a block that the user made in Instagram itself.
    @Test
    func whoIsOnlyBlockedInWitlyIsNotUnblockedInTheOtherApp() async throws {
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([Self.instagram])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.instagram)
        
        #expect(try await blocking.unblock(userID, in: blocking.chat(Self.instagram.id, with: userID)).get() == .done)
        #expect(bridge.sent.isEmpty)
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
    }
    
    /// The block could still arrive.
    @Test
    func aBlockThatIsStillOpenIsTakenBack() async {
        let bridge = StandInBridge(.refuses)
        let blocking = Self.blocking([Self.whatsApp], bridge)
        let userID = Self.person(Self.whatsApp)
        let chat = blocking.chat(Self.whatsApp.id, with: userID)
        
        _ = await blocking.block(userID, in: chat)
        _ = await blocking.unblock(userID, in: chat)
        #expect(bridge.sent.map(\.isBlocked) == [true, false])
    }
    
    @Test
    func whoIsOnlyBlockedInWhatsAppIsUnblockedThere() async throws {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(Self.whatsApp)
        
        #expect(try await blocking.unblock(userID, in: blocking.chat(Self.whatsApp.id, with: userID), isBlockedInWitly: false).get() == .done)
        #expect(bridge.sent.map(\.isBlocked) == [false])
        #expect(!clientProxy.unignoreUserCalled)
    }
    
    /// They stay in "Blocked people" until the bridge has confirmed it, also after the app was closed.
    @Test(arguments: [WitlyPlatformIdentity.whatsapp, .instagram])
    func anUnblockThatIsNotConfirmedKeepsThemInTheList(platform: WitlyPlatformIdentity) async throws {
        let chat = platform == .instagram ? Self.instagram : Self.whatsApp
        let place = platform == .instagram ? WitlyBlockPlace.fromWitly(since: StandInBridge.date) : .onlyInWhatsApp
        let bridge = StandInBridge(.refuses, blocked: [chat.id])
        let clientProxy = Self.clientProxy([chat])
        let blocking = Self.blocking(clientProxy, bridge)
        let userID = Self.person(chat)
        
        let answer = try await blocking.unblock(userID, in: blocking.chat(chat.id, with: userID)).get()
        #expect(answer == .onlyInWitly(appName: chat.platform.displayName ?? ""))
        #expect(clientProxy.unignoreUserReceivedInvocations == [userID])
        #expect(await blocking.people(blockedInWitly: []).places == [userID: place])
        
        // After a restart only the bridge's note is left.
        WitlyOpenBlocks.setBlock(chat.id, isOpen: false)
        WitlyOpenBlocks.setUnblock(chat.id, isOpen: false)
        let restarted = Self.blocking([chat], bridge)
        let people = await restarted.people(blockedInWitly: [])
        #expect(people.places == [userID: place])
        #expect(people.inOtherApps.map(\.id) == [userID])
        
        bridge.behaviour = .confirms
        #expect(try await restarted.unblock(userID, in: people.chats[userID], isBlockedInWitly: false).get() == .done)
        #expect(await restarted.people(blockedInWitly: []).places.isEmpty)
    }
    
    @Test
    func withoutAnyAnswerTheyStayInTheListToo() async throws {
        let bridge = StandInBridge(.silent)
        let blocking = Self.blocking([Self.whatsApp], bridge)
        let userID = Self.person(Self.whatsApp)
        
        #expect(try await blocking.unblock(userID, in: blocking.chat(Self.whatsApp.id, with: userID)).get() == .onlyInWitly(appName: "WhatsApp"))
        #expect(await blocking.people(blockedInWitly: []).places == [userID: .unchecked(appName: "WhatsApp")])
        
        // The bridge answers again, and they aren't blocked there.
        bridge.behaviour = .confirms
        #expect(await blocking.people(blockedInWitly: []).places.isEmpty)
    }
    
    // MARK: - Where they are blocked
    
    @Test
    func everybodyHasTheirPlace() async {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id, Self.instagram.id])
        let blocking = Self.blocking([Self.whatsApp, Self.instagram, Self.slack, Self.matrix], bridge)
        let blocked = [Self.instagram, Self.slack, Self.matrix].map(Self.person)
        
        let people = await blocking.people(blockedInWitly: blocked)
        
        #expect(people.places == [Self.person(Self.whatsApp): .onlyInWhatsApp,
                                  Self.person(Self.instagram): .fromWitly(since: StandInBridge.date),
                                  Self.person(Self.slack): .onlyInWitly,
                                  Self.person(Self.matrix): .onlyInWitly])
        #expect(Set(people.chats.keys) == [Self.person(Self.whatsApp), Self.person(Self.instagram)])
        #expect(people.hasInstagram && people.isRead && people.uncheckedApps.isEmpty)
        #expect(bridge.sent.isEmpty, "Looking blocks nobody.")
    }
    
    /// The update itself changes nothing in another app.
    @Test
    func whoWasBlockedEarlierStaysOnlyInWitly() async {
        let bridge = StandInBridge()
        let blocking = Self.blocking([Self.whatsApp, Self.instagram], bridge)
        let blocked = [Self.whatsApp, Self.instagram].map(Self.person)
        #expect(await blocking.people(blockedInWitly: blocked).places == [blocked[0]: .onlyInWitly, blocked[1]: .onlyInWitly])
        #expect(bridge.sent.isEmpty)
    }
    
    @Test
    func whoIsKnownStaysWhenTheNotesCannotBeRead() async {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let blocking = Self.blocking([Self.whatsApp, Self.instagram], bridge)
        let userID = Self.person(Self.whatsApp)
        var known = await blocking.people(blockedInWitly: [])
        #expect(known.places == [userID: .onlyInWhatsApp])
        
        bridge.behaviour = .silent
        // More than once, as the page goes on reading.
        for _ in 0..<2 {
            known = await blocking.people(blockedInWitly: [], known: known)
            #expect(known.places == [userID: .unchecked(appName: "WhatsApp")])
            #expect(known.inOtherApps.map(\.id) == [userID])
            #expect(known.uncheckedApps == ["WhatsApp", "Instagram"])
        }
        
        bridge.behaviour = .confirms
        known = await blocking.people(blockedInWitly: [], known: known)
        #expect(known.places == [userID: .onlyInWhatsApp])
        #expect(known.uncheckedApps.isEmpty)
    }
    
    /// Nor somebody whom nobody blocked there.
    @Test
    func whoWasUnblockedDoesNotComeBackWithoutAnAnswer() async {
        let bridge = StandInBridge(blocked: [Self.whatsApp.id])
        let blocking = Self.blocking([Self.whatsApp, Self.instagram], bridge)
        var known = await blocking.people(blockedInWitly: [Self.person(Self.instagram)])
        #expect(known.places[Self.person(Self.instagram)] == .onlyInWitly)
        
        known.remove(Self.person(Self.whatsApp))
        bridge.behaviour = .silent
        #expect(await blocking.people(blockedInWitly: [], known: known).places.isEmpty)
    }
    
    @Test
    func onlyTheAppWithoutAnAnswerIsNamed() async {
        let bridge = StandInBridge(.silent)
        #expect(await Self.blocking([Self.instagram, Self.slack], bridge).people(blockedInWitly: []).uncheckedApps == ["Instagram"])
        #expect(await Self.blocking([Self.slack], bridge).people(blockedInWitly: []).uncheckedApps.isEmpty)
    }
    
    @Test
    func theDateIsAskedForOnce() async {
        let bridge = StandInBridge(blocked: [Self.instagram.id])
        let blocking = Self.blocking([Self.instagram], bridge)
        let userID = Self.person(Self.instagram)
        let first = await blocking.people(blockedInWitly: [userID])
        let second = await blocking.people(blockedInWitly: [userID], known: first)
        #expect(second.places == first.places)
        #expect(bridge.dates == 1)
    }
    
    @Test
    func somebodyFromAnAppInAGroupMayBeBlockedThereToo() async {
        let blocking = Self.blocking([], StandInBridge())
        #expect(await blocking.place(of: Self.person(Self.whatsApp), in: nil) == nil)
        #expect(await blocking.place(of: Self.person(Self.slack), in: nil) == .onlyInWitly)
        #expect(await blocking.place(of: Self.person(Self.matrix), in: nil) == .onlyInWitly)
    }
    
    // MARK: - Words
    
    @Test
    func theWordsAreTheApprovedOnes() throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        #expect(WitlyBlockPlace.onlyInWitly.text == "Only in Witly")
        #expect(WitlyBlockPlace.alsoOnWhatsApp.text == "Also on WhatsApp")
        #expect(WitlyBlockPlace.onlyInWhatsApp.text == "Blocked in WhatsApp")
        #expect(WitlyBlockPlace.fromWitly(since: nil).text == "Blocked from Witly")
        let since = WitlyBlockPlace.fromWitly(since: StandInBridge.date).text
        #expect(since.hasPrefix("Blocked from Witly on "))
        // A line can end before the date, but not inside it.
        #expect(since.split(separator: " ").count == 5, "\(since)")
        #expect(since.contains("2026"))
        #expect(WitlyBlockPlace.unchecked(appName: "Instagram").text == "Couldn’t check Instagram")
        #expect(WitlyBlockWords.unchecked([]) == nil)
        #expect(WitlyBlockWords.unchecked(["WhatsApp"]) == "Couldn’t check WhatsApp")
        #expect(WitlyBlockWords.unchecked(["WhatsApp", "Instagram"]) == "Couldn’t check WhatsApp and Instagram")
        #expect(UntranslatedL10n.screenWitlySettingsBlockedUncheckedNote == "People blocked there may be missing here.")
        #expect(WitlyBlockWords.uncheckedFoot([]) == nil)
        #expect(WitlyBlockWords.uncheckedFoot(["Instagram"]) == "Couldn’t check Instagram.\nPeople blocked there may be missing here.")
        #expect(WitlyBlockWords.uncheckedFoot(["WhatsApp", "Instagram"]) == "Couldn’t check WhatsApp and Instagram.\nPeople blocked there may be missing here.")
        #expect(WitlyBlockPlace.alsoOnWhatsApp.unblockNote == "They won’t be able to message or call you on WhatsApp.")
        
        let refused = WitlyBlockWords.onlyInWitly(isBlocked: true, appName: "Instagram")
        #expect(refused.title == "Blocked only in Witly")
        #expect(refused.message == "You won’t see their messages in Witly. They may still be able to message and call you on Instagram.")
        let stillBlocked = WitlyBlockWords.onlyInWitly(isBlocked: false, appName: "WhatsApp")
        #expect(stillBlocked.title == "Unblocked only in Witly")
        #expect(stillBlocked.message == "They may still be blocked on WhatsApp. You can try again in Blocked people.")
        let inInstagram = try #require(WitlyBlocking.Chat(Self.instagram.summary))
        #expect(WitlyBlockWords.notice(.init(userID: "", chat: inInstagram)) == "Blocked in Witly and Instagram")
        #expect(WitlyBlockWords.notice(.init(userID: "")) == "Blocked only in Witly")
        #expect(WitlyBlockWords.reportHint(alsoIn: "WhatsApp") == "Hides all their messages, old and new. Also blocks them on WhatsApp.")
        #expect(WitlyBlockWords.reportHint(alsoIn: nil) == L10n.screenReportContentBlockUserHint)
    }
    
    @Test
    func theQuestionsSayWhatWillHappen() throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let chat = try #require(WitlyBlocking.Chat(Self.instagram.summary))
        var state = WitlyBlockState(chat: chat, isOn: true)
        #expect(state.question == "You won’t see their messages in Witly. Also blocks them on Instagram.")
        #expect(state.note(isBlocked: false) == "Also blocks them on Instagram.")
        
        state.place = .fromWitly(since: nil)
        #expect(state.unblockQuestion == "You’ll see new messages from them again. Also unblocks them on Instagram.")
        for place in [WitlyBlockPlace.onlyInWitly, .unchecked(appName: "Instagram"), nil] {
            state.place = place
            #expect(state.unblockQuestion == "You’ll see new messages from them again.")
        }
        
        #expect(WitlyBlockState(isOn: true).note(isBlocked: false) == "Only in Witly")
        #expect(WitlyBlockState(appName: "Slack", isOn: true).note(isBlocked: false) == "Only in Witly. This won’t change anything in Slack.")
        #expect(WitlyBlockState(appName: "Slack").note(isBlocked: false) == nil)
        #expect(WitlyBlockState().note(isBlocked: false) == nil)
        #expect(WitlyBlockState().question == nil)
    }
    
    // MARK: - The question
    
    @Test("Block is red, Cancel does nothing, and VoiceOver starts at the title")
    func theQuestionBeforeBlocking() {
        var count = 0
        let question = WitlyQuestion.blocking(title: "Block this person", message: "All of it.", confirm: "Block", cancel: "Cancel", isBlock: true) { count += 1 }
        #expect(question.startsAtTitle)
        #expect(question.answers.map(\.isDanger) == [true])
        #expect(!question.wayOut.isDanger)
        question.wayOut.action()
        #expect(count == 0)
        question.answers.first?.action()
        #expect(count == 1)
        #expect(WitlyQuestion.blocking(title: "", message: "", confirm: "", cancel: "", isBlock: false) { }.answers.map(\.isDanger) == [false])
    }
    
    @Test("In Blocked people it has the same words as Element's, without the red")
    func theQuestionBeforeUnblocking() {
        var count = 0
        let question = WitlyQuestion.unblocking(AlertInfo(id: "unblock", title: "Unblock user", message: "All of it.",
                                                          primaryButton: .init(title: "Unblock", role: .destructive) { count += 1 },
                                                          secondaryButton: .init(title: "Cancel", role: .cancel, action: nil)))
        #expect(question.startsAtTitle)
        #expect(question.message == "All of it.")
        #expect(question.answers.map(\.title) == ["Unblock"])
        #expect(question.answers.map(\.isDanger) == [false])
        #expect(question.wayOut.title == "Cancel")
        question.answers.first?.action()
        #expect(count == 1)
    }
    
    // MARK: - The pages
    
    @Test
    func chatInfoSaysThatItOnlyWorkedInWitly() async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let member = RoomMemberProxyMock.mockDan
        let chat = Self.chat("details", .whatsapp, member.userID)
        let bridge = StandInBridge(.refuses)
        let clientProxy = Self.clientProxy([chat])
        let indicators = UserIndicatorControllerMock()
        let viewModel = Self.chatInfo(chat, member, clientProxy, bridge, indicators)
        let context = viewModel.context
        try await deferFulfillment(context.observe(\.viewState.dmRecipientInfo)) { $0 != nil }.fulfill()
        
        context.send(viewAction: .processTapIgnore)
        #expect(context.ignoreUserRoomAlertItem?.description == "You won’t see their messages in Witly. Also blocks them on WhatsApp.")
        
        let alert = deferFulfillment(context.observe(\.alertInfo)) { $0 != nil }
        context.send(viewAction: .ignoreConfirmed)
        try await alert.fulfill()
        
        #expect(context.alertInfo?.title == "Blocked only in Witly")
        #expect(context.viewState.dmRecipientInfo?.member.isIgnored == true)
        #expect(bridge.sent == [.init(roomID: chat.id, isBlocked: true)])
        #expect(!indicators.submitIndicatorDelayReceivedInvocations.contains { $0.indicator.witlyUndo != nil }, "Never both")
    }
    
    @Test
    func chatInfoHasUndoOnceTheBridgeHasConfirmed() async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let member = RoomMemberProxyMock.mockDan
        let chat = Self.chat("details", .whatsapp, member.userID)
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([chat])
        let indicators = UserIndicatorControllerMock()
        var wasConfirmed = false
        indicators.submitIndicatorDelayClosure = { indicator, _ in
            if indicator.witlyUndo != nil {
                wasConfirmed = bridge.blocked == [chat.id]
            }
        }
        let viewModel = Self.chatInfo(chat, member, clientProxy, bridge, indicators)
        let context = viewModel.context
        try await deferFulfillment(context.observe(\.viewState.dmRecipientInfo)) { $0 != nil }.fulfill()
        
        context.send(viewAction: .ignoreConfirmed)
        try await Self.wait { Self.notice(in: indicators) != nil }
        #expect(wasConfirmed)
        #expect(Self.notice(in: indicators)?.text == "Blocked in Witly and WhatsApp")
        #expect(context.alertInfo == nil)
        #expect(context.viewState.dmRecipientInfo?.member.isIgnored == true)
        
        Self.notice(in: indicators)?.onUndo?()
        try await Self.wait { context.viewState.dmRecipientInfo?.member.isIgnored == false }
        #expect(bridge.sent.map(\.isBlocked) == [true, false])
        #expect(clientProxy.unignoreUserReceivedInvocations == [member.userID])
        #expect(context.alertInfo == nil)
    }
    
    @Test(arguments: ClosedPage.allCases, [StandInBridge.Behaviour.refuses, .unreachable])
    func anUndoThatFailsOnceThePageIsClosedIsSaidInAToast(page: ClosedPage, behaviour: StandInBridge.Behaviour) async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let bridge = StandInBridge()
        let indicators = UserIndicatorControllerMock()
        let opened = try await Self.open(page, Self.clientProxy([Self.chat("details", .whatsapp, RoomMemberProxyMock.mockDan.userID)]), bridge, indicators)
        opened.block()
        try await Self.wait { Self.notice(in: indicators) != nil }
        
        bridge.behaviour = .waits
        let looks = bridge.looks
        Self.notice(in: indicators)?.onUndo?()
        try await Self.wait { bridge.looks > looks }
        opened.stop()
        bridge.behaviour = behaviour
        
        try await Self.wait { Self.toasts(in: indicators).contains("Unblocked only in Witly") }
        #expect(!opened.hasAlert())
    }
    
    @Test(arguments: ClosedPage.allCases)
    func anUndoThatWitlyRefusesOnceThePageIsClosedIsSaidInAToast(page: ClosedPage) async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let bridge = StandInBridge()
        let indicators = UserIndicatorControllerMock()
        let clientProxy = Self.clientProxy([Self.chat("details", .whatsapp, RoomMemberProxyMock.mockDan.userID)])
        clientProxy.unignoreUserClosure = { _ in .failure(.sdkError(ClientProxyMockError.generic)) }
        let opened = try await Self.open(page, clientProxy, bridge, indicators)
        opened.block()
        try await Self.wait { Self.notice(in: indicators) != nil }
        
        bridge.behaviour = .waits
        Self.notice(in: indicators)?.onUndo?()
        opened.stop()
        bridge.behaviour = .confirms
        
        try await Self.wait { Self.toasts(in: indicators).contains(UntranslatedL10n.screenWitlyInboxActionFailed) }
    }
    
    @Test(arguments: ClosedPage.allCases)
    func aBlockConfirmedOnceThePageIsClosedHasItsNoticeAboveTheMessageField(page: ClosedPage) async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let bridge = StandInBridge(.waits)
        let indicators = UserIndicatorControllerMock()
        let opened = try await Self.open(page, Self.clientProxy([Self.chat("details", .whatsapp, RoomMemberProxyMock.mockDan.userID)]), bridge, indicators)
        let looks = bridge.looks
        opened.block()
        try await Self.wait { bridge.looks > looks }
        opened.stop()
        #expect(Self.notice(in: indicators) == nil)
        bridge.behaviour = .confirms
        
        try await Self.wait { Self.notice(in: indicators) != nil }
        #expect(Self.notice(in: indicators)?.text == "Blocked in Witly and WhatsApp")
        #expect(Self.notice(in: indicators)?.bottomPadding == 84)
        
        bridge.behaviour = .refuses
        Self.notice(in: indicators)?.onUndo?()
        try await Self.wait { Self.toasts(in: indicators).contains("Unblocked only in Witly") }
    }
    
    @Test(arguments: ClosedPage.allCases)
    func aBlockRefusedOnceThePageIsClosedIsSaidInAToast(page: ClosedPage) async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let bridge = StandInBridge(.waits)
        let indicators = UserIndicatorControllerMock()
        let opened = try await Self.open(page, Self.clientProxy([Self.chat("details", .whatsapp, RoomMemberProxyMock.mockDan.userID)]), bridge, indicators)
        let looks = bridge.looks
        opened.block()
        try await Self.wait { bridge.looks > looks }
        opened.stop()
        bridge.behaviour = .refuses
        
        try await Self.wait { Self.toasts(in: indicators).contains("Blocked only in Witly") }
        #expect(Self.notice(in: indicators) == nil)
        #expect(!opened.hasAlert())
    }
    
    /// On the page of somebody in a group, though there is a chat between the two as well.
    @Test
    func thePageOfSomebodyInAGroupSendsNothing() async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let member = RoomMemberProxyMock.mockAlice
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([Self.chat("details", .whatsapp, member.userID)])
        let roomProxy = JoinedRoomProxyMock(.init(id: "!group:example.com", name: "Group"))
        roomProxy.getMemberUserIDClosure = { _ in .success(member) }
        let indicators = UserIndicatorControllerMock()
        let viewModel = RoomMemberDetailsScreenViewModel(userID: member.userID, roomProxy: roomProxy,
                                                         userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                         analytics: AnalyticsServiceMock(.init()),
                                                         userIndicatorController: indicators,
                                                         witlyBlocking: Self.blocking(clientProxy, bridge))
        try await deferFulfillment(viewModel.context.$viewState) { $0.memberDetails != nil }.fulfill()
        
        let ignored = deferFulfillment(viewModel.context.$viewState) { $0.memberDetails?.isIgnored == true }
        viewModel.context.send(viewAction: .ignoreConfirmed)
        try await ignored.fulfill()
        
        #expect(clientProxy.ignoreUserReceivedInvocations == [member.userID])
        try await Self.wait { Self.notice(in: indicators) != nil }
        #expect(Self.notice(in: indicators)?.text == "Blocked only in Witly")
        
        let unignored = deferFulfillment(viewModel.context.$viewState) { $0.memberDetails?.isIgnored == false }
        Self.notice(in: indicators)?.onUndo?()
        try await unignored.fulfill()
        #expect(clientProxy.unignoreUserReceivedInvocations == [member.userID])
        #expect(bridge.sent.isEmpty)
    }
    
    @Test
    func blockedPeopleChangesByItself() async throws {
        let bridge = StandInBridge()
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let userID = Self.person(Self.whatsApp)
        clientProxy.ignoredUsersPublisher = .init([userID])
        let viewModel = BlockedUsersScreenViewModel(hideProfiles: true, userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                    userIndicatorController: UserIndicatorControllerMock(),
                                                    witlyBlocking: Self.blocking(clientProxy, bridge), witlyReadsAgainAfter: .milliseconds(20))
        try await deferFulfillment(viewModel.context.observe(\.viewState.witly.places)) { $0 == [userID: .onlyInWitly] }.fulfill()
        
        let changed = deferFulfillment(viewModel.context.observe(\.viewState.witly.places)) { $0 == [userID: .alsoOnWhatsApp] }
        bridge.blocked = [Self.whatsApp.id]
        try await changed.fulfill()
    }
    
    @Test
    func anUnblockThatIsNotConfirmedIsSaidInBlockedPeople() async throws {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        let bridge = StandInBridge(.refuses, blocked: [Self.whatsApp.id])
        let clientProxy = Self.clientProxy([Self.whatsApp])
        clientProxy.ignoredUsersPublisher = .init([])
        let viewModel = BlockedUsersScreenViewModel(hideProfiles: true, userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                    userIndicatorController: UserIndicatorControllerMock(),
                                                    witlyBlocking: Self.blocking(clientProxy, bridge))
        let context = viewModel.context
        try await deferFulfillment(context.observe(\.viewState.witly.isRead)) { $0 }.fulfill()
        let person = try #require(context.viewState.witly.inOtherApps.first)
        
        context.send(viewAction: .unblockUser(person))
        #expect(context.alertInfo?.message == "You’ll see new messages from them again. Also unblocks them on WhatsApp.")
        
        let alert = deferFulfillment(context.observe(\.alertInfo?.title)) { $0 == "Unblocked only in Witly" }
        context.alertInfo?.primaryButton.action?()
        try await alert.fulfill()
        
        #expect(bridge.sent == [.init(roomID: Self.whatsApp.id, isBlocked: false)])
        #expect(!clientProxy.unignoreUserCalled, "Witly's own block wasn't there.")
        #expect(context.viewState.witly.places == [person.id: .onlyInWhatsApp])
    }
    
    @Test
    func theSwitchWhileReportingDoesTheSame() async throws {
        let bridge = StandInBridge(.refuses)
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let userID = Self.person(Self.whatsApp)
        let roomProxy = JoinedRoomProxyMock(.init(id: Self.whatsApp.id, name: "Test"))
        roomProxy.reportContentReasonReturnValue = .success(())
        let viewModel = ReportContentScreenViewModel(eventID: "$event", senderID: userID, roomProxy: roomProxy, clientProxy: clientProxy,
                                                     witlyBlocking: Self.blocking(clientProxy, bridge))
        #expect(viewModel.state.witlyBlockHint == WitlyBlockWords.reportHint(alsoIn: "WhatsApp"))
        
        viewModel.state.bindings.ignoreUser = true
        let answered = deferFulfillment(viewModel.context.observe(\.viewState.bindings.witlyAlert)) { $0 != nil }
        viewModel.context.send(viewAction: .submit)
        try await answered.fulfill()
        
        #expect(roomProxy.reportContentReasonCallsCount == 1)
        #expect(bridge.sent == [.init(roomID: Self.whatsApp.id, isBlocked: true)])
        #expect(clientProxy.ignoreUserReceivedInvocations == [userID])
        
        let finished = deferFulfillment(viewModel.actions) { $0 == .submitFinished }
        viewModel.context.witlyAlert?.primaryButton.action?()
        try await finished.fulfill()
    }
    
    @Test
    func theSwitchWhileReportingHasUndoToo() async throws {
        let clientProxy = Self.clientProxy([Self.whatsApp])
        let userID = Self.person(Self.whatsApp)
        let roomProxy = JoinedRoomProxyMock(.init(id: Self.whatsApp.id, name: "Test"))
        roomProxy.reportContentReasonReturnValue = .success(())
        let blocking = Self.blocking(clientProxy, StandInBridge())
        let viewModel = ReportContentScreenViewModel(eventID: "$event", senderID: userID, roomProxy: roomProxy, clientProxy: clientProxy,
                                                     witlyBlocking: blocking)
        var actions = [ReportContentScreenViewModelAction]()
        let cancellable = viewModel.actions.sink { actions.append($0) }
        defer { cancellable.cancel() }
        
        viewModel.state.bindings.ignoreUser = true
        viewModel.context.send(viewAction: .submit)
        try await Self.wait { actions.last == .submitFinished }
        
        let change = WitlyBlocking.Change(userID: userID, chat: blocking.chat(Self.whatsApp.id, with: userID), isNewInOtherApp: true)
        #expect(actions == [.submitStarted, .witlyBlocked(change), .submitFinished])
        #expect(viewModel.context.witlyAlert == nil)
    }
    
    // MARK: - Helpers
    
    private static func change(_ result: Result<WitlyBlocking.Answer, ClientProxyError>) throws -> WitlyBlocking.Change {
        guard case .blocked(let change) = try result.get() else {
            throw ClientProxyMockError.generic
        }
        return change
    }
    
    private static func notice(in indicators: UserIndicatorControllerMock) -> WitlyUndoIndicator? {
        indicators.submitIndicatorDelayReceivedInvocations.compactMap(\.indicator.witlyUndo).last
    }
    
    private static func toasts(in indicators: UserIndicatorControllerMock) -> [String] {
        indicators.submitIndicatorDelayReceivedInvocations.filter { $0.indicator.witlyUndo == nil }.map(\.indicator.title)
    }
    
    nonisolated enum ClosedPage: CaseIterable {
        case chatInfo
        case person
    }
    
    private struct OpenedPage {
        let block: () -> Void
        let stop: () -> Void
        let hasAlert: () -> Bool
    }
    
    /// One of the two pages for Dan, in the only chat of `clientProxy`.
    private static func open(_ page: ClosedPage, _ clientProxy: ClientProxyMock, _ bridge: StandInBridge,
                             _ indicators: UserIndicatorControllerMock) async throws -> OpenedPage {
        let member = RoomMemberProxyMock.mockDan
        let chat = Self.chat("details", .whatsapp, member.userID)
        switch page {
        case .chatInfo:
            let viewModel = chatInfo(chat, member, clientProxy, bridge, indicators)
            try await deferFulfillment(viewModel.context.observe(\.viewState.dmRecipientInfo)) { $0 != nil }.fulfill()
            return .init(block: { viewModel.context.send(viewAction: .ignoreConfirmed) },
                         stop: { viewModel.stop() },
                         hasAlert: { viewModel.context.alertInfo != nil })
        case .person:
            let roomProxy = JoinedRoomProxyMock(.init(id: chat.id, name: "Test", isDirect: true, members: [.mockMe, member]))
            roomProxy.getMemberUserIDClosure = { _ in .success(member) }
            let viewModel = RoomMemberDetailsScreenViewModel(userID: member.userID, roomProxy: roomProxy,
                                                             userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                             analytics: AnalyticsServiceMock(.init()),
                                                             userIndicatorController: indicators,
                                                             witlyBlocking: blocking(clientProxy, bridge))
            try await deferFulfillment(viewModel.context.$viewState) { $0.memberDetails != nil }.fulfill()
            return .init(block: { viewModel.context.send(viewAction: .ignoreConfirmed) },
                         stop: { viewModel.stop() },
                         hasAlert: { viewModel.context.alertInfo != nil })
        }
    }
    
    private static func wait(until isRight: () -> Bool) async throws {
        for _ in 0..<500 where !isRight() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(isRight())
    }
    
    private static func chatInfo(_ chat: WitlyMadeUp.Chat, _ member: RoomMemberProxyMock, _ clientProxy: ClientProxyMock, _ bridge: StandInBridge,
                                 _ indicators: UserIndicatorControllerMock) -> RoomDetailsScreenViewModel {
        .init(roomProxy: JoinedRoomProxyMock(.init(id: chat.id, name: "Test", isDirect: true, members: [.mockMe, member])),
              userSession: UserSessionMock(.init(clientProxy: clientProxy)),
              analyticsService: AnalyticsServiceMock(.init()),
              userIndicatorController: indicators,
              notificationSettingsProxy: NotificationSettingsProxyMock(with: .init()),
              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock),
              witlyBlocking: blocking(clientProxy, bridge))
    }
    
    private static func chat(_ name: String, _ platform: WitlyPlatformIdentity, _ userID: String) -> WitlyMadeUp.Chat {
        .init(id: "!blocking-\(name):example.com", name: name, platform: platform, people: [.init(name: name, id: userID)], messages: [])
    }
    
    private static func person(_ chat: WitlyMadeUp.Chat) -> String {
        chat.people[0].id
    }
    
    /// `whatsApp` in a room that can be looked at.
    private static func summary(_ id: String, _ room: Room) -> RoomSummary {
        RoomSummary(room: room, id: id, settingsMode: .allMessages, hasUnreadMessages: false, hasUnreadMentions: false, hasUnreadNotifications: false)
    }
    
    private static func clientProxy(_ chats: [WitlyMadeUp.Chat]) -> ClientProxyMock {
        let clientProxy = ClientProxyMock(.init(userID: RoomMemberProxyMock.mockMe.userID))
        let summaries = chats.map(\.summary)
        clientProxy.staticRoomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.roomSummaryForIdentifierClosure = { id in summaries.first { $0.id == id } }
        clientProxy.ignoredUsersPublisher = .init([])
        clientProxy.ignoreUserClosure = { _ in .success(()) }
        clientProxy.unignoreUserClosure = { _ in .success(()) }
        return clientProxy
    }
    
    private static func blocking(_ chats: [WitlyMadeUp.Chat], _ bridge: StandInBridge) -> WitlyBlocking {
        blocking(clientProxy(chats), bridge)
    }
    
    private static func blocking(_ clientProxy: ClientProxyMock, _ bridge: StandInBridge) -> WitlyBlocking {
        var blocking = WitlyBlocking(clientProxy: clientProxy, bridge: bridge.bridge)
        blocking.isOn = true
        blocking.waits = Array(repeating: .milliseconds(1), count: 4)
        return blocking
    }
}

/// Keeps what it was asked, and blocks nobody.
@MainActor
final class StandInBridge {
    nonisolated enum Behaviour: Equatable {
        case confirms
        case confirmsAtLook(Int)
        /// It only tells the user so in a message of its bot, which the app doesn't see.
        case refuses
        /// Not even its notes can be read.
        case silent
        case unreachable
        /// It confirms, but this look at its notes finds nothing.
        case silentAtLook(Int)
        /// The look at its notes takes until it is something else.
        case waits
    }
    
    nonisolated struct Request: Equatable {
        let roomID: String
        let isBlocked: Bool
    }
    
    nonisolated static let date = Date(timeIntervalSince1970: 1_797_076_800)
    
    var behaviour: Behaviour
    var blocked: Set<String>
    private(set) var sent = [Request]()
    private(set) var looks = 0
    private(set) var dates = 0
    
    init(_ behaviour: Behaviour = .confirms, blocked: Set<String> = []) {
        self.behaviour = behaviour
        self.blocked = blocked
    }
    
    var bridge: WitlyBlockBridge {
        .init { roomID, isBlocked in
            self.sent.append(.init(roomID: roomID, isBlocked: isBlocked))
            switch self.behaviour {
            case .confirms, .silentAtLook: self.apply(roomID, isBlocked)
            default: break
            }
            return self.behaviour != .unreachable
        } notes: { roomIDs in
            self.looks += 1
            while self.behaviour == .waits {
                try? await Task.sleep(for: .milliseconds(1))
            }
            if case .confirmsAtLook(let look) = self.behaviour, self.looks == look, let last = self.sent.last {
                self.apply(last.roomID, last.isBlocked)
            }
            guard self.behaviour != .silent, self.behaviour != .silentAtLook(self.looks) else { return [:] }
            return Dictionary(uniqueKeysWithValues: roomIDs.map { ($0, WitlyBridgeNote(isBlocked: self.blocked.contains($0))) })
        } blockedSince: { _ in
            self.dates += 1
            return Self.date
        }
    }
    
    private func apply(_ roomID: String, _ isBlocked: Bool) {
        if isBlocked {
            blocked.insert(roomID)
        } else {
            blocked.remove(roomID)
        }
    }
}
#endif
