//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The last reply ideas of each chat, for when the user comes back to it: they have been paid for. Only in memory, so they are gone
/// once the app is closed or the account signs out. `WitlyRoomSuggestionsViewModel` says what is kept and until when.
final class WitlyKeptRounds {
    private var rounds: [String: WitlyRoomSuggestionsState] = [:]
    
    func round(in roomID: String) -> WitlyRoomSuggestionsState? {
        rounds[roomID]
    }
    
    /// Only ideas about the chat itself. Those for one message go with the reply to it, and a round without an idea doesn't take the
    /// place of the one before. What had come when the user left is all there is of a round.
    func keep(_ round: WitlyRoomSuggestionsState, in roomID: String) {
        guard round.replyTo == nil, !round.suggestions.isEmpty, [.streaming, .ready].contains(round.phase) else { return }
        var round = round
        round.phase = .ready
        rounds[roomID] = round
    }
    
    func forget(_ roomID: String) {
        rounds[roomID] = nil
    }
}
