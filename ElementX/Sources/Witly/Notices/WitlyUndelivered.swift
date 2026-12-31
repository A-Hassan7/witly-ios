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
    let reason: String?
    /// False if it may have gone out all the same.
    let isCertain: Bool
    /// The name of the app that didn't get it.
    let app: String
    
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
        case .message: reasonText
        case .edit: reasonText + "\n" + (isCertain ? UntranslatedL10n.screenWitlyUndeliveredEditNote(app) : UntranslatedL10n.screenWitlyUndeliveredEditMaybeNote(app))
        case .deletion: UntranslatedL10n.screenWitlyUndeliveredDeletionNote
        }
    }
    
    private var reasonText: String {
        switch reason {
        case "too_large": UntranslatedL10n.screenWitlyUndeliveredLarge(app)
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
                marks[eventID] = .init(what: what, reason: notice.details.reason, isCertain: notice.details.isCertain, app: app)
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
    }
    
    /// Puts the marks on the messages. One that was deleted since has none, except that this didn't go out.
    func marked(_ items: [RoomTimelineItemProtocol]) -> [RoomTimelineItemProtocol] {
        guard !marks.isEmpty else { return items }
        return items.map { item in
            guard var event = item as? EventBasedTimelineItemProtocol, let eventID = event.id.eventID, let mark = marks[eventID],
                  mark.what == .deletion ? event.isRedacted : event.isOutgoing && !event.isRedacted else { return item }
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
