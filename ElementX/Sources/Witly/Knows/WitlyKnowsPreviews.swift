//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import os
import SwiftUI

// Made-up data for previews. Never put anything from a real chat here.

/// Answers with what it was given.
nonisolated struct WitlyPreviewContextService: WitlyContextServiceProtocol {
    var notes: [WitlyContextNote] = []
    var briefs: [String: WitlyContextSections] = [:]
    var summary = WitlyContextSections()
    /// What Witly writes when asked to. Without one it doesn't know enough.
    var draft: String?
    /// Chats whose brief fails, each with its own error.
    var brokenBriefs: [String: any Error] = [:]
    /// Chats whose brief never comes.
    var stuckBriefs: Set<String> = []
    /// Fails everything.
    var error: (any Error)?
    /// Fails forgetting and switching off, after a check that works.
    var forgetError: (any Error)?
    var forgetCheckResult = WitlyForgetCheck.sample
    var offCheckResult = WitlyForgetCheck(code: "1", things: 12, media: ["photo": 9], aboutYou: 2, askAnswers: 3)
    /// Never answers.
    var isStuck = false
    /// The chats Witly is switched off in.
    var off: [String] = []
    /// The same for a screen where the user switches it, which asks again after that. Then it goes before `off`.
    var switchedOff: OSAllocatedUnfairLock<[String]>?
    
    func notes() async throws -> [WitlyContextNote] {
        try await check()
        return notes
    }
    
    func save(_ note: WitlyContextNote) async throws {
        try await check()
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try await check()
        if stuckBriefs.contains(roomID) {
            try await Task.sleep(for: .seconds(3600))
        }
        if let error = brokenBriefs[roomID] {
            throw error
        }
        return briefs[roomID] ?? .init()
    }
    
    func allBriefs() async throws -> WitlyContextBriefs? {
        try await check()
        let notIncluded = stuckBriefs.union(brokenBriefs.keys)
        return .init(briefs: briefs.filter { !notIncluded.contains($0.key) }, notIncluded: notIncluded)
    }
    
    func summary() async throws -> WitlyContextSections {
        try await check()
        return summary
    }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        try await check()
        guard let draft else { throw AGChatAPIError(status: 409, detail: "not_enough_known") }
        return draft
    }
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        try await check()
        var result = forgetCheckResult
        // As the backend answers: a whole chat names no lines.
        if id == nil {
            (result.also, result.rewritten) = ([], [])
        }
        return result
    }
    
    func forget(roomID: String, id: String?, code: String) async throws {
        try await check()
        if let forgetError {
            throw forgetError
        }
    }
    
    func offChats() async throws -> [String] {
        try await check()
        return switchedOff?.withLock { $0 } ?? off
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        try await check()
        return offCheckResult
    }
    
    func turnOff(roomID: String, code: String) async throws {
        try await forget(roomID: roomID, id: nil, code: code)
        switchedOff?.withLock { $0 = [roomID] + $0.filter { $0 != roomID } }
    }
    
    func turnOn(roomID: String) async throws {
        try await check()
        switchedOff?.withLock { $0.removeAll { $0 == roomID } }
    }
    
    private func check() async throws {
        if isStuck {
            try await Task.sleep(for: .seconds(3600))
        }
        if let error {
            throw error
        }
    }
}

nonisolated extension WitlyForgetCheck {
    static let sample = Self(code: "1", things: 12,
                             also: [.init(id: "2", text: "Sam calls the stock cupboard the vault")],
                             rewritten: [.init(id: "3", text: "You and Sam tease each other about work")],
                             media: ["photo": 9], aboutYou: 2, askAnswers: 3)
}

struct WitlyPreviewKnowsDirectory: WitlyKnowsDirectoryProtocol {
    var chats: [WitlyKnowsChat] = []
    var members: [String: [WitlyKnowsMember]] = [:]
    
    func chat(roomID: String) -> WitlyKnowsChat? {
        chats.first { $0.id == roomID }
    }
    
