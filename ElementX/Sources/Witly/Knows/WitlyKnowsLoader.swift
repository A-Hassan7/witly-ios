//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The one place that loads what Witly knows. Nothing is kept beyond the memory of the app, and that only while the lock is open.
final class WitlyKnowsLoader {
    /// The backend can't list the chats it knows something about, so the list asks for them one by one.
    static let maxChats = 200
    private static let maxRequests = 10
    /// Of a group, the people that get the first heading.
    private static let maxTalkMost = 2
    /// Loose ends that Witly may have wrong. They are not shown.
    private static let hiddenSections: Set = ["open"]
    
    let service: WitlyContextServiceProtocol
    private let directory: WitlyKnowsDirectoryProtocol
    private var briefs: [String: WitlyContextSections] = [:]
    
    init(service: WitlyContextServiceProtocol, directory: WitlyKnowsDirectoryProtocol) {
        self.service = service
        self.directory = directory
    }
    
    func chat(roomID: String) -> WitlyKnowsChat? {
        directory.chat(roomID: roomID)
    }
    
    /// Everything on one card, always up to date.
    func card(for subject: WitlyKnowsSubject) async throws -> WitlyKnowsCard {
        async let notes = service.notes()
        switch subject {
        case .you:
            async let summary = service.summary()
            return try await Self.yourCard(notes: notes, summary: summary)
        case .chat(let roomID):
            async let brief = service.brief(roomID: roomID)
            briefs[roomID] = try await brief
            return try await chatCard(roomID: roomID, notes: notes)
        }
    }
    
    /// The user and every chat with something to show.
    func overview() async throws -> WitlyKnowsOverview {
        async let notes = service.notes()
        async let summary = service.summary()
        let chats = Array(directory.chats.prefix(Self.maxChats))
        try await loadBriefs(of: chats.map(\.id))
        return try await .init(knowsYou: !Self.yourCard(notes: notes, summary: summary).isEmpty,
                               entries: entries(for: chats, notes: notes))
    }
    
    /// The people in a group. Someone's card is that of the one-to-one chat with them.
    func people(in roomID: String) async throws -> WitlyKnowsPeople {
        async let notes = service.notes()
        let members = await directory.members(of: roomID)
        let memberIDs = Set(members.map(\.id))
        let chats = directory.chats.filter { $0.contactID.map(memberIDs.contains) ?? false }
        try await loadBriefs(of: chats.map(\.id))
        
        let entries = try await entries(for: chats, notes: notes)
        let known = Set(entries.compactMap(\.chat.contactID))
        return .init(talkMost: Array(entries.prefix(Self.maxTalkMost)),
                     alsoHere: Array(entries.dropFirst(Self.maxTalkMost)),
                     others: members.filter { !known.contains($0.id) }.map(\.name)
                         .sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }
    
    /// The date of the newest line on a chat's card. The lines themselves are not kept, as this also runs outside the lock.
    func newestDate(in roomID: String) async throws -> Date? {
        try await Self.lines(of: service.brief(roomID: roomID)).compactMap(\.lastSeen).max()
    }
    
    /// Called when the lock closes.
    func forget() {
        briefs = [:]
    }
    
    // MARK: - Private
    
    private func entries(for chats: [WitlyKnowsChat], notes: [WitlyContextNote]) -> [WitlyKnowsEntry] {
        chats.compactMap { chat in
            chatCard(roomID: chat.id, notes: notes).about.first.map { .init(chat: chat, firstLine: $0.text) }
        }
    }
    
    private func chatCard(roomID: String, notes: [WitlyContextNote]) -> WitlyKnowsCard {
        let note = notes.first { $0.kind == .chat && $0.roomID == roomID }
        return .init(about: Self.ownLines(of: note) + Self.lines(of: briefs[roomID]))
    }
    
    private static func yourCard(notes: [WitlyContextNote], summary: WitlyContextSections) -> WitlyKnowsCard {
        .init(about: ownLines(of: notes.first { $0.kind == .aboutMe }) + lines(of: summary),
              rules: ownLines(of: notes.first { $0.kind == .instructions }))
    }
    
    /// Every row of a note is a line.
    static func ownLines(of note: WitlyContextNote?) -> [WitlyKnowsLine] {
        guard let note else { return [] }
        return note.text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .enumerated()
            .map { .init(id: "\(note.kind.rawValue)-\($0)", text: $1, origin: .own) }
    }
    
    static func lines(of sections: WitlyContextSections?,
                      isIncluded: (_ section: String) -> Bool = { !hiddenSections.contains($0) }) -> [WitlyKnowsLine] {
        (sections?.sections ?? [:])
            .filter { isIncluded($0.key) }
            // The order of a dictionary changes, that of lines from the same day shouldn't.
            .sorted { $0.key < $1.key }
            .flatMap { name, lines in
                lines.enumerated().map { index, line in
                    WitlyKnowsLine(id: "\(name)-\(index)", text: line.text,
                                   origin: .witly(isGuess: line.isGuess, sources: line.sources, lastSeen: line.lastSeen))
                }
            }
            .sorted { $0.lastSeen ?? .distantPast > $1.lastSeen ?? .distantPast }
    }
    
    /// A chat that fails is left out, unless they all do or there is no connection.
    private func loadBriefs(of roomIDs: [String]) async throws {
        let missing = roomIDs.filter { briefs[$0] == nil }
        let service = service
        var failures: [Error] = []
        
        await withTaskGroup(of: (String, Result<WitlyContextSections, Error>).self) { group in
            var remaining = missing.makeIterator()
            func addNext() {
                guard let roomID = remaining.next() else { return }
                group.addTask {
                    do {
                        return try await (roomID, .success(service.brief(roomID: roomID)))
                    } catch {
                        return (roomID, .failure(error))
                    }
                }
            }
            
            for _ in 0..<Self.maxRequests {
                addNext()
            }
            for await (roomID, result) in group {
                switch result {
                case .success(let brief): briefs[roomID] = brief
                case .failure(let error): failures.append(error)
                }
                // Without a connection the rest would fail too.
                if !failures.contains(where: { $0 is URLError }) {
                    addNext()
                }
            }
        }
        
        try Task.checkCancellation()
        if let error = failures.first(where: { $0 is URLError }) ?? (failures.count == missing.count ? failures.first : nil) {
            throw error
        }
        if !failures.isEmpty {
            WitlyLog.warning("knows: \(failures.count) of \(missing.count) chats could not be loaded")
        }
    }
}

extension WitlyKnowsLine {
    /// When the newest message behind it was sent.
    var lastSeen: Date? {
        guard case .witly(_, _, let lastSeen) = origin else { return nil }
        return lastSeen
    }
}
