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
    
    enum CodingKeys: String, CodingKey {
        case id, title
        case roomID = "room_id"
        case updatedAt = "updated_at"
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
    /// Nil while the creation tool is only open.
    var creationID: String?
    var kind: String?
    var prompt: String?
    
    enum CodingKeys: String, CodingKey {
        case type, text, sources, found, kind, prompt
        case creationID = "creation_id"
        case webSources = "web_sources"
    }
}

nonisolated protocol WitlyAskHistoryServiceProtocol: Sendable {
    /// The latest first. `roomID` leaves only those asked from that chat.
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage
    func entries(id: String) async throws -> [WitlyAskSavedEntry]
    /// Replaces what was saved under this ID.
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws
    func delete(id: String) async throws
    func deleteAll() async throws
}

/// `/ask/conversations` (docs/witly/ask-witly.md in AGChat). They are encrypted there. Only a question whose answer is still
/// to come is on this device too (`WitlyKeptQuestions`).
nonisolated struct WitlyAskHistoryService: WitlyAskHistoryServiceProtocol {
    private struct Saved: Decodable {
        let entries: [WitlyAskSavedEntry]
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
    
    func entries(id: String) async throws -> [WitlyAskSavedEntry] {
        let saved: Saved = try await apiClient.request("\(Self.path)/\(id)", method: "GET")
        return saved.entries
    }
    
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws {
        let body = try JSONEncoder().encode(SaveBody(roomID: roomID, entries: entries))
        _ = try await apiClient.send("\(Self.path)/\(id)", method: "PUT", rawBody: body)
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
                try await service.save(id: id, roomID: roomID, entries: entries)
                return WitlyAskSaveResult.saved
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
                      webSources: answer.webSources.isEmpty ? nil : answer.webSources)
            case .tool(let draft):
                .init(type: "creation", kind: draft.kind.rawValue, prompt: draft.trimmedPrompt)
            case .creation(let id, let kind, let prompt):
                .init(type: "creation", creationID: id, kind: kind.rawValue, prompt: prompt)
            case .progress, .problem:
                nil
            }
        }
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
