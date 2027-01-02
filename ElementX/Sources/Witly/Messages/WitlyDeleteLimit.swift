//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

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

extension AlertInfo {
    /// The question before a sent message is deleted, in a chat and in the viewer for photos and files. It asks for no reason.
    static func witlyDelete(id: T, on platform: WitlyPlatformIdentity, delete: @escaping () -> Void) -> Self {
        .init(id: id,
              title: UntranslatedL10n.screenWitlyMessageDeleteTitle,
              message: platform == .slack ? UntranslatedL10n.screenWitlyMessageDeleteMessageSlack : UntranslatedL10n.screenWitlyMessageDeleteMessage,
              primaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil),
              secondaryButton: .init(title: L10n.actionDelete, role: .destructive, action: delete))
    }
    
    /// The question before a poll ends, from its own button and from the menu of the held message.
    static func witlyEndPoll(id: T, end: @escaping () -> Void) -> Self {
        .init(id: id,
              title: UntranslatedL10n.screenWitlyMessageEndPollTitle,
              message: UntranslatedL10n.screenWitlyMessageEndPollMessage,
              primaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil),
              secondaryButton: .init(title: L10n.actionEndPoll, role: .destructive, action: end))
    }
}
