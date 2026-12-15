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
    /// A retryable failure (network, auth, backend error, or an empty/parse-failed result).
    case error(message: String)
    /// AI is switched off for this room (a Slack room, or one whose provenance isn't resolved yet).
    case unavailable
}

/// Whether Witly AI may run in a room. Everything that dispatches AI work consults this.
nonisolated enum WitlyAIAvailability: Equatable, Sendable {
    case allowed
    case blockedSlack
    /// Room info couldn't be read, so Slack can't be ruled out.
    case unresolved
    
    var isAllowed: Bool {
        self == .allowed
    }
}

nonisolated enum WitlyAIPolicy {
    /// Slack evidence (the bot as creator or as service member) blocks AI; missing evidence blocks it too,
    /// so only a room positively read as not Slack is allowed.
    static func availability(evidence: WitlyPlatformEvidence?, ownUserID: String) -> WitlyAIAvailability {
        guard let evidence, WitlyPlatformIdentity.server(of: ownUserID) != nil else { return .unresolved }
        if WitlyPlatformIdentity.slack.hasBotEvidence(creators: evidence.creators,
                                                      serviceMembers: evidence.serviceMembers,
                                                      ownUserID: ownUserID) {
            return .blockedSlack
        }
        return evidence.creators.isEmpty ? .unresolved : .allowed
    }
    
    /// Reads the evidence from the live room info. `serviceMembers` only exists on the SDK's `RoomInfo`, so any
    /// other info implementation (or an unparsable own user ID) is treated as unresolved.
    static func availability(info: RoomInfoProxyProtocol, ownUserID: String) -> WitlyAIAvailability {
        guard let info = info as? RoomInfoProxy else { return .unresolved }
        let evidence = WitlyPlatformEvidence(id: info.id,
                                             creators: info.creators,
                                             serviceMembers: info.roomInfo.serviceMembers,
                                             isSpace: info.isSpace)
        return availability(evidence: evidence, ownUserID: ownUserID)
    }
    
    /// Re-evaluates on every room-info update; emits the current room info first.
    static func availabilityPublisher(info: CurrentValuePublisher<RoomInfoProxyProtocol, Never>,
                                      ownUserID: String) -> AnyPublisher<WitlyAIAvailability, Never> {
        info.map { availability(info: $0, ownUserID: ownUserID) }.eraseToAnyPublisher()
    }
}

nonisolated struct WitlyRoomSuggestionsState: Equatable, Sendable {
    var phase: WitlyRoomSuggestionsPhase = .idle
    var suggestions: [WitlySuggestion] = []
    
    static let idle = WitlyRoomSuggestionsState()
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
