//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

// The tabs of the bottom bar, with `WITLY_BAR=1`. Chats is `app`, and You is `settings`.

/// Ask Witly, before anything was asked.
final class WitlyMadeUpAskTabScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "askTab"
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showConversation(.inbox)
    }
}

/// Find a chat. Only where the bar floats, from iOS 26. Before that this is Chats.
final class WitlyMadeUpSearchTabScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "searchTab"
    }
    
    override var route: AppRoute? {
        .search
    }
}

/// A page inside You, which has no bar.
final class WitlyMadeUpYouPageScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "youPage"
    }
    
    override var route: AppRoute? {
        .chatBackupSettings
    }
}
#endif
