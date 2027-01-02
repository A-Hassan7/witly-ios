//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import MatrixRustSDK
import SwiftUI

/// What the menu of a held message asks about its chat. Nothing is looked up until it does.
struct WitlyMessageChat {
    let platform: () -> WitlyPlatformIdentity
    /// How often the user edited a message. Nil if that isn't known.
    let editCount: (_ eventID: String) async -> Int?
    /// Sends again what couldn't be sent: the message, or an edit or a reaction. Nil if there is nothing to send any more.
    let retry: (_ itemID: TimelineItemIdentifier) -> (() -> Void)?
    /// Sends again what reached the user's own server but not the other app, or removes a reaction once more. False if it didn't work.
    let resend: (_ undelivered: WitlyUndelivered, _ original: String?, _ latestEdit: String?) async -> Bool
    /// Whether that was done before, so that it isn't offered once more.
    let wasSentAgain: (_ undelivered: WitlyUndelivered) -> Bool
    let videoPermission: WitlyVideoPermission
    /// Where the bubbles are on the screen, for the one that is held.
    let places = WitlyMenuPlaces()
    
    /// Takes its pictures at once: the keyboard goes next, and the chat moves with it. Nil if the message isn't on the screen.
    func held(_ itemID: TimelineItemIdentifier) -> WitlyHeldMessage? {
        let id = itemID.uniqueID
        guard WitlyRedesign.showsHeldMessage, let frame = places.frame(of: id), let window = places.window(of: id),
              let picture = places.pictureOfEnd(of: id, maxHeight: window.bounds.height) else { return nil }
        let insets = window.safeAreaInsets
        return .init(frame: frame, picture: picture, background: places.picture(around: id), ground: places.pictureBehindCell(of: id),
                     window: .init(size: window.bounds.size, top: insets.top, left: insets.left, bottom: insets.bottom, right: insets.right))
    }
}

extension WitlyMessageChat {
    init(roomID: String, clientProxy: ClientProxyProtocol, timelineController: TimelineControllerProtocol) {
        platform = { clientProxy.roomSummaryForIdentifier(roomID)?.platform ?? .unknown }
        editCount = { eventID in
            guard let room = clientProxy.roomSummaryForIdentifier(roomID)?.room else { return nil }
            do {
                // From what is on the phone, else from the user's own homeserver.
                let found = try await room.loadOrFetchEventWithRelations(eventId: eventID, relationFilter: [.replacement])
                let sender = found.event.senderId()
                let count = found.relatedEvents.count { $0.senderId() == sender }
                // It was edited, so without any of its edits the answer is incomplete.
                return count > 0 ? count : nil
            } catch {
                WitlyLog.warning("messages: couldn't count the edits: \(type(of: error))")
                return nil
            }
        }
        videoPermission = WitlyVideoPermission(roomID: roomID, clientProxy: clientProxy)
        let resender = WitlyResender(roomID: roomID, clientProxy: clientProxy)
        resend = { await resender.resend($0, original: $1, latestEdit: $2) }
        wasSentAgain = { resender.sentAgain.contains($0.failedEventID) }
        // As "Retry" after a tap on the red sign beside the message.
        retry = { itemID in
            guard let target = timelineController.pendingSendTarget(for: itemID) else { return nil }
            return {
                Task { await timelineController.retrySend(itemID, target: target) }
            }
        }
    }
}
