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
    private static let priya = "!priya:example.com"
    private static let saved = "Met at school\nHates phone calls\nLives in Leeds"
    private let service = WitlyKnowsNotesService([.init(kind: .chat, roomID: sam, text: saved),
                                                  .init(kind: .chat, roomID: priya, text: "Works on the ward"),
                                                  .init(kind: .instructions, text: "Keep it short")])
    
    // MARK: - One text
    
    @Test
    func linesSavedBeforeAreAllInTheBoxAsTheyWere() async throws {
        let card = await makeCard()
        #expect(card.card.words == Self.saved)
        let editor = try edit(card)
        
        #expect(editor.text == Self.saved)
        #expect(!editor.hasChanges)
        #expect(!editor.canSave)
    }
    
    @Test
    func theBoxStartsBlankWhenNothingIsSaved() async throws {
        let editor = try await edit(makeCard(.chat(roomID: "!new:example.com")))
        #expect(editor.text.isEmpty)
        #expect(!editor.canSave)
        editor.text = " \n "
        #expect(!editor.canSave)
    }
    
    @Test
    func nothingIsSavedBeforeSave() async throws {
        let card = await makeCard()
        let editor = try edit(card)
        service.draft = "A friend from school."
        editor.text += "\nHas a dog"
        await editor.generate()
        editor.startBlank()
        await editor.generate()
        #expect(service.saved.isEmpty)
        
        // Cancelling leaves everything as it was, also in the box the next time.
        card.editor = nil
        #expect(service.saved.isEmpty)
        #expect(card.card.words == Self.saved)
        #expect(try edit(card).text == Self.saved)
    }
    
    @Test
    func savingReplacesTheWholeTextInTheSamePlace() async throws {
        let card = await makeCard()
        try edit(card).text = "Met at school. Lives in Leeds.\n"
        await card.save()
        
        #expect(service.saved == [.init(kind: .chat, roomID: Self.sam, text: "Met at school. Lives in Leeds.")])
        #expect(service.text(.chat, Self.priya) == "Works on the ward")
        #expect(card.card.words == "Met at school. Lives in Leeds.")
        #expect(card.editor == nil)
        #expect(card.message == .saved)
        #expect(card.canUndo)
    }
    
    @Test
    func anEmptyTextDeletesWhatWasThere() async throws {
        let card = await makeCard()
        try edit(card).text = ""
        await card.save()
        
        #expect(service.text(.chat, Self.sam) == nil)
        #expect(card.card.words.isEmpty)
        #expect(card.message == .removed)
        // Witly's own lines stay.
        #expect(card.card.lines.map(\.text) == ["Jokes a lot"])
    }
    
    @Test
    func theUsersPageHasTwoTexts() async throws {
        let you = await makeCard(.you)
        try edit(you).text = "Nurse"
        await you.save()
        you.edit(.init(kind: .instructions))
        #expect(you.editor?.text == "Keep it short")
        // Witly writes no rules.
        #expect(you.editor?.canGenerate == false)
        you.editor?.text += "\nNever use emoji"
        await you.save()
        
        #expect(service.text(.aboutMe) == "Nurse")
        #expect(service.text(.instructions) == "Keep it short\nNever use emoji")
        #expect(you.card.words == "Nurse")
        #expect(you.card.rules == "Keep it short\nNever use emoji")
    }
    
    @Test
    func theBoxNeverOpensBeforeWhatWasSavedIsKnown() async {
        let card = WitlyKnowsCardModel(subject: .chat(roomID: Self.sam), loader: makeLoader(), isDescribing: true)
        card.edit(.words(about: card.subject))
        #expect(card.editor == nil)
        
        service.isBroken = true
        await card.load()
        #expect(card.editor == nil)
        service.isBroken = false
        await card.retry()
        #expect(card.editor?.text == Self.saved)
    }
    
    // MARK: - In the list
    
    @Test
    func aChangeShowsInTheListWhileSomeChatsKeepFailing() async throws {
        service.brokenRoomIDs = ["!mum:example.com", "!jo:example.com"]
        let loader = makeLoader()
        let list = WitlyKnowsListModel(loader: loader)
        await list.load()
        #expect(list.entries.filter { !$0.isFailed }.map(\.firstLine) == ["Met at school", "Works on the ward"])
        
        let card = WitlyKnowsCardModel(subject: .chat(roomID: Self.sam), loader: loader)
        await card.load()
        try edit(card).text = "Has a dog"
        await card.save()
        
        // At once, although the chats that fail take their time.
        service.failureDelay = .seconds(30)
        let load = Task { await list.load() }
        defer { load.cancel() }
        try await waitUntil { list.entries.first?.firstLine == "Has a dog" }
        #expect(list.entries.filter { !$0.isFailed }.map(\.firstLine) == ["Has a dog", "Works on the ward"])
        load.cancel()
        await load.value
        #expect(list.entries.filter { !$0.isFailed }.map(\.firstLine) == ["Has a dog", "Works on the ward"])
        
        // Also once they have failed again, and they are there as soon as they work.
        service.failureDelay = .zero
        await list.load()
        #expect(list.entries.filter { !$0.isFailed }.map(\.firstLine) == ["Has a dog", "Works on the ward"])
        service.brokenRoomIDs = []
        service.set("Your landlord", .chat, "!jo:example.com")
        await list.load()
        #expect(list.entries.filter { !$0.isFailed }.map(\.firstLine) == ["Has a dog", "Works on the ward", "Your landlord"])
    }
    
    // MARK: - Failing
    
    @Test
    func whatWasTypedStaysWhenSavingFails() async throws {
        let card = await makeCard()
        let editor = try edit(card)
        editor.text += "\nHas a dog"
        service.isBroken = true
        await card.save()
        #expect(card.editor === editor)
        #expect(editor.text.hasSuffix("Has a dog"))
        #expect(editor.saveProblem == .failed)
        #expect(!editor.isSaving)
        #expect(card.message == nil)
        
        service.isBroken = false
        await card.save()
        #expect(card.card.words.hasSuffix("Has a dog"))
        #expect(card.editor == nil)
    }
    
    @Test
    func aTextThatIsTooLongIsNotSent() async throws {
        let card = await makeCard()
        let editor = try edit(card)
        editor.text = String(repeating: "a", count: WitlyKnowsNote.maxLength + 1)
        #expect(!editor.canSave)
        await card.save()
        #expect(service.saved.isEmpty)
        editor.text.removeLast()
        #expect(editor.canSave)
    }
    
    // MARK: - At the same time
    
    @Test
    func whatWasAddedElsewhereIsShownBeforeItIsSaved() async throws {
        let card = await makeCard()
        let editor = try edit(card)
        editor.text = "Met at school"
        service.set(Self.saved + "\nWritten elsewhere", .chat, Self.sam)
        await card.save()
        
        #expect(service.saved.isEmpty)
        #expect(editor.saveProblem == .addedElsewhere)
        #expect(editor.text == "Met at school\nWritten elsewhere")
        await card.save()
        #expect(service.text(.chat, Self.sam) == "Met at school\nWritten elsewhere")
    }
    
    @Test
    func aTextSavedWhileThePageLoadsAgainIsNotLost() async throws {
        let card = await makeCard()
        try edit(card).text = "Has a dog"
        async let load: Void = card.load()
        await card.save()
        await load
        #expect(card.card.words == "Has a dog")
    }
    
    // MARK: - Undo
    
    @Test
    func undoPutsTheTextBack() async throws {
        let card = await makeCard()
        try edit(card).text = ""
        await card.save()
        await card.undo()
        
        #expect(service.text(.chat, Self.sam) == Self.saved)
        #expect(card.card.words == Self.saved)
        #expect(card.message == nil)
        #expect(!card.canUndo)
    }
    
    @Test
    func undoIsGoneAfterAWhile() async throws {
        let card = await makeCard(messageDuration: .milliseconds(20))
        try edit(card).text = "Has a dog"
        await card.save()
        try await waitUntil { card.message == nil }
        #expect(!card.canUndo)
        await card.undo()
        #expect(card.card.words == "Has a dog")
    }
    
    /// In the new look they are edited on a page of their own.
    @Test
    func theUsersPageShowsRulesThatWereSavedElsewhere() async {
        let you = await makeCard(.you)
        #expect(you.card.rules == "Keep it short")
        // Another device added a rule in the meantime.
        service.set("Never use emoji\nNo slang", .instructions, nil)
        await you.rulesSaved("Never use emoji")
        
        #expect(you.card.rules == "Never use emoji\nNo slang")
        #expect(you.message == .saved)
        #expect(!you.canUndo)
    }
    
    @Test
    func savedRulesShowAlsoWhenLoadingAgainFails() async {
        let you = await makeCard(.you)
        service.set("Never use emoji", .instructions, nil)
        service.isBroken = true
        await you.rulesSaved("Never use emoji")
        
        #expect(you.card.rules == "Never use emoji")
        #expect(you.message == .saved)
    }
    
    @Test
    func undoNeverReplacesSomethingNewer() async throws {
        let card = await makeCard()
        try edit(card).text = "Has a dog"
        await card.save()
        service.set("Written elsewhere", .chat, Self.sam)
        await card.undo()
        
        #expect(service.text(.chat, Self.sam) == "Written elsewhere")
        #expect(card.message == .failed)
    }
    
    // MARK: - Drafts
    
    @Test
    func aDraftGoesBelowWhatWasTyped() async throws {
        let editor = try await edit(makeCard(.chat(roomID: "!new:example.com")))
        service.draft = "A friend from school."
        await editor.generate()
        #expect(editor.text == "A friend from school.")
        #expect(editor.hasDraft)
        editor.startBlank()
        #expect(editor.text.isEmpty)
        #expect(!editor.hasDraft)
        
        editor.text = "Has a dog"
        await editor.generate()
        #expect(editor.text == "Has a dog\nA friend from school.")
        // Taking it out leaves the user's own.
        editor.startBlank()
        #expect(editor.text == "Has a dog")
        #expect(service.saved.isEmpty)
    }
    
    @Test
    func anotherDraftReplacesOnlyTheLastOne() async throws {
        let editor = try await edit(makeCard())
        service.draft = "First draft."
        await editor.generate()
        service.draft = "Second draft."
        await editor.generate()
        #expect(editor.text == Self.saved + "\nSecond draft.")
        
        // Once the user worked on it, it's theirs.
        editor.text = Self.saved + "\nSecond draft, but better."
        service.draft = "Third draft."
        await editor.generate()
        #expect(editor.text == Self.saved + "\nSecond draft, but better.\nThird draft.")
    }
    
    @Test
    func whatIsTypedWhileWitlyWritesStays() async throws {
        let editor = try await edit(makeCard())
        service.draft = "A draft."
        async let draft: Void = editor.generate()
        try await waitUntil { editor.isGenerating }
        #expect(!editor.canSave)
        editor.text += "\nTyped meanwhile"
        await draft
        #expect(editor.text == Self.saved + "\nTyped meanwhile\nA draft.")
    }
    
    @Test(arguments: [(409, WitlyKnowsEditor.DraftProblem.nothingToAdd), (404, .unavailable), (503, .unavailable), (402, .outOfCredits), (429, .failed), (502, .failed)])
    func withoutADraftTheUserHearsWhy(status: Int, problem: WitlyKnowsEditor.DraftProblem) async throws {
        let editor = try await edit(makeCard())
        service.draftError = AGChatAPIError(status: status, detail: "")
        await editor.generate()
        
        #expect(editor.draftProblem == problem)
        #expect(problem.canRetry == (problem == .failed))
        #expect(editor.text == Self.saved)
        #expect(!editor.hasDraft)
        #expect(!editor.isGenerating)
    }
    
    @Test
    func withNothingSavedTooLittleIsKnown() async throws {
        let editor = try await edit(makeCard(.chat(roomID: "!new:example.com")))
        service.draftError = AGChatAPIError(status: 409, detail: "", code: "not_enough_known")
        await editor.generate()
        #expect(editor.draftProblem == .notEnoughKnown)
    }
    
    /// What the box offers after a try, with and without a draft of Witly's in it.
    @Test(arguments: [(nil, true), (502, true), (402, false), (503, false), (409, false)] as [(Int?, Bool)])
    func anotherDraftIsOfferedOnlyWhenItCouldWork(status: Int?, offersDraft: Bool) async throws {
        let editor = try await edit(makeCard())
        #expect(editor.offersDraft)
        #expect(!editor.offersStartBlank)
        
        service.draftError = status.map { AGChatAPIError(status: $0, detail: "") }
        service.draft = "A draft."
        await editor.generate()
        #expect(editor.offersDraft == offersDraft)
        #expect(WitlyKnowsLook(isNew: true).problemToShow(in: editor) == editor.draftProblem)
        #expect(editor.offersStartBlank == (status == nil))
        
        let another = try await edit(makeCard())
        service.draftError = nil
        await another.generate()
        service.draftError = status.map { AGChatAPIError(status: $0, detail: "") }
        await another.generate()
        #expect(another.offersDraft == offersDraft)
        #expect(another.offersStartBlank)
        another.startBlank()
        #expect(another.text == Self.saved)
        #expect(another.offersDraft)
    }
    
    /// Witly was switched off somewhere else since the draft.
    @Test
    func aDraftCanBeTakenOutOnceWitlyIsOff() async throws {
        let editor = try await edit(makeCard())
        service.draft = "A draft."
        await editor.generate()
        service.draftError = AGChatAPIError(status: 409, detail: "", code: "witly_off")
        await editor.generate()
        
        #expect(editor.draftProblem == .off)
        #expect(editor.showsDrafts)
        #expect(!editor.offersDraft)
        #expect(editor.offersStartBlank)
        editor.startBlank()
        #expect(editor.text == Self.saved)
        #expect(!editor.showsDrafts)
    }
    
    @Test
    func groupsAndTheUserHaveTheirOwnWords() async {
        let group = await makeCard(.chat(roomID: "!football:example.com"))
        #expect(group.describeTitle == "Describe this group")
        #expect(group.nameInSentence == "this group")
        let you = await makeCard(.you)
        #expect(you.describeTitle == "Describe yourself")
        #expect(you.placeholder(for: .words(about: .you)) == "What should Witly know about you?")
        let sam = await makeCard()
        #expect(sam.placeholder(for: .words(about: sam.subject)) == "Who is Sam to you?")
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
    
    /// Opens the box for the user's own words.
    @discardableResult
    private func edit(_ card: WitlyKnowsCardModel) throws -> WitlyKnowsEditor {
        card.edit(.words(about: card.subject))
        return try #require(card.editor)
    }
}

