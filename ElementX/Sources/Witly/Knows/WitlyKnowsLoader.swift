//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import Observation

/// The one place that loads what Witly knows. Nothing is kept beyond the memory of the app, and that only while the lock is open.
@Observable
final class WitlyKnowsLoader {
    /// The most recent ones, as many as the backend gives at once.
    static let maxChats = 200
    private static let maxRequests = 10
    /// Of a group, the people that get the first heading.
    private static let maxTalkMost = 2
    
    /// Goes up when something of the user's own was saved or forgotten, so that the screens under it load again.
    private(set) var changeCount = 0
    /// For what else holds something that was forgotten. `WitlyAssistant` sets it.
    @ObservationIgnored var onForgotten: () async -> Void = { }
    /// A draft used credits. `WitlyAssistant` sets it.
    @ObservationIgnored var onDrafted: () async -> Void = { }
    /// The chat in which something was forgotten, or may have been.
    @ObservationIgnored let forgottenRooms = PassthroughSubject<String, Never>()
    
    /// The chats Witly is switched off in. Nothing is asked about them.
    let chatsOff: WitlyChatsOff
    @ObservationIgnored let service: WitlyContextServiceProtocol
    @ObservationIgnored private let directory: WitlyKnowsDirectoryProtocol
    @ObservationIgnored private var briefs: [String: WitlyContextSections] = [:]
    /// The chats that couldn't be loaded the last time. Every load tries them again.
    @ObservationIgnored private var failedRoomIDs: Set<String> = []
    /// The list was opened again, and hasn't been asked for since. Until then there can be chats that Witly learned about meanwhile.
    @ObservationIgnored private var isListOutdated = false
    /// How often each chat changed. What was asked before a change is never used after it.
    private var versions: [String: Int] = [:]
    /// How often the lock closed. Whatever was loading then is thrown away.
    @ObservationIgnored private var closeCount = 0
    
    init(service: WitlyContextServiceProtocol, directory: WitlyKnowsDirectoryProtocol, chatsOff: WitlyChatsOff? = nil) {
        self.service = service
        self.directory = directory
        self.chatsOff = chatsOff ?? .init(service: service)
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
        let closeCount = closeCount
        async let notes = service.notes()
        switch subject {
        case .you:
            async let summary = service.summary()
            let card = try await Self.yourCard(notes: notes, summary: summary)
            try checkStillOpen(since: closeCount)
            return card
        case .chat(let roomID):
            // Not asked for while Witly is off there, so nothing it learned can show.
            if chatsOff.isOff(roomID) {
                briefs[roomID] = nil
            } else {
                try await loadBrief(of: roomID)
            }
            let notes = try await notes
            try checkStillOpen(since: closeCount)
            return chatCard(roomID: roomID, notes: notes)
        }
    }
    
    /// Goes up when something was forgotten in the chat, or Witly was switched off or on there.
    func version(of roomID: String) -> Int {
        versions[roomID, default: 0]
    }
    
    /// Called when the page with the list opens, not when the user comes back to it from a chat's page. The next `overview` then asks
    /// for all chats again, also those that are in memory. What is in memory shows until the answer is there.
    func listOpened() {
        isListOutdated = !briefs.isEmpty
    }
    
