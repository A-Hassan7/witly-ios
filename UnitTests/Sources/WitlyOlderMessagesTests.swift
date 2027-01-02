//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// When a chat shows the wheel above its oldest message, and the line below it. `WitlyOlderMessagesUITests` looks at both.
struct WitlyOlderMessagesTests {
    private final class Bridge {
        var json: String?
    }
    
    private let clock = ManualClock()
    private let bridge = Bridge()
    private let olderMessages: WitlyOlderMessages
    
    init() {
        olderMessages = WitlyOlderMessages(clock: clock, interval: .milliseconds(10)) { [bridge] in WitlyHistoryImport(json: bridge.json) }
        olderMessages.update(items: Self.items(["$2", "$3"]))
    }
    
    @Test("It shows only at the top of what has loaded, and only while the start of the chat hasn't")
    func topOfTheChat() {
        #expect(!olderMessages.isShown)
        olderMessages.update(hasMore: true)
        #expect(!olderMessages.isShown, "At the newest messages")
        olderMessages.update(isAtTop: true)
        #expect(olderMessages.isShown)
        olderMessages.update(isAtTop: false)
        #expect(!olderMessages.isShown)
        olderMessages.update(isAtTop: true)
        #expect(olderMessages.isShown)
        olderMessages.update(hasMore: false)
        #expect(!olderMessages.isShown, "The start of the chat is there")
    }
    
    @Test("An empty chat shows it without being at the top of anything, until its first message is there")
    func emptyChat() async throws {
        olderMessages.update(items: [PaginationIndicatorRoomTimelineItem(position: .start)])
        #expect(olderMessages.isEmpty)
        #expect(!olderMessages.isShown)
        try await showInEmptyChat()
        olderMessages.update(items: Self.items(["$3"]))
        #expect(!olderMessages.isEmpty)
        #expect(!olderMessages.isShown)
        #expect(!clock.hasPendingSleep)
    }
    
    @Test("It never shows in the middle of a chat whose first messages come within half a second")
    func emptyForAMoment() async {
        olderMessages.update(hasMore: true)
        olderMessages.update(items: Self.items([]))
        #expect(await clock.waitForScheduledSleep() == .milliseconds(500))
        clock.advance(by: .milliseconds(499))
        #expect(clock.hasPendingSleep)
        #expect(!olderMessages.isShown)
        olderMessages.update(items: Self.items(["$3"]))
        #expect(!clock.hasPendingSleep, "Nothing is left that could show it")
        #expect(!olderMessages.isShown)
    }
    
    @Test("A chat that gets empty again waits the half second again")
    func emptyAgain() async throws {
        olderMessages.update(items: Self.items([]))
        try await showInEmptyChat()
        olderMessages.update(items: Self.items(["$3"]))
        olderMessages.update(items: Self.items([]))
        #expect(!olderMessages.isShown)
        try await showInEmptyChat()
    }
    
    @Test("In an empty chat the 30 seconds start when it shows, and a pull brings it back at once")
    func nothingComesInAnEmptyChat() async throws {
        olderMessages.update(items: Self.items([]))
        try await showInEmptyChat()
        #expect(await clock.waitForScheduledSleep() == .seconds(30))
        clock.advance(by: .seconds(30))
        try await waitUntil { !olderMessages.isShown }
        olderMessages.pulled()
        #expect(olderMessages.isShown)
        #expect(await clock.waitForScheduledSleep() == .seconds(30))
    }
    
    @Test("It goes once nothing has come for 30 seconds")
    func nothingComes() async throws {
        showAtTop()
        #expect(await clock.waitForScheduledSleep() == .seconds(30))
        clock.advance(by: .seconds(29))
        #expect(olderMessages.isShown)
        #expect(clock.hasPendingSleep)
        clock.advance(by: .seconds(1))
        try await waitUntil { !olderMessages.isShown }
        // The list asks again and again, which brings nothing either.
        olderMessages.update(hasMore: true)
        #expect(!olderMessages.isShown)
    }
    
    @Test("Older messages start the 30 seconds anew, and new ones at the end don't")
    func somethingComes() async {
        showAtTop()
        await clock.waitForScheduledSleep()
        clock.advance(by: .seconds(20))
        olderMessages.update(items: Self.items(["$2", "$3", "$4"]))
        #expect(await clock.waitForScheduledSleep() == .seconds(10))
        olderMessages.update(items: Self.items(["$1", "$2", "$3", "$4"]))
        #expect(await clock.waitForScheduledSleep() == .seconds(30))
        #expect(olderMessages.isShown)
    }
    
