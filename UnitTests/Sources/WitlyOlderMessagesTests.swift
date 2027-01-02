//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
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
    func emptyChat() {
        olderMessages.update(items: [PaginationIndicatorRoomTimelineItem(position: .start)])
        #expect(olderMessages.isEmpty)
        #expect(!olderMessages.isShown)
        olderMessages.update(hasMore: true)
        #expect(olderMessages.isShown)
        olderMessages.update(items: Self.items(["$3"]))
        #expect(!olderMessages.isEmpty)
        #expect(!olderMessages.isShown)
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
    
    private func showAtTop() {
        olderMessages.update(hasMore: true)
        olderMessages.update(isAtTop: true)
        #expect(olderMessages.isShown)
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