    /// The user and every chat with something to show. One that can't be loaded is in it too, marked.
    /// - Parameter onPart: Gets what there is so far, each time a chat is added. Only once there is something to read.
    func overview(onPart: (WitlyKnowsOverview) -> Void = { _ in }) async throws -> WitlyKnowsOverview {
        let closeCount = closeCount
        // First, as nothing can show without them. Waiting for the chats too would only tell later that it failed.
        let notes = try await service.notes()
        try checkStillOpen(since: closeCount)
        let chats = shownChats
        let chatsByID = Dictionary(chats.map { ($0.id, $0) }) { first, _ in first }
        var found = chatsByID.compactMapValues { listEntry(for: $0, notes: notes) }
        
        func showPart() {
            guard found.values.contains(where: { !$0.isFailed }) else { return }
            onPart(.init(knowsYou: true, entries: chats.compactMap { found[$0.id] }, isLoading: true, isMissingChats: isMissingAny(of: chats)))
        }
        
        showPart()
        let failure = try await loadBriefs(of: chats.map(\.id), isRefresh: isListOutdated) { roomIDs in
            // Only these are worked out again: there can be hundreds.
            var isNew = false
            for roomID in roomIDs {
                let entry = chatsByID[roomID].flatMap { listEntry(for: $0, notes: notes) }
                guard entry != found[roomID] else { continue }
                found[roomID] = entry
                isNew = true
            }
            if isNew {
                showPart()
            }
        }
        
        // An empty list would say that Witly knows nobody.
        if let failure, self.entries(for: chats, notes: notes).isEmpty {
            throw failure
        }
        var entries = chats.filter { !chatsOff.isOff($0.id) }.compactMap { listEntry(for: $0, notes: notes) }
        // What Witly knows about the user only matters when there is nobody else, so nobody waits for it otherwise.
        var knowsYou = false
        if entries.isEmpty {
            let summary = try await service.summary()
            try checkStillOpen(since: closeCount)
            knowsYou = !Self.yourCard(notes: notes, summary: summary).isEmpty
            // A chat can have been switched on meanwhile.
            entries = chats.filter { !chatsOff.isOff($0.id) }.compactMap { listEntry(for: $0, notes: notes) }
        }
        return .init(knowsYou: knowsYou, entries: entries, isMissingChats: isMissingAny(of: chats))
    }
    
    /// Every chat that was loaded is in memory, also one that Witly knows nothing about.
    private func isMissingAny(of chats: [WitlyKnowsChat]) -> Bool {
        isListOutdated || chats.contains { briefs[$0.id] == nil && !failedRoomIDs.contains($0.id) && !chatsOff.isOff($0.id) }
    }
    
    private var shownChats: [WitlyKnowsChat] {
        Array(directory.chats.filter { !chatsOff.isOff($0.id) }.prefix(Self.maxChats))
    }
    
