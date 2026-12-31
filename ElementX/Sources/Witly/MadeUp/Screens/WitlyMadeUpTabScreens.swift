//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

// The tabs of the bottom bar, with `WITLY_BAR=1`. Chats is `app`, and You is `settings`.

/// Ask Witly, before anything was asked.
class WitlyMadeUpAskTabScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "askTab"
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showConversation(.inbox)
    }
}

/// The same, where every answer fills the screen.
final class WitlyMadeUpAskTabLongScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askTabLong"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let answer = WitlyMadeUp.json(["text": WitlyMadeUp.longAnswer.text, "found": true, "sources": []] as [String: Any])
        return super.answers.merging(["GET /ai/stream/made-up": .init("event: answer\ndata: \(answer)\n\n")]) { $1 }
    }
}

/// The same with no credits left, for "See credits" on the page and in Create.
final class WitlyMadeUpAskTabNoCreditsScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askTabNoCredits"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging([
            "GET /ai/credits": #"{"tokens_allocated": 2000000, "tokens_used": 2000000, "tokens_remaining": 0, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#
        ]) { $1 }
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

/// Find a chat by itself, when no chat has the name.
final class WitlyMadeUpSearchNoHitsScreen: WitlyMadeUpScreen {
    private let search = WitlyChatSearch(roomSummaryProvider: WitlyMadeUp.roomList(WitlyMadeUp.chats.map(\.summary)))
    
    override class var name: String {
        "searchTabNoHits"
    }
    
    override var view: AnyView {
        search.query = "karoke"
        return AnyView(ElementNavigationStack {
            WitlyChatSearchScreen(search: search, mediaProvider: nil) { _, _ in } onAskWitly: { _ in } onCancel: { }
        })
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
