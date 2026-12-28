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
    /// Loose ends that Witly may have wrong. They are not shown.
    private static let hiddenSections: Set = ["open"]
    
    /// Goes up when the user's own lines were saved. A line that is open is saved as its card goes away, which is after the
    /// screen under it has loaded, so that one loads again.
    private(set) var changeCount = 0
    
    @ObservationIgnored let service: WitlyContextServiceProtocol
    @ObservationIgnored private let directory: WitlyKnowsDirectoryProtocol
    @ObservationIgnored private var briefs: [String: WitlyContextSections] = [:]
    @ObservationIgnored private var lastChange: Task<Void, Never>?
    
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
    
    /// Changes the user's own lines, one change after another. It starts from what they are on the backend by then,
    /// so that nothing written on another device is lost, and goes on when the screen is left.
    func change(_ note: WitlyKnowsNote, _ change: @escaping ([String]) throws -> [String]) async throws -> WitlyKnowsChange {
        let previous = lastChange
        let task = Task { [self] in
            await previous?.value
            let before = try await Self.rows(of: service.notes().first { $0.kind == note.kind && $0.roomID == note.roomID })
            let after = try change(before)
            if after != before {
                let text = after.joined(separator: "\n")
                guard text.unicodeScalars.count <= WitlyKnowsNote.maxLength else { throw WitlyKnowsSaveError.tooLong }
                try await service.save(.init(kind: note.kind, roomID: note.roomID, text: text))
                changeCount += 1
            }
            return WitlyKnowsChange(before: before, after: after, lines: Self.ownLines(after, kind: note.kind))
        }
        lastChange = Task { _ = try? await task.value }
        return try await task.value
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
    
    static func ownLines(of note: WitlyContextNote?) -> [WitlyKnowsLine] {
        guard let note else { return [] }
        return ownLines(rows(of: note), kind: note.kind)
    }
    
    /// Every row of a note is a line.
    private static func rows(of note: WitlyContextNote?) -> [String] {
        (note?.text ?? "").split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    
    /// Named after its text, a line stays the same one when another is removed.
    private static func ownLines(_ rows: [String], kind: WitlyContextNote.Kind) -> [WitlyKnowsLine] {
        var counts: [String: Int] = [:]
        return rows.map { row in
            counts[row, default: 0] += 1
            return .init(id: "\(kind.rawValue)-\(counts[row, default: 0])-\(row)", text: row, origin: .own)
        }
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
                        // Wait first, then build the pair. Waiting inside the pair crashes optimised builds
                        // (Swift 6.4): the finished task reports to a group that is already gone.
                        let brief = try await service.brief(roomID: roomID)
                        return (roomID, .success(brief))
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