/// Keeps the notes in memory, as the backend does.
final nonisolated class WitlyKnowsNotesService: WitlyContextServiceProtocol {
    private struct State {
        var notes: [WitlyContextNote]
        var saved: [WitlyContextNote] = []
        var isBroken = false
        var brokenRoomIDs: Set<String> = []
        var failureDelay = Duration.zero
        var draft = ""
        var draftError: AGChatAPIError?
    }
    
    private let state: OSAllocatedUnfairLock<State>
    
    init(_ notes: [WitlyContextNote]) {
        state = .init(initialState: .init(notes: notes))
    }
    
    var isBroken: Bool {
        get { state.withLock { $0.isBroken } }
        set { state.withLock { $0.isBroken = newValue } }
    }
    
    /// Chats whose brief always fails, and how long that takes.
    var brokenRoomIDs: Set<String> {
        get { state.withLock { $0.brokenRoomIDs } }
        set { state.withLock { $0.brokenRoomIDs = newValue } }
    }
    
    var failureDelay: Duration {
        get { state.withLock { $0.failureDelay } }
        set { state.withLock { $0.failureDelay = newValue } }
    }
    
    var draft: String {
        get { state.withLock { $0.draft } }
        set { state.withLock { $0.draft = newValue } }
    }
    
    var draftError: AGChatAPIError? {
        get { state.withLock { $0.draftError } }
        set { state.withLock { $0.draftError = newValue } }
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
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        throw CancellationError()
    }
    
    func forget(roomID: String, id: String?, code: String) async throws {
        throw CancellationError()
    }
    
    func offChats() async throws -> [String] {
        []
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        .sample
    }
    
    func turnOff(roomID: String, code: String) async throws { }
    
    func turnOn(roomID: String) async throws { }
    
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
    
    func allBriefs() async throws -> WitlyContextBriefs? {
        nil
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try check()
        if brokenRoomIDs.contains(roomID) {
            try await Task.sleep(for: failureDelay)
            throw AGChatAPIError(status: 500, detail: "")
        }
        guard roomID == "!sam:example.com" else { return .init() }
        return .init(sections: ["tone": [.init(text: "Jokes a lot", isGuess: true, sources: [.init(roomID: roomID, eventID: "$1")])]])
    }
    
    func summary() async throws -> WitlyContextSections {
        try check()
        return .init()
    }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        try check()
        try await Task.sleep(for: .milliseconds(20))
        if let draftError {
            throw draftError
        }
        return draft
    }
    
    private func check() throws {
        if isBroken {
            throw AGChatAPIError(status: 500, detail: "")
        }
    }
}