    func members(of roomID: String) async -> [WitlyKnowsMember] {
        members[roomID] ?? []
    }
}

extension WitlyPreviewContextService {
    /// Sam is known well, Priya is new, Mum's notes are from before there were titles, and Jo is only guessed at.
    static let samples: Self = {
        func line(_ title: String?, _ text: String, date: String? = nil, isGuess: Bool = false, day: Double) -> WitlyContextLine {
            .init(title: title, text: text, date: date.flatMap(Date.init(witlyDay:)), isGuess: isGuess,
                  sources: [.init(roomID: "!sam:example.com", eventID: "$1")], lastSeen: Date(timeIntervalSince1970: 1_790_000_000 + day * 86400))
        }
        let sam: [String: [WitlyContextLine]] = [
            "relationship": [line("Close friend", "You met at school and talk most days", day: 5),
                             line("Families who help out", "Your families lend each other things", day: 4)],
            "tone": [line("quick, warm, teasing", "Short messages with a lot of teasing", day: 5),
                     line("No calls", "Sam prefers a text to a call", day: 3)],
            "in_jokes": [line("The great paper heist", "Sam \"borrows\" printer paper from work, and you call it a crime ring", day: 9),
                         line("Two left feet", "What you say whenever football comes up", day: 2),
                         line("Captain Drill", "Sam's name for you since the shelf went up", isGuess: true, day: 2)],
            "history": [line("You printed Sam's label", "For the parcel to Leeds", date: "2026-09-18", day: 1),
                        line("You picked up a parcel", "Sam was away for the weekend", date: "2026-11-14", day: 6),
                        line("Sam borrowed your drill", "For the shelf in the hall", date: "2026-12-20", day: 9)],
            "open": [line("The drill", "Sam said they would bring it back", isGuess: true, day: 9)],
            "me": [line("The one who fixes things", "Sam asks you when something breaks", day: 4)]
        ]
        let mum: [String: [WitlyContextLine]] = [
            "relationship": [line(nil, "Your mum, you talk every Sunday and she likes to hear about work", day: 4)],
            "tone": [line(nil, "Long, warm messages with full sentences, a lot of hearts and hardly any slang or jokes", day: 4)],
            "history": [line(nil, "Early November 2026: she started a pottery class on Tuesdays with a friend from the choir", day: 2),
                        line(nil, "5 December 2026: you agreed to bring dessert when the family comes over", day: 4)],
            "me": [line(nil, "You reply in short bursts and forget to answer questions", isGuess: true, day: 3)],
            "open": [line(nil, "She asked when you arrive, with no answer yet", day: 4)]
        ]
        return .init(notes: [.init(kind: .aboutMe, text: "I'm a nurse, I work nights every other week"),
                             .init(kind: .instructions, text: "Never agree to plans before asking me\nKeep it short"),
                             .init(kind: .chat, roomID: "!sam:example.com", text: "My oldest friend, we met at school\nHates phone calls"),
                             .init(kind: .chat, roomID: "!football:example.com", text: "Keep it friendly. Nobody is any good.")],
                     briefs: ["!sam:example.com": .init(sections: sam),
                              "!priya:example.com": .init(sections: ["relationship": [line("You met at Dan's party", "Dan introduced you in June", isGuess: true, day: 3)]]),
                              "!football:example.com": .init(sections: ["group": [line("Five-a-side", "You play on Fridays at 7", day: 4)],
                                                                        "members": [line("Marcus", "Books the pitch and collects the money", day: 2)],
                                                                        "history": [line("Won for once", "Against the team from the pub", date: "2026-12-12", day: 4)]]),
                              "!mum:example.com": .init(sections: mum),
                              "!jo:example.com": .init(sections: ["relationship": [line("Your landlord", "Jo asks about the rent", isGuess: true, day: 1)]])],
                     summary: .init(sections: ["about": [line("Lives in Manchester", "In a flat with a small garden", day: 9),
                                                         line("Likes to cook", "Mostly at the weekend", day: 7)],
                                               "people": [line("Sam", "Your oldest friend", day: 9)],
                                               "style": [line("short, dry, kind", "Hardly ever with a full stop", day: 8)],
                                               "now": [line("New ward", "You start on the new ward", date: "2027-01-04", day: 8)]]),
                     draft: "A close friend from school. We swap favours and tease each other a lot, mostly about printers and football.")
    }()
}

