//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The messages behind a line, and where they are.
nonisolated struct WitlyContextSource: Hashable, Sendable {
    let roomID: String
    let eventID: String
}

/// Something Witly worked out from the user's chats.
nonisolated struct WitlyContextLine: Equatable, Sendable {
    let text: String
    /// Witly worked it out, as opposed to someone having said it.
    var isGuess = false
    var sources: [WitlyContextSource] = []
    /// When the newest message behind it was sent.
    var lastSeen: Date?
}

/// Lines by the backend's section names, for one chat or for the user. The names can change there at any time.
nonisolated struct WitlyContextSections: Equatable, Sendable {
    var sections: [String: [WitlyContextLine]] = [:]
}

/// Something the user wrote for Witly to go by. There is one text per kind, and per chat for `chat`.
nonisolated struct WitlyContextNote: Equatable, Sendable {
    enum Kind: String, Sendable {
        /// How to reply, in every chat.
        case instructions
        /// About one chat.
        case chat
        /// About the user.
        case aboutMe = "about_me"
    }
    
    let kind: Kind
    /// Only for `chat`.
    var roomID: String?
    let text: String
}

nonisolated protocol WitlyContextServiceProtocol: Sendable {
    func notes() async throws -> [WitlyContextNote]
    /// Replaces the note of this kind and chat. An empty text deletes it.
    func save(_ note: WitlyContextNote) async throws
    /// What Witly worked out about a chat. Empty when that is nothing.
    func brief(roomID: String) async throws -> WitlyContextSections
    /// What Witly worked out about the user. Empty when that is nothing.
    func summary() async throws -> WitlyContextSections
}

/// `/context` (docs/mobile-integration.md in AGChat). Everything it returns is private: never log it or keep it on this device.
nonisolated struct WitlyContextService: WitlyContextServiceProtocol {
    private let apiClient: AGChatAPIClient
    
    init(apiClient: AGChatAPIClient) {
        self.apiClient = apiClient
    }
    
    init(session: WitlySession = WitlySession()) {
        // The shared session writes responses to a cache on disk.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        self.init(apiClient: AGChatAPIClient(session: session, urlSession: URLSession(configuration: configuration)))
    }
    
    func notes() async throws -> [WitlyContextNote] {
        let response: NotesResponse = try await apiClient.request("/context/notes", method: "GET")
        return response.notes.compactMap { note in
            WitlyContextNote.Kind(rawValue: note.kind).map { .init(kind: $0, roomID: note.roomID, text: note.text) }
        }
    }
    
    func save(_ note: WitlyContextNote) async throws {
        var body = ["kind": note.kind.rawValue, "text": note.text]
        body["room_id"] = note.roomID
        _ = try await apiClient.send("/context/notes", method: "PUT", body: body)
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try await emptyIfMissing {
            let path = "/context/brief?room_id=\(AGChatAPIClient.pathComponent(roomID))"
            let response: BriefResponse = try await apiClient.request(path, method: "GET")
            return .init(sections: response.brief.sections.mapValues { $0.map { $0.line { .init(roomID: roomID, eventID: $0) } } })
        }
    }
    
    func summary() async throws -> WitlyContextSections {
        try await emptyIfMissing {
            let response: SummaryResponse = try await apiClient.request("/context/summary", method: "GET")
            return .init(sections: response.summary.sections.mapValues { $0.map { $0.line { .init(roomID: $0.roomID, eventID: $0.eventID) } } })
        }
    }
    
    // MARK: - Private
    
    private func emptyIfMissing(_ load: () async throws -> WitlyContextSections) async throws -> WitlyContextSections {
        do {
            return try await load()
        } catch let error as AGChatAPIError where error.status == 404 {
            return .init()
        }
    }
}

// MARK: - Responses

private nonisolated struct NotesResponse: Decodable {
    struct Note: Decodable {
        let kind: String
        let roomID: String?
        let text: String
        
        enum CodingKeys: String, CodingKey {
            case kind, text
            case roomID = "room_id"
        }
    }
    
    let notes: [Note]
}

private nonisolated struct BriefResponse: Decodable {
    let brief: SectionsResponse<String>
}

private nonisolated struct SummaryResponse: Decodable {
    let summary: SectionsResponse<RoomAndEvent>
}

/// `["!room", "$event"]`
private nonisolated struct RoomAndEvent: Decodable {
    let roomID: String
    let eventID: String
    
    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        roomID = try container.decode(String.self)
        eventID = try container.decode(String.self)
    }
}

private nonisolated struct SectionsResponse<Source: Decodable>: Decodable {
    struct Line: Decodable {
        let text: String
        let basis: String
        let sources: [Source]
        let lastSeen: Double?
        
        enum CodingKeys: String, CodingKey {
            case text, basis, sources
            case lastSeen = "last_seen"
        }
        
        func line(_ source: (Source) -> WitlyContextSource) -> WitlyContextLine {
            .init(text: text, isGuess: basis == "inferred", sources: sources.map(source),
                  lastSeen: lastSeen.map { Date(timeIntervalSince1970: $0 / 1000) })
        }
    }
    
    let sections: [String: [Line]]
}
