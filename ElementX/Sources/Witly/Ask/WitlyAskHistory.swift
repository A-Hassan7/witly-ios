//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// A past conversation, as the list shows it.
nonisolated struct WitlyAskPastConversation: Equatable, Sendable, Decodable, Identifiable {
    let id: String
    /// What the user said first. Empty when that was only a photo.
    let title: String
    /// The chat it was asked from.
    var roomID: String?
    let updatedAt: Date
    /// What was made in it. Text, as this app may not know every kind.
    var kind: String?
    
    enum CodingKeys: String, CodingKey {
        case id, title, kind
        case roomID = "room_id"
        case updatedAt = "updated_at"
    }
}

extension WitlyAskPastConversation {
    /// What a list calls it: without words, the kind of what was made.
    var shownTitle: String {
        guard title.isEmpty else { return title }
        return switch kind.flatMap(WitlyCreationKind.init) {
        case .image: UntranslatedL10n.screenWitlyCreationsKindPicture
        case .meme: UntranslatedL10n.screenWitlyCreationsKindMeme
        case .video: L10n.commonVideo
        case nil: UntranslatedL10n.screenWitlyAskHistoryUntitled
        }
    }
}

nonisolated struct WitlyAskHistoryPage: Sendable, Decodable {
    let conversations: [WitlyAskPastConversation]
    /// Where the next page starts, for the backend only. Nil on the last page.
    var next: String?
}

/// One part of a conversation, as it is saved. Photos aren't.
nonisolated struct WitlyAskSavedEntry: Equatable, Sendable, Codable {
    /// Text, as this app may not know every type.
    let type: String
    var text: String?
    var sources: [WitlyAskSource]?
    var found: Bool?
    var webSources: [WitlyAskWebSource]?
    /// True, or left out.
    var help: Bool?
    /// The titles of its sections. Left out when it has none.
    var helpTitles: [String]?
    /// True, or left out.
    var nothingToCheck: Bool?
    /// Nil while the creation tool is only open.
    var creationID: String?
    var kind: String?
    var prompt: String?
    
    enum CodingKeys: String, CodingKey {
        case type, text, sources, found, help, kind, prompt
        case creationID = "creation_id"
        case helpTitles = "help_titles"
        case nothingToCheck = "nothing_to_check"
        case webSources = "web_sources"
    }
}

/// What the server has of one conversation.
nonisolated struct WitlyAskSavedConversation: Equatable, Sendable {
    var entries: [WitlyAskSavedEntry]
    /// The user switched Witly off in a chat that it used or may have used. It can be read, but no question is answered in it any more, also
    /// when Witly is on again in that chat.
    var isEnded = false
}

nonisolated extension AGChatAPIError {
    static let conversationEnded = "conversation_ended"
    
    var isConversationEnded: Bool {
        code == Self.conversationEnded
    }
}

nonisolated protocol WitlyAskHistoryServiceProtocol: Sendable {
    /// The latest first. `roomID` leaves only those asked from that chat.
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage
    func conversation(id: String) async throws -> WitlyAskSavedConversation
    /// Replaces what was saved under this ID. True if the conversation has ended.
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool
    func delete(id: String) async throws
    func deleteAll() async throws
}

/// `/ask/conversations` (docs/witly/ask-witly.md in AGChat). They are encrypted there. Only a question whose answer is still
/// to come is on this device too (`WitlyKeptQuestions`).
nonisolated struct WitlyAskHistoryService: WitlyAskHistoryServiceProtocol {
    private struct Saved: Decodable {
        let entries: [WitlyAskSavedEntry]
    }
    
    private struct Ending: Decodable {
        /// How much of the conversation comes before what was cut off. Any number means that it has ended, also 0. An older server doesn't
        /// send it.
        let cutAfter: Int?
        
        enum CodingKeys: String, CodingKey {
            case cutAfter = "cut_after"
        }
        
        static func isIn(_ data: Data) -> Bool {
            (try? JSONDecoder().decode(Self.self, from: data))?.cutAfter != nil
        }
    }
    
    private struct SaveBody: Encodable {
        let roomID: String?
        let entries: [WitlyAskSavedEntry]
        
        enum CodingKeys: String, CodingKey {
            case entries
            case roomID = "room_id"
        }
    }
    
    private static let path = "/ask/conversations"
    
    let apiClient: AGChatAPIClient
    
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage {
        var components = URLComponents()
        components.path = Self.path
        let items = [URLQueryItem(name: "room_id", value: roomID), URLQueryItem(name: "before", value: before)].filter { $0.value != nil }
        components.queryItems = items.isEmpty ? nil : items
        return try await apiClient.request(components.string ?? Self.path, method: "GET")
    }
    
    func conversation(id: String) async throws -> WitlyAskSavedConversation {
        do {
            let (data, _) = try await apiClient.send("\(Self.path)/\(id)", method: "GET")
            return try .init(entries: JSONDecoder().decode(Saved.self, from: data).entries, isEnded: Ending.isIn(data))
        } catch let error as AGChatAPIError where error.isConversationEnded {
            // Nothing that was said in it is left.
            return .init(entries: [], isEnded: true)
        }
    }
    
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool {
        let body = try JSONEncoder().encode(SaveBody(roomID: roomID, entries: entries))
        do {
            let (data, _) = try await apiClient.send("\(Self.path)/\(id)", method: "PUT", rawBody: body)
            return Ending.isIn(data)
        } catch let error as AGChatAPIError where error.isConversationEnded {
            return true
        }
    }
    
    func delete(id: String) async throws {
        _ = try await apiClient.send("\(Self.path)/\(id)", method: "DELETE")
    }
    
    func deleteAll() async throws {
        _ = try await apiClient.send(Self.path, method: "DELETE")
    }
}