    @Test("After it has gone it comes back with the next older messages")
    func comesBackWithMessages() async throws {
        try await showUntilItGoes()
        olderMessages.update(items: Self.items(["$2", "$3", "$4"]))
        #expect(!olderMessages.isShown, "A new message at the end")
        olderMessages.update(items: Self.items(["$1", "$2", "$3", "$4"]))
        #expect(olderMessages.isShown)
        #expect(await clock.waitForScheduledSleep() == .seconds(30))
    }
    
    @Test("After it has gone it comes back with a pull at the top")
    func comesBackWithAPull() async throws {
        try await showUntilItGoes()
        olderMessages.pulled()
        #expect(olderMessages.isShown)
        #expect(await clock.waitForScheduledSleep() == .seconds(30))
    }
    
    @Test("It goes at once if loading failed, and a pull brings it back")
    func loadingFailed() async {
        showAtTop()
        await clock.waitForScheduledSleep()
        olderMessages.loadingFailed()
        #expect(!olderMessages.isShown)
        #expect(!clock.hasPendingSleep)
        olderMessages.pulled()
        #expect(olderMessages.isShown)
    }
    
    @Test("The line is there for as long as the bridge says that it brings in chats")
    func line() async throws {
        #expect(!olderMessages.isImporting)
        let watching = Task { await olderMessages.watchImport() }
        defer { watching.cancel() }
        bridge.json = #"{"state": "importing"}"#
        try await waitUntil { olderMessages.isImporting }
        bridge.json = #"{"state": "complete"}"#
        try await waitUntil { !olderMessages.isImporting }
    }
    
    @Test("12 are above the wheel, 6 between it and the line, and 16 below them to the first bubble", arguments: [DynamicTypeSize.large, .accessibility5])
    func distances(size: DynamicTypeSize) async throws {
        showAtTop()
        let wheel = height(of: ProgressView(), size: size)
        let row = WitlyOlderMessagesView(olderMessages: olderMessages)
        let below = 16 - WitlyTokens.Space.betweenBubbles / 2 // The rest is in the row of the bubble.
        #expect(abs(height(of: row, size: size) - (12 + wheel + below)) < 1)
        
        bridge.json = #"{"state": "importing"}"#
        let watching = Task { await olderMessages.watchImport() }
        defer { watching.cancel() }
        try await waitUntil { olderMessages.isImporting }
        let line = height(of: Text(UntranslatedL10n.screenWitlyChatOlderMessages)
            .font(WitlyTokens.Fonts.note)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, WitlyTokens.Space.screenEdge), size: size)
        #expect(abs(height(of: row, size: size) - (12 + wheel + 6 + line + below)) < 1)
    }
    
    @Test("Only the bridges of WhatsApp and Instagram say it, and a thread doesn't ask", arguments: [
        (WitlyPlatformIdentity.whatsapp, TimelineKind.live, "com.witly.history_import.whatsapp"),
        (.whatsapp, .detached, "com.witly.history_import.whatsapp"),
        (.instagram, .live, "com.witly.history_import.instagram"),
        (.slack, .live, nil),
        (.unknown, .live, nil),
        (.whatsapp, .thread(rootEventID: "$1"), nil)
    ] as [(WitlyPlatformIdentity, TimelineKind, String?)])
    func importEventType(platform: WitlyPlatformIdentity, kind: TimelineKind, eventType: String?) {
        #expect(WitlyOlderMessages.importEventType(platform: platform, timelineKind: kind) == eventType)
    }
    
    // MARK: - Helpers
    
    private func height(of view: some View, size: DynamicTypeSize) -> CGFloat {
        UIHostingController(rootView: view.environment(\.dynamicTypeSize, size)).sizeThatFits(in: .init(width: 375, height: 2000)).height
    }
    
    private func showAtTop() {
        olderMessages.update(hasMore: true)
        olderMessages.update(isAtTop: true)
        #expect(olderMessages.isShown)
    }
    
    private func showInEmptyChat() async throws {
        olderMessages.update(hasMore: true)
        #expect(await clock.waitForScheduledSleep() == .milliseconds(500))
        #expect(!olderMessages.isShown)
        clock.advance(by: .milliseconds(500))
        try await waitUntil { olderMessages.isShown }
    }
    
    private func showUntilItGoes() async throws {
        showAtTop()
        await clock.waitForScheduledSleep()
        clock.advance(by: .seconds(30))
        try await waitUntil { !olderMessages.isShown }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    /// As the list has them while the start of the chat hasn't loaded.
    private static func items(_ eventIDs: [String]) -> [RoomTimelineItemProtocol] {
        [PaginationIndicatorRoomTimelineItem(position: .start)] + eventIDs.map { eventID in
            TextRoomTimelineItem(id: .event(uniqueID: .init(eventID), eventOrTransactionID: .eventID(eventID)), timestamp: .mock, isOutgoing: false,
                                 isEditable: false, canBeRepliedTo: true, sender: .init(id: "@priya:example.com"), content: .init(body: "hi"))
        }
    }
}

