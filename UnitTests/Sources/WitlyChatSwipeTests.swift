//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

/// Swiping and holding a chat in the new inbox.
struct WitlyChatSwipeTests {
    private let width = WitlyChatSwipe.buttonsWidth
    private let full = WitlyChatSwipe.full
    private let inbox = UUID()
    
    // MARK: - Swipe
    
    @Test
    func aSwipeToTheLeftOpensTheButtonsAndStaysOpen() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: -60)
        #expect(swipe.buttons == 60)
        #expect(swipe.startButtons == 0)
        // Further than the buttons are wide, it only follows slowly.
        swipe.moved("a", by: -width - 40)
        #expect(swipe.buttons == width + 10)
        #expect(!swipe.ended("a", by: -width - 40))
        #expect(swipe.isOpen("a"))
        #expect(swipe.buttons == width)
    }
    
    @Test
    func aSwipeToTheRightOpensTheOtherButtonsAndStaysOpen() async {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: 50)
        #expect(swipe.startButtons == 50)
        #expect(swipe.buttons == 0)
        #expect(!swipe.isFull)
        #expect(!swipe.ended("a", by: 50), "only the buttons do something")
        #expect(swipe.isOpen("a"))
        #expect(swipe.startButtons == width)
        #expect(swipe.buttons == 0)
        
        // The finger that swiped is no tap, also just after it lifted.
        swipe.released("a")
        #expect(!swipe.tapped("a"))
        #expect(swipe.startButtons == width)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        
        // A tap on the chat closes them, and only the next one opens it.
        #expect(!swipe.isTouching("a"), "or the tap would do nothing")
        #expect(!swipe.tapped("a"), "it only closes the buttons")
        #expect(swipe.startButtons == 0)
        #expect(!swipe.isOpen("a"))
        #expect(swipe.tapped("a"))
    }
    
    @Test
    func aFullSwipeToTheRightChangesReadOnceTheFingerLifts() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: full + 40)
        #expect(swipe.isFull)
        #expect(swipe.startButtons == full + 10, "from there on it follows slowly")
        let changesRead = swipe.ended("a", by: full + 40)
        #expect(changesRead)
        #expect(swipe.roomID == nil)
        #expect(swipe.startButtons == 0)
        #expect(!swipe.isFull)
    }
    
    /// The finger may think again.
    @Test
    func aFullSwipeThatCameBackOnlyShowsTheButtons() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: full + 20)
        swipe.moved("a", by: full - 20)
        #expect(!swipe.isFull)
        #expect(swipe.ticks == 3, "far enough, full, and not full any more")
        #expect(!swipe.ended("a", by: full - 20))
        #expect(swipe.startButtons == width)
    }
    
    @Test
    func theButtonsAtTheStartCloseToTheLeftAndGoOnToTheRight() {
        let swipe = WitlyChatSwipe()
        swipe.openStart("a")
        swipe.began("a")
        swipe.moved("a", by: -100)
        #expect(swipe.startButtons == width - 100)
        swipe.moved("a", by: -width - 60)
        #expect(swipe.startButtons == 0)
        #expect(swipe.buttons == 0, "the other two need a swipe of their own")
        #expect(!swipe.ended("a", by: -width - 60))
        #expect(!swipe.isOpen("a"))
        
        swipe.openStart("a")
        swipe.began("a")
        #expect(!swipe.ended("a", by: 10))
        #expect(swipe.startButtons == width)
        
        swipe.began("a")
        swipe.moved("a", by: full - width + 10)
        #expect(swipe.isFull)
        let changesRead = swipe.ended("a", by: full - width + 10)
        #expect(changesRead)
        #expect(!swipe.isOpen("a"))
    }
    
    /// Nor does one that came back.
    @Test(arguments: [-30.0, 0, 30])
    func aShortSwipeDoesNothing(distance: Double) {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: 100)
        swipe.moved("a", by: distance)
        let changesRead = swipe.ended("a", by: distance)
        #expect(!changesRead)
        #expect(swipe.roomID == nil)
    }
    
    /// To the right it closes them, and neither opens the others nor marks the chat, however far it goes.
    @Test
    func openButtonsAreClosedByASwipeToTheRight() {
        let swipe = WitlyChatSwipe()
        swipe.open("a")
        swipe.began("a")
        swipe.moved("a", by: 100)
        #expect(swipe.buttons == width - 100)
        swipe.moved("a", by: full + 100)
        #expect(swipe.startButtons == 0)
        #expect(!swipe.isFull)
        let changesRead = swipe.ended("a", by: full + 100)
        #expect(!changesRead)
        #expect(!swipe.isOpen("a"))
        
        // Too short to mean it.
        swipe.open("a")
        swipe.began("a")
        _ = swipe.ended("a", by: 10)
        #expect(swipe.buttons == width)
    }
    
    @Test
    func onlyOneChatIsOpen() {
        let swipe = WitlyChatSwipe()
        swipe.open("a")
        swipe.began("b")
        #expect(!swipe.isOpen("a"))
        swipe.moved("b", by: -80)
        // What still comes from the other one doesn't count.
        swipe.moved("a", by: 20)
        #expect(!swipe.ended("a", by: 60))
        #expect(swipe.isOpen("b"))
        #expect(swipe.buttons == 80)
    }
    
    @Test
    func aStoppedGestureLeavesEverythingAsItWas() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: 100)
        swipe.cancelled("a")
        #expect(swipe.roomID == nil)
        
        swipe.open("a")
        swipe.began("a")
        swipe.moved("a", by: 100)
        swipe.cancelled("a")
        #expect(swipe.buttons == width)
        
        swipe.openStart("a")
        swipe.began("a")
        swipe.moved("a", by: full)
        swipe.cancelled("a")
        #expect(swipe.startButtons == width)
        #expect(!swipe.isFull)
    }
    
    @Test
    func withReduceMotionTheRowStaysAndTheSwipeWorks() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: -100, isStill: true)
        #expect(swipe.buttons == 0)
        #expect(!swipe.ended("a", by: -100))
        #expect(swipe.isOpen("a"))
        
        swipe.close()
        swipe.began("a")
        swipe.moved("a", by: full + 20, isStill: true)
        #expect(swipe.startButtons == 0)
        let changesRead = swipe.ended("a", by: full + 20)
        #expect(changesRead)
    }
    
    /// Once per swipe, when it is far enough.
    @Test
    func itIsFeltWhenTheSwipeCounts() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: -20)
        #expect(swipe.ticks == 0)
        swipe.moved("a", by: -50)
        swipe.moved("a", by: -90)
        #expect(swipe.ticks == 1)
    }
    
    /// A button may take the end of a swipe or of a hold for a tap.
    @Test
    func theFingerThatSwipedDoesNotAlsoTap() async {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        #expect(swipe.isTouching("a"))
        #expect(!swipe.isTouching("b"))
        _ = swipe.ended("a", by: 60)
        swipe.released("a")
        #expect(swipe.isTouching("a"))
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(!swipe.isTouching("a"))
    }
    
    /// SwiftUI can take a finger for a tap although it went on to swipe.
    @Test(arguments: [-60.0, 60])
    func aSwipeFromAnOpenButtonDoesNotPressIt(distance: CGFloat) async {
        let swipe = WitlyChatSwipe()
        swipe.openStart("a")
        swipe.began("a")
        swipe.moved("a", by: distance)
        #expect(!swipe.buttonTapped("a"))
        #expect(swipe.isOpen("a"), "the swipe says what becomes of the buttons")
        let changesRead = swipe.ended("a", by: distance)
        #expect(changesRead == (distance > 0))
        swipe.released("a")
        #expect(!swipe.buttonTapped("a"), "the tap can come just after the finger lifted")
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        
        // A real tap does what the button says, and closes the buttons.
        swipe.openStart("a")
        #expect(swipe.buttonTapped("a"))
        #expect(!swipe.isOpen("a"))
    }
    
    /// The list can move another chat under the finger just before it taps.
    @Test
    func whileButtonsShowATapOnAnyChatOnlyClosesThem() {
        let swipe = WitlyChatSwipe()
        for tapped in ["kofi", "priya"] {
            swipe.open("kofi")
            #expect(!swipe.tapped(tapped))
            #expect(!swipe.isOpen("kofi"))
            #expect(swipe.roomID == nil)
            // The next one opens it.
            #expect(swipe.tapped(tapped))
        }
    }
    
    /// For example, a chat that was read on another device, with only unread ones in the list.
    @Test
    func aChatThatLeftTheListUnderTheFingerCanBeTappedAgain() {
        let swipe = WitlyChatSwipe()
        swipe.began("kofi")
        swipe.moved("kofi", by: -80)
        #expect(!swipe.tapped("kofi"))
        // Another row that goes changes nothing.
        swipe.disappeared("priya")
        #expect(swipe.isTouching("kofi"))
        
        swipe.disappeared("kofi")
        #expect(swipe.roomID == nil)
        #expect(swipe.buttons == 0)
        #expect(swipe.tapped("kofi"))
        
        swipe.held("kofi")
        swipe.disappeared("kofi")
        #expect(swipe.tapped("kofi"))
    }
    
    /// Lifting the finger must not open the chat, as that tells its sender that it was read.
    @Test
    func aHoldIsNeitherATapNorASwipe() async {
        let swipe = WitlyChatSwipe()
        #expect(swipe.held("kofi"))
        #expect(swipe.isHolding)
        #expect(!swipe.tapped("kofi"))
        swipe.began("kofi")
        swipe.moved("kofi", by: full + 100)
        #expect(swipe.startButtons == 0)
        #expect(!swipe.ended("kofi", by: full + 100))
        
        // The tap may also come late, when the menu is there.
        swipe.isMenuShown = true
        swipe.released("kofi")
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(!swipe.isHolding)
        #expect(!swipe.tapped("kofi"))
        
        swipe.isMenuShown = false
        #expect(swipe.tapped("kofi"))
    }
    
    @Test
    func theNextChatCanBeHeldAlsoIfTheLiftWasMissed() {
        let swipe = WitlyChatSwipe()
        swipe.held("kofi")
        swipe.isMenuShown = true
        swipe.isMenuShown = false
        #expect(swipe.tapped("kofi"))
        #expect(swipe.held("priya"))
    }
    
    @Test
    func aFingerThatSwipesDoesNotOpenTheMenu() {
        let swipe = WitlyChatSwipe()
        swipe.began("kofi")
        swipe.moved("kofi", by: -20)
        #expect(!swipe.held("kofi"))
        #expect(!swipe.isHolding)
        #expect(swipe.buttons == 20)
    }
    
    /// Slowly from the edge of the screen, or up and down with a pointer: no swipe, but the row stays pressed.
    @Test
    func aFingerThatMovedDoesNotOpenTheMenu() {
        let swipe = WitlyChatSwipe()
        swipe.fingerCameDown("kofi")
        swipe.fingerMoved("kofi")
        #expect(!swipe.held("kofi"))
        #expect(!swipe.isHolding)
        #expect(swipe.tapped("kofi"))
        
        // The next finger counts again.
        swipe.fingerCameDown("kofi")
        #expect(swipe.held("kofi"))
    }
    
    @Test
    func scrollingAndTheWayBackComeFirst() {
        #expect(WitlyChatSwipe.isSideways(.init(x: -300, y: 40)))
        #expect(!WitlyChatSwipe.isSideways(.init(x: 100, y: 90)))
        #expect(!WitlyChatSwipe.isSideways(.init(x: 5, y: -400)))
        
        #expect(WitlyChatSwipe.isForBack(x: 10, width: 393, isRightToLeft: false))
        #expect(!WitlyChatSwipe.isForBack(x: 60, width: 393, isRightToLeft: false))
        #expect(!WitlyChatSwipe.isForBack(x: 10, width: 393, isRightToLeft: true))
        #expect(WitlyChatSwipe.isForBack(x: 385, width: 393, isRightToLeft: true))
    }
    
    // MARK: - What a chat offers
    
    @Test
    func theMenuSaysWhatWillHappen() throws {
        let rooms = WitlyMadeUp.chats.map { HomeScreenRoom(summary: $0.summary) }
        let priya = try #require(rooms.first { $0.name == "Priya" })
        #expect(WitlyChatAction.all(for: priya, canReport: true).map(\.title) == ["Mark as read", "Unfavourite", "Mute", "Chat info", "Report chat", "Remove from Chats"])
        let mum = try #require(rooms.first { $0.name == "Mum" })
        #expect(WitlyChatAction.all(for: mum, canReport: false).map(\.title) == ["Mark as unread", "Favourite", "Mute", "Chat info", "Remove from Chats"])
        let flat = try #require(rooms.first { $0.name == "Flat 4 (no drama)" })
        #expect(WitlyChatAction.mute(flat).title == "Unmute")
        #expect(WitlyChatAction.all(for: flat, canReport: true).last == .remove(.init(appName: "WhatsApp", isGroup: true)))
        #expect(WitlyChatAction.all(for: priya, canReport: true).last == .remove(.init(appName: "WhatsApp", isGroup: false)))
        // Nobody has tried it on Instagram and Slack yet.
        for name in ["Kofi", "Design team"] {
            let room = try #require(rooms.first { $0.name == name })
            #expect(WitlyChatAction.all(for: room, canReport: true).last == .report)
        }
        // The swipe has room for one word only.
        #expect(WitlyChatAction.read(priya).shortTitle == "Read")
        #expect(WitlyChatAction.read(mum).shortTitle == "Unread")
    }
    
    // MARK: - Actions
    
    /// The bridge hands a normal receipt on, and the sender would see it in the other app.
    @Test
    func markAsReadIsNotToldToAnybody() async {
        let (actions, room, _) = setUp()
        await actions.perform(.markAsRead, roomID: "a")
        #expect(room.flagAsUnreadReceivedInvocations == [false])
        #expect(room.markAsReadReceiptTypeReceivedInvocations == [.readPrivate])
        
        await actions.perform(.markAsUnread, roomID: "a")
        #expect(room.flagAsUnreadReceivedInvocations == [false, true])
        #expect(room.markAsReadReceiptTypeCallsCount == 1)
        #expect(actions.muted == nil)
    }
    
    @Test
    func favouriteNeedsNoUndo() async {
        let (actions, room, _) = setUp()
        await actions.perform(.favourite(true), roomID: "a")
        await actions.perform(.favourite(false), roomID: "a")
        #expect(room.flagAsFavouriteReceivedInvocations == [true, false])
        #expect(actions.muted == nil)
    }
    
    /// The server can take seconds.
    @Test
    func theStarShowsBeforeTheServerAnswers() async throws {
        let (actions, room, _) = setUp()
        let list = try [listed("Kofi"), listed("Priya")]
        #expect(list.map(\.isFavourite) == [false, true])
        let answer = AsyncStream<Void>.makeStream()
        room.flagAsFavouriteClosure = { _ in
            for await _ in answer.stream { break }
            return .success(())
        }
        
        let request = Task { await actions.perform(.favourite(true), roomID: list[0].id) }
        await wait { room.flagAsFavouriteCallsCount == 1 }
        #expect(actions.shown(list).map(\.isFavourite) == [true, true])
        #expect(actions.shown(list).map(\.name) == list.map(\.name), "nothing moves up")
        answer.continuation.yield()
        await request.value
        #expect(actions.shown(list).map(\.isFavourite) == [true, true], "the list doesn't know it yet")
        
        // Once it does, another device can take the star away again.
        actions.listChanged(actions.shown(list))
        #expect(actions.shown(list).map(\.isFavourite) == [false, true])
        #expect(actions.notice == nil)
    }
    
    @Test
    func aStarThatCannotBeSavedGoesAgainAndItSaysSo() async throws {
        let (actions, room, _) = setUp()
        let kofi = try listed("Kofi")
        let priya = try listed("Priya")
        room.flagAsFavouriteReturnValue = .failure(.eventNotFound)
        await actions.perform(.favourite(true), roomID: kofi.id)
        #expect(hasFailed(actions))
        #expect(actions.shown([kofi]) == [kofi])
        await actions.perform(.favourite(false), roomID: priya.id)
        #expect(actions.shown([priya]) == [priya])
    }
    
    /// The answers could come in another order than the taps.
    @Test
    func theLastOfTwoQuickTapsCounts() async throws {
        let (actions, room, _) = setUp()
        let kofi = try listed("Kofi")
        let answer = AsyncStream<Void>.makeStream()
        room.flagAsFavouriteClosure = { _ in
            for await _ in answer.stream { break }
            return .success(())
        }
        let request = Task { await actions.perform(.favourite(true), roomID: kofi.id) }
        await wait { room.flagAsFavouriteCallsCount == 1 }
        await actions.perform(.favourite(false), roomID: kofi.id)
        #expect(room.flagAsFavouriteCallsCount == 1, "one request at a time")
        #expect(!actions.shown([kofi])[0].isFavourite)
        
        answer.continuation.finish()
        await request.value
        #expect(room.flagAsFavouriteReceivedInvocations == [true, false])
        #expect(!actions.shown([kofi])[0].isFavourite)
    }
    
    /// The list may never say it, as when another device took the star away at once.
    @Test
    func afterAWhileTheListIsRight() async throws {
        let room = JoinedRoomProxyMock(.init())
        room.flagAsFavouriteReturnValue = .success(())
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomForIdentifierClosure = { _ in .joined(room) }
        let actions = WitlyChatActions(clientProxy: clientProxy, timeForList: .milliseconds(50))
        let kofi = try listed("Kofi")
        await actions.perform(.favourite(true), roomID: kofi.id)
        #expect(actions.shown([kofi])[0].isFavourite)
        await wait { !actions.shown([kofi])[0].isFavourite }
    }
    
    private func listed(_ name: String) throws -> HomeScreenRoom {
        try #require(WitlyMadeUp.chats.map { HomeScreenRoom(summary: $0.summary) }.first { $0.name == name })
    }
    
    @Test
    func undoGivesTheChatItsOwnNotificationsBack() async {
        let (actions, _, settings) = setUp(mode: .mentionsAndKeywordsOnly)
        await actions.perform(.mute(true), roomID: "a")
        #expect(settings.setNotificationModeRoomIdModeReceivedArguments?.mode == .mute)
        #expect(actions.muted?.roomID == "a")
        
        await actions.undoMute()
        #expect(actions.muted == nil)
        #expect(settings.setNotificationModeRoomIdModeReceivedArguments?.mode == .mentionsAndKeywordsOnly)
        #expect(settings.restoreDefaultNotificationModeRoomIdCallsCount == 0)
        
        // There is nothing left to undo.
        await actions.undoMute()
        #expect(settings.setNotificationModeRoomIdModeCallsCount == 2)
    }
    
    @Test
    func undoGivesTheUsualNotificationsBackIfTheChatHadNoneOfItsOwn() async {
        let (actions, _, settings) = setUp()
        await actions.perform(.mute(true), roomID: "a")
        await actions.undoMute()
        #expect(settings.restoreDefaultNotificationModeRoomIdReceivedInvocations == ["a"])
        #expect(settings.setNotificationModeRoomIdModeCallsCount == 1)
    }
    
    /// Nothing says "Muted in Witly" before it has happened.
    @Test
    func aFailedMuteSaysSo() async throws {
        let (actions, _, settings) = setUp()
        settings.setNotificationModeRoomIdModeThrowableError = RoomProxyError.eventNotFound
        await actions.perform(.mute(true), roomID: "a")
        #expect(hasFailed(actions))
        #expect(actions.muted == nil)
        try actions.closeNotice(#require(actions.notice).id)
        #expect(actions.notice == nil)
    }
    
    /// "Unmute" would give the chat the usual notifications instead of its own.
    @Test(arguments: [.mentionsAndKeywordsOnly, nil] as [RoomNotificationModeProxy?])
    func anUndoThatFailedCanBeTriedAgain(mode: RoomNotificationModeProxy?) async throws {
        let (actions, _, settings) = setUp(mode: mode)
        await actions.perform(.mute(true), roomID: "a")
        let first = try #require(actions.notice)
        
        settings.setNotificationModeRoomIdModeThrowableError = RoomProxyError.eventNotFound
        settings.restoreDefaultNotificationModeRoomIdThrowableError = RoomProxyError.eventNotFound
        await actions.undoMute()
        // First only the message. The time of the first notice doesn't end it.
        #expect(hasFailed(actions))
        actions.closeNotice(first.id)
        await actions.undoMute()
        let message = try #require(actions.notice)
        #expect(hasFailed(actions))
        
        actions.closeNotice(message.id)
        #expect(!hasFailed(actions))
        #expect(actions.muted?.roomID == "a")
        #expect(actions.muted?.previousMode == mode)
        #expect(actions.notice?.id != first.id)
        
        settings.setNotificationModeRoomIdModeThrowableError = nil
        settings.restoreDefaultNotificationModeRoomIdThrowableError = nil
        await actions.undoMute()
        #expect(actions.notice == nil)
        if let mode {
            #expect(settings.setNotificationModeRoomIdModeReceivedArguments?.mode == mode)
        } else {
            #expect(settings.restoreDefaultNotificationModeRoomIdCallsCount == 1)
        }
    }
    
    /// The user opened a chat meanwhile. "Undo" would come up whenever they are back.
    @Test
    func anUndoThatFailsAwayFromTheInboxOnlySaysSo() async throws {
        let (actions, _, settings) = setUp()
        await actions.perform(.mute(true), roomID: "a")
        settings.restoreDefaultNotificationModeRoomIdClosure = { _ in
            actions.inboxDisappeared(inbox)
            throw RoomProxyError.eventNotFound
        }
        await actions.undoMute()
        #expect(hasFailed(actions))
        #expect(actions.muted == nil)
        
        actions.inboxAppeared(inbox)
        try actions.closeNotice(#require(actions.notice).id)
        #expect(actions.notice == nil)
    }
    
    @Test
    func leavingTheInboxEndsTheNotice() async throws {
        let (actions, _, settings) = setUp()
        await actions.perform(.mute(true), roomID: "a")
        actions.inboxDisappeared(inbox)
        #expect(actions.notice == nil)
        
        // Nor does one start there.
        await actions.perform(.mute(true), roomID: "b")
        #expect(settings.setNotificationModeRoomIdModeCallsCount == 2)
        #expect(actions.notice == nil)
        try await Task.sleep(for: WitlyChatActions.timeToReturn + .milliseconds(100))
        actions.inboxAppeared(inbox)
        #expect(actions.notice == nil)
    }
    
    /// The swipe was felt, so the user takes it for done.
    @Test
    func readUnreadAndFavouriteSayWhenTheyFail() async throws {
        let (actions, room, _) = setUp()
        await actions.perform(.markAsRead, roomID: "a")
        await actions.perform(.favourite(true), roomID: "a")
        #expect(actions.notice == nil)
        
        // The chat keeps its mark, as nothing has changed.
        room.markAsReadReceiptTypeReturnValue = .failure(.eventNotFound)
        try await expectFailure(.markAsRead, actions)
        #expect(room.flagAsUnreadCallsCount == 1)
        
        room.markAsReadReceiptTypeReturnValue = .success(())
        room.flagAsUnreadReturnValue = .failure(.eventNotFound)
        try await expectFailure(.markAsRead, actions)
        try await expectFailure(.markAsUnread, actions)
        room.flagAsFavouriteReturnValue = .failure(.eventNotFound)
        try await expectFailure(.favourite(true), actions)
    }
    
    /// The message takes its place for a moment only.
    @Test
    func anotherFailureKeepsUndo() async throws {
        let (actions, room, _) = setUp(mode: .mentionsAndKeywordsOnly)
        await actions.perform(.mute(true), roomID: "a")
        room.flagAsFavouriteReturnValue = .failure(.eventNotFound)
        await actions.perform(.favourite(true), roomID: "b")
        #expect(hasFailed(actions))
        try actions.closeNotice(#require(actions.notice).id)
        #expect(!hasFailed(actions))
        #expect(actions.muted?.roomID == "a")
        #expect(actions.muted?.previousMode == .mentionsAndKeywordsOnly)
        
        // Once the chat isn't muted any more, there is nothing to offer after the message.
        await actions.perform(.favourite(true), roomID: "b")
        await actions.perform(.mute(false), roomID: "a")
        #expect(hasFailed(actions))
        #expect(actions.muted == nil)
    }
    
    @Test
    func unmuteTakesTheNoticeAway() async {
        let (actions, _, settings) = setUp()
        await actions.perform(.mute(true), roomID: "a")
        await actions.perform(.mute(false), roomID: "a")
        #expect(settings.unmuteRoomRoomIdIsEncryptedIsOneToOneCallsCount == 1)
        #expect(actions.muted == nil)
    }
    
    /// The time of an earlier notice doesn't end a later one.
    @Test
    func theNoticeOfAnotherChatStays() async throws {
        let (actions, _, _) = setUp()
        await actions.perform(.mute(true), roomID: "a")
        let first = try #require(actions.notice)
        await actions.perform(.mute(true), roomID: "b")
        actions.closeNotice(first.id)
        let second = try #require(actions.notice)
        #expect(second.muted?.roomID == "b")
        actions.closeNotice(second.id)
        #expect(actions.muted == nil)
    }
    
    // MARK: - How long a notice stays
    
    /// "Undo" can fail at once, so that no moment without a notice lies between the two.
    @Test
    func afterAFailedUndoTheMessageGoesAndUndoIsBack() async {
        let (actions, _, settings) = setUp { notice in
            if case .failed = notice {
                .milliseconds(50)
            } else {
                .seconds(1)
            }
        }
        await actions.perform(.mute(true), roomID: "a")
        settings.restoreDefaultNotificationModeRoomIdThrowableError = RoomProxyError.eventNotFound
        await actions.undoMute()
        #expect(hasFailed(actions))
        
        await wait { !hasFailed(actions) }
        #expect(actions.muted?.roomID == "a")
        await wait { actions.notice == nil }
    }
    
    @Test
    func theNoticeOfASecondChatGoesToo() async {
        let (actions, _, _) = setUp { _ in .milliseconds(300) }
        await actions.perform(.mute(true), roomID: "a")
        await actions.perform(.mute(true), roomID: "b")
        #expect(actions.muted?.roomID == "b")
        await wait { actions.notice == nil }
    }
    
    @Test
    func aMessageWaitsUntilTheUserIsBack() async throws {
        let (actions, room, _) = setUp { _ in .milliseconds(50) }
        actions.inboxDisappeared(inbox)
        room.flagAsFavouriteReturnValue = .failure(.eventNotFound)
        await actions.perform(.favourite(true), roomID: "a")
        try await Task.sleep(for: .milliseconds(200))
        #expect(hasFailed(actions))
        
        actions.inboxAppeared(inbox)
        await wait { actions.notice == nil }
    }
    
    // MARK: - When the phone turns
    
    /// The new inbox appears before the old one disappears.
    @Test
    func aSecondInboxThatOverlapsKeepsTheNotice() async throws {
        let (actions, _, _) = setUp()
        await actions.perform(.mute(true), roomID: "a")
        let first = try #require(actions.notice)
        let turned = UUID()
        actions.inboxAppeared(turned)
        actions.inboxDisappeared(inbox)
        #expect(actions.isInboxShown)
        #expect(actions.notice == first)
        
        // Another chat that is muted then has its notice too, and that still ends with the inbox.
        await actions.perform(.mute(true), roomID: "b")
        #expect(actions.muted?.roomID == "b")
        actions.inboxDisappeared(turned)
        #expect(!actions.isInboxShown)
        #expect(actions.notice == nil)
    }
    
    /// The old one disappears first.
    @Test
    func aSecondInboxThatFollowsAtOnceKeepsTheNotice() async throws {
        let (actions, _, _) = setUp { _ in .milliseconds(300) }
        await actions.perform(.mute(true), roomID: "a")
        let first = try #require(actions.notice)
        actions.inboxDisappeared(inbox)
        #expect(actions.notice == nil)
        actions.inboxAppeared(UUID())
        #expect(actions.notice == first)
        await wait { actions.notice == nil }
    }
    
    // MARK: - Helpers
    
    private func wait(until isDone: () -> Bool) async {
        let end = ContinuousClock.now + .seconds(10)
        while !isDone(), ContinuousClock.now < end {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(isDone())
    }
    
    private func hasFailed(_ actions: WitlyChatActions) -> Bool {
        if case .failed = actions.notice {
            true
        } else {
            false
        }
    }
    
    private func expectFailure(_ action: WitlyChatAction, _ actions: WitlyChatActions) async throws {
        await actions.perform(action, roomID: "a")
        #expect(hasFailed(actions))
        try actions.closeNotice(#require(actions.notice).id)
        #expect(actions.notice == nil)
    }
    
    private func setUp(mode: RoomNotificationModeProxy? = nil,
                       stay: @escaping (WitlyChatActions.Notice) -> Duration = { $0.stay }) -> (WitlyChatActions, JoinedRoomProxyMock, NotificationSettingsProxyMock) {
        let room = JoinedRoomProxyMock(.init(id: "a"))
        let settings = NotificationSettingsProxyMock(with: .init())
        settings.getUserDefinedRoomNotificationModeRoomIdReturnValue = mode
        let clientProxy = ClientProxyMock(.init())
        clientProxy.notificationSettings = settings
        clientProxy.roomForIdentifierClosure = { _ in .joined(room) }
        let actions = WitlyChatActions(clientProxy: clientProxy, stay: stay)
        actions.inboxAppeared(inbox)
        return (actions, room, settings)
    }
}

private extension WitlyChatActions {
    /// What "Undo" would take back, now or after the message.
    var muted: Muted? {
        notice?.muted
    }
}
