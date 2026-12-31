//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import Observation
import SwiftUI

/// The chats the user switched Witly off in. The setting belongs to the account, so the backend has it. What it said last is
/// kept on this device for when it can't be reached. "Switch Witly off in a chat" in AGChat's `docs/mobile-integration.md`.
@Observable
final class WitlyChatsOff {
    /// The same list for what is built from plain values, such as the menu of a message.
    private(set) static var current: Set<String> = []
    
    /// The one switched off last first.
    private(set) var roomIDs: [String]
    
    /// Witly is off in a chat where it wasn't by the last answer, whichever device did it.
    @ObservationIgnored var onSwitchedOff: () -> Void = { }
    /// Told of every list that is taken, also one from the backend.
    @ObservationIgnored var onChange: (([String]) -> Void)?
    
    @ObservationIgnored private let service: WitlyContextServiceProtocol
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let key: String
    /// Goes up with every change made here, so that a list asked for before it isn't taken after it.
    @ObservationIgnored private var changeCount = 0
    @ObservationIgnored private var cancellable: AnyCancellable?
    
    /// - Parameter defaults: where the last answer is kept, nil for nowhere.
    init(service: WitlyContextServiceProtocol, userID: String = "", defaults: UserDefaults? = nil) {
        self.service = service
        self.defaults = defaults
        key = "witly.off.\(userID)"
        roomIDs = defaults?.stringArray(forKey: key) ?? []
        if defaults != nil {
            Self.current = Set(roomIDs)
        }
    }
    
    func isOff(_ roomID: String) -> Bool {
        roomIDs.contains(roomID)
    }
    
    /// Now, and each time the app comes to the front, as the user can have switched on another device.
    func keepCurrent() {
        cancellable = NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in Task { await self?.load() } }
        Task { await load() }
    }
    
    /// False when the backend couldn't say, which keeps the last answer.
    @discardableResult
    func load() async -> Bool {
        do {
            var count: Int
            var loaded: [String]
            repeat {
                count = changeCount
                loaded = try await service.offChats()
            } while count != changeCount
            set(loaded)
            return true
        } catch {
            WitlyLog.warning("off: loading failed: \(type(of: error))")
            return false
        }
    }
    
    /// What the backend has just done or said about one chat.
    func changed(_ roomID: String, isOff: Bool) {
        changeCount += 1
        let others = roomIDs.filter { $0 != roomID }
        set(isOff ? [roomID] + others : others)
    }
    
    private func set(_ new: [String]) {
        let isMore = !Set(new).isSubset(of: roomIDs)
        roomIDs = new
        Self.current = Set(new)
        defaults?.set(new, forKey: key)
        if isMore {
            onSwitchedOff()
        }
        onChange?(new)
    }
}
