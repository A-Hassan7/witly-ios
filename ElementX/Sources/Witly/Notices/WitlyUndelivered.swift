//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// That something of the user's reached their own server but not the other app. It stands on the message itself, in the place of the
/// time, and never has a row of its own.
nonisolated struct WitlyUndelivered: Hashable {
    enum What: Hashable {
        case message, edit, deletion
        /// This one is only ever on a reaction (`WitlyKeptReaction`), not on a message.
        case reactionRemoval
    }
    
    let what: What
    /// The event that failed: for an edit or a deletion not the message itself.
    let failedEventID: String
    let reason: String?
    /// False if it may have gone out all the same.
    var isCertain: Bool
    /// Whether the bridge says that trying again makes sense.
    var mayRetry: Bool
    /// The name of the app that didn't get it.
    let app: String
    /// The connection broke off while it was sent again.
    var isUnanswered = false
    /// The reaction that is removed once more by "Try again".
    var reactionID: String?
    
    /// Nobody knows whether it went out, so it isn't sent once more.
    mutating func setUnanswered() {
        isUnanswered = true
        isCertain = false
        mayRetry = false
    }
    
    /// Not for what would fail again, whatever the bridge says.
    var canTryAgain: Bool {
        guard mayRetry, what != .deletion, what != .reactionRemoval || reactionID != nil else { return false }
        return switch reason {
        case "too_large", "unsupported", "not_allowed": false
        default: true
        }
    }
    
    var title: String {
        switch what {
        case .message: isCertain ? UntranslatedL10n.screenWitlyChatNotSent : UntranslatedL10n.screenWitlyUndeliveredMaybe
        case .edit: isCertain ? UntranslatedL10n.screenWitlyUndeliveredEdit : UntranslatedL10n.screenWitlyUndeliveredEditMaybe
        case .deletion: UntranslatedL10n.screenWitlyUndeliveredDeletion(app)
        case .reactionRemoval: isCertain ? UntranslatedL10n.screenWitlyUndeliveredReactionRemoval : UntranslatedL10n.screenWitlyUndeliveredReactionRemovalMaybe
        }
    }
    
    /// After a tap.
    var explanation: String {
        switch what {
        case .message where isUnanswered: reasonText + "\n" + UntranslatedL10n.screenWitlyUndeliveredDroppedCheck(app)
        case .message: canTryAgain && !isCertain ? reasonText + "\n" + UntranslatedL10n.screenWitlyUndeliveredCheck(app) : reasonText
        case .edit: reasonText + "\n" + editNote
        case .deletion: UntranslatedL10n.screenWitlyUndeliveredDeletionNote
        case .reactionRemoval: reasonText
        }
    }
    
    private var editNote: String {
        isCertain ? UntranslatedL10n.screenWitlyUndeliveredEditNote(app) : UntranslatedL10n.screenWitlyUndeliveredEditMaybeNote(app)
    }
    
    private var reasonText: String {
        guard !isUnanswered || what == .reactionRemoval else {
            return what == .edit ? UntranslatedL10n.screenWitlyUndeliveredEditDropped : UntranslatedL10n.screenWitlyUndeliveredDropped
        }
        return switch reason {
        case "too_large": UntranslatedL10n.screenWitlyUndeliveredLarge(app)
        // It came too late or once too often, or the chat takes no edits: the bridge doesn't say which.
        case "unsupported" where what == .edit: UntranslatedL10n.screenWitlyUndeliveredEditNotAllowed(app)
        case "unsupported": UntranslatedL10n.screenWitlyUndeliveredUnsupported(app)
        case "not_allowed": UntranslatedL10n.screenWitlyUndeliveredNotAllowed(app)
        case "not_logged_in": UntranslatedL10n.screenWitlyUndeliveredConnect(app)
        default: UntranslatedL10n.screenWitlyUndeliveredWrong
        }
    }
}

/// A reaction that the user removed and that the other app still has. The app only shows it: a new one would be a duplicate for the
/// bridge, and could never be removed again.
nonisolated struct WitlyKeptReaction: Hashable {
    let noticeID: String
    let noticedAt: Date
    /// Nil if the bridge doesn't know it, and then there is nothing to show on the message.
    let key: String?
    let messageID: String?
    /// Why, and whether removing it once more makes sense.
    let mark: WitlyUndelivered
    /// In WhatsApp and Instagram a person's new reaction takes the place of the one before.
    let isOnlyOne: Bool
    
    /// Whether two keys are the same emoji. Apps differ in the invisible sign after it that asks for its coloured or its plain form.
    static func isSame(_ key: String, _ other: String) -> Bool {
        let plain = { (key: String) in key.unicodeScalars.map(\.value).filter { $0 != 0xFE0F && $0 != 0xFE0E } }
        return plain(key) == plain(other)
    }
    
    func added(to reactions: [AggregatedReaction], ownUserID: String) -> [AggregatedReaction] {
        guard let key, !reactions.contains(where: { $0.isHighlighted && (isOnlyOne || Self.isSame($0.key, key)) }) else { return reactions }
        let me = ReactionSender(id: ownUserID, timestamp: noticedAt)
        guard let index = reactions.firstIndex(where: { Self.isSame($0.key, key) }) else {
            return reactions + [.init(accountOwnerID: ownUserID, key: key, senders: [me])]
        }
        var reactions = reactions
        reactions[index] = .init(accountOwnerID: ownUserID, key: reactions[index].key, senders: [me] + reactions[index].senders)
        return reactions
    }
}

