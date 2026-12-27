//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import SwiftUI

// Made-up data for previews. Never put anything from a real chat here.

/// Answers with what it was given.
nonisolated struct WitlyPreviewContextService: WitlyContextServiceProtocol {
    var notes: [WitlyContextNote] = []
    var briefs: [String: WitlyContextSections] = [:]
    var summary = WitlyContextSections()
    /// Fails everything.
    var error: (any Error)?
    /// Never answers.
    var isStuck = false
    
    func notes() async throws -> [WitlyContextNote] {
        try await check()
        return notes
    }
    
    func save(_ note: WitlyContextNote) async throws {
        try await check()
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try await check()
        return briefs[roomID] ?? .init()
    }
    
    func summary() async throws -> WitlyContextSections {
        try await check()
        return summary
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
    static let samples: Self = {
        func lines(_ texts: String..., isGuess: Bool = false, day: Double) -> [WitlyContextLine] {
            texts.map { .init(text: $0, isGuess: isGuess, sources: [.init(roomID: "!sam:example.com", eventID: "$1")],
                              lastSeen: Date(timeIntervalSince1970: 1_790_000_000 + day * 86400)) }
        }
        return .init(notes: [.init(kind: .aboutMe, text: "I'm a nurse, I work nights every other week"),
                             .init(kind: .instructions, text: "Never agree to plans before asking me\nKeep it short"),
                             .init(kind: .chat, roomID: "!sam:example.com", text: "My oldest friend, we met at school")],
                     briefs: ["!sam:example.com": .init(sections: ["relationship": lines("Plans the Lisbon trip with you", day: 9),
                                                                   "tone": lines("Jokes a lot, rarely serious over text", isGuess: true, day: 8),
                                                                   "history": lines("Moved to Leeds in March", "Has a dog called Biscuit", day: 7),
                                                                   "me": lines("You owe Sam for the train tickets", day: 6),
                                                                   "in_jokes": lines("Calls every plan \"the big one\"", isGuess: true, day: 5)]),
                              "!priya:example.com": .init(sections: ["relationship": lines("Works with you on the ward", day: 3)]),
                              "!football:example.com": .init(sections: ["group": lines("Plays five-a-side on Fridays at 7", day: 4),
                                                                        "members": lines("Marcus books the pitch", day: 2)]),
                              "!mum:example.com": .init(sections: ["relationship": lines("Calls on Sundays", day: 1)]),
                              "!jo:example.com": .init(sections: ["relationship": lines("Your landlord", isGuess: true, day: 1)])],
                     summary: .init(sections: ["about": lines("Lives in Manchester", day: 9),
                                               "style": lines("Writes in short messages, hardly ever with a full stop", day: 8)]))
    }()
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
        list(.preview(isOpen: false)).previewDisplayName("Locked")
        
        card(.chat(roomID: "!sam:example.com")).previewDisplayName("Person")
        card(.chat(roomID: "!sam:example.com")).dynamicTypeSize(.accessibility3).previewDisplayName("Person, large text")
        card(.you).previewDisplayName("You")
        card(.chat(roomID: "!football:example.com")).previewDisplayName("Group")
        card(.chat(roomID: "!new:example.com")).previewDisplayName("Empty card")
        card(.chat(roomID: "!sam:example.com"), .preview(service: .init(isStuck: true))).previewDisplayName("Card loading")
        
        describe(.chat(roomID: "!sam:example.com")).previewDisplayName("Describe")
        describe(.you).previewDisplayName("Describe yourself")
        editing().previewDisplayName("Typing a line")
        editing { await $0.editor.describe("Has a dog. Lives in Leeds.") }.previewDisplayName("Saved")
        why().previewDisplayName("Why")
        
        WitlyKnowsSetPINScreen(onSet: { }, onCancel: { }).previewDisplayName("Set a PIN")
        
        Form {
            WitlyKnowsRow { }
        }
        .compoundList()
        .previewDisplayName("Row")
    }
    
    static func list(_ knows: WitlyKnows = .preview(), _ change: (WitlyKnowsListModel) -> Void = { _ in }) -> some View {
        let model = WitlyKnowsListModel(loader: knows.loader)
        change(model)
        return ElementNavigationStack {
            WitlyKnowsListScreen(model: model, lock: knows.lock, mediaProvider: nil) { _ in }
        }
    }
    
    static func card(_ subject: WitlyKnowsSubject, _ knows: WitlyKnows = .preview()) -> some View {
        let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader)
        return ElementNavigationStack {
            WitlyKnowsCardScreen(model: model, lock: knows.lock, mediaProvider: nil, sources: knows.sources) { _ in }
        }
    }
    
    static func describe(_ subject: WitlyKnowsSubject) -> some View {
        let knows = WitlyKnows.preview()
        return WitlyKnowsDescribeScreen(model: .init(subject: subject, loader: knows.loader), lock: knows.lock) { }
    }
    
    /// Sam's card, with a line open unless told otherwise.
    static func editing(_ change: @escaping (WitlyKnowsCardModel) async -> Void = { model in
        guard let line = model.lines(in: .about).first else { return }
        await model.editor.change(line, in: .about)
    }) -> some View {
        let knows = WitlyKnows.preview()
        let model = WitlyKnowsCardModel(subject: .chat(roomID: "!sam:example.com"), loader: knows.loader, messageDuration: .seconds(3600))
        return ElementNavigationStack {
            WitlyKnowsCardScreen(model: model, lock: knows.lock, mediaProvider: nil, sources: knows.sources) { _ in }
        }
        .task {
            await model.load()
            await change(model)
        }
    }
    
    static func why() -> some View {
        let line = WitlyKnowsLine(id: "1", text: "Flies in on Friday",
                                  origin: .witly(isGuess: true, sources: ["$1", "$2"].map { .init(roomID: "!sam:example.com", eventID: $0) }, lastSeen: nil))
        return Form {
            WitlyKnowsFoundLineRow(line: line, isOpen: true, loader: WitlyPreviewSourceLoader(), onTap: { }, onOpenMessage: { _ in })
            WitlyKnowsFoundLineRow(line: line, isOpen: true, loader: WitlyPreviewSourceLoader(), showsSources: true, onTap: { }, onOpenMessage: { _ in })
        }
        .compoundList()
    }
}
