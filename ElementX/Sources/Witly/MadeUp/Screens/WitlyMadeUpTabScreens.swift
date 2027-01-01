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
    
    /// With the popular memes and GIFs, for the third picture on the Make sheet.
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.popularAnswers) { $1 }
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
class WitlyMadeUpAskTabNoCreditsScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askTabNoCredits"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging([
            "GET /ai/credits": #"{"tokens_allocated": 2000000, "tokens_used": 2000000, "tokens_remaining": 0, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z", "help_answers": true}"#
        ]) { $1 }
    }
}

/// The same after 30 free questions about Witly today, so the next one is refused.
final class WitlyMadeUpAskTabHelpLimitScreen: WitlyMadeUpAskTabNoCreditsScreen {
    override class var name: String {
        "askTabHelpLimit"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let limit = WitlyMadeUp.helpLimit
        let refusal: [String: Any] = ["code": "credit_exceeded", "message": "Token budget exceeded",
                                      "daily_limit": ["questions": limit.questions, "resets_at": limit.resetsAt.formatted(.iso8601)] as [String: Any]]
        return super.answers.merging(["POST /ask": .init(WitlyMadeUp.json(["detail": refusal]), status: 402)]) { $1 }
    }
}

/// That one after a new start of the app: the balance says it, before anything is asked.
final class WitlyMadeUpAskTabHelpLimitKnownScreen: WitlyMadeUpAskTabNoCreditsScreen {
    override class var name: String {
        "askTabHelpLimitKnown"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let limit = WitlyMadeUp.helpLimit
        let balance: [String: Any] = ["tokens_allocated": 2_000_000, "tokens_used": 2_000_000, "tokens_remaining": 0, "reset_period": "month",
                                      "last_reset_at": "2026-12-01T00:00:00Z", "help_answers": true,
                                      "daily_limit": ["questions": limit.questions, "resets_at": limit.resetsAt.formatted(.iso8601)] as [String: Any]]
        return super.answers.merging(["GET /ai/credits": .init(WitlyMadeUp.json(balance))]) { $1 }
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

/// Ask Witly, opened from there with the words. It has Back.
class WitlyMadeUpAskInsteadScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "askTabInstead"
    }
    
    override var route: AppRoute? {
        .search
    }
    
    override var askedInstead: (words: String, draft: String)? {
        ("Karaoke", "")
    }
}

/// The same with "Draft replaced", for five seconds.
final class WitlyMadeUpAskInsteadDraftScreen: WitlyMadeUpAskInsteadScreen {
    override class var name: String {
        "askTabInsteadDraft"
    }
    
    override var askedInstead: (words: String, draft: String)? {
        ("Karaoke", "What’s the plan for Friday?")
    }
}

/// Find a chat by itself, when no chat has the name.
class WitlyMadeUpSearchNoHitsScreen: WitlyMadeUpScreen {
    private let search = WitlyChatSearch(roomSummaryProvider: WitlyMadeUp.roomList(WitlyMadeUp.chats.map(\.summary)))
    
    override class var name: String {
        "searchTabNoHits"
    }
    
    var query: String {
        "Karaoke"
    }
    
    override var view: AnyView {
        search.query = query
        return AnyView(ElementNavigationStack {
            WitlyChatSearchScreen(search: search, mediaProvider: nil) { _, _ in } onAskWitly: { _ in } onCancel: { }
        })
    }
}

/// With more chats than fit.
final class WitlyMadeUpSearchManyHitsScreen: WitlyMadeUpSearchNoHitsScreen {
    override class var name: String {
        "searchTabMany"
    }
    
    override var query: String {
        "a"
    }
}

final class WitlyMadeUpSearchOneHitScreen: WitlyMadeUpSearchNoHitsScreen {
    override class var name: String {
        "searchTabOne"
    }
    
    override var query: String {
        "Priya"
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
