//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Something Witly wrote, to show what it used for it.
nonisolated enum WitlyKnowsTraceSubject: Hashable, Sendable {
    /// The replies it suggests in a chat. Those in a group use the same as those to one person.
    case replies(roomID: String)
    /// An answer of Ask Witly in a chat, and the other chats its references are from.
    case answer(roomID: String, otherRoomIDs: [String])
    
    var roomID: String {
        switch self {
        case .replies(let roomID), .answer(let roomID, _): roomID
        }
    }
}

/// What the replies, or an answer, were made from. The messages of the chat always were.
struct WitlyKnowsTrace: Equatable {
    let chat: WitlyKnowsChat
    /// What the user wrote about the chat.
    var words = ""
    /// What Witly knows about the chat.
    var topics: [WitlyKnowsTopic] = []
    /// How the user wants replies.
    var rules = ""
    /// Only for an answer: what the user wrote about themselves, and what Witly knows about them.
    var yourWords = ""
    var yourTopics: [WitlyKnowsTopic] = []
    /// Chats that only messages were used of.
    var otherChats: [WitlyKnowsChat] = []
    
    /// Whether nothing but the messages of the chat was used.
    var isOnlyChat: Bool {
        words.isEmpty && topics.isEmpty && rules.isEmpty && yourWords.isEmpty && yourTopics.isEmpty && otherChats.isEmpty
    }
}

extension WitlyKnowsLoader {
    /// The parts of a chat's brief that Ask Witly gets. Replies get all of them.
    private static let askSections: Set = ["relationship", "group", "members", "history", "open"]
    
    /// What the backend gives the model now, as `context/suggestions.py` and `context/ask.py` in AGChat have it.
    func trace(of subject: WitlyKnowsTraceSubject) async throws -> WitlyKnowsTrace {
        let page = WitlyKnowsSubject.chat(roomID: subject.roomID)
        async let loadedNotes = service.notes()
        async let loadedBrief = chatsOff.isOff(subject.roomID) ? WitlyContextSections() : service.brief(roomID: subject.roomID)
        
        var trace = WitlyKnowsTrace(chat: anyChat(roomID: subject.roomID))
        var isIncluded: (String) -> Bool = { _ in true }
        if case .answer(_, let otherRoomIDs) = subject {
            trace.yourTopics = try await WitlyKnowsTopic.topics(of: service.summary(), about: .you)
            trace.yourWords = try await Self.text(of: .words(about: .you), in: loadedNotes)
            trace.otherChats = otherRoomIDs.map(anyChat)
            isIncluded = Self.askSections.contains
        }
        
        let notes = try await loadedNotes
        trace.words = Self.text(of: .words(about: page), in: notes)
        trace.rules = Self.text(of: .init(kind: .instructions), in: notes)
        trace.topics = try await WitlyKnowsTopic.topics(of: loadedBrief, about: page, isIncluded: isIncluded)
        return trace
    }
}
