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
    
    // MARK: - Swipe
    
    @Test
    func aSwipeToTheLeftOpensTheButtonsAndStaysOpen() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: -60)
        #expect(swipe.buttons == 60)
        #expect(swipe.read == 0)
        // Further than the buttons are wide, it only follows slowly.
        swipe.moved("a", by: -width - 40)
        #expect(swipe.buttons == width + 10)
        #expect(!swipe.ended("a", by: -width - 40))
        #expect(swipe.isOpen("a"))
        #expect(swipe.buttons == width)
    }
    
    @Test
    func aSwipeToTheRightChangesReadOnceTheFingerLifts() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: 50)
        #expect(swipe.read == 50)
        #expect(swipe.buttons == 0)
        let changesRead = swipe.ended("a", by: 50)
        #expect(changesRead)
        #expect(swipe.roomID == nil)
        #expect(swipe.read == 0)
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
    
    /// To the right it closes them, and doesn't mark the chat as well.
    @Test
    func openButtonsAreClosedByASwipeToTheRight() {
        let swipe = WitlyChatSwipe()
        swipe.open("a")
        swipe.began("a")
        swipe.moved("a", by: 100)
        #expect(swipe.buttons == width - 100)
        #expect(swipe.read == 0)
        let changesRead = swipe.ended("a", by: 100)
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
    }
    
    @Test
    func withReduceMotionTheRowStaysAndTheSwipeWorks() {
        let swipe = WitlyChatSwipe()
        swipe.began("a")
        swipe.moved("a", by: -100, isStill: true)
        #expect(swipe.buttons == 0)
        #expect(!swipe.ended("a", by: -100))
        #expect(swipe.isOpen("a"))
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
        #expect(WitlyChatAction.all(for: priya, canReport: true).map(\.title) == ["Mark as read", "Unfavourite", "Mute", "Chat info", "Report chat"])
        let mum = try #require(rooms.first { $0.name == "Mum" })
        #expect(WitlyChatAction.all(for: mum, canReport: false).map(\.title) == ["Mark as unread", "Favourite", "Mute", "Chat info"])
        let flat = try #require(rooms.first { $0.name == "Flat 4 (no drama)" })
        #expect(WitlyChatAction.mute(flat).title == "Unmute")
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
    func aFailedMuteSaysSo() async {
        let (actions, _, settings) = setUp()
        settings.setNotificationModeRoomIdModeThrowableError = RoomProxyError.eventNotFound
        var failures: [String] = []
        let cancellable = actions.failures.sink { failures.append($0) }
        await actions.perform(.mute(true), roomID: "a")
        #expect(actions.muted == nil)
        #expect(failures == ["Failed muting this chat, please try again."])
        cancellable.cancel()
    }
    
    /// "Unmute" would give the chat the usual notifications instead of its own.
    @Test
    func anUndoThatFailedCanBeTriedAgain() async throws {
        let (actions, _, settings) = setUp(mode: .mentionsAndKeywordsOnly)
        await actions.perform(.mute(true), roomID: "a")
        let first = try #require(actions.muted)
        var failures: [String] = []
        let cancellable = actions.failures.sink { failures.append($0) }
        
        settings.setNotificationModeRoomIdModeThrowableError = RoomProxyError.eventNotFound
        await actions.undoMute()
        #expect(failures == ["Failed unmuting this chat, please try again."])
        let second = try #require(actions.muted)
        #expect(second.roomID == "a")
        #expect(second.previousMode == .mentionsAndKeywordsOnly)
        // The time of the first notice doesn't end this one.
        actions.closeNotice(first.id)
        #expect(actions.muted == second)
        
        settings.setNotificationModeRoomIdModeThrowableError = nil
        await actions.undoMute()
        #expect(actions.muted == nil)
        #expect(settings.setNotificationModeRoomIdModeReceivedArguments?.mode == .mentionsAndKeywordsOnly)
        #expect(failures.count == 1)
        cancellable.cancel()
    }
    
    /// The swipe was felt, so the user takes it for done.
    @Test
    func readUnreadAndFavouriteSayWhenTheyFail() async {
        let (actions, room, _) = setUp()
        var failures: [String] = []
        let cancellable = actions.failures.sink { failures.append($0) }
        await actions.perform(.markAsRead, roomID: "a")
        await actions.perform(.favourite(true), roomID: "a")
        #expect(failures.isEmpty)
        
        room.markAsReadReceiptTypeReturnValue = .failure(.eventNotFound)
        await actions.perform(.markAsRead, roomID: "a")
        #expect(failures.count == 1)
        room.flagAsUnreadReturnValue = .failure(.eventNotFound)
        await actions.perform(.markAsRead, roomID: "a")
        await actions.perform(.markAsUnread, roomID: "a")
        #expect(failures.count == 3)
        room.flagAsFavouriteReturnValue = .failure(.eventNotFound)
        await actions.perform(.favourite(true), roomID: "a")
        #expect(failures == Array(repeating: "We encountered an issue. Please try again.", count: 4))
        #expect(actions.muted == nil)
        cancellable.cancel()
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
        let first = try #require(actions.muted)
        await actions.perform(.mute(true), roomID: "b")
        actions.closeNotice(first.id)
        let second = try #require(actions.muted)
        #expect(second.roomID == "b")
        actions.closeNotice(second.id)
        #expect(actions.muted == nil)
    }
    
    // MARK: - Helpers
    
    private func setUp(mode: RoomNotificationModeProxy? = nil) -> (WitlyChatActions, JoinedRoomProxyMock, NotificationSettingsProxyMock) {
        let room = JoinedRoomProxyMock(.init(id: "a"))
        let settings = NotificationSettingsProxyMock(with: .init())
        settings.getUserDefinedRoomNotificationModeRoomIdReturnValue = mode
        let clientProxy = ClientProxyMock(.init())
        clientProxy.notificationSettings = settings
        clientProxy.roomForIdentifierClosure = { _ in .joined(room) }
        return (WitlyChatActions(clientProxy: clientProxy), room, settings)
    }
}
