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
    /// It couldn't be loaded, and `firstLine` says so.
    var isFailed = false
    /// Which state of the chat the line is from (`WitlyKnowsLoader.version(of:)`). Nil when it isn't one that Witly wrote.
    var version: Int?
    
    var id: String {
        chat.id
    }
}

struct WitlyKnowsOverview: Equatable {
    /// Whether the user's own card has anything on it. Only looked up when there are no `entries`.
    var knowsYou = false
    /// Only chats with something to show, and those that couldn't be loaded, the most recent first.
    var entries: [WitlyKnowsEntry] = []
    /// Whether answers are still to come.
    var isLoading = false
    /// Whether there are chats that nothing was found out about: not answered yet, or not asked for without a connection.
    /// They aren't in `entries`.
    var isMissingChats = false
    
    /// Whether trying again could add something. Witly may know something about those chats, so the list has to say so.
    var isIncomplete: Bool {
        !isLoading && (isMissingChats || entries.contains(where: \.isFailed))
    }
    
    /// Whether Witly knows nothing at all. Never while something is still to come or couldn't be checked.
    var isEmpty: Bool {
        !knowsYou && entries.isEmpty && !isLoading && !isMissingChats
    }
}

/// The people in a group. Those with a card of their own come with the chat it belongs to.
struct WitlyKnowsPeople: Equatable {
    var talkMost: [WitlyKnowsEntry] = []
    var alsoHere: [WitlyKnowsEntry] = []
    /// People that Witly has nothing about.
    var others: [String] = []
    
    /// Without the names of those that a line is about, for a page that shows the lines too. Someone with a page of their
    /// own stays, as this may be the only way there.
    ///
    /// A line has a name as its title, often only the first one. It counts when just one person can be meant.
    func leavingOut(peopleIn lines: [WitlyKnowsLine]) -> Self {
        let titles = Set(lines.compactMap(\.title).map(Self.key))
        guard !titles.isEmpty, !others.isEmpty else { return self }
        
        // A group can have thousands of people, so every name is looked at once.
        let names = (talkMost + alsoHere).map(\.chat.name) + others
        let fullNames = Dictionary(names.map { (Self.key($0), 1) }, uniquingKeysWith: +)
        let firstNames = Dictionary(names.map { (Self.key(Self.firstName(of: $0)), 1) }, uniquingKeysWith: +)
        
        var people = self
        people.others.removeAll { name in
            let fullName = Self.key(name)
            if titles.contains(fullName) {
                return fullNames[fullName] == 1
            }
            let firstName = Self.key(Self.firstName(of: name))
            return titles.contains(firstName) && fullNames[firstName] == nil && firstNames[firstName] == 1
        }
        return people
    }
    
    private static func firstName(of name: String) -> String {
        String(name.prefix { !$0.isWhitespace })
    }
    
    private static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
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