nonisolated enum WitlyAskSaveResult: Sendable {
    case saved
    /// No question is answered in it any more. What is left of it was saved.
    case ended
    /// The user deleted the conversation, possibly on another device.
    case deleted
    case failed
}

/// Saves conversations one after the other, so that an older version can't replace a newer one. It also knows what was
/// deleted, so that no list goes on showing that, also when it can't be loaded again.
@Observable
final class WitlyAskHistory {
    static let maxEntries = 500
    
    @ObservationIgnored let service: WitlyAskHistoryServiceProtocol
    /// The server never takes one of them back.
    private(set) var deletedIDs: Set<String> = []
    /// How often all of them were deleted. A list from before that has nothing left to show.
    private(set) var deletionsOfAll = 0
    @ObservationIgnored private var lastSave: Task<WitlyAskSaveResult, Never>?
    
    init(service: WitlyAskHistoryServiceProtocol) {
        self.service = service
    }
    
    /// Every save holds the whole conversation, so the next one makes up for one that failed.
    /// Nil if there is nothing to save.
    @discardableResult
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) -> Task<WitlyAskSaveResult, Never>? {
        let entries = Array(entries.suffix(Self.maxEntries))
        guard entries.contains(where: { $0.type == "question" }) else { return nil }
        let save = Task { [lastSave, service] in
            _ = await lastSave?.value
            do {
                return try await service.save(id: id, roomID: roomID, entries: entries) ? WitlyAskSaveResult.ended : .saved
            } catch where (error as? AGChatAPIError)?.status == 410 {
                return .deleted
            } catch {
                WitlyLog.warning("ask: couldn't save the conversation: \(type(of: error))")
                return .failed
            }
        }
        lastSave = save
        return save
    }
    
    func waitForSaves() async {
        _ = await lastSave?.value
    }
    
    func delete(id: String) async throws {
        try await service.delete(id: id)
        deletedIDs.insert(id)
    }
    
    /// Waits for a new conversation that is still being saved, which would be missed otherwise.
    func deleteAll() async throws {
        await waitForSaves()
        try await service.deleteAll()
        deletionsOfAll += 1
    }
}

// MARK: - Entries

extension WitlyAskConversation {
    static func savedEntries(from entries: [Entry]) -> [WitlyAskSavedEntry] {
        entries.compactMap { entry in
            switch entry.content {
            case .question(let text, _):
                .init(type: "question", text: text)
            case .answer(let answer):
                .init(type: "answer", text: answer.text, sources: answer.sources, found: answer.found,
                      webSources: answer.webSources.isEmpty ? nil : answer.webSources,
                      help: answer.isFromHelp ? true : nil, helpTitles: answer.helpTitles.isEmpty ? nil : answer.helpTitles,
                      nothingToCheck: answer.hasNothingToCheck ? true : nil)
            case .tool(let draft):
                .init(type: "creation", kind: draft.kind.rawValue, prompt: draft.trimmedPrompt)
            case .creation(let id, let kind, let prompt):
                .init(type: "creation", creationID: id, kind: kind.rawValue, prompt: prompt)
            case .progress, .problem:
                nil
            }
        }
    }
    
    /// The answer below this question, with what follows from it. Empty if the last time it was asked got none.
    static func answer(to question: String, in saved: [WitlyAskSavedEntry], scope: WitlyAskScope) -> [Entry] {
        guard let index = saved.lastIndex(where: { $0.type == "question" && $0.text == question }) else { return [] }
        let below = saved[(index + 1)...].prefix { $0.type != "question" }
        guard below.first?.type == "answer" else { return [] }
        return entries(from: Array(below), scope: scope)
    }
    
    /// A question without an answer can be asked again.
    static func entries(from saved: [WitlyAskSavedEntry], scope: WitlyAskScope) -> [Entry] {
        var entries: [Entry] = []
        
        func closeQuestion() {
            guard case let .question(text, _) = entries.last?.content, !text.isEmpty else { return }
            entries.append(.init(content: .problem(.failed)))
        }
        
        for (index, entry) in saved.enumerated() {
            switch entry.type {
            case "question":
                closeQuestion()
                entries.append(.init(content: .question(entry.text ?? "", photo: nil)))
            case "answer":
                var answer = WitlyAskAnswer(text: entry.text ?? "", sources: entry.sources ?? [], found: entry.found ?? true)
                answer.webSources = entry.webSources ?? []
                answer.isFromHelp = entry.help ?? false
                answer.helpTitles = entry.helpTitles ?? []
                answer.hasNothingToCheck = entry.nothingToCheck ?? false
                // The line above the creation tool isn't an answer from the chats.
                if let next = saved.dropFirst(index + 1).first, next.type == "creation" {
                    answer.create = next.kind.flatMap(WitlyCreationKind.init).map { .init(kind: $0, prompt: next.prompt ?? "") }
                }
                entries.append(.init(content: .answer(answer)))
            case "creation":
                guard let kind = entry.kind.flatMap(WitlyCreationKind.init),
                      entry.creationID != nil || WitlyCreationKind.askable.contains(kind) else { continue }
                let prompt = entry.prompt ?? ""
                entries.append(.init(content: entry.creationID.map { .creation(id: $0, kind: kind, prompt: prompt) }
                        ?? .tool(.init(scope: scope, kind: kind, prompt: prompt))))
            default:
                continue
            }
        }
        closeQuestion()
        return entries
    }
}
