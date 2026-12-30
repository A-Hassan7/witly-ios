//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Generates in-room reply suggestions via the shared AGChat AI contract (`POST /suggestions` +
/// `GET /ai/stream/{stream_key}` SSE) — the same primitive the web client uses for both in-room
/// suggestions and Ask AI (`docs/project/FRONTEND_CONTEXT.md` §6).
///
/// v1 always uses the `suggestions/me_wittier` feature, the zero-config "Me + Wittier" prompt
/// (not the backend's separate `suggestions/mix` handler) — this matches product-spec's DRIVE-C2
/// ("no mandatory Wit selection; default zero-config 'Me + Wittier'"). There is no Wit mix / custom
/// Wit / Wildcard fan-out here (unlike the web engine's per-source multi-call `suggestionStore.ts`) —
/// that's explicitly out of scope for this task (Wit Library / custom Wits UI) and iOS has no wit-mix
/// storage yet (`docs/witly/parity-ledger.md` §2/§4). Swap the feature/variables here, not the
/// call sites, if/when Wit-mix support lands on iOS.
nonisolated struct WitlySuggestionsService: Sendable {
    struct Round: Sendable {
        /// Names the round when asking for ideas beside it.
        let requestID: String
        /// For `events(streamKey:)`. Whoever has it can read the replies, so it is never logged.
        let streamKey: String
        let events: AsyncThrowingStream<WitlyAIStreamEvent, Error>
    }
    
    /// One more reply in a mood, in place of a round with one in each.
    struct OneMore: Sendable {
        let mood: WitlyMood.ID
        /// The replies in it that the user has seen, the oldest first.
        let shown: [String]
    }
    
    private static let feature = "suggestions/me_wittier"
    
    private let apiClient: AGChatAPIClient
    private let streamClient: WitlyAIStreamClient
    
    init(apiClient: AGChatAPIClient, streamClient: WitlyAIStreamClient = WitlyAIStreamClient()) {
        self.apiClient = apiClient
        self.streamClient = streamClient
    }
    
    /// Enqueues one generation round for `context` and returns its live SSE event stream.
    /// Throws only on a genuine request failure (auth, network, validation, credits) — a stream that
    /// opens successfully never throws for a backend-reported failure (see `.serverError`).
    ///
    /// - Parameters:
    ///   - customIntent: Free-form "what I want to say" text from the Witly panel's Suggestions tab,
    ///     sent as `draft_text` — the prompt already treats that variable as "additional evidence of
    ///     what I intend to say" (see `backend/app/ai/seed.py`'s `_ME_WITTIER_USER`), so a typed
    ///     intent and an in-progress composer draft are handled identically server-side.
    ///   - replyTo: The message that every suggestion has to answer. The context is then only background.
    ///   - styleControls: `{control_id: option_id}` (e.g. `["boldness": "high"]`) for the room's
    ///     effective response-style selections (global default + per-room override already merged
    ///     by the caller). Omitted entirely when empty so the backend's own defaults apply.
    ///   - oneMore: Nil for a round. It uses credits as a round does, and `AGChatAPIError.code` is `mood_gone` when the mood is off.
    func generate(context: [WitlyContextMessage], roomID: String, customIntent: String? = nil, replyTo: WitlyReplyTarget? = nil,
                  styleControls: [String: String] = [:], oneMore: OneMore? = nil) async throws -> Round {
        var variables: [String: Any] = ["messages": context.map(\.jsonObject)]
        if let customIntent, !customIntent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            variables["draft_text"] = customIntent
        }
        if let replyTo {
            variables["reply_to"] = replyTo.jsonObject
        }
        let response = try await apiClient.postSuggestions(feature: Self.feature, variables: variables, roomId: roomID,
                                                           styleControls: styleControls.isEmpty ? nil : styleControls,
                                                           oneMore: oneMore)
        return .init(requestID: response.requestId, streamKey: response.streamKey, events: events(streamKey: response.streamKey))
    }
    
    /// The replies of a round once more, from the first. The server keeps them for 5 minutes, and only making them costs credits.
    func events(streamKey: String) -> AsyncThrowingStream<WitlyAIStreamEvent, Error> {
        streamClient.stream(streamKey: streamKey)
    }
}
