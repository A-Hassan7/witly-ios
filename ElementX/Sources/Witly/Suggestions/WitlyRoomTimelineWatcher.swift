//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// Watches one room's live timeline for genuinely new **inbound** messages and drives the
/// Smart-timing burst debounce, mirroring the web engine's `suggestions/timing.ts` (Manual mode isn't
/// modelled here — v1 is always-on Smart timing; see `WitlyRoomSuggestionsViewModel`).
///
/// This is the only Witly type that touches `TimelineControllerProtocol` directly — kept separate
/// from generation/state so the debounce policy can be reasoned about (and tested) in isolation.
///
/// Guardrails (DRIVE-C3 / product-spec §7.2):
///  - only genuinely new **inbound** items fire generation, never the user's own sends;
///  - a burst of inbound messages resets the debounce timer rather than firing once per message;
///  - typing is never observed here at all, so it can never suppress a fire;
///  - a frequency cap (cooldown) prevents runaway auto-fires in a very chatty room.
@MainActor
final class WitlyRoomTimelineWatcher {
    /// Delay after the last new inbound message before firing a generation.
    static let debounceInterval: Duration = .seconds(5)
    /// Minimum gap between two auto-fires in the same room.
    static let cooldownInterval: TimeInterval = 30
    /// How many recent messages to hand the backend as context. Matches the backend's own cap
    /// (`text_msgs[-100:]` in `backend/app/ai/handlers/suggestions.py`) — raising this further
    /// would have no effect since the backend would just truncate the extra messages anyway.
    static let contextLimit = 100
    
    private let timelineController: TimelineControllerProtocol
    private let debounce: Duration
    
    private var cancellable: AnyCancellable?
    /// What waits for the chat's first message, and since when.
    private var onLoaded: (since: Date, action: () -> Void)?
    private var debounceTask: Task<Void, Never>?
    private var lastFireDate: Date?
    private var seenItemIDs: Set<TimelineItemIdentifier>
    /// The newest message timestamp seen so far. Alongside `seenItemIDs`, this is what stops a
    /// backward pagination (loading *older* history into the same array) from being misread as new
    /// activity: paginated-in items are unseen IDs too, but their timestamps are always older than
    /// this watermark, so they never qualify as "new".
    private var latestSeenTimestamp: Date
    
    /// Fires once the debounce window elapses after new inbound activity — time to generate.
    var onShouldGenerate: (() -> Void)?
    /// Fires the instant a new inbound message arrives, even before the debounce completes, so the
    /// caller can invalidate/clear whatever suggestions are currently on screen right away.
    var onNewInboundMessage: (() -> Void)?
    
    init(timelineController: TimelineControllerProtocol, debounce: Duration = WitlyRoomTimelineWatcher.debounceInterval) {
        self.timelineController = timelineController
        self.debounce = debounce
        // Snapshot existing history as "already seen" so opening a room with prior messages never
        // fires a generation on attach — only genuinely new activity should.
        let initialItems = timelineController.timelineItems
        seenItemIDs = Set(initialItems.map(\.id))
        latestSeenTimestamp =
            initialItems.compactMap { ($0 as? EventBasedTimelineItemProtocol)?.timestamp }.max()
                ?? .distantPast
        
        cancellable = timelineController.callbacks.sink { [weak self] callback in
            guard let self, case .updatedTimelineItems(let items, let isSwitchingTimelines) = callback else {
                return
            }
            processUpdate(items: items, isSwitchingTimelines: isSwitchingTimelines)
            // Not in a sink of its own, which would run first: these messages can look new, and then they end a round.
            finishLoading()
        }
    }
    
    /// Calls it once, as soon as the chat has a message to go by: a chat that was just opened has none yet.
    func whenLoaded(_ action: @escaping () -> Void) {
        guard newestMessage == nil else { return action() }
        onLoaded = (.now, action)
    }
    
    /// Replies to everything that is here now are being made, so none of it may start another round. The first update of a
    /// chat isn't looked at for news and leaves no date behind: then even a message from long ago would look new.
    func answeredNewestMessage() {
        cancelPendingGeneration()
        let dates = timelineController.timelineItems.compactMap { ($0 as? EventBasedTimelineItemProtocol)?.timestamp }
        latestSeenTimestamp = dates.reduce(latestSeenTimestamp, max)
    }
    
    func stop() {
        cancellable?.cancel()
        onLoaded = nil
        debounceTask?.cancel()
    }
    
