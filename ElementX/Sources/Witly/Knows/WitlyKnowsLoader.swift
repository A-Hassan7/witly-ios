//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// The one place that loads what Witly knows. Nothing is kept beyond the memory of the app, and that only while the lock is open.
@Observable
final class WitlyKnowsLoader {
    /// The backend can't list the chats it knows something about, so the list asks for them one by one.
    static let maxChats = 200
    private static let maxRequests = 10
    /// Of a group, the people that get the first heading.
    private static let maxTalkMost = 2
    
    /// Goes up when something of the user's own was saved, so that the screens under it load again.
    private(set) var changeCount = 0
    
    @ObservationIgnored let service: WitlyContextServiceProtocol
    @ObservationIgnored private let directory: WitlyKnowsDirectoryProtocol
    @ObservationIgnored private var briefs: [String: WitlyContextSections] = [:]
    
    init(service: WitlyContextServiceProtocol, directory: WitlyKnowsDirectoryProtocol) {
        self.service = service
        self.directory = directory
    }
    
    func chat(roomID: String) -> WitlyKnowsChat? {
        directory.chat(roomID: roomID)
    }
    
    /// Without a name when it isn't in the inbox.
    func anyChat(roomID: String) -> WitlyKnowsChat {
        chat(roomID: roomID) ?? .init(id: roomID, name: "", avatar: .room(id: roomID, name: nil, avatarURL: nil))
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
    
    /// The names and pictures of the people in a group, which this device knows.
    func members(of roomID: String) async -> [WitlyKnowsMember] {
        await directory.members(of: roomID)
    }
    
    /// Replaces one of the user's own texts. `base` is what it was when they started. What another device added since
    /// is never lost: it is thrown, for the user to see before they save.
    func save(_ text: String, as note: WitlyKnowsNote, over base: String) async throws {
        guard Self.length(of: text) <= WitlyKnowsNote.maxLength else { throw WitlyKnowsSaveError.tooLong }
        let current = try await Self.text(of: note, in: service.notes())
        let known = Set(Self.rows(of: base) + Self.rows(of: text))
        let added = Self.rows(of: current).filter { !known.contains($0) }
        guard added.isEmpty else { throw WitlyKnowsSaveError.addedElsewhere(rows: added, text: current) }
        try await service.save(.init(kind: note.kind, roomID: note.roomID, text: text))
        changeCount += 1
    }
    
    /// Asks Witly for a draft. Nothing is saved.
    func draft(of note: WitlyKnowsNote) async throws -> String {
        try await service.describe(note.kind, roomID: note.roomID).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// The date of the newest line on a chat's page. The lines themselves are not kept, as this also runs outside the lock.
    func newestDate(in roomID: String) async throws -> Date? {
        try await service.brief(roomID: roomID).sections.values.joined().compactMap(\.lastSeen).max()
    }
    
    /// Called when the lock closes.
    func forget() {
        briefs = [:]
    }
    
    // MARK: - Private
    
    private func entries(for chats: [WitlyKnowsChat], notes: [WitlyContextNote]) -> [WitlyKnowsEntry] {
        chats.compactMap { chat in
            let card = chatCard(roomID: chat.id, notes: notes)
            let newest = card.lines.max { $0.lastSeen ?? .distantPast < $1.lastSeen ?? .distantPast }
            return (Self.rows(of: card.words).first ?? newest?.text).map { .init(chat: chat, firstLine: $0) }
        }
    }
    
    private func chatCard(roomID: String, notes: [WitlyContextNote]) -> WitlyKnowsCard {
        .init(words: Self.text(of: .words(about: .chat(roomID: roomID)), in: notes),
              topics: WitlyKnowsTopic.topics(of: briefs[roomID] ?? .init(), about: .chat(roomID: roomID)))
    }
    
    private static func yourCard(notes: [WitlyContextNote], summary: WitlyContextSections) -> WitlyKnowsCard {
        .init(words: text(of: .words(about: .you), in: notes),
              rules: text(of: .init(kind: .instructions), in: notes),
              topics: WitlyKnowsTopic.topics(of: summary, about: .you))
    }
    
    static func text(of note: WitlyKnowsNote, in notes: [WitlyContextNote]) -> String {
        (notes.first { $0.kind == note.kind && $0.roomID == note.roomID }?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    static func rows(of text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    
    /// As the backend counts it.
    static func length(of text: String) -> Int {
        text.unicodeScalars.count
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
