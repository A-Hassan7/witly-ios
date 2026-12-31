//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Messages that aren't sent yet because an earlier one in the chat failed. The SDK sends a chat's messages in their order, so
/// they wait until the user has sent that one again or removed it.
enum WitlyWaitingMessages {
    /// Only messages after the failed one count: what comes before it isn't held up by it. A failure that passes by itself, such as
    /// a missing network, needs nothing from the user, and then nothing has to wait for them either.
    static func ids(in timelineItems: [RoomTimelineItemProtocol]) -> Set<TimelineItemIdentifier> {
        var isBehindFailure = false
        var ids = Set<TimelineItemIdentifier>()
        for case let item as EventBasedTimelineItemProtocol in timelineItems {
            switch item.properties.deliveryStatus {
            case .sendingFailed(.unknown(_, witlyIsTemporary: true)):
                break
            case .sendingFailed:
                isBehindFailure = true
            case .sending where isBehindFailure:
                ids.insert(item.id)
            case .sending, .sent, .none:
                break
            }
        }
        return ids
    }
}
