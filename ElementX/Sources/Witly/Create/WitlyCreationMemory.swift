//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// What this phone remembers about creations, by their id: which it asked for and still has to show in the pill, how the
/// user liked them, and what was counted. Nothing of it leaves the phone, and no words, chats or pictures are in it.
@Observable
final class WitlyCreationMemory {
    nonisolated enum Rating: String, Codable, CaseIterable {
        case good
        case notFunny
    }
    
    private nonisolated struct Entry: Codable {
        var date: Date
        /// Asked for on this phone, and neither opened, sent nor put away since.
        var isAwaited = false
        /// Asked for on this phone, also after it was put away. Nil in what was saved before this was.
        var isOwn: Bool?
        /// The user swiped the pill away, so only the small sign in the title line shows it.
        var isSmall: Bool?
        var rating: Rating?
        var counted: Set<WitlyIdeaEvent> = []
    }
    
    /// Longer than the server keeps a creation.
    private static let lifetime: TimeInterval = 8 * 24 * 60 * 60
    
    /// Those in use, so that a sign-out reaches them.
    private static let open = NSHashTable<WitlyCreationMemory>.weakObjects()
    
    private var entries: [WitlyCreation.ID: Entry] {
        didSet { save() }
    }
    
    /// Its account has signed out, so nothing is saved any more.
    @ObservationIgnored private var isClosed = false
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let key: String
    
    /// - Parameter defaults: where it is kept, nil for nowhere.
    init(userID: String = "", defaults: UserDefaults? = nil, now: Date = .now) {
        self.defaults = defaults
        key = Self.key(userID: userID)
        let saved = defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode([WitlyCreation.ID: Entry].self, from: $0) } ?? [:]
        entries = saved.filter { $0.value.date > now.addingTimeInterval(-Self.lifetime) }
        Self.open.add(self)
        if entries.count < saved.count {
            save()
        }
    }
    
    /// At a sign-out. A chat that is still on the screen by then can't bring anything back.
    static func remove(userID: String, from defaults: UserDefaults) {
        let key = key(userID: userID)
        for memory in open.allObjects where memory.key == key && memory.defaults === defaults {
            memory.isClosed = true
        }
        defaults.removeObject(forKey: key)
    }
    
    // MARK: - In the pill
    
    func isAwaited(_ id: WitlyCreation.ID) -> Bool {
        entries[id]?.isAwaited ?? false
    }
    
    /// Whether it was asked for on this phone, also one that was put away while it was being made.
    func isOwn(_ id: WitlyCreation.ID) -> Bool {
        isAwaited(id) || entries[id]?.isOwn == true
    }
    
    func asked(for id: WitlyCreation.ID) {
        change(id) {
            $0.isAwaited = true
            $0.isOwn = true
            $0.isSmall = nil
        }
    }
    
    /// It isn't shown any more.
    func putAway(_ id: WitlyCreation.ID) {
        guard isAwaited(id) else { return }
        change(id) { $0.isAwaited = false }
    }
    
    func isSmall(_ id: WitlyCreation.ID) -> Bool {
        entries[id]?.isSmall ?? false
    }
    
    /// Changes only how it shows. It is still awaited, also after a restart.
    func setSmall(_ isSmall: Bool, _ id: WitlyCreation.ID) {
        guard isAwaited(id), self.isSmall(id) != isSmall else { return }
        change(id) { $0.isSmall = isSmall }
    }
    
    // MARK: - How it was
    
    func rating(of id: WitlyCreation.ID) -> Rating? {
        entries[id]?.rating
    }
    
    func rate(_ rating: Rating?, _ id: WitlyCreation.ID) {
        change(id) { $0.rating = rating }
    }
    
    // MARK: - Counting
    
    /// True the first time only, also after a restart. Of "Good" and "Not funny" only the first counts.
    func isFirst(_ event: WitlyIdeaEvent, of id: WitlyCreation.ID) -> Bool {
        let counted = entries[id]?.counted ?? []
        guard counted.isDisjoint(with: event.isRating ? [.good, .notFunny] : [event]) else { return false }
        change(id) { $0.counted.insert(event) }
        return true
    }
    
    func forget(_ id: WitlyCreation.ID) {
        entries[id] = nil
    }
    
    // MARK: - Private
    
    private static func key(userID: String) -> String {
        "witly.creations.\(userID)"
    }
    
    private func change(_ id: WitlyCreation.ID, _ change: (inout Entry) -> Void) {
        var entry = entries[id] ?? .init(date: .now)
        change(&entry)
        entries[id] = entry
    }
    
    private func save() {
        guard let defaults, !isClosed else { return }
        if entries.isEmpty {
            defaults.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: key)
        }
    }
}
