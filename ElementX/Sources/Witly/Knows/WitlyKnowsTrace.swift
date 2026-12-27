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

/// What Witly used besides the messages in the chat.
struct WitlyKnowsTrace: Equatable {
    struct Card: Identifiable, Equatable {
        /// Nil for the user's own card.
        var chat: WitlyKnowsChat?
        /// Empty when only messages of that chat were used.
        var lines: [WitlyKnowsLine] = []
        
        var id: WitlyKnowsSubject {
            chat.map { .chat(roomID: $0.id) } ?? .you
        }
    }
    
    var cards: [Card] = []
}

extension WitlyKnowsLoader {
    /// The parts of a chat's brief that Ask Witly gets. Replies get all of them.
    private static let askSections: Set = ["relationship", "group", "members", "history", "open"]
    
    /// What the backend gives the model now, as `context/suggestions.py` and `context/ask.py` in AGChat have it.
    /// That includes the loose ends which the cards leave out: hiding them here would be untrue.
    func trace(of subject: WitlyKnowsTraceSubject) async throws -> WitlyKnowsTrace {
        let roomID = subject.roomID
        async let loadedNotes = service.notes()
        async let loadedBrief = service.brief(roomID: roomID)
        
        var yours = [WitlyKnowsLine]()
        var otherRoomIDs = [String]()
        var isIncluded: (String) -> Bool = { _ in true }
        if case .answer(_, let roomIDs) = subject {
            async let summary = service.summary()
            yours = try await Self.ownLines(of: loadedNotes.first { $0.kind == .aboutMe }) + Self.lines(of: summary) { _ in true }
            otherRoomIDs = roomIDs
            isIncluded = Self.askSections.contains
        }
        
        let (notes, brief) = try await (loadedNotes, loadedBrief)
        yours += Self.ownLines(of: notes.first { $0.kind == .instructions })
        let chatLines = Self.ownLines(of: notes.first { $0.kind == .chat && $0.roomID == roomID })
            + Self.lines(of: brief, isIncluded: isIncluded)
        
        return .init(cards: [.init(chat: namedChat(roomID), lines: chatLines), .init(lines: yours)].filter { !$0.lines.isEmpty }
            + otherRoomIDs.map { .init(chat: namedChat($0)) })
    }
    
    private func namedChat(_ roomID: String) -> WitlyKnowsChat {
        chat(roomID: roomID) ?? .init(id: roomID, name: L10n.commonNoRoomName, avatar: .room(id: roomID, name: nil, avatarURL: nil))
    }
}
