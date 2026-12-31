//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Shows that the reply on the idea card can be swiped, to somebody who has looked at one for a while and never swiped.
///
/// When it is right to show it is up to `WitlyRoomSuggestionsViewModel.ideaToSwipe`.
@Observable
final class WitlySwipeHint {
    nonisolated enum Phase {
        case hidden
        /// The card has moved aside, and some of the next one shows.
        case aside
        /// It goes back.
        case back
        /// With Reduce Motion: an arrow and a word beside the card, which stays where it is.
        case still
    }
    
    nonisolated struct Times {
        var wait: Duration = .seconds(5)
        /// Of the card, one way.
        var travel: Duration = .milliseconds(527)
        var stay: Duration = .milliseconds(496)
    }
    
    private(set) var phase = Phase.hidden
    
    @ObservationIgnored var times: Times
    /// Shows it as with Reduce Motion, for made-up data.
    @ObservationIgnored var isAlwaysStill = false
    @ObservationIgnored private let memory: WitlySwipeHintMemory
    @ObservationIgnored private var task: Task<Void, Never>?
    
    init(memory: WitlySwipeHintMemory, times: Times = .init()) {
        self.memory = memory
        self.times = times
    }
    
    /// Starts the wait. It counts only once it shows.
    /// - Parameters:
    ///   - isStill: Whether nothing may move.
    ///   - isAllowed: Asked once the wait is over.
    func offer(isStill: Bool, isAllowed: @escaping () -> Bool) {
        cancel()
        guard memory.isWanted else { return }
        let isStill = isStill || isAlwaysStill
        task = Task { [weak self, times] in
            try? await Task.sleep(for: times.wait)
            // Another chat may have shown it meanwhile.
            guard !Task.isCancelled, let self, memory.isWanted, isAllowed() else { return }
            memory.shown()
            guard !isStill else {
                phase = .still
                return
            }
            phase = .aside
            try? await Task.sleep(for: times.travel + times.stay)
            guard !Task.isCancelled else { return }
            phase = .back
            try? await Task.sleep(for: times.travel)
            guard !Task.isCancelled else { return }
            phase = .hidden
        }
    }
    
    func cancel() {
        task?.cancel()
        task = nil
        if phase != .hidden {
            phase = .hidden
        }
    }
    
    /// The user knows it now.
    func swiped() {
        cancel()
        memory.swiped()
    }
}

/// How often an account has seen the hint on this phone, in all of its chats, and whether it has swiped.
final class WitlySwipeHintMemory {
    private static let limit = 3
    
    private let defaults: UserDefaults?
    private let userID: String
    private(set) var count: Int
    private(set) var hasSwiped: Bool
    
    /// - Parameter defaults: where it is kept, nil for nowhere.
    init(userID: String = "", defaults: UserDefaults? = nil) {
        self.userID = userID
        self.defaults = defaults
        count = defaults?.integer(forKey: Self.countKey(userID)) ?? 0
        hasSwiped = defaults?.bool(forKey: Self.swipedKey(userID)) ?? false
    }
    
    var isWanted: Bool {
        !hasSwiped && count < Self.limit
    }
    
    func shown() {
        count += 1
        defaults?.set(count, forKey: Self.countKey(userID))
    }
    
    func swiped() {
        guard !hasSwiped else { return }
        hasSwiped = true
        defaults?.set(true, forKey: Self.swipedKey(userID))
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: countKey(userID))
        defaults.removeObject(forKey: swipedKey(userID))
    }
    
    private static func countKey(_ userID: String) -> String {
        "witly.swipe_hint.count.\(userID)"
    }
    
    private static func swipedKey(_ userID: String) -> String {
        "witly.swipe_hint.swiped.\(userID)"
    }
}
