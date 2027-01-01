//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What Witly looks for ideas beside. Asked again for the same replies, the server gives the look that there is, from the first: Witly never
/// looks twice for them.
struct WitlyIdeaLook {
    /// The request ID of the replies.
    let repliesID: String
    let isRefresh: Bool
    /// When the replies were asked for.
    let askedAt: Date
    
    /// The server gives none for replies that are older.
    func canBeAsked(at date: Date) -> Bool {
        date.timeIntervalSince(askedAt) < 120
    }
}

/// In which chats Witly has looked for an idea because the Make sheet was opened without one. It looks once until there is a new message, as
/// it would only say the same again. Only in memory.
final class WitlyMakeSheetLooks {
    private var moments: [String: WitlyRoomTimelineWatcher.Moment] = [:]
    
    /// What there was in the chat then. Nil if Witly hasn't looked.
    func moment(in roomID: String) -> WitlyRoomTimelineWatcher.Moment? {
        moments[roomID]
    }
    
    func looked(in roomID: String, at moment: WitlyRoomTimelineWatcher.Moment) {
        moments[roomID] = moment
    }
}

/// The last reply ideas of each chat, for when the user comes back to it: they have been paid for. Only in memory, so they are gone
/// once the app is closed or the account signs out. `WitlyRoomSuggestionsViewModel` says what is kept and until when.
final class WitlyKeptRounds {
    struct Kept {
        let round: WitlyRoomSuggestionsState
        /// Set once one of its ideas was put into the message field: the date of the user's newest message then. A newer one of theirs
        /// ends the round, also when they had left with the idea as a draft.
        let ideaUsedAfter: Date?
        /// Set if Witly was still looking for ideas beside it when the chat was left.
        var look: WitlyIdeaLook?
    }
    
    private var rounds: [String: Kept] = [:]
    
    func kept(in roomID: String) -> Kept? {
        rounds[roomID]
    }
    
    func round(in roomID: String) -> WitlyRoomSuggestionsState? {
        rounds[roomID]?.round
    }
    
    /// Only ideas about the chat itself. Those for one message go with the chat's screen, and a round without an idea doesn't take the
    /// place of the one before. What had come when the user left is all there is of a round.
    func keep(_ round: WitlyRoomSuggestionsState, ideaUsedAfter: Date? = nil, in roomID: String) {
        guard round.replyTo == nil, !round.suggestions.isEmpty, [.streaming, .ready].contains(round.phase) else { return }
        var round = round
        round.phase = .ready
        rounds[roomID] = .init(round: round, ideaUsedAfter: ideaUsedAfter)
    }
    
    /// For the round that is kept there.
    func keep(_ look: WitlyIdeaLook, in roomID: String) {
        rounds[roomID]?.look = look
    }
    
    func forget(_ roomID: String) {
        rounds[roomID] = nil
    }
}
