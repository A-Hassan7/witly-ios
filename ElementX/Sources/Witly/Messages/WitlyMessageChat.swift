//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// What the menu of a held message asks about its chat. Nothing is looked up until it does.
struct WitlyMessageChat {
    let platform: () -> WitlyPlatformIdentity
    /// How often the user edited a message. Nil if that isn't known.
    let editCount: (_ eventID: String) async -> Int?
}

extension WitlyMessageChat {
    init(roomID: String, clientProxy: ClientProxyProtocol) {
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
    }
}
