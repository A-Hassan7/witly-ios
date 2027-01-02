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
///  - only a new last message from someone else fires generation, never the user's own sends;
///  - each message does so once, also when the chat is opened again (`WitlyAnsweredMessages`);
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
    
    private let roomID: String
    private let timelineController: TimelineControllerProtocol
    private let answered: WitlyAnsweredMessages
    private let debounce: Duration
    
    private var cancellable: AnyCancellable?
    /// What waits for the chat's first message, and since when.
    private var onLoaded: (since: Date, action: () -> Void)?
    private var debounceTask: Task<Void, Never>?
    private var lastFireDate: Date?
    /// The date of the newest message from someone else so far. An older one never counts as new: it can be from history that
    /// was just loaded.
    private(set) var latestInboundDate: Date
    /// The user's newest message so far. When it is deleted, the one before it is no news.
    private var latestOwn: (id: TimelineItemIdentifier.UniqueID, date: Date)?
    
    /// Fires with everything that is loaded, at each change of it.
    var onUpdate: (([RoomTimelineItemProtocol]) -> Void)?
    /// Fires once the debounce window elapses after new inbound activity — time to generate.
    var onShouldGenerate: (() -> Void)?
    /// Fires the instant a new inbound message arrives, even before the debounce completes, so the
    /// caller can invalidate/clear whatever suggestions are currently on screen right away.
    var onNewInboundMessage: (() -> Void)?
    /// Fires when a message of the user becomes the last one.
    var onNewOwnMessage: (() -> Void)?
    /// Fires when the user's message is the last one, and one from someone else before it never was: both came at once, as when the
    /// user answered on another device. Again with each update until Witly had its turn.
    var onMissedMessage: (() -> Void)?
    
    init(roomID: String, timelineController: TimelineControllerProtocol, answered: WitlyAnsweredMessages,
         debounce: Duration = WitlyRoomTimelineWatcher.debounceInterval) {
        self.roomID = roomID
        self.timelineController = timelineController
        self.answered = answered
        self.debounce = debounce
        // Not taken from the timeline: it is still empty when a chat opens, and the phone's own messages come in as updates.
        latestInboundDate = answered.date(for: roomID)
        
        cancellable = timelineController.callbacks.sink { [weak self] callback in
            guard let self, case .updatedTimelineItems(let items, _) = callback else { return }
            onUpdate?(items)
            processUpdate(items: items)
            // Not in a sink of its own, which would run first: these messages can look new, and then they end a round.
            finishLoading()
        }
    }
    
    var hasMessages: Bool {
        newestMessage != nil
    }
    
    /// What there was in the chat, to tell later whether something was added. A message that the server hasn't confirmed has the phone's
    /// time and gets another one, so those are only counted.
    struct Moment {
        /// Of the newest confirmed message, from anybody.
        let date: Date
        let unconfirmedCount: Int
    }
    
    var moment: Moment {
        let messages = messages
        return .init(date: messages.filter { $0.id.eventID != nil }.map(\.timestamp).max() ?? .distantPast,
                     unconfirmedCount: messages.count { $0.id.eventID == nil })
    }
    
    func hasNewMessages(since moment: Moment) -> Bool {
        messages.count { $0.id.eventID == nil || $0.timestamp > moment.date } > moment.unconfirmedCount
    }
    
    /// A message that Witly didn't have its turn with yet, also one that has not come in as an update.
    var hasUnansweredMessage: Bool {
        newestInboundDate > latestInboundDate
    }
    
    /// Whether the timeline has the end of the chat, so that a new message would be in it.
    var isLive: Bool {
        timelineController.timelineKind == .live
    }
    
    /// Of the user's messages. `distantPast` without any.
    var newestOwnDate: Date {
        timelineController.timelineItems.lazy
            .filter { !($0 is StateRoomTimelineItem) }
            .compactMap { $0 as? EventBasedTimelineItemProtocol }
            .filter(\.isOutgoing)
            .map(\.timestamp)
            .reduce(latestOwn?.date ?? .distantPast, max)
    }
    
    /// Calls it once, as soon as the chat has a message to go by: a chat that was just opened has none yet, and
    /// the server refuses a request without any.
    func whenLoaded(_ action: @escaping () -> Void) {
        guard newestMessage == nil else { return action() }
        onLoaded = (.now, action)
    }
    
    func stop() {
        cancellable?.cancel()
        onLoaded = nil
        debounceTask?.cancel()
    }
    
    /// Suggestions about the chat as it is now are being made, so none of the messages in it may start another round. Also not
    /// one that is there already but has not come in as an update yet.
    func answeredNewestMessage() {
        cancelPendingGeneration()
        latestInboundDate = newestInboundDate
        answered.answered(latestInboundDate, in: roomID)
    }
    
    /// The most recent text-bearing messages in the room, oldest → newest. Media-only items collapse
    /// to their existing short placeholder body (e.g. a filename), matching how Element itself
    /// summarises them elsewhere — never the raw attachment. What Element writes about an event, such as who joined, is no message.
    func recentContext(limit: Int = WitlyRoomTimelineWatcher.contextLimit) -> [WitlyContextMessage] {
        var out: [WitlyContextMessage] = []
        for item in timelineController.timelineItems.reversed() {
            guard let message = item as? EventBasedTimelineItemProtocol, !(message is StateRoomTimelineItem), !message.body.isEmpty
            else { continue }
            out.append(WitlyContextMessage(senderID: message.sender.id,
                                           isOwn: message.isOutgoing,
                                           body: message.body,
                                           // Not "Unknown person", which would be one name for several.
                                           senderDisplayName: WitlyPersonName.known(message.sender.displayName, of: message.sender.id),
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
    
    func message(eventID: String) -> EventBasedTimelineItemProtocol? {
        timelineController.timelineItems.lazy.compactMap { $0 as? EventBasedTimelineItemProtocol }.last { $0.id.eventID == eventID }
    }
    
    /// The message to suggest replies to. Nil for one without text, and for ones that aren't loaded.
    func replyTarget(eventID: String) -> WitlyReplyTarget? {
        for case let item as EventBasedTimelineItemProtocol in timelineController.timelineItems.reversed() where item.id.eventID == eventID {
            guard !item.body.isEmpty else { return nil }
            return .init(eventID: eventID, senderID: item.sender.id, body: item.body, isOwn: item.isOutgoing)
        }
        return nil
    }
    
    // MARK: - Private
    
    private func processUpdate(items: [RoomTimelineItemProtocol]) {
        // An older part of the chat has no news. What came in meanwhile is there when the user is back.
        guard timelineController.timelineKind == .live else { return }
        
        // Only the last message decides: after one from the user there is nothing to answer.
        guard let newest = items.reversed().lazy
            .filter({ !($0 is StateRoomTimelineItem) })
            .compactMap({ $0 as? EventBasedTimelineItemProtocol })
            .first(where: { $0.isOutgoing || !$0.body.isEmpty }) else { return }
        
        if newest.isOutgoing {
            if latestOwn.map({ $0.id != newest.id.uniqueID && $0.date < newest.timestamp }) ?? true {
                latestOwn = (newest.id.uniqueID, newest.timestamp)
                onNewOwnMessage?()
            }
            if hasUnansweredMessage {
                onMissedMessage?()
            }
            guard debounceTask != nil else { return }
            // The user replied before Witly fired — the pending suggestion round is moot.
            WitlyLog.info("suggestions: own message sent — cancelling any pending generation")
            cancelPendingGeneration()
        } else if newest.timestamp > latestInboundDate {
            latestInboundDate = newest.timestamp
            WitlyLog.info("suggestions: new inbound message — waiting \(debounce) before generating")
            onNewInboundMessage?()
            scheduleGeneration()
        }
    }
    
    private var messages: [EventBasedTimelineItemProtocol] {
        timelineController.timelineItems.compactMap { $0 is StateRoomTimelineItem ? nil : $0 as? EventBasedTimelineItemProtocol }
    }
    
    /// Something that can be answered: not who joined, and nothing that can't be read (yet).
    private var newestMessage: EventBasedTimelineItemProtocol? {
        timelineController.timelineItems.reversed().lazy
            .filter { !($0 is StateRoomTimelineItem || $0 is EncryptedRoomTimelineItem || $0 is RedactedRoomTimelineItem || $0 is UnsupportedRoomTimelineItem) }
            .compactMap { $0 as? EventBasedTimelineItemProtocol }
            .first { !$0.body.isEmpty }
    }
    
    private var newestInboundDate: Date {
        timelineController.timelineItems.lazy
            .filter { !($0 is StateRoomTimelineItem) }
            .compactMap { $0 as? EventBasedTimelineItemProtocol }
            .filter { !$0.isOutgoing }
            .map(\.timestamp)
            .reduce(latestInboundDate, max)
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
            debounceTask = nil
            // Whatever comes of it. The user can always ask.
            answered.answered(latestInboundDate, in: roomID)
            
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