    /// The people in a group. Someone's card is that of the one-to-one chat with them.
    func people(in roomID: String) async throws -> WitlyKnowsPeople {
        async let notes = service.notes()
        let members = await directory.members(of: roomID)
        let memberIDs = Set(members.map(\.id))
        let chats = directory.chats.filter { !chatsOff.isOff($0.id) && $0.contactID.map(memberIDs.contains) ?? false }
        // Nothing on the page says that some are missing, so one failed request must not take everyone's card.
        let failure = try await loadBriefs(of: chats.map(\.id), asksOneByOneAfterFailure: true)
        
        let entries = try await entries(for: chats, notes: notes)
        if let failure, entries.isEmpty {
            throw failure
        }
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
        let draft = try await service.describe(note.kind, roomID: note.roomID).trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await onDrafted() }
        return draft
    }
    
    /// The date of the newest line on a chat's page. The lines themselves are not kept, as this also runs outside the lock.
    func newestDate(in roomID: String) async throws -> Date? {
        guard !chatsOff.isOff(roomID) else { return nil }
        return try await service.brief(roomID: roomID).sections.values.joined().compactMap(\.lastSeen).max()
    }
    
    /// After a Forget in a chat: what was loaded before it goes, and what it can have changed is loaded again.
    /// The page that asked loads the chat's lines itself.
    func forgot(roomID: String) async {
        changed(roomID: roomID)
        forgottenRooms.send(roomID)
        await onForgotten()
        _ = try? await service.summary()
    }
    
    /// The check before Witly is switched off in a chat.
    func turnOffModel(roomID: String, retryDelay: Duration = .seconds(2)) -> WitlyKnowsForgetModel {
        let chat = chat(roomID: roomID)
        let subtitle = chat.map { [$0.name, $0.platform.displayName].compactMap(\.self).joined(separator: " · ") }
        return .init(roomID: roomID, chatName: chat?.name ?? "", line: nil, isTurningOff: true, subtitle: subtitle,
                     service: service, retryDelay: retryDelay) { [weak self] outcome in
            await self?.turnOffEnded(outcome, roomID: roomID)
        }
    }
    
    func turnOn(roomID: String) async throws {
        try await service.turnOn(roomID: roomID)
        chatsOff.changed(roomID, isOff: false)
        changed(roomID: roomID)
    }
    
    /// What was loaded about a chat no longer holds.
    func changed(roomID: String) {
        briefs[roomID] = nil
        versions[roomID, default: 0] += 1
        changeCount += 1
    }
    
    /// Called when the lock closes.
    func forget() {
        closeCount += 1
        briefs = [:]
        failedRoomIDs = []
        isListOutdated = false
    }
    
    // MARK: - Private
    
    private func turnOffEnded(_ outcome: WitlyKnowsForgetModel.Outcome, roomID: String) async {
        if outcome == .turnedOff {
            chatsOff.changed(roomID, isOff: true)
        }
        // Also when it got no answer, as it may have happened.
        await forgot(roomID: roomID)
        await chatsOff.load()
    }
    
    private func entries(for chats: [WitlyKnowsChat], notes: [WitlyContextNote]) -> [WitlyKnowsEntry] {
        chats.compactMap { entry(for: $0, notes: notes) }
    }
    
    private func entry(for chat: WitlyKnowsChat, notes: [WitlyContextNote]) -> WitlyKnowsEntry? {
        let card = chatCard(roomID: chat.id, notes: notes)
        if let words = Self.rows(of: card.words).first {
            return .init(chat: chat, firstLine: words)
        }
        let newest = card.lines.max { $0.lastSeen ?? .distantPast < $1.lastSeen ?? .distantPast }
        return newest.map { .init(chat: chat, firstLine: $0.text, version: version(of: chat.id)) }
    }
    
    /// Also for a chat that couldn't be loaded. The user's own words still show then.
    private func listEntry(for chat: WitlyKnowsChat, notes: [WitlyContextNote]) -> WitlyKnowsEntry? {
        if let entry = entry(for: chat, notes: notes) {
            return entry
        }
        guard briefs[chat.id] == nil, failedRoomIDs.contains(chat.id) else { return nil }
        return .init(chat: chat, firstLine: UntranslatedL10n.screenWitlyKnowsFailedTitle, isFailed: true)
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
    
    /// Throws when the lock has closed since, as nothing from behind it may stay.
    private func checkStillOpen(since count: Int) throws {
        guard count == closeCount else { throw CancellationError() }
    }
    
    private func loadBrief(of roomID: String) async throws {
        let closeCount = closeCount
        // Asked again when the chat changed meanwhile.
        while !chatsOff.isOff(roomID) {
            let version = version(of: roomID)
            let brief = try await service.brief(roomID: roomID)
            try checkStillOpen(since: closeCount)
            if version == self.version(of: roomID) {
                briefs[roomID] = brief
                return
            }
        }
    }
    
    /// `AGChatAPIClient` gives a request that took too long the status -1.
    private static func isWithoutAnswer(_ error: Error) -> Bool {
        error is URLError || (error as? AGChatAPIError)?.status == -1
    }
    
    /// Loads those that aren't in memory. Returns why, when after that not one of them is. A chat that Witly knows nothing
    /// about counts as loaded, so without an error there can still be some missing. `onAnswer` gets the chats of each answer.
    /// - Parameter isRefresh: Asks for those in memory too, when the server can answer for all at once.
    private func loadBriefs(of roomIDs: [String], isRefresh: Bool = false, asksOneByOneAfterFailure: Bool = false,
                            onAnswer: ([String]) -> Void = { _ in }) async throws -> Error? {
        // One that failed is asked for by itself, as that waits longer for its answer.
        if isRefresh || roomIDs.count(where: { briefs[$0] == nil && !failedRoomIDs.contains($0) }) > 1 {
            do {
                try await loadAllBriefs(for: roomIDs, isRefresh: isRefresh, onAnswer: onAnswer)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                WitlyLog.warning("knows: the chats could not be loaded")
                // Asking for hundreds of chats one by one would most often only fail more often.
                guard asksOneByOneAfterFailure else {
                    return roomIDs.contains { briefs[$0] != nil } ? nil : error
                }
            }
        }
        return try await loadBriefsOneByOne(of: roomIDs, onAnswer: onAnswer)
    }
    
    /// One request for all of them. Those that still aren't in memory after it have to be asked for one by one: all of them
    /// when the server can't do this yet.
    private func loadAllBriefs(for roomIDs: [String], isRefresh: Bool, onAnswer: ([String]) -> Void) async throws {
        let closeCount = closeCount
        let asked = roomIDs.filter { (isRefresh || briefs[$0] == nil) && !chatsOff.isOff($0) }.map { (roomID: $0, version: version(of: $0)) }
        let answer: WitlyContextBriefs?
        do {
            answer = try await service.allBriefs()
        } catch {
            try Task.checkCancellation()
            try checkStillOpen(since: closeCount)
            throw error
        }
        try Task.checkCancellation()
        try checkStillOpen(since: closeCount)
        if isRefresh {
            isListOutdated = false
        }
        guard let answer else { return }
        // Witly knew nothing about these before, and does now. They are asked for one by one, as they aren't in memory any more.
        for roomID in answer.notIncluded where briefs[roomID]?.sections.values.allSatisfy(\.isEmpty) == true {
            briefs[roomID] = nil
        }
        // Not one that changed since, as the answer may hold what was forgotten.
        let answered = asked.filter { !answer.notIncluded.contains($0.roomID) && !chatsOff.isOff($0.roomID) && $0.version == version(of: $0.roomID) }.map(\.roomID)
        for roomID in answered {
            briefs[roomID] = answer.briefs[roomID] ?? .init()
            failedRoomIDs.remove(roomID)
        }
        onAnswer(answered)
    }
    
    private func loadBriefsOneByOne(of roomIDs: [String], onAnswer: ([String]) -> Void) async throws -> Error? {
        let missing = roomIDs.filter { briefs[$0] == nil }
        let service = service
        let closeCount = closeCount
        var failures: [Error] = []
        var remaining = missing[...]
        var askedVersions: [String: Int] = [:]
        
        func takeNext() -> String? {
            // One can have been switched off since.
            remaining = remaining.drop { chatsOff.isOff($0) }
            guard let roomID = remaining.popFirst() else { return nil }
            askedVersions[roomID] = version(of: roomID)
            return roomID
        }
        
        await withTaskGroup(of: (String, Result<WitlyContextSections, Error>).self) { group in
            func ask(_ roomID: String?) {
                guard let roomID else { return }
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
                ask(takeNext())
            }
            for await (roomID, result) in group {
                // Leaving the screen says nothing about the chats, and nothing may be kept once the lock has closed.
                guard !Task.isCancelled, closeCount == self.closeCount else {
                    group.cancelAll()
                    continue
                }
                // It changed since it was asked for, so the answer may hold what was forgotten.
                guard askedVersions[roomID] == version(of: roomID) else {
                    remaining.append(roomID)
                    ask(takeNext())
                    continue
                }
                switch result {
                case .success(let brief):
                    briefs[roomID] = brief
                    failedRoomIDs.remove(roomID)
                case .failure(let error):
                    failures.append(error)
                    failedRoomIDs.insert(roomID)
                }
                onAnswer([roomID])
                // Without a connection or an answer the rest would fail too, each after half a minute. One that was lost
                // can be a coincidence.
                if failures.count(where: Self.isWithoutAnswer) < Self.maxRequests {
                    ask(takeNext())
                }
            }
        }
        
        try Task.checkCancellation()
        try checkStillOpen(since: closeCount)
        if !failures.isEmpty {
            WitlyLog.warning("knows: \(failures.count) of \(missing.count) chats could not be loaded")
        }
        return roomIDs.contains { briefs[$0] != nil } ? nil : failures.first
    }
}
