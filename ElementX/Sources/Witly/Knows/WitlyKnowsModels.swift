//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Who or what a card is about.
nonisolated enum WitlyKnowsSubject: Hashable, Sendable {
    case you
    /// A person, or a group.
    case chat(roomID: String)
}

/// The screens behind the lock.
nonisolated enum WitlyKnowsDestination: Hashable, Sendable {
    case list
    case card(WitlyKnowsSubject)
    /// "Why these replies?"
    case trace(WitlyKnowsTraceSubject)
}

/// One thing Witly knows.
nonisolated struct WitlyKnowsLine: Identifiable, Equatable, Sendable {
    enum Origin: Equatable, Sendable {
        /// The user wrote it.
        case own
        case witly(isGuess: Bool, sources: [WitlyContextSource], lastSeen: Date?)
    }
    
    let id: String
    let text: String
    let origin: Origin
    
    var isGuess: Bool {
        guard case .witly(isGuess: true, _, _) = origin else { return false }
        return true
    }
}

/// One of the user's texts on the backend, which holds a line per row.
nonisolated struct WitlyKnowsNote: Equatable, Sendable {
    /// The longest text the backend takes.
    static let maxLength = 2000
    
    let kind: WitlyContextNote.Kind
    var roomID: String?
}

/// The user's own lines before and after a change.
nonisolated struct WitlyKnowsChange: Equatable, Sendable {
    let before: [String]
    let after: [String]
    /// Those after it, as a card shows them.
    let lines: [WitlyKnowsLine]
}

nonisolated enum WitlyKnowsSaveError: Error {
    case tooLong
    /// There is something newer that shouldn't be lost.
    case changedElsewhere
}

nonisolated struct WitlyKnowsCard: Equatable, Sendable {
    /// What is true: the user's own lines, then Witly's with the newest first.
    var about: [WitlyKnowsLine] = []
    /// What Witly should do when replying. A chat has none of its own yet, as the backend keeps one note per chat.
    var rules: [WitlyKnowsLine] = []
    
    var isEmpty: Bool {
        about.isEmpty && rules.isEmpty
    }
}

/// A chat as these screens name it. It comes from this device, so it is there at once.
struct WitlyKnowsChat: Identifiable, Equatable {
    let id: String
    let name: String
    let avatar: RoomAvatar
    var platform = WitlyPlatformIdentity.unknown
    var isGroup = false
    /// Everyone in it, with the user and without the bridge's bot.
    var peopleCount = 0
    /// Who a one-to-one chat is with.
    var contactID: String?
}

/// A chat in the list, with the first of its lines.
struct WitlyKnowsEntry: Identifiable, Equatable {
    let chat: WitlyKnowsChat
    let firstLine: String
    
    var id: String {
        chat.id
    }
}

struct WitlyKnowsOverview: Equatable {
    /// Whether the user's own card has anything on it.
    var knowsYou = false
    /// Only chats with something to show, the most recent first.
    var entries: [WitlyKnowsEntry] = []
    
    var isEmpty: Bool {
        !knowsYou && entries.isEmpty
    }
}

/// The people in a group. Those with a card of their own come with the chat it belongs to.
struct WitlyKnowsPeople: Equatable {
    var talkMost: [WitlyKnowsEntry] = []
    var alsoHere: [WitlyKnowsEntry] = []
    /// People that Witly has nothing about.
    var others: [String] = []
}

enum WitlyKnowsState<Value> {
    case loading
    case loaded(Value)
    case offline
    case failed
    
    var value: Value? {
        guard case .loaded(let value) = self else { return nil }
        return value
    }
    
    /// Loads again. What was already on the screen stays there until something newer arrives.
    func updated(_ load: () async throws -> Value) async -> Self {
        do {
            return try await .loaded(load())
        } catch {
            guard value == nil, !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return self }
            // Never the error itself: one from decoding could quote a card.
            WitlyLog.warning("knows: loading failed: \(type(of: error))")
            return (error as? URLError)?.isWitlyOffline == true ? .offline : .failed
        }
    }
}

nonisolated extension URLError {
    var isWitlyOffline: Bool {
        [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains(code)
    }
}
