//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// A round that the server was asked for. It uses AI credits whether or not somebody waits for it.
struct WitlyAskedRound {
    /// Goes on when the chat is left, as only then the key of the round is known in any case.
    let answer: Task<WitlySuggestionsService.Round, Error>
    let askedAt: Date
    let request: String?
    let replyTo: WitlyReplyTarget?
    /// The date of the newest message at that time.
    let newestMessage: Date
    
    /// The server keeps the replies for 5 minutes at least.
    static func isKept(askedAt: Date, at date: Date) -> Bool {
        date.timeIntervalSince(askedAt) < 280
    }
}

/// The rounds that were still being made when their chat was left. They are read to the end here, so that coming back never costs credits for
/// the same round again. Only in memory. `WitlyRoomSuggestionsViewModel` hands them over and takes them back.
final class WitlyLeftRounds {
    typealias Events = [WitlyAIStreamEvent]
    
    private nonisolated struct Key: Hashable {
        let roomID: String
        /// The message that the round answers. Nil for a round about the chat.
        let eventID: String?
    }
    
    private final class Left {
        let round: WitlyAskedRound
        var events: Events = []
        var isWhole = false
        var reading: Task<Void, Never>?
        
        init(_ round: WitlyAskedRound) {
            self.round = round
        }
    }
    
    private var rounds: [Key: Left] = [:]
    
    /// - Parameter read: the replies of the round with this stream key, from the first.
    func keep(_ round: WitlyAskedRound, in roomID: String, read: @escaping (String) -> AsyncThrowingStream<WitlyAIStreamEvent, Error>) {
        let key = Key(roomID: roomID, eventID: round.replyTo?.eventID)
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
            guard self != nil, !Task.isCancelled else { return }
            do {
                for try await event in read(streamKey) {
                    guard self != nil, !Task.isCancelled else { return }
                    left.events.append(event)
                    switch event {
                    case .done, .serverError: left.isWhole = true
                    case .suggestion, .skippedSuggestion: break
                    }
                }
            } catch {
                // It can be read once more when the user is back.
                WitlyLog.warning("suggestions: reading a round after leaving failed: \(type(of: error))")
            }
        }
    }
    
    /// The round is the caller's from then on.
    /// - Returns: the round, with its events if all of them are here. Nil if there is none, or the server no longer has it.
    func take(in roomID: String, replyTo eventID: String?, at date: Date) -> (round: WitlyAskedRound, events: Events?)? {
        let key = Key(roomID: roomID, eventID: eventID)
        guard let left = rounds[key] else { return nil }
        forget(key)
        guard left.isWhole || WitlyAskedRound.isKept(askedAt: left.round.askedAt, at: date) else { return nil }
        return (left.round, left.isWhole ? left.events : nil)
    }
    
    func forget(in roomID: String, replyTo eventID: String?) {
        forget(Key(roomID: roomID, eventID: eventID))
    }
    
    /// - Parameter date: only those that were asked for before a message of this date.
    func forget(in roomID: String, before date: Date = .distantFuture) {
        rounds.filter { $0.key.roomID == roomID && $0.value.round.newestMessage < date }.keys.forEach(forget)
    }
    
    func forget(where isGone: (String) -> Bool) {
        rounds.keys.filter { isGone($0.roomID) }.forEach(forget)
    }
    
    private func forget(_ key: Key) {
        rounds.removeValue(forKey: key)?.reading?.cancel()
    }
}
