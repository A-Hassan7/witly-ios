//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@Suite("The hint that a reply can be swiped")
final class WitlySwipeHintTests {
    private static let short = WitlySwipeHint.Times(wait: .milliseconds(30), travel: .milliseconds(20), stay: .milliseconds(20))
    private static let long = WitlySwipeHint.Times(wait: .milliseconds(30), travel: .seconds(60), stay: .seconds(60))
    
    private let suiteName = "witly-swipe-hint-\(UUID().uuidString)"
    private let defaults: UserDefaults
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }
    
    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }
    
    @Test("It waits five seconds, and the movement takes 1,550 milliseconds")
    func times() {
        let times = WitlySwipeHint.Times()
        #expect(times.wait == .seconds(5))
        #expect(times.travel * 2 + times.stay == .milliseconds(1550))
    }
    
    @Test("It comes after the wait, goes by itself and counts once")
    func shows() async throws {
        let memory = WitlySwipeHintMemory()
        let hint = WitlySwipeHint(memory: memory, times: Self.short)
        hint.offer(isStill: false) { true }
        #expect(hint.phase == .hidden)
        #expect(memory.count == 0, "the wait uses nothing up")
        try await waitUntil { memory.count == 1 }
        try await waitUntil { hint.phase == .hidden }
        #expect(memory.count == 1)
    }
    
    @Test("With Reduce Motion it stays until something ends it")
    func still() async throws {
        let hint = WitlySwipeHint(memory: .init(), times: Self.short)
        hint.offer(isStill: true) { true }
        try await waitUntil { hint.phase == .still }
        try await Task.sleep(for: .milliseconds(200))
        #expect(hint.phase == .still)
        hint.cancel()
        #expect(hint.phase == .hidden)
    }
    
    @Test("A touch during the wait uses nothing up, and one during the movement ends it")
    func cancelled() async throws {
        let memory = WitlySwipeHintMemory()
        let hint = WitlySwipeHint(memory: memory, times: Self.long)
        hint.offer(isStill: false) { true }
        hint.cancel()
        try await Task.sleep(for: .milliseconds(200))
        #expect(hint.phase == .hidden)
        #expect(memory.count == 0)
        
        hint.offer(isStill: false) { true }
        try await waitUntil { hint.phase == .aside }
        hint.cancel()
        #expect(hint.phase == .hidden)
        #expect(memory.count == 1)
    }
    
    @Test("If it isn't right any more after the wait, it doesn't show and doesn't count")
    func notAllowed() async throws {
        let memory = WitlySwipeHintMemory()
        let hint = WitlySwipeHint(memory: memory, times: Self.short)
        var wasAsked = false
        hint.offer(isStill: false) {
            wasAsked = true
            return false
        }
        try await waitUntil { wasAsked }
        #expect(hint.phase == .hidden)
        #expect(memory.count == 0)
    }
    
    @Test("At most three times in all chats, also after a restart")
    func threeTimes() async throws {
        for number in 1...3 {
            // As in another chat, or after a restart.
            let memory = WitlySwipeHintMemory(userID: "@a:b", defaults: defaults)
            #expect(memory.isWanted)
            let hint = WitlySwipeHint(memory: memory, times: Self.long)
            hint.offer(isStill: false) { true }
            try await waitUntil { hint.phase == .aside }
            #expect(memory.count == number)
            hint.cancel()
        }
        let memory = WitlySwipeHintMemory(userID: "@a:b", defaults: defaults)
        #expect(!memory.isWanted)
        let hint = WitlySwipeHint(memory: memory, times: Self.short)
        hint.offer(isStill: false) { true }
        try await Task.sleep(for: .milliseconds(200))
        #expect(memory.count == 3)
        #expect(WitlySwipeHintMemory(userID: "@other:b", defaults: defaults).isWanted, "each account has its own")
    }
    
    @Test("Never again after a swipe, and as new once the account has left the phone")
    func swiped() {
        let memory = WitlySwipeHintMemory(userID: "@a:b", defaults: defaults)
        WitlySwipeHint(memory: memory).swiped()
        #expect(!memory.isWanted)
        #expect(!WitlySwipeHintMemory(userID: "@a:b", defaults: defaults).isWanted)
        #expect(WitlySwipeHintMemory(userID: "@other:b", defaults: defaults).isWanted)
        
        WitlySwipeHintMemory.forget(userID: "@a:b", defaults: defaults)
        #expect(WitlySwipeHintMemory(userID: "@a:b", defaults: defaults).isWanted)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(condition())
    }
}
