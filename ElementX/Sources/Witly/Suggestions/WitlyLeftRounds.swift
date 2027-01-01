//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// A round, or one more idea, that the server was asked for. It uses AI credits whether or not somebody waits for it.
struct WitlyAskedRound {
    /// Goes on when the chat is left, as only then the key of the round is known in any case.
    let answer: Task<WitlySuggestionsService.Round, Error>
    let askedAt: Date
    let request: String?
    let replyTo: WitlyReplyTarget?
    /// The chat at that time.
    let chat: WitlyRoomTimelineWatcher.Moment
    /// What was there already when the chat was left, for `keepAsked(_:)`.
    var ideas: [WitlyIdea] = []
    /// Nobody asked for it.
    var isAutomatic = false
    /// Of one more idea. Nil for a round.
    var mood: WitlyMood?
    /// What one more idea goes into, if that was done when the chat was left.
    var round: WitlyRoomSuggestionsState?
    /// `WitlyKeptRounds.Kept.look`, for that round.
    var look: WitlyIdeaLook?
    /// `WitlyKeptRounds.Kept.ideaUsedAfter`, when the chat was left.
    var ideaUsedAfter: Date?
    /// All that the server had to say, once it was read while nobody waited for it.
    var events: [WitlyAIStreamEvent]?
    
    /// Whether it can still be read without paying again.
    func isKept(at date: Date) -> Bool {
        events != nil || Self.isKept(askedAt: askedAt, at: date)
    }
    
    /// The server keeps the replies for 5 minutes at least.
    static func isKept(askedAt: Date, at date: Date) -> Bool {
        date.timeIntervalSince(askedAt) < 280
    }
}

/// The rounds and ideas that were still being made when their chat, or the reply to one message, was left. They are read to the end here, so that coming back never costs credits for
/// the same round again. Only in memory. `WitlyRoomSuggestionsViewModel` hands them over and takes them back.
final class WitlyLeftRounds {
    private nonisolated struct Key: Hashable {
        let roomID: String
        /// The message that the round answers. Nil for a round about the chat.
        let eventID: String?
        /// Of one more idea. Nil for a round.
        var mood: WitlyMood.ID?
    }
    
    private final class Left {
        var round: WitlyAskedRound
        var reading: Task<Void, Never>?
        
        init(_ round: WitlyAskedRound) {
            self.round = round
        }
    }
    
    private var rounds: [Key: Left] = [:]
    
    /// - Parameter read: the replies of the round with this stream key, from the first.
    func keep(_ round: WitlyAskedRound, in roomID: String, read: @escaping (String) -> AsyncThrowingStream<WitlyAIStreamEvent, Error>) {
        let key = Key(roomID: roomID, eventID: round.replyTo?.eventID, mood: round.mood?.id)
        let left = Left(round)
        forget(key)
        rounds[key] = left
        left.reading = Task { [weak self] in
            guard let streamKey = try? await round.answer.value.streamKey else {
                // Nothing was made, or nobody knows where it is.
                if self?.rounds[key] === left {
                    self?.rounds[key] = nil
                }
                return
            }
            // Not once the account has signed out, or the round is somebody else's to read.
            guard self != nil, !Task.isCancelled, left.round.events == nil else { return }
            var events: [WitlyAIStreamEvent] = []
            do {
                for try await event in read(streamKey) {
                    guard self != nil, !Task.isCancelled else { return }
                    events.append(event)
                    switch event {
                    case .done, .serverError: left.round.events = events
                    case .suggestion, .skippedSuggestion: break
                    }
                }
            } catch {
                // It can be read once more when the user is back.
                WitlyLog.warning("suggestions: reading a round after leaving failed: \(type(of: error))")
            }
        }
    }
    
    /// - Parameter eventID: nil for what was about the chat.
    func hasAny(in roomID: String, replyTo eventID: String?) -> Bool {
        rounds.keys.contains { $0.roomID == roomID && $0.eventID == eventID }
    }
    
    /// They are the caller's from then on.
    /// - Returns: the round, and the ideas in one mood with the newest first. Without what the server no longer has.
    func take(in roomID: String, replyTo eventID: String?, at date: Date) -> (round: WitlyAskedRound?, ideas: [WitlyAskedRound]) {
        let taken = rounds.filter { $0.key.roomID == roomID && $0.key.eventID == eventID }
        taken.keys.forEach(forget)
        let kept = taken.values.map(\.round).filter { $0.isKept(at: date) }
        return (kept.first { $0.mood == nil }, kept.filter { $0.mood != nil }.sorted { $0.askedAt > $1.askedAt })
    }
    
    func forget(in roomID: String, replyTo eventID: String?) {
        rounds.keys.filter { $0.roomID == roomID && $0.eventID == eventID }.forEach(forget)
    }
    
    func forget(in roomID: String, where isGone: (WitlyAskedRound) -> Bool = { _ in true }) {
        rounds.filter { $0.key.roomID == roomID && isGone($0.value.round) }.keys.forEach(forget)
    }
    
    func forget(where isGone: (String) -> Bool) {
        rounds.keys.filter { isGone($0.roomID) }.forEach(forget)
    }
    
    private func forget(_ key: Key) {
        rounds.removeValue(forKey: key)?.reading?.cancel()
    }
}
