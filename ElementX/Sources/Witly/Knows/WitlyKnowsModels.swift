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
    /// "Your rules", from the Board.
    case rules
}

/// One thing Witly worked out.
nonisolated struct WitlyKnowsLine: Identifiable, Equatable, Sendable {
    let id: String
    /// Missing on lines that can't be forgotten one by one.
    var memoryID: String?
    /// Missing on what Witly wrote down before it gave its lines titles.
    var title: String?
    let text: String
    /// The day it happened.
    var date: Date?
    var isGuess = false
    var sources: [WitlyContextSource] = []
    /// When the newest message behind it was sent.
    var lastSeen: Date?
    
    var headline: String {
        title ?? text
    }
}

/// One of the user's texts on the backend.
nonisolated struct WitlyKnowsNote: Hashable, Sendable {
    /// The longest text the backend takes.
    static let maxLength = 2000
    
    let kind: WitlyContextNote.Kind
    var roomID: String?
    
    /// The user's own words about someone, a group or themselves.
    static func words(about subject: WitlyKnowsSubject) -> Self {
        switch subject {
        case .you: .init(kind: .aboutMe)
        case .chat(let roomID): .init(kind: .chat, roomID: roomID)
        }
    }
}

nonisolated enum WitlyKnowsSaveError: Error, Equatable {
    case tooLong
    /// Another device added these rows. `text` is what is saved now.
    case addedElsewhere(rows: [String], text: String)
}

nonisolated struct WitlyKnowsCard: Equatable, Sendable {
    /// What the user wrote, as they wrote it.
    var words = ""
    /// What Witly should do when replying. Only the user has these, as the backend keeps one note per chat.
    var rules = ""
    /// Only those with lines, in the order they are listed.
    var topics: [WitlyKnowsTopic] = []
    
    var lines: [WitlyKnowsLine] {
        topics.flatMap(\.lines)
    }
    
    var isEmpty: Bool {
        words.isEmpty && rules.isEmpty && topics.isEmpty
    }
    
    func topic(_ kind: WitlyKnowsTopic.Kind) -> WitlyKnowsTopic? {
        topics.first { $0.kind == kind }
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
