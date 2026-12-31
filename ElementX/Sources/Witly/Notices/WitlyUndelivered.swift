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
    }
    
    let what: What
    /// The event that failed: for an edit or a deletion not the message itself.
    let failedEventID: String
    let reason: String?
    /// False if it may have gone out all the same.
    let isCertain: Bool
    /// Whether the bridge says that trying again makes sense.
    let mayRetry: Bool
    /// The name of the app that didn't get it.
    let app: String
    
    /// Not for what would fail again, whatever the bridge says.
    var canTryAgain: Bool {
        guard mayRetry, what != .deletion else { return false }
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
        }
    }
    
    /// After a tap.
    var explanation: String {
        switch what {
        case .message: canTryAgain && !isCertain ? reasonText + "\n" + UntranslatedL10n.screenWitlyUndeliveredCheck(app) : reasonText
        case .edit: reasonText + "\n" + editNote
        case .deletion: UntranslatedL10n.screenWitlyUndeliveredDeletionNote
        }
    }
    
    private var editNote: String {
        isCertain ? UntranslatedL10n.screenWitlyUndeliveredEditNote(app) : UntranslatedL10n.screenWitlyUndeliveredEditMaybeNote(app)
    }
    
    private var reasonText: String {
        switch reason {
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

/// What the notices of the user's bridges in a chat say about what they couldn't deliver.
nonisolated struct WitlyUndeliveredNotices {
    /// By the event of the message.
    private(set) var marks = [String: WitlyUndelivered]()
    /// The events of reactions that didn't go out.
    private(set) var reactions = Set<String>()
    /// The messages that were sent again, whether or not the failed one is deleted yet.
    private(set) var replaced = Set<String>()
    
    /// - Parameter itemProxies: The oldest first. A later notice about the same message counts.
    init(in itemProxies: [TimelineItemProxy], ownUserID: String) {
        for case .event(let event) in itemProxies {
            guard case .msgLike(let content) = event.content, case .message(let message) = content.kind,
                  case .other(let type, let body) = message.msgType, WitlyNotice.kind(of: type) == .notDelivered,
                  let failedEventID = content.inReplyTo?.eventId(),
                  let notice = WitlyNotice(type: type, body: body, from: event.sender.id, ownUserID: ownUserID, roomPlatform: .unknown,
                                           json: event.item.lazyProvider.latestJson()),
                  // Nobody else can say this about the user's messages.
                  notice.isFromBot, let app = notice.platform.displayName else { continue }
            
            func mark(_ eventID: String?, _ what: WitlyUndelivered.What) {
                guard let eventID else { return }
                marks[eventID] = .init(what: what, failedEventID: failedEventID, reason: notice.details.reason, isCertain: notice.details.isCertain,
                                       mayRetry: notice.details.mayRetry, app: app)
            }
            switch notice.details.what {
            case "edit": mark(notice.details.target, .edit)
            case "deletion": mark(notice.details.target, .deletion)
            case "reaction": reactions.insert(failedEventID)
            // The emoji went with the reaction, so it can't come back yet.
            case "reaction_removal": break
            default: mark(failedEventID, .message)
            }
        }
        findReplaced(in: itemProxies)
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
        guard !marks.isEmpty || !replaced.isEmpty else { return items }
        return items.compactMap { item in
            if let eventID = (item as? EventBasedTimelineItemProtocol)?.id.eventID, replaced.contains(eventID) { return nil }
            guard var event = item as? EventBasedTimelineItemProtocol, let eventID = event.id.eventID, let mark = marks[eventID],
                  event.isOutgoing || mark.what == .deletion else { return item }
            if mark.what == .message, event.isRedacted { return nil }
            guard event.isRedacted == (mark.what == .deletion) else { return item }
            event.properties.witlyUndelivered = mark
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
