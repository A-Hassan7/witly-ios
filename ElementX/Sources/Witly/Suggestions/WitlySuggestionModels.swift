//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// A single reply suggestion, as rendered in the compact bar above the composer.
nonisolated struct WitlySuggestion: Identifiable, Equatable, Sendable {
    /// The card's own id, never used for another card. An older server sends none: then it is the card's place in
    /// its round, which repeats from round to round.
    let id: String
    let text: String
    /// The tone/persona label from the backend (e.g. "casual", "banter"). Deliberately not shown
    /// prominently in the UI (see product-spec §7.1 / DRIVE-C4) — kept only for potential future use.
    let tone: String?
    /// When the card stops being worth offering. Nil from an older server.
    var expiresAt: Date?
    /// The mood it is in. Nil from an older server, and for a reply without one, which shows all the same.
    var mood: WitlyMood?
    var shape = WitlyReplyShape.line
    
    func hasEnded(at date: Date) -> Bool {
        expiresAt.map { $0 <= date } ?? false
    }
}

/// What a card holds. Cards with any other format are for a newer build, and are skipped.
nonisolated enum WitlySuggestionFormat: String, Sendable {
    /// A reply to put in the composer.
    case text
}

/// The compact bar's visible state for one room. Mirrors the web engine's `RoomSuggestionState`
/// (`apps/web/src/witly/suggestions/types.ts`), simplified for v1 (no per-Wit multi-source fan-out —
/// see `WitlyRoomSuggestionsViewModel` for why).
nonisolated enum WitlyRoomSuggestionsPhase: Equatable, Sendable {
    /// Nothing to show; the bar renders collapsed (just the ✨ button).
    case idle
    /// A generation is in flight and nothing has arrived yet.
    case generating
    /// 1+ suggestions have arrived and more may still be coming.
    case streaming
    /// The generation finished; `suggestions` won't change until the next round.
    case ready
    /// Network, auth, backend error, or an empty result. The user can try again.
    case failed
    /// Trying again won't help until the allowance is refilled.
    case outOfCredits
}

nonisolated struct WitlyRoomSuggestionsState: Equatable, Sendable {
    var phase: WitlyRoomSuggestionsPhase = .idle
    var suggestions: [WitlySuggestion] = []
    /// Up to two, the best first. They come some seconds after the replies, and usually there are none.
    var ideas: [WitlyIdea] = []
    /// How many there have been, with those that have gone since.
    private(set) var ideaCount = 0
    /// What the user asked these suggestions to say, from the panel. Nil for suggestions about the chat itself.
    var request: String?
    /// The message these suggestions answer. Nil for suggestions about the chat itself.
    var replyTo: WitlyReplyTarget?
    /// Which of `suggestions` is on the idea card.
    var deck = WitlyIdeaDeck()
    
    static let idle = WitlyRoomSuggestionsState()
    static let maxIdeas = 2
    
    /// Cards that already show keep their place and their text, also when one of them comes again.
    mutating func add(_ suggestion: WitlySuggestion) {
        phase = .streaming
        guard !suggestions.contains(where: { $0.id == suggestion.id }) else { return }
        suggestions.append(suggestion)
    }
    
    /// Only beside replies: a round that failed or was taken away gets none. But one that the user asked for while the replies were made stays when
    /// those fail (`keepAsked(_:)`).
    mutating func add(_ idea: WitlyIdea) {
        guard [.generating, .streaming, .ready].contains(phase) || (idea.isAsked && phase == .failed), ideas.count < Self.maxIdeas,
              !ideas.contains(where: { $0.id == idea.id }) else { return }
        var idea = idea
        idea.place = ideaCount
        ideaCount += 1
        ideas.append(idea)
    }
    
    /// Those of the replies that these take the place of, as far as the user asked for them. They keep their colour.
    mutating func keepAsked(_ old: [WitlyIdea]) {
        ideas = old.filter(\.isAsked)
        ideaCount = ideas.map { $0.place + 1 }.max() ?? 0
    }
}

/// The message that the user is replying to. Its text is never logged.
nonisolated struct WitlyReplyTarget: Equatable, Sendable {
    let eventID: String
    let senderID: String
    let body: String
    /// The user wrote it.
    var isOwn = false
    
    var jsonObject: [String: Any] {
        ["event_id": eventID, "sender_id": senderID, "is_own": isOwn, "body": body]
    }
}

/// One recent room message, flattened for the `suggestions/mix` backend contract
/// (`{sender_id, is_own, body, sender_display_name?, timestamp}` — see
/// `backend/app/ai/handlers/mix_suggestions.py`). Never logged.
nonisolated struct WitlyContextMessage: Sendable {
    let senderID: String
    let isOwn: Bool
    let body: String
    /// The sender's resolved display name, when known — lets the backend prompt reference a real
    /// name instead of a raw Matrix ID. `nil` when the profile hasn't resolved yet.
    let senderDisplayName: String?
    /// Epoch milliseconds the message was sent, matching the web client's `timestamp` convention.
    let timestamp: Int
    
    var jsonObject: [String: Any] {
        var object: [String: Any] = ["sender_id": senderID, "is_own": isOwn, "body": body, "timestamp": timestamp]
        if let senderDisplayName {
            object["sender_display_name"] = senderDisplayName
        }
        return object
    }
}
