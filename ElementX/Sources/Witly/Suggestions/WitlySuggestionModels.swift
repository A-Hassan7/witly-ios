//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// A single reply suggestion, as rendered in the compact bar above the composer.
nonisolated struct WitlySuggestion: Identifiable, Equatable, Sendable {
    /// Stable within one generation round (the backend's `index`); not stable across rounds.
    let id: Int
    let text: String
    /// The tone/persona label from the backend (e.g. "casual", "banter"). Deliberately not shown
    /// prominently in the UI (see product-spec §7.1 / DRIVE-C4) — kept only for potential future use.
    let tone: String?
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
    /// What the user asked these suggestions to say, from the panel. Nil for suggestions about the chat itself.
    var request: String?
    /// The message these suggestions answer. Nil for suggestions about the chat itself.
    var replyTo: WitlyReplyTarget?
    
    static let idle = WitlyRoomSuggestionsState()
}

/// Someone else's message that the user is replying to. Its text is never logged.
nonisolated struct WitlyReplyTarget: Equatable, Sendable {
    let eventID: String
    let senderID: String
    let body: String
    
    var jsonObject: [String: Any] {
        ["event_id": eventID, "sender_id": senderID, "is_own": false, "body": body]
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
