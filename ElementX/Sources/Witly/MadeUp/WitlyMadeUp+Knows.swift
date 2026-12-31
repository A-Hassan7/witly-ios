//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// What Witly knows about the invented people. Most of it is the drawing's.
@MainActor extension WitlyMadeUp {
    /// The one Witly is switched off in.
    static let offChat = chat("Design team")
    /// With the largest text they are longer than the screen.
    static let longOffWords = """
    We share a studio on Thursdays.
    Everyone has an opinion about the kettle.
    Keep it short, nobody reads the long ones.
    No jokes about the blue poster, it is still a sore point.
    Plans change until the last minute, so never promise a time.
    """
    
    static func chat(_ name: String) -> Chat {
        guard let chat = chats.first(where: { $0.name == name }) else { fatalError("There is no made-up chat \(name)") }
        return chat
    }
    
    /// Behind a lock that is open, or that waits for Face ID.
    /// - Parameters:
    ///   - isRefused: The first time Face ID is cancelled at once, and the next time it passes.
    ///   - offWords: What the user wrote about the chat that Witly is off in.
    ///   - service: What the server knows, in place of what it knows about everybody.
    ///   - unchecked: Chats that the server can't check right now.
    ///   - waiting: Chats that the server hasn't answered for yet.
    ///   - strangers: More people in every group, with the names that their app gives.
    static func knows(isEmpty: Bool = false, isOpen: Bool = true, isRefused: Bool = false, offWords: String? = nil,
                      service: WitlyPreviewContextService? = nil, unchecked: [Chat] = [], waiting: [Chat] = [],
                      strangers: [UserProfile] = []) -> WitlyKnows {
        let appLockService = AppLockServiceMock.mock(pinCode: nil)
        // It never answers, so that the locked screen stays. With `isRefused` it is cancelled once, at the start or after coming back.
        appLockService.verifyDeviceOwnerReasonClosure = { [appLockService] _ in
            if isRefused {
                return appLockService.verifyDeviceOwnerReasonCallsCount == 1 ? .cancelled : .verified
            }
            try? await Task.sleep(for: .seconds(3600))
            return .cancelled
        }
        var service = service ?? (isEmpty ? WitlyPreviewContextService() : knowsService)
        service.stuckBriefs = Set(waiting.map(\.id))
        for chat in unchecked {
            service.brokenBriefs[chat.id] = AGChatAPIError(status: 503, detail: "")
        }
        if let offWords {
            service.notes.append(.init(kind: .chat, roomID: offChat.id, text: offWords))
        }
        let loader = WitlyKnowsLoader(service: service, directory: knowsDirectory(strangers: strangers))
        if !isEmpty {
            loader.chatsOff.changed(offChat.id, isOff: true)
        }
        let knows = WitlyKnows(lock: WitlyKnowsLock(appLockService: appLockService), loader: loader,
                               // All but one line of Priya's page was there the last time.
                               seen: .init(dates: [.you: day(9), .chat(roomID: chats[0].id): day(8), .chat(roomID: chat("Sunday five-a-side").id): day(9)]),
                               sources: WitlyMadeUpKnowsSources())
        if isOpen {
            knows.lock.open()
        }
        return knows
    }
    
    /// Somebody of whom WhatsApp only gives the number, and somebody of whom it gives nothing.
    static let strangers = [UserProfile(userID: "@whatsapp_447700900142:example.com"), UserProfile(userID: "@whatsapp_lid-1234:example.com")]
    
    private static func knowsDirectory(strangers: [UserProfile]) -> WitlyPreviewKnowsDirectory {
        .init(chats: chats.map { chat in
            .init(id: chat.id, name: chat.name, avatar: .room(id: chat.id, name: chat.name, avatarURL: nil), platform: chat.platform,
                  isGroup: chat.isGroup, peopleCount: chat.people.count + 1 + (chat.isGroup ? strangers.count : 0),
                  contactID: chat.isGroup ? nil : chat.people.first?.id)
        }, members: Dictionary(uniqueKeysWithValues: chats.filter(\.isGroup).map { chat in
            (chat.id, chat.people.map { WitlyKnowsMember(id: $0.id, name: $0.name) } + strangers.map { WitlyKnowsMember(id: $0.id, name: $0.witlyName) })
        }))
    }
    