/// What an open chat and its list tell the wheel.
struct WitlyOlderMessagesInListTests {
    private let timelineController: TimelineControllerMock
    private let viewModel: TimelineViewModel
    private let olderMessages: WitlyOlderMessages
    
    init() throws {
        timelineController = TimelineControllerMock(.init(timelineItems: [], paginationState: .init(backward: .paginating, forward: .endReached)))
        let userSession = UserSessionMock(.init())
        viewModel = TimelineViewModel(roomProxy: JoinedRoomProxyMock(.init(name: "")),
                                      timelineController: timelineController,
                                      userSession: userSession,
                                      mediaPlayerProvider: MediaPlayerProviderMock(),
                                      userIndicatorController: UserIndicatorControllerMock(),
                                      appMediator: AppMediatorMock(.init()),
                                      analyticsService: AnalyticsServiceMock(.init()),
                                      emojiProvider: EmojiProvider(userSettings: .mock()),
                                      linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                      timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                      witlyHasNewLook: true)
        olderMessages = try #require(viewModel.context.viewState.witlyOlderMessages)
    }
    
    @Test("A chat whose messages haven't been read yet isn't an empty one")
    func opening() async throws {
        await settle()
        #expect(!olderMessages.isShown)
        #expect(!olderMessages.isEmpty)
        await receive([])
        #expect(olderMessages.isEmpty)
        // After half a second of the real clock.
        for _ in 0..<300 where !olderMessages.isShown {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(olderMessages.isShown)
    }
    
    @Test("It stays while a finger holds the list and older messages wait, and goes once they are in the list")
    func olderMessagesWait() async throws {
        let (list, table, window) = try await showList()
        defer { window.isHidden = true }
        #expect(olderMessages.isShown)
        
        list.scrollViewWillBeginDragging(table)
        await receive(Self.songs(0..<60))
        list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
        list.scrollViewDidScroll(table)
        await settle()
        #expect(olderMessages.isShown)
        
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        await settle()
        #expect(!olderMessages.isShown)
    }
    
    @Test("The drag in which it went doesn't bring it back, and the next pull does")
    func pull() async throws {
        let (list, table, window) = try await showList()
        defer { window.isHidden = true }
        
        list.scrollViewWillBeginDragging(table)
        olderMessages.loadingFailed()
        await pull(table, in: list)
        #expect(!olderMessages.isShown)
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        await settle()
        #expect(!olderMessages.isShown)
        
        list.scrollViewWillBeginDragging(table)
        await pull(table, in: list)
        #expect(olderMessages.isShown)
        list.scrollViewDidEndDragging(table, willDecelerate: false)
    }
    
    // MARK: - Helpers
    
    /// The list with three messages, which don't fill the page.
    private func showList() async throws -> (TimelineTableViewController, UITableView, UIWindow) {
        await receive(Self.songs(57..<60))
        let list = TimelineTableViewController(coordinator: .init(viewModelContext: viewModel.context),
                                               isScrolledToBottom: .constant(true),
                                               isReadMarkerVisible: .constant(false),
                                               hasNewMessagesAtBottom: .constant(false),
                                               floatingDate: .constant(nil),
                                               scrollToBottomPublisher: .init(),
                                               scrollToFirstItemForDatePublisher: .init(),
                                               scrollToReadMarkerPublisher: .init(),
                                               witlyPageLoadedPublisher: .init())
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = list
        window.isHidden = false
        window.layoutIfNeeded()
        let table = try #require(list.view.subviews.compactMap { $0 as? UITableView }.first)
        list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
        table.layoutIfNeeded()
        await settle()
        return (list, table, window)
    }
    
    private func receive(_ items: [RoomTimelineItemProtocol]) async {
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: [PaginationIndicatorRoomTimelineItem(position: .start)] + items,
                                                                isSwitchingTimelines: false))
        await settle()
    }
    
    /// Far beyond the top of the list, so that no message is in view any more.
    private func pull(_ table: UITableView, in list: TimelineTableViewController) async {
        table.contentOffset.y = 200
        list.scrollViewDidScroll(table)
        await settle()
    }
    
    /// What the chat and the list do in the next turns of the main queue, where one thing can ask for another.
    private func settle() async {
        for _ in 0..<5 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }
    
    private static func songs(_ numbers: Range<Int>) -> [RoomTimelineItemProtocol] {
        WitlyMadeUp.rows(of: numbers.map { WitlyMadeUp.text("Song \($0)", id: "$\($0)", from: WitlyMadeUp.priyaOnWhatsApp) })
    }
}
