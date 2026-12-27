//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

@MainActor
struct WitlyKnowsEditingTests {
    private static let sam = "!sam:example.com"
    private let service = WitlyKnowsNotesService([.init(kind: .chat, roomID: sam, text: "Met at school\nHates phone calls\nLives in Leeds"),
                                                  .init(kind: .chat, roomID: "!priya:example.com", text: "Works on the ward"),
                                                  .init(kind: .instructions, text: "Keep it short")])
    
    // MARK: - Lines
    
    @Test
    func aNewLineGoesAfterTheOthers() async {
        let card = await makeCard()
        await card.editor.add(to: .about)
        #expect(card.editor.isAdding(to: .about))
        card.editor.setText("  Has a dog ")
        
        #expect(await card.editor.finish())
        #expect(service.text(.chat, Self.sam) == "Met at school\nHates phone calls\nLives in Leeds\nHas a dog")
        #expect(ownLines(of: card) == ["Met at school", "Hates phone calls", "Lives in Leeds", "Has a dog"])
        #expect(card.editor.edit == nil)
        #expect(card.editor.message == .saved(count: 1))
        #expect(card.editor.canUndo)
        // Nothing else is touched.
        #expect(service.saved.count == 1)
        #expect(service.text(.chat, "!priya:example.com") == "Works on the ward")
    }
    
    @Test
    func aLineChangesInPlace() async throws {
        let card = await makeCard()
        let line = try #require(card.lines(in: .about).first { $0.text == "Hates phone calls" })
        await card.editor.change(line, in: .about)
        #expect(card.editor.edit?.text == "Hates phone calls")
        card.editor.setText("Prefers texts")
        await card.editor.finish()
        
        #expect(ownLines(of: card) == ["Met at school", "Prefers texts", "Lives in Leeds"])
        #expect(service.text(.chat, Self.sam) == "Met at school\nPrefers texts\nLives in Leeds")
    }
    
    @Test
    func theReturnKeyMeansDone() async throws {
        let card = await makeCard()
        await card.editor.add(to: .about)
        card.editor.setText("Has a dog\n")
        
        try await waitUntil { card.editor.edit == nil }
        #expect(ownLines(of: card).last == "Has a dog")
    }
    