extension WitlyPreviewContextService {
    /// The server couldn't check two of the chats it knows something about.
    static let incomplete: Self = {
        var service = samples
        service.brokenBriefs = notChecked(["!priya:example.com", "!mum:example.com"])
        return service
    }()
    
    /// Two chats haven't answered yet.
    static let answering: Self = {
        var service = samples
        service.stuckBriefs = ["!mum:example.com", "!jo:example.com"]
        return service
    }()
    
    /// It couldn't check any of those it knows something about, and knows nothing about the others.
    static let noneChecked = Self(brokenBriefs: notChecked(["!sam:example.com", "!priya:example.com"]))
    
    private static func notChecked(_ roomIDs: [String]) -> [String: any Error] {
        .init(uniqueKeysWithValues: roomIDs.map { ($0, AGChatAPIError(status: 503, detail: "")) })
    }
}

extension WitlyPreviewKnowsDirectory {
    static let samples: Self = {
        func chat(_ id: String, _ name: String, _ platform: WitlyPlatformIdentity, peopleCount: Int = 2) -> WitlyKnowsChat {
            let roomID = "!\(id):example.com"
            return .init(id: roomID, name: name, avatar: .room(id: roomID, name: name, avatarURL: nil), platform: platform,
                         isGroup: peopleCount > 2, peopleCount: peopleCount, contactID: peopleCount > 2 ? nil : "@\(id):example.com")
        }
        return .init(chats: [chat("sam", "Sam", .whatsapp), chat("football", "Friday football", .whatsapp, peopleCount: 8),
                             chat("priya", "Priya", .instagram), chat("mum", "Mum", .whatsapp), chat("jo", "Jo", .whatsapp),
                             chat("new", "Alex", .instagram)],
                     members: ["!football:example.com": [("sam", "Sam"), ("priya", "Priya"), ("jo", "Jo"), ("marcus", "Marcus"),
                                                         ("lena", "Lena"), ("tom", "Tom"), ("ife", "Ife")]
                             .map { .init(id: "@\($0.0):example.com", name: $0.1) }])
    }()
}

extension WitlyKnows {
    /// One that never opens and knows nothing, for tests and previews of the screens around it.
    static func inert() -> WitlyKnows {
        preview(service: .init(error: CancellationError()), directory: .init(), isOpen: false)
    }
    
    static func preview(service: WitlyPreviewContextService = .samples, directory: WitlyPreviewKnowsDirectory = .samples, isOpen: Bool = true) -> WitlyKnows {
        let appLockService = AppLockServiceMock.mock(pinCode: nil)
        appLockService.verifyDeviceOwnerReasonReturnValue = .cancelled
        let knows = WitlyKnows(lock: WitlyKnowsLock(appLockService: appLockService),
                               loader: WitlyKnowsLoader(service: service, directory: directory),
                               sources: WitlyPreviewSourceLoader())
        if isOpen {
            knows.lock.open()
        }
        return knows
    }
}