    private nonisolated static func day(_ number: Double) -> Date {
        Date(timeIntervalSince1970: 1_790_000_000 + number * 86400)
    }
    
    private static let knowsService: WitlyPreviewContextService = {
        func line(_ title: String, _ text: String, in chat: Chat? = nil, message: Int = 0, date: String? = nil, isGuess: Bool = false,
                  canForget: Bool = true, day: Double = 5) -> WitlyContextLine {
            .init(memoryID: chat == nil || !canForget ? nil : title, title: title, text: text, date: date.flatMap(Date.init(witlyDay:)), isGuess: isGuess,
                  sources: chat.map { [.init(roomID: $0.id, eventID: $0.messages[message].id)] } ?? [], lastSeen: WitlyMadeUp.day(day))
        }
        let priya = chats[0]
        let team = chat("Sunday five-a-side")
        let flat = chat("Flat 4 (no drama)")
        return .init(notes: [.init(kind: .chat, roomID: priya.id, text: "My oldest friend. We met at school.\nHates phone calls."),
                             .init(kind: .chat, roomID: team.id, text: "Keep it friendly. Nobody is any good.")],
                     briefs: [
                         priya.id: .init(sections: [
                             "relationship": [line("Close friend", "You met at school", in: priya), line("You sing together", "Most Fridays", in: priya)],
                             "tone": [line("quick, warm, teasing", "Short replies", in: priya), line("Teasing", "You tease each other", in: priya)],
                             "in_jokes": [line("The six-minute solo", "Jonah wants to sing all of it", in: priya, message: 3, day: 9),
                                          line("Bring a cape", "For whoever sings the solo", in: priya, message: 2),
                                          line("The emergency taxi", "It never came", in: priya, isGuess: true)],
                             "history": [line("You looked at venues", "The one by the canal was full", in: priya, date: "2026-10-30"),
                                         line("You picked a duet", "Neither of you can sing it", in: priya, date: "2026-11-14"),
                                         line("You settled on Friday", "For karaoke", in: priya, date: "2026-12-20")],
                             "me": [line("The planner", "You organise the nights out", in: priya)]
                         ]),
                         team.id: .init(sections: [
                             "group": [line("Five-a-side", "You play on Sundays", in: team)],
                             "members": [line("Tess", "Books the pitch", in: team)],
                             "history": [line("Won by one goal", "Nobody knows how", in: team, date: "2026-12-20")]
                         ]),
                         flat.id: .init(sections: ["group": [line("Your flatmates", "Bins, milk and who took it", in: flat)]]),
                         chat("Kofi").id: .init(sections: ["relationship": [line("Friend from football", "You ask who is around on Sunday", in: chat("Kofi"))]]),
                         chat("Mum").id: .init(sections: ["relationship": [line("Your mum", "She likes to know if you eat with them", in: chat("Mum"))]]),
                         chat("Leila").id: .init(sections: ["relationship": [line("Friend with a cat", "She feeds it with a fork", in: chat("Leila"))]])
                     ],
                     summary: .init(sections: [
                         "people": [line("Close friend", "Priya is a close friend", isGuess: true), line("Jonah", "You know him from school", isGuess: true)],
                         "style": [line("brief, playful, teasing", "Hardly ever with a full stop"), line("No capitals", "Except when it matters")],
                         "now": [line("Karaoke plans", "Friday, with Priya and Jonah", date: "2026-12-20"),
                                 line("Finding a venue", "For seven people", date: "2026-11-14")],
                         "about": [line("Music", "You like singing"), line("Records", "You collect them")]
                     ]),
                     draft: "We sing together on Fridays.")
    }()
}

/// Reads the messages behind a line from the invented chats.
private struct WitlyMadeUpKnowsSources: WitlyAskSourceLoaderProtocol {
    func roomName(for roomID: String) -> String? {
        chat(roomID)?.name
    }
    
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        guard let chat = chat(source.roomID), let message = chat.messages.first(where: { $0.id == source.eventID }) else { return nil }
        return .init(name: message.sender?.name ?? "You", avatar: .room(id: chat.id, name: chat.name, avatarURL: nil), platform: chat.platform,
                     date: message.date, text: message.text, sender: message.sender?.name ?? "You")
    }
    
    private func chat(_ roomID: String) -> WitlyMadeUp.Chat? {
        WitlyMadeUp.chats.first { $0.id == roomID }
    }
}
#endif