/// What the notices of the user's bridges in a chat say about what they couldn't deliver.
nonisolated struct WitlyUndeliveredNotices {
    /// By the event of the message.
    private(set) var marks = [String: WitlyUndelivered]()
    /// The events of reactions that didn't go out.
    private(set) var reactions = Set<String>()
    /// The oldest first, and one for each reaction.
    private(set) var keptReactions = [WitlyKeptReaction]()
    /// The messages that were sent again, whether or not the failed one is deleted yet.
    private(set) var replaced = Set<String>()
    /// The notices of a bridge without kinds that stand on a message now, and so have no line of their own.
    private(set) var placed = Set<String>()
    private let ownUserID: String
    
    /// - Parameters:
    ///   - itemProxies: The oldest first. A later notice about the same message counts.
    ///   - unanswered: The failed events that may or may not have been sent again (`WitlySentAgain`).
    ///   - answered: Those that were. The bridge says nothing when a reaction is gone at last, and writes a new notice if it isn't.
    init(in itemProxies: [TimelineItemProxy], ownUserID: String, unanswered: Set<String> = [], answered: Set<String> = []) {
        self.ownUserID = ownUserID
        var places: [String: Place]?
        for case .event(let event) in itemProxies {
            guard case .msgLike(let content) = event.content, case .message(let message) = content.kind,
                  Self.mayBeRefusal(message.msgType, from: event.sender.id, ownUserID: ownUserID),
                  let failedEventID = content.inReplyTo?.eventId(),
                  let notice = WitlyNotice(message.msgType, from: event.sender.id, ownUserID: ownUserID, roomPlatform: .unknown, item: event.item),
                  notice.kind == .notDelivered || notice.kind == .notBridged,
                  // Nobody else can say this about the user's messages.
                  notice.isFromBot, let app = notice.platform.displayName else { continue }
            
            var details = notice.details
            if notice.kind == .notBridged {
                let known = places ?? Self.places(in: itemProxies)
                places = known
                // A reaction has no place to say it, and isn't taken back: old chats are full of these, and nobody waits for it any more.
                guard details.what != "reaction", let place = known[failedEventID] else { continue }
                details.what = place.what
                details.target = place.eventID
                if let noticeID = event.id.eventID { placed.insert(noticeID) }
                // It never went out, so there was nothing to delete.
                if place.what == "deletion", let mark = marks[place.eventID], mark.what == .message, mark.isCertain { continue }
            }
            
            func makeMark(_ what: WitlyUndelivered.What) -> WitlyUndelivered {
                var mark = WitlyUndelivered(what: what, failedEventID: failedEventID, reason: details.reason, isCertain: details.isCertain,
                                            mayRetry: details.mayRetry, app: app)
                if unanswered.contains(failedEventID) { mark.setUnanswered() }
                return mark
            }
            func mark(_ eventID: String?, _ what: WitlyUndelivered.What) {
                guard let eventID else { return }
                marks[eventID] = makeMark(what)
            }
            switch details.what {
            case "edit": mark(details.target, .edit)
            case "deletion": mark(details.target, .deletion)
            case "reaction": reactions.insert(failedEventID)
            case "reaction_removal":
                var mark = makeMark(.reactionRemoval)
                mark.reactionID = details.target
                if let reactionID = mark.reactionID { keptReactions.removeAll { $0.mark.reactionID == reactionID } }
                keptReactions.append(.init(noticeID: event.id.eventID ?? failedEventID, noticedAt: event.timestamp, key: details.reaction,
                                           messageID: details.message, mark: mark, isOnlyOne: notice.platform != .slack))
            default: mark(failedEventID, .message)
            }
        }
        keptReactions.removeAll { answered.contains($0.mark.failedEventID) }
        findReplaced(in: itemProxies)
    }
    
    private nonisolated struct Place {
        let what: String
        let eventID: String
    }
    
    private static func mayBeRefusal(_ message: MessageType, from senderID: String, ownUserID: String) -> Bool {
        switch message {
        case .other(let type, _): WitlyNotice.kind(of: type) == .notDelivered
        case .notice: WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID)
        default: false
        }
    }
    
    /// A bridge without kinds only names the event that failed. What that was shows on the user's own messages: it is one of them, or the
    /// newest edit of one, or what deleted one. One that isn't here stays unknown.
    private static func places(in itemProxies: [TimelineItemProxy]) -> [String: Place] {
        var places = [String: Place]()
        for case .event(let event) in itemProxies where event.isOwn {
            guard let eventID = event.id.eventID else { continue }
            places[eventID] = .init(what: "message", eventID: eventID)
            let json = event.item.lazyProvider.latestJson()
            if case .msgLike(let content) = event.content, case .redacted = content.kind {
                if let deletionID = WitlyResend.deletionID(in: json) {
                    places[deletionID] = .init(what: "deletion", eventID: eventID)
                }
            } else if let editID = WitlyResend.eventID(in: json), editID != eventID {
                places[editID] = .init(what: "edit", eventID: eventID)
            }
        }
        return places
    }
    
    /// Only looked for where something failed. Every try names the very first event, so of those that name the same one the newest counts.
    /// An edit has the whole text, so a newer one takes the place of one that failed, sent again or not.
    private mutating func findReplaced(in itemProxies: [TimelineItemProxy]) {
        guard !marks.isEmpty else { return }
        var firstEvents = [String: String]()
        var newestTries = [String: String]()
        for case .event(let event) in itemProxies where event.isOwn {
            guard let eventID = event.id.eventID else { continue }
            let json = event.item.lazyProvider.latestJson()
            if let mark = marks[eventID], mark.what == .edit,
               let newestEventID = WitlyResend.eventID(in: json), ![eventID, mark.failedEventID].contains(newestEventID) {
                marks[eventID] = nil
            }
            if let firstEventID = WitlyResend.firstEventID(in: json) {
                firstEvents[eventID] = firstEventID
                newestTries[firstEventID] = eventID
            }
        }
        for (eventID, mark) in marks where mark.what == .message {
            guard let newestTry = newestTries[firstEvents[eventID] ?? eventID], newestTry != eventID else { continue }
            marks[eventID] = nil
            replaced.insert(eventID)
        }
    }
    
    /// Puts the marks on the messages. Leaves out those that were sent again, and "Message removed" for one that never went out.
    func marked(_ items: [RoomTimelineItemProtocol]) -> [RoomTimelineItemProtocol] {
        let items = withKeptReactions(items)
        guard !marks.isEmpty || !replaced.isEmpty || !placed.isEmpty else { return items }
        return items.compactMap { item in
            if let eventID = (item as? EventBasedTimelineItemProtocol)?.id.eventID, replaced.contains(eventID) || placed.contains(eventID) { return nil }
            guard var event = item as? EventBasedTimelineItemProtocol, let eventID = event.id.eventID, let mark = marks[eventID],
                  event.isOutgoing || mark.what == .deletion else { return item }
            if mark.what == .message, event.isRedacted { return nil }
            guard event.isRedacted == (mark.what == .deletion) else { return item }
            event.properties.witlyUndelivered = mark
            return event
        }
    }
    
    private func withKeptReactions(_ items: [RoomTimelineItemProtocol]) -> [RoomTimelineItemProtocol] {
        let keptByMessage = Dictionary(grouping: keptReactions.filter { $0.key != nil && $0.messageID != nil }, by: \.messageID)
        guard !keptByMessage.isEmpty else { return items }
        return items.map { item in
            guard var event = item as? EventBasedTimelineItemProtocol, !event.isRedacted,
                  let eventID = event.id.eventID, let kept = keptByMessage[eventID] else { return item }
            // The newest first, as it is the one that counts where a person has only one.
            for reaction in kept.reversed() {
                let reactions = reaction.added(to: event.properties.reactions, ownUserID: ownUserID)
                guard let key = reaction.key, reactions != event.properties.reactions else { continue }
                event.properties.reactions = reactions
                event.properties.witlyKeptReactions[key] = reaction.mark
            }
            return event
        }
    }
}

