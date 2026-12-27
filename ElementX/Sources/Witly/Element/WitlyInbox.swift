//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Customer-visible inbox chrome decisions (Phase 1 UX v0.5). Each flag only hides a surface; the
/// underlying coordinators, view actions and room-list filters stay in place so they can come back.
///
/// Platform provenance, badges and the platform filter live in `WitlyPlatformIdentity`, `WitlyPlatformIndex`,
/// `WitlyInboxFilter` and `WitlyPlatformViews`.
/// Everything here is read from main-actor UI code, so it keeps the target's default isolation
/// (it references `RoomListFilter`, which is main-actor by default).
enum WitlyInbox {
    /// The bottom Spaces/Chats tab switcher. The Spaces tab and its flow coordinator are still built and started.
    static let showsSpacesTab = false
    /// The new-chat plus button in the inbox header.
    static let showsHeaderNewChatButton = false
    /// The space-filter button in the inbox header.
    static let showsHeaderSpaceFilterButton = false
    
    /// The legacy "get started by messaging someone" copy and start-chat button in the empty state.
    static let showsEmptyStateStartChat = false
    
    /// Room-list filters offered as chips (Element's own order is kept).
    static func isFilterVisible(_ filter: RoomListFilter) -> Bool {
        switch filter {
        case .unreads, .favourites, .rooms: true
        case .mentions, .people, .invites, .lowPriority: false
        }
    }
    
    /// The count badge is read out with its number, which sighted users see.
    static func unreadCountLabel(_ count: String) -> String {
        "\(L10n.a11yNotificationsNewMessages), \(count)"
    }
}

/// Blocking is not a Witly feature. This one switch hides every way to block or unblock someone; Element's
/// screens and services stay in place, so updates from Element X stay easy and it can be turned back on.
/// Anyone already blocked stays blocked.
nonisolated enum WitlyBlocking {
    static let isAvailable = false
}

/// How strongly a chat's preview text stands out in the inbox.
enum WitlyInboxPreviewTone: Equatable {
    case read, unread, failed
    
    init(isUnread: Bool, hasFailed: Bool) {
        self = hasFailed ? .failed : isUnread ? .unread : .read
    }
    
    var color: Color {
        switch self {
        case .read: .compound.textSecondary
        case .unread: .compound.textPrimary
        case .failed: .compound.textCriticalPrimary
        }
    }
}

extension RoomEventStringBuilder {
    /// A builder that renders messages without the "Sender:" prefix, for direct rooms where the sender is
    /// implied. The prefix is never stripped from a built string: the builder just isn't asked to add it,
    /// so state/membership sentences and emotes are untouched.
    nonisolated func witlyPreviewBuilder(isDirect: Bool) -> RoomEventStringBuilder {
        guard isDirect else { return self }
        
        return RoomEventStringBuilder(stateEventStringBuilder: stateEventStringBuilder,
                                      messageEventStringBuilder: .init(attributedStringBuilder: messageEventStringBuilder.attributedStringBuilder,
                                                                       style: .plain),
                                      shouldPrefixSenderName: false)
    }
}