struct WitlyKnowsPreviews_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        list().previewDisplayName("List")
        list { $0.query = "pri" }.previewDisplayName("Search")
        list { $0.query = "zebra" }.previewDisplayName("Nothing found")
        list(.preview(service: .init(), directory: .samples)).previewDisplayName("Brand new")
        list(.preview(service: .init(isStuck: true))).previewDisplayName("List loading")
        list(.preview(service: .init(error: URLError(.notConnectedToInternet)))).previewDisplayName("Offline")
        list(.preview(service: .init(error: AGChatAPIError(status: 500, detail: "")))).previewDisplayName("Failed")
        list(.preview(service: .incomplete)).previewDisplayName("Some not checked")
        list(.preview(service: .answering)).previewDisplayName("Some still loading")
        list(.preview(service: .noneChecked)).previewDisplayName("Known ones not checked")
        list(.preview(isOpen: false)).previewDisplayName("Locked")
        
        card(.chat(roomID: "!sam:example.com")).previewDisplayName("Person")
        card(.chat(roomID: "!sam:example.com")).dynamicTypeSize(.accessibility3).previewDisplayName("Person, large text")
        card(.you).previewDisplayName("You")
        card(.chat(roomID: "!mum:example.com")).previewDisplayName("Person, no titles")
        card(.chat(roomID: "!priya:example.com")).previewDisplayName("New person")
        card(.chat(roomID: "!football:example.com")).previewDisplayName("Group")
        card(.chat(roomID: "!new:example.com")).previewDisplayName("Nothing known")
        card(.chat(roomID: "!sam:example.com"), .preview(service: .init(isStuck: true))).previewDisplayName("Person loading")
        card(.chat(roomID: "!sam:example.com"), off("!sam:example.com")).previewDisplayName("Person, Witly off")
        list(off("!sam:example.com", "!football:example.com")).previewDisplayName("List, Witly off")
        
        topics(.chat(roomID: "!sam:example.com")).previewDisplayName("Everything")
        topic(.jokes, of: .chat(roomID: "!sam:example.com")).previewDisplayName("Topic")
        topic(.happened, of: .chat(roomID: "!mum:example.com")).previewDisplayName("Topic, no titles")
        topic(.people, of: .chat(roomID: "!football:example.com")).previewDisplayName("People in a group")
        why().previewDisplayName("Why")
        
        editor(.chat(roomID: "!priya:example.com")).previewDisplayName("Describe")
        editor(.chat(roomID: "!sam:example.com")).previewDisplayName("Edit words")
        editor(.chat(roomID: "!priya:example.com")) { await $0.generate() }.previewDisplayName("Draft")
        editor(.chat(roomID: "!priya:example.com"), .preview(service: .init())) { await $0.generate() }.previewDisplayName("Not enough known")
        saved().previewDisplayName("Saved")
        
        WitlyKnowsSetPINScreen(onSet: { }, onCancel: { }).previewDisplayName("Set a PIN")
        
        Form {
            WitlyKnowsRow { }
        }
        .compoundList()
        .previewDisplayName("Row")
        
        newLook
            .environment(\.witlyShowsNewKnows, true)
    }
    
    /// The same screens as in the redesign.
    @ViewBuilder
    private static var newLook: some View {
        list().previewDisplayName("New: list")
        list(.preview(service: .init(), directory: .samples)).previewDisplayName("New: brand new")
        list(.preview(service: .init(error: URLError(.notConnectedToInternet)))).previewDisplayName("New: offline")
        list(.preview(service: .incomplete)).previewDisplayName("New: some not checked")
        list(.preview(service: .answering)).previewDisplayName("New: some still loading")
        list(.preview(service: .noneChecked)).previewDisplayName("New: known ones not checked")
        list(.preview(isOpen: false)).previewDisplayName("New: locked")
        card(.chat(roomID: "!sam:example.com")).previewDisplayName("New: person")
        card(.chat(roomID: "!mum:example.com")).previewDisplayName("New: person, no titles")
        card(.chat(roomID: "!football:example.com")).previewDisplayName("New: group")
        card(.you).previewDisplayName("New: you")
        card(.chat(roomID: "!sam:example.com"), off("!sam:example.com")).previewDisplayName("New: person, Witly off")
        card(.chat(roomID: "!priya:example.com"), off("!priya:example.com")).previewDisplayName("New: person without words, Witly off")
        topics(.chat(roomID: "!sam:example.com")).previewDisplayName("New: everything")
        topic(.jokes, of: .chat(roomID: "!sam:example.com")).previewDisplayName("New: topic")
        editor(.chat(roomID: "!sam:example.com")).previewDisplayName("New: edit words")
        editor(.chat(roomID: "!sam:example.com"), off("!sam:example.com")).previewDisplayName("New: edit words, Witly off")
    }
    
    static func off(_ roomIDs: String...) -> WitlyKnows {
        let knows = WitlyKnows.preview()
        roomIDs.forEach { knows.loader.chatsOff.changed($0, isOff: true) }
        return knows
    }
    
    static func list(_ knows: WitlyKnows = .preview(), _ change: (WitlyKnowsListModel) -> Void = { _ in }) -> some View {
        let model = WitlyKnowsListModel(loader: knows.loader)
        change(model)
        return ElementNavigationStack {
            WitlyKnowsListScreen(model: model, lock: knows.lock, mediaProvider: nil) { _ in }
        }
    }
    
    static func card(_ subject: WitlyKnowsSubject, _ knows: WitlyKnows = .preview()) -> some View {
        card(WitlyKnowsCardModel(subject: subject, loader: knows.loader), knows)
    }
    
    static func card(_ model: WitlyKnowsCardModel, _ knows: WitlyKnows) -> some View {
        ElementNavigationStack {
            WitlyKnowsCardScreen(model: model, lock: knows.lock, mediaProvider: nil, onOpenEverything: { }, onOpenTopic: { _ in })
        }
    }
    
    static func topics(_ subject: WitlyKnowsSubject) -> some View {
        let knows = WitlyKnows.preview()
        let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader)
        return ElementNavigationStack {
            WitlyKnowsTopicsScreen(model: model, lock: knows.lock) { _ in }
        }
        .task { await model.load() }
    }
    
    static func topic(_ kind: WitlyKnowsTopic.Kind, of subject: WitlyKnowsSubject) -> some View {
        let knows = WitlyKnows.preview()
        let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader)
        return ElementNavigationStack {
            WitlyKnowsTopicScreen(model: model, kind: kind, lock: knows.lock, mediaProvider: nil, sources: knows.sources,
                                  onOpen: { _ in }, onOpenMessage: { _ in })
        }
        .task { await model.load() }
    }
    
    static func editor(_ subject: WitlyKnowsSubject, _ knows: WitlyKnows = .preview(),
                       _ change: @escaping (WitlyKnowsEditor) async -> Void = { _ in }) -> some View {
        let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader)
        let saved = subject == .chat(roomID: "!sam:example.com") ? "My oldest friend, we met at school\nHates phone calls" : ""
        let editor = WitlyKnowsEditor(note: .words(about: subject), saved: saved, loader: knows.loader)
        return WitlyKnowsEditorScreen(model: model, editor: editor, lock: knows.lock)
            .task { await change(editor) }
    }
    
    static func saved() -> some View {
        let knows = WitlyKnows.preview()
        let model = WitlyKnowsCardModel(subject: .chat(roomID: "!priya:example.com"), loader: knows.loader, messageDuration: .seconds(3600))
        return card(model, knows)
            .task {
                // The fake forgets what was saved, so not before the screen has loaded.
                while model.state.value == nil {
                    try? await Task.sleep(for: .milliseconds(20))
                }
                model.edit(.words(about: model.subject))
                model.editor?.text = "We met at Dan's party. Always late."
                await model.save()
            }
    }
    
    static func why() -> some View {
        let line = WitlyKnowsLine(id: "1", title: "Lands on Friday", text: "Sam flies in on Friday evening", isGuess: true,
                                  sources: ["$1", "$2"].map { .init(roomID: "!sam:example.com", eventID: $0) })
        return Form {
            WitlyKnowsFoundLineRow(line: line, isOpen: true, loader: WitlyPreviewSourceLoader(), onTap: { }, onOpenMessage: { _ in })
            WitlyKnowsFoundLineRow(line: line, isOpen: true, loader: WitlyPreviewSourceLoader(), showsSources: true, onTap: { }, onOpenMessage: { _ in })
        }
        .compoundList()
    }
}
