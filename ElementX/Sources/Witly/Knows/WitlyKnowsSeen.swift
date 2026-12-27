//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// How far the user has seen each card: the date of the newest line that was on it. Anything newer is new.
///
/// Not when they opened it. Witly learns from messages some time after they were sent, so a line can turn up later with a
/// date from before that. It is kept in Matrix account data, for all of the user's devices, and holds only dates and room IDs.
final class WitlyKnowsSeen {
    static let accountDataEventType = "witly.knows_seen"
    
    private struct Content: Codable {
        /// Epoch milliseconds, by room ID or `you`.
        var seen: [String: Int64]
    }
    
    /// Nil keeps it in memory only.
    private let clientProxy: ClientProxyProtocol?
    /// Also what was saved a moment ago, which account data only returns after the next sync.
    private var seen: [String: Int64] = [:]
    
    init(clientProxy: ClientProxyProtocol? = nil, dates: [WitlyKnowsSubject: Date] = [:]) {
        self.clientProxy = clientProxy
        seen = .init(uniqueKeysWithValues: dates.map { (Self.key(for: $0), Self.milliseconds($1)) })
    }
    
    /// Nil when the user never saw the card.
    func date(for subject: WitlyKnowsSubject) async -> Date? {
        _ = await update()
        return seen[Self.key(for: subject)].map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }
    
    /// The user saw a card whose newest line is from this date. Nil when no line has one.
    func save(_ date: Date?, for subject: WitlyKnowsSubject) async {
        let isUpdated = await update()
        let key = Self.key(for: subject)
        let milliseconds = date.map(Self.milliseconds) ?? 0
        guard seen[key].map({ $0 < milliseconds }) ?? true else { return }
        seen[key] = milliseconds
        
        // What couldn't be read must not be replaced.
        guard isUpdated, let clientProxy, let data = try? JSONEncoder().encode(Content(seen: seen)) else { return }
        _ = await clientProxy.setWitlyAccountDataEvent(eventType: Self.accountDataEventType, content: String(decoding: data, as: UTF8.self))
    }
    
    // MARK: - Private
    
    /// Adds what the user's other devices saved. False when it couldn't be read.
    private func update() async -> Bool {
        guard let clientProxy else { return true }
        guard case .success(let json) = await clientProxy.witlyAccountDataEvent(eventType: Self.accountDataEventType) else { return false }
        if let json, let content = try? JSONDecoder().decode(Content.self, from: Data(json.utf8)) {
            seen.merge(content.seen, uniquingKeysWith: max)
        }
        return true
    }
    
    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }
    
    private static func key(for subject: WitlyKnowsSubject) -> String {
        switch subject {
        case .you: "you"
        case .chat(let roomID): roomID
        }
    }
}
