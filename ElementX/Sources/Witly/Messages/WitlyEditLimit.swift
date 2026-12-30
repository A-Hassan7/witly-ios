//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// How long, and how often, an app lets the user change a message that was sent. The bridge refuses an edit after that.
///
/// These are the limits of the bridges, in `capabilities.go` of mautrix-whatsapp and mautrix-meta. Slack has none of its own: a
/// workspace can set one, which only its bridge knows. In a chat of no known app there is nothing to say.
nonisolated struct WitlyEditLimit: Equatable {
    /// What is left of it for one message.
    struct Left: Equatable {
        /// Rounded up, so that the last minute is 1.
        let minutes: Int
        /// Nil if the app doesn't count edits, or how many there were isn't known.
        let edits: Int?
    }
    
    let minutes: Int
    /// Nil if the app doesn't count them.
    let edits: Int?
    
    /// Nil if the app has no limit, or none that is known.
    init?(platform: WitlyPlatformIdentity) {
        switch platform {
        case .whatsapp: (minutes, edits) = (15, nil)
        case .instagram: (minutes, edits) = (15, 5)
        case .slack, .unknown: return nil
        }
    }
    
    /// Nil once the message can't be edited any more.
    /// - Parameters:
    ///   - sentAt: when the message was sent. The clock of the phone can be behind the server's.
    ///   - now: the time to count from.
    ///   - editCount: how often the message was edited. Nil if that isn't known.
    func left(sentAt: Date, now: Date, editCount: Int?) -> Left? {
        let seconds = Double(minutes * 60) - max(now.timeIntervalSince(sentAt), 0)
        guard seconds > 0 else { return nil }
        let editsLeft = edits.flatMap { edits in editCount.map { edits - $0 } }
        if let editsLeft, editsLeft <= 0 {
            return nil
        }
        return .init(minutes: Int((seconds / 60).rounded(.up)), edits: editsLeft)
    }
}
