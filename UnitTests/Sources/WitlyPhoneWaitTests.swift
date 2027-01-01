//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// Chats says that the import from WhatsApp waits for the phone, from what the bridge wrote.
struct WitlyPhoneWaitTests {
    private final class Bridge {
        var json: String?
        var readCount = 0
        var spoken: [String] = []
    }
    
    private nonisolated static let waiting = #"{"state": "importing", "waiting_for_phone": true, "phone_progress": 40, "phone_last_ts": 1798700000000}"#
    private nonisolated static let goingOn = #"{"state": "importing", "phone_progress": 45}"#
    /// Nothing came for 15 minutes.
    private nonisolated static let stopped = #"{"state": "complete", "phone_progress": 45}"#
    private nonisolated static let complete = #"{"state": "complete", "phone_progress": 100}"#
    
    private let bridge = Bridge()
    private let inboxID = UUID()
    
    @Test("Only an import that is going on can wait for the phone", arguments: [
        (Self.waiting, true),
        (Self.goingOn, false),
        (#"{"state": "importing"}"#, false),
        (#"{"state": "importing", "waiting_for_phone": false}"#, false),
        (#"{"state": "importing", "waiting_for_phone": "yes"}"#, false),
        (#"{"state": "importing", "waiting_for_phone": true}"#, true),
        (#"{"state": "complete", "waiting_for_phone": true}"#, false),
        (#"{"state": "something new", "waiting_for_phone": true}"#, false),
        (Self.stopped, false),
        (Self.complete, false)
    ] as [(String, Bool)])
    func eventContent(json: String, waitsForPhone: Bool) throws {
        #expect(try #require(WitlyHistoryImport(json: json)).waitsForPhone == waitsForPhone)
    }
    
    @Test("An event that is missing or can't be read says nothing", arguments: [nil, "", "{}", "[]", #"{"waiting_for_phone": true}"#] as [String?])
    func unreadableEvent(json: String?) {
        #expect(WitlyHistoryImport(json: json) == nil)
    }
    
    @Test("It reads the event of WhatsApp from the account data on the phone, and hears about the connection")
    func clientProxy() async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.witlyAccountDataEventEventTypeReturnValue = .success(Self.waiting)
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
        let phoneWait = WitlyPhoneWait(clientProxy: clientProxy, network: network.asCurrentValuePublisher())
        let watching = Task { await phoneWait.watch() }
        defer { watching.cancel() }
        try await waitUntil { phoneWait.isWaiting }
        #expect(clientProxy.witlyAccountDataEventEventTypeReceivedEventType == "com.witly.history_import.whatsapp")
        #expect(phoneWait.trouble == nil)
        network.send(.unreachable)
        try await waitUntil { phoneWait.trouble == .noSignal }
    }
    
    @Test("Once it can be seen it stays for the shortest time, also if the phone goes on at once")
    func shortestTime() async throws {
        let minimum = Duration.milliseconds(600)
        let phoneWait = makePhoneWait(minimum: minimum)
        let watching = Task { await phoneWait.watch() }
        defer { watching.cancel() }
        phoneWait.setSeen(true, in: inboxID)
        bridge.json = Self.waiting
        try await waitUntil { phoneWait.isWaiting }
        let start = ContinuousClock.now
        bridge.json = Self.goingOn
        try await waitUntil { !phoneWait.isWaiting }
        // It was seen a moment before the test noticed.
        #expect(start.duration(to: .now) > minimum - .milliseconds(200))
    }
    
    @Test("What nobody saw goes at once, and so does what was left behind")
    func unseen() async throws {
        let phoneWait = makePhoneWait(minimum: .seconds(600))
        bridge.json = Self.waiting
        let watching = Task { await phoneWait.watch() }
        try await waitUntil { phoneWait.isWaiting }
        bridge.json = Self.complete
        try await waitUntil { !phoneWait.isWaiting }
        
        // The user leaves Chats, and the import ends meanwhile.
        phoneWait.setSeen(true, in: inboxID)
        bridge.json = Self.waiting
        try await waitUntil { phoneWait.isWaiting }
        watching.cancel()
        await watching.value
        phoneWait.setSeen(false, in: inboxID)
        bridge.json = Self.complete
        phoneWait.setSeen(true, in: inboxID)
        let watchingAgain = Task { await phoneWait.watch() }
        defer { watchingAgain.cancel() }
        try await waitUntil { !phoneWait.isWaiting }
    }
    
    @Test("It knows about the import also while the phone isn't waited for, until all is there")
    func importing() async throws {
        let phoneWait = makePhoneWait(minimum: .zero)
        let watching = Task { await phoneWait.watch() }
        defer { watching.cancel() }
        for (json, isImporting) in [(Self.goingOn, true), (Self.waiting, true), (Self.complete, false), (Self.goingOn, true), (Self.stopped, false)] {
            try await write(json)
            #expect(phoneWait.isImporting == isImporting)
        }
    }
    
    @Test("VoiceOver says it once per import, also if that stops and goes on later")
    func announcement() async throws {
        let phoneWait = makePhoneWait(minimum: .zero)
        let watching = Task { await phoneWait.watch() }
        defer { watching.cancel() }
        
        bridge.json = Self.waiting
        try await waitUntil { phoneWait.isWaiting }
        #expect(bridge.spoken.isEmpty)
        phoneWait.setSeen(true, in: inboxID)
        #expect(bridge.spoken == ["Waiting for WhatsApp. Opening it on your phone may help."])
        
        for json in [Self.goingOn, Self.waiting, Self.stopped, Self.goingOn, Self.waiting] {
            try await write(json)
            #expect(phoneWait.isWaiting == (json == Self.waiting))
        }
        #expect(bridge.spoken.count == 1)
        
        for json in [Self.complete, #"{"state": "importing"}"#, Self.waiting] {
            try await write(json)
        }
        #expect(bridge.spoken.count == 2)
    }
    
    // MARK: - Helpers
    
    private func makePhoneWait(minimum: Duration) -> WitlyPhoneWait {
        WitlyPhoneWait(minimum: minimum, interval: .milliseconds(10), calmInterval: .milliseconds(10), read: { [bridge] in
            bridge.readCount += 1
            return bridge.json
        }, announce: { [bridge] in
            bridge.spoken.append($0)
        })
    }
    
    /// Returns once it was read, and what follows from it was done.
    private func write(_ json: String) async throws {
        bridge.json = json
        let count = bridge.readCount
        try await waitUntil { bridge.readCount >= count + 2 }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}