/// Takes back the user's reactions that didn't go out, each once.
final class WitlyUndeliveredReactions {
    /// More than one page can show the same chat.
    private static var seen = Set<String>()
    
    private let isStillThere: (_ eventID: String) async -> Bool
    private let remove: (_ eventID: String) async -> Bool
    
    /// - Parameters:
    ///   - isStillThere: Whether the event is a reaction of the user's, and not removed before.
    ///   - remove: Whether it worked.
    init(isStillThere: @escaping (String) async -> Bool, remove: @escaping (String) async -> Bool) {
        self.isStillThere = isStillThere
        self.remove = remove
    }
    
    convenience init(roomProxy: JoinedRoomProxyProtocol, timeline: TimelineProxyProtocol) {
        self.init { eventID in
            guard case .success(let event) = await roomProxy.loadOrFetchEventDetails(for: eventID), event.senderId() == roomProxy.ownUserID,
                  case .messageLike(.reactionContent) = try? event.content() else { return false }
            return true
        } remove: { eventID in
            guard case .success = await timeline.redact(.eventID(eventID), reason: nil) else { return false }
            return true
        }
    }
    
    /// Whether the user has to know, as one was taken back.
    func takeBack(_ eventIDs: Set<String>) async -> Bool {
        let new = eventIDs.subtracting(Self.seen)
        Self.seen.formUnion(new)
        var hasRemoved = false
        for eventID in new where await isStillThere(eventID) {
            let isRemoved = await remove(eventID)
            WitlyLog.info("notices: took back a reaction that didn't go out: \(isRemoved)")
            hasRemoved = hasRemoved || isRemoved
        }
        return hasRemoved
    }
}
