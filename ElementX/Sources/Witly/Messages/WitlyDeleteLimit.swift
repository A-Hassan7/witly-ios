//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// For how long an app deletes a message for everyone.
enum WitlyDeleteLimit {
    private static let whatsApp: TimeInterval = 48 * 60 * 60
    
    /// Whether "Delete for everyone" still does it. WhatsApp's limit is for everybody's messages, also when a group's admin deletes.
    /// What never left the phone can always go.
    /// - Parameter date: the time to count from.
    static func allowsDeleting(_ item: EventBasedTimelineItemProtocol, on platform: WitlyPlatformIdentity, at date: Date) -> Bool {
        guard platform == .whatsapp, item.isRemoteMessage else { return true }
        return date.timeIntervalSince(item.timestamp) < whatsApp
    }
}