    @Test
    func leavingALineAsItWasSavesNothing() async throws {
        let card = await makeCard()
        try await card.editor.change(#require(card.lines(in: .about).first), in: .about)
        await card.editor.finish()
        await card.editor.add(to: .about)
        await card.editor.finish()
        
        #expect(card.editor.edit == nil)
        #expect(card.editor.message == nil)
        #expect(service.saved.isEmpty)
    }
    
    @Test
    func removingAndEmptyingALine() async throws {
        let card = await makeCard()
        try await card.editor.remove(#require(card.lines(in: .about).first), in: .about)
        #expect(ownLines(of: card) == ["Hates phone calls", "Lives in Leeds"])
        #expect(card.editor.message == .removed)
        
        try await card.editor.change(#require(card.lines(in: .about).first), in: .about)
        card.editor.setText("")
        await card.editor.finish()
        #expect(ownLines(of: card) == ["Lives in Leeds"])
        #expect(card.editor.message == .removed)
        #expect(card.editor.edit == nil)
    }
    
    @Test
    func openingAnotherLineSavesTheFirst() async throws {
        let card = await makeCard()
        await card.editor.add(to: .about)
        card.editor.setText("Has a dog")
        try await card.editor.change(#require(card.lines(in: .about).first), in: .about)
        
        #expect(ownLines(of: card).last == "Has a dog")
        #expect(card.editor.edit?.text == "Met at school")
    }
    
    @Test
    func witlysLinesStayAsTheyAre() async throws {
        let card = await makeCard()
        let line = try #require(card.allLines(in: .about).first { $0.origin != .own })
        await card.editor.change(line, in: .about)
        
        #expect(card.editor.edit == nil)
        #expect(card.allLines(in: .about).last?.text == "Jokes a lot")
    }
    
    @Test
    func onlyTheUsersOwnCardHasRules() async {
        #expect(await !makeCard().editor.canEdit(.rules))
        
        let you = await makeCard(.you)
        await you.editor.add(to: .rules)
        you.editor.setText("Never use emoji")
        await you.editor.finish()
        #expect(service.text(.instructions) == "Keep it short\nNever use emoji")
        #expect(you.lines(in: .rules).map(\.text) == ["Keep it short", "Never use emoji"])
    }
    
    // MARK: - Failing
    
    @Test
    func whatWasTypedStaysWhenSavingFails() async {
        let card = await makeCard()
        await card.editor.add(to: .about)
        card.editor.setText("Has a dog")
        service.isBroken = true
        
        #expect(await !card.editor.finish())
        #expect(card.editor.edit?.text == "Has a dog")
        #expect(card.editor.edit?.isSaving == false)
        #expect(card.editor.message == .failed)
        #expect(!card.editor.canUndo)
        
        service.isBroken = false
        #expect(await card.editor.finish())
        #expect(ownLines(of: card).last == "Has a dog")
    }
    
    @Test
    func aTextThatIsTooLongIsNotSent() async {
        let card = await makeCard()
        await card.editor.add(to: .about)
        card.editor.setText(String(repeating: "a", count: 1990))
        
        #expect(card.editor.editLength > WitlyKnowsNote.maxLength)
        #expect(await !card.editor.finish())
        #expect(service.saved.isEmpty)
    }
    
    // MARK: - At the same time
    
    @Test
    func whatWasWrittenElsewhereIsKept() async throws {
        let card = await makeCard()
        service.set("Met at school\nWritten elsewhere", .chat, Self.sam)
        try await card.editor.remove(#require(card.lines(in: .about).first), in: .about)
        
        #expect(service.text(.chat, Self.sam) == "Written elsewhere")
        #expect(ownLines(of: card) == ["Written elsewhere"])
    }
    
    @Test
    func changesWaitForEachOther() async {
        let card = await makeCard()
        let lines = card.lines(in: .about)
        async let first = card.editor.remove(lines[0], in: .about)
        async let second = card.editor.remove(lines[1], in: .about)
        _ = await (first, second)
        
        #expect(service.text(.chat, Self.sam) == "Lives in Leeds")
    }
    
    // MARK: - Undo
    
    @Test
    func undoPutsALineBackWhereItWas() async throws {
        let card = await makeCard()
        try await card.editor.remove(#require(card.lines(in: .about).first), in: .about)
        await card.editor.undo()
        
        #expect(ownLines(of: card) == ["Met at school", "Hates phone calls", "Lives in Leeds"])
        #expect(service.text(.chat, Self.sam) == "Met at school\nHates phone calls\nLives in Leeds")
        #expect(card.editor.message == nil)
        #expect(!card.editor.canUndo)
    }
    
    @Test
    func undoIsGoneAfterAWhile() async throws {
        let card = await makeCard(messageDuration: .milliseconds(20))
        try await card.editor.remove(#require(card.lines(in: .about).first), in: .about)
        
        try await waitUntil { card.editor.message == nil }
        #expect(!card.editor.canUndo)
        await card.editor.undo()
        #expect(ownLines(of: card).count == 2)
    }
    
    @Test
    func undoNeverReplacesSomethingNewer() async throws {
        let card = await makeCard()
        try await card.editor.remove(#require(card.lines(in: .about).first), in: .about)
        service.set("Written elsewhere", .chat, Self.sam)
        await card.editor.undo()
        
        #expect(service.text(.chat, Self.sam) == "Written elsewhere")
        #expect(card.editor.message == .failed)
    }
    
    // MARK: - Describe
    
    @Test
    func everySentenceIsALine() {
        #expect(WitlyKnowsEditor.lines(from: "Sam's my cousin, not my brother. We grew up in Leeds!\n\nHates calls, so just text. Works for Dr. Jones...")
            == ["Sam's my cousin, not my brother", "We grew up in Leeds!", "Hates calls, so just text", "Works for Dr. Jones..."])
        #expect(WitlyKnowsEditor.lines(from: " \n . ").isEmpty)
    }
    
    @Test
    func describingAddsLinesThatCanBeUndoneTogether() async {
        let card = await makeCard()
        
        #expect(await card.editor.describe("Has a dog. Supports Leeds United."))
        #expect(ownLines(of: card).suffix(2) == ["Has a dog", "Supports Leeds United"])
        #expect(card.editor.message?.text == "Saved 2 things.")
        // The new ones are in sight.
        #expect(card.lines(in: .about).contains { $0.text == "Supports Leeds United" })
        
        await card.editor.undo()
        #expect(ownLines(of: card).count == 3)
    }
    
    @Test
    func aQuickPickIsTheUsersOwnLine() async {
        let card = await makeCard(.chat(roomID: "!new:example.com"))
        #expect(card.state.value?.isEmpty == true)
        #expect(card.quickPicks == ["cousin", "friend", "partner", "colleague"])
        
        await card.save(pick: "cousin")
        #expect(service.text(.chat, "!new:example.com") == "Alex is my cousin")
        #expect(ownLines(of: card) == ["Alex is my cousin"])
    }
    
    @Test
    func groupsAndTheUserHaveTheirOwnWords() async {
        let group = await makeCard(.chat(roomID: "!football:example.com"))
        #expect(group.describeTitle == "Describe this group")
        #expect(group.quickPicks.isEmpty)
        let you = await makeCard(.you)
        #expect(you.describeTitle == "Describe yourself")
        #expect(you.quickPicks.isEmpty)
    }
    
    @Test
    func savingBeforeTheCardHasLoadedIsNotLost() async {
        let card = WitlyKnowsCardModel(subject: .chat(roomID: Self.sam), loader: makeLoader(), isDescribing: true)
        async let load: Void = card.load()
        #expect(await card.editor.describe("Has a dog"))
        await load
        
        #expect(ownLines(of: card).last == "Has a dog")
    }
    
    // MARK: - Why
    
    @Test
    func openingAMessageLeavesForItsChat() {
        let knows = WitlyKnows.preview()
        let assistant = WitlyAssistant.inert(knows: knows)
        var opened: String?
        let cancellable = assistant.actions.sink { action in
            if case .openMessage(let roomID, let eventID) = action {
                opened = roomID + eventID
            }
        }
        defer { cancellable.cancel() }
        
        knows.openMessage(.init(roomID: "!a:b", eventID: "$1"))
        #expect(opened == "!a:b$1")
    }
    
    // MARK: - Helpers
    
    private func makeLoader() -> WitlyKnowsLoader {
        WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
    }
    
    private func makeCard(_ subject: WitlyKnowsSubject = .chat(roomID: sam), messageDuration: Duration = .seconds(60)) async -> WitlyKnowsCardModel {
        let card = WitlyKnowsCardModel(subject: subject, loader: makeLoader(), messageDuration: messageDuration)
        await card.load()
        return card
    }
    
    private func ownLines(of card: WitlyKnowsCardModel) -> [String] {
        card.allLines(in: .about).filter { $0.origin == .own }.map(\.text)
    }
}

/// Keeps the notes in memory, as the backend does.
final nonisolated class WitlyKnowsNotesService: WitlyContextServiceProtocol {
    private struct State {
        var notes: [WitlyContextNote]
        var saved: [WitlyContextNote] = []
        var isBroken = false
    }
    
    private let state: OSAllocatedUnfairLock<State>
    
    init(_ notes: [WitlyContextNote]) {
        state = .init(initialState: .init(notes: notes))
    }
    
    var isBroken: Bool {
        get { state.withLock { $0.isBroken } }
        set { state.withLock { $0.isBroken = newValue } }
    }
    
    var saved: [WitlyContextNote] {
        state.withLock { $0.saved }
    }
    
    func text(_ kind: WitlyContextNote.Kind, _ roomID: String? = nil) -> String? {
        state.withLock { $0.notes.first { $0.kind == kind && $0.roomID == roomID }?.text }
    }
    
    func set(_ text: String, _ kind: WitlyContextNote.Kind, _ roomID: String?) {
        state.withLock { state in
            state.notes.removeAll { $0.kind == kind && $0.roomID == roomID }
            if !text.isEmpty {
                state.notes.append(.init(kind: kind, roomID: roomID, text: text))
            }
        }
    }
    
    func notes() async throws -> [WitlyContextNote] {
        try check()
        let notes = state.withLock { $0.notes }
        try await Task.sleep(for: .milliseconds(5))
        return notes
    }
    
    func save(_ note: WitlyContextNote) async throws {
        try check()
        try await Task.sleep(for: .milliseconds(5))
        set(note.text, note.kind, note.roomID)
        state.withLock { $0.saved.append(note) }
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try check()
        guard roomID == "!sam:example.com" else { return .init() }
        return .init(sections: ["tone": [.init(text: "Jokes a lot", isGuess: true, sources: [.init(roomID: roomID, eventID: "$1")])]])
    }
    
    func summary() async throws -> WitlyContextSections {
        try check()
        return .init()
    }
    
    private func check() throws {
        if isBroken {
            throw AGChatAPIError(status: 500, detail: "")
        }
    }
}