    /// The most recent text-bearing messages in the room, oldest → newest. Media-only items collapse
    /// to their existing short placeholder body (e.g. a filename), matching how Element itself
    /// summarises them elsewhere — never the raw attachment.
    func recentContext(limit: Int = WitlyRoomTimelineWatcher.contextLimit) -> [WitlyContextMessage] {
        var out: [WitlyContextMessage] = []
        for item in timelineController.timelineItems.reversed() {
            guard let message = item as? EventBasedTimelineItemProtocol, !message.body.isEmpty
            else { continue }
            out.append(WitlyContextMessage(senderID: message.sender.id,
                                           isOwn: message.isOutgoing,
                                           body: message.body,
                                           senderDisplayName: message.sender.displayName,
                                           timestamp: Int(message.timestamp.timeIntervalSince1970 * 1000)))
            if out.count >= limit {
                break
            }
        }
        return out.reversed()
    }
    
    /// The newest message that is on the server. Nil while the timeline shows an older part of the chat.
    var newestEventID: String? {
        guard timelineController.timelineKind == .live else { return nil }
        return timelineController.timelineItems.reversed().lazy
            .filter { $0 is EventBasedTimelineItemProtocol && !($0 is StateRoomTimelineItem) }
            .compactMap(\.id.eventID)
            .first
    }
    
    /// The message to suggest replies to. Nil for the user's own messages, and for ones that aren't loaded.
    func replyTarget(eventID: String) -> WitlyReplyTarget? {
        for case let item as EventBasedTimelineItemProtocol in timelineController.timelineItems.reversed() where item.id.eventID == eventID {
            guard !item.isOutgoing, !item.body.isEmpty else { return nil }
            return .init(eventID: eventID, senderID: item.sender.id, body: item.body)
        }
        return nil
    }
    
    // MARK: - Private
    
    private func processUpdate(items: [RoomTimelineItemProtocol], isSwitchingTimelines: Bool) {
        defer { seenItemIDs = Set(items.map(\.id)) }
        
        // A full reload (e.g. jumping to a focused/pinned event) isn't new conversation activity.
        guard !isSwitchingTimelines else { return }
        
        var sawNewInbound = false
        var sawNewOwn = false
        var newWatermark = latestSeenTimestamp
        for item in items {
            guard !seenItemIDs.contains(item.id),
                  let message = item as? EventBasedTimelineItemProtocol,
                  message.timestamp > latestSeenTimestamp
            else {
                continue
            }
            newWatermark = max(newWatermark, message.timestamp)
            if message.isOutgoing {
                sawNewOwn = true
            } else if !message.body.isEmpty {
                sawNewInbound = true
            }
        }
        latestSeenTimestamp = newWatermark
        
        if sawNewInbound {
            WitlyLog.info("suggestions: new inbound message — waiting \(debounce) before generating")
            onNewInboundMessage?()
            scheduleGeneration()
        } else if sawNewOwn {
            // The user replied before Witly fired — the pending suggestion round is moot.
            WitlyLog.info("suggestions: own message sent — cancelling any pending generation")
            cancelPendingGeneration()
        }
    }
    
    /// Something that can be answered: not who joined, and nothing that can't be read (yet).
    private var newestMessage: EventBasedTimelineItemProtocol? {
        timelineController.timelineItems.reversed().lazy
            .filter { !($0 is StateRoomTimelineItem || $0 is EncryptedRoomTimelineItem || $0 is RedactedRoomTimelineItem || $0 is UnsupportedRoomTimelineItem) }
            .compactMap { $0 as? EventBasedTimelineItemProtocol }
            .first { !$0.body.isEmpty }
    }
    
    private func finishLoading() {
        guard let onLoaded, let newestMessage else { return }
        self.onLoaded = nil
        // The user wrote it while the chat was empty, so there is nothing to answer.
        guard !newestMessage.isOutgoing || newestMessage.timestamp <= onLoaded.since else { return }
        onLoaded.action()
    }
    
    private func scheduleGeneration() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self else { return }
            
            if let last = lastFireDate, Date().timeIntervalSince(last) < Self.cooldownInterval {
                WitlyLog.info("suggestions: within cooldown, skipping auto-fire")
                return
            }
            lastFireDate = Date()
            WitlyLog.info("suggestions: debounce elapsed — firing generation")
            onShouldGenerate?()
        }
    }
    
    private func cancelPendingGeneration() {
        debounceTask?.cancel()
        debounceTask = nil
    }
}
