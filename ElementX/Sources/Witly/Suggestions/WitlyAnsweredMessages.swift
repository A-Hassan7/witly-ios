//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The date of the newest message in each chat that Witly already had its turn with, so that it doesn't write replies again
/// each time the chat is opened. Kept on this phone only, and nothing else about the message.
final class WitlyAnsweredMessages {
    private let defaults: UserDefaults?
    private let key: String
    /// Counts for the chats that have no date of their own. Without it, every older chat would get replies once.
    private let start: Date
    private var dates: [String: Date]
    
    /// - Parameters:
    ///   - defaults: where the dates are kept, nil for nowhere.
    ///   - now: becomes the start when there is none yet.
    init(userID: String = "", defaults: UserDefaults? = nil, now: Date = .now) {
        self.defaults = defaults
        key = Self.key(userID)
        let saved = defaults?.dictionary(forKey: key)
        dates = saved?["rooms"] as? [String: Date] ?? [:]
        if let start = saved?["start"] as? Date {
            self.start = start
        } else {
            start = now
            save()
        }
    }
    
    func date(for roomID: String) -> Date {
        dates[roomID] ?? start
    }
    
    func answered(_ date: Date, in roomID: String) {
        guard date > self.date(for: roomID) else { return }
        dates[roomID] = date
        save()
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
    }
    
    private func save() {
        defaults?.set(["start": start, "rooms": dates], forKey: key)
    }
    
    private static func key(_ userID: String) -> String {
        "witly.answered.\(userID)"
    }
}
