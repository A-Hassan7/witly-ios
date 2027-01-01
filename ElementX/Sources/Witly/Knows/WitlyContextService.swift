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
    /// Only on lines of a chat that Witly remembers one by one. It is what Forget takes.
    var memoryID: String?
    /// A few words. For how someone talks it is one to three of them, with commas.
    var title: String?
    let text: String
    /// The day it happened.
    var date: Date?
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

/// What Witly worked out about all chats. It knows nothing about a chat that is in neither.
nonisolated struct WitlyContextBriefs: Equatable, Sendable {
    var briefs: [String: WitlyContextSections] = [:]
    /// Witly knows something about these too, but it isn't in this answer, as when it couldn't be checked in time.
    /// Each has to be asked for by itself.
    var notIncluded: Set<String> = []
}

/// What a Forget would take with it, as the backend says before it does anything.
nonisolated struct WitlyForgetCheck: Equatable, Sendable, Decodable {
    struct Line: Equatable, Sendable, Decodable {
        let id: String
        let text: String
    }
    
    /// Sent back to forget exactly this.
    let code: String
    /// Lines of the chat's page that go, the chosen one included.
    var things = 0
    /// The other lines that go.
    var also: [Line] = []
    /// Lines that are written again without the messages.
    var rewritten: [Line] = []
    /// Descriptions that go, by kind.
    var media: [String: Int] = [:]
    var aboutYou = 0
    var askAnswers = 0
    
    enum CodingKeys: String, CodingKey {
        case code, things, also, rewritten, media
        case aboutYou = "about_you"
        case askAnswers = "ask_answers"
    }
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
    /// The same for all chats in one answer. Nil when the server is from before it could do that.
    func allBriefs() async throws -> WitlyContextBriefs?
    /// What Witly worked out about the user. Empty when that is nothing.
    func summary() async throws -> WitlyContextSections
    /// A draft of a note, written from what Witly knows. It isn't saved. Fails with 409 when that is too little.
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String
    /// What forgetting one line of a chat would take, or without an `id`, everything of the chat. Changes nothing.
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck
    /// Forgets what a check showed. Fails with 409 when something else would go now.
    func forget(roomID: String, id: String?, code: String) async throws
    /// The chats Witly is switched off in, the one switched off last first.
    func offChats() async throws -> [String]
    /// What switching Witly off in a chat would delete. Changes nothing.
    func offCheck(roomID: String) async throws -> WitlyForgetCheck
    /// Fails with 409 `changed` when something else would go now.
    func turnOff(roomID: String, code: String) async throws
    func turnOn(roomID: String) async throws
}

/// `/context` (docs/mobile-integration.md in AGChat). Everything it returns is private: never log it or keep it on this device.
nonisolated struct WitlyContextService: WitlyContextServiceProtocol {
    private let apiClient: AGChatAPIClient
    
    init(apiClient: AGChatAPIClient) {
        self.apiClient = apiClient
    }
    
    init(session: WitlySession = WitlySession()) {
        self.init(apiClient: AGChatAPIClient(session: session))
    }
    
    /// Says that the user opened a chat, so that Witly catches up on it. Never sent a second time, not even after
    /// a 401: the next opening is soon enough.
    func chatOpened(roomID: String) async throws {
        _ = try await apiClient.send("/context/opened", method: "POST", body: ["room_id": roomID], retried: true)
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
            return response.brief.lines(ofRoom: roomID)
        }
    }
    
    func allBriefs() async throws -> WitlyContextBriefs? {
        do {
            let response: BriefsResponse = try await apiClient.request("/context/briefs", method: "GET")
            return .init(briefs: .init(response.briefs.map { ($0.roomID, $0.brief.lines(ofRoom: $0.roomID)) }) { first, _ in first },
                         notIncluded: Set(response.notIncluded))
        } catch let error as AGChatAPIError where error.status == 404 {
            return nil
        }
    }
    
    func summary() async throws -> WitlyContextSections {
        try await emptyIfMissing {
            let response: SummaryResponse = try await apiClient.request("/context/summary", method: "GET")
            return .init(sections: response.summary.sections.mapValues { $0.map { $0.line { .init(roomID: $0.roomID, eventID: $0.eventID) } } })
        }
    }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        var body = ["kind": kind.rawValue]
        body["room_id"] = roomID
        let response: DescribeResponse = try await apiClient.request("/context/describe", method: "POST", body: body, timeout: 60)
        return response.text
    }
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        var body = ["room_id": roomID]
        body["id"] = id
        return try await apiClient.request("/context/forget/check", method: "POST", body: body, timeout: 45)
    }
    
    func forget(roomID: String, id: String?, code: String) async throws {
        var body = ["room_id": roomID, "code": code]
        body["id"] = id
        _ = try await apiClient.send("/context/forget", method: "POST", body: body, timeout: 45)
    }
    
    func offChats() async throws -> [String] {
        let response: OffChatsResponse = try await apiClient.request("/context/off", method: "GET")
        return response.chats.map(\.roomID)
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        let response: OffCheckResponse = try await apiClient.request("/context/off/check", method: "POST", body: ["room_id": roomID], timeout: 45)
        return .init(code: response.code, things: response.things, media: response.media,
                     aboutYou: response.aboutYou, askAnswers: response.askAnswers)
    }
    
    func turnOff(roomID: String, code: String) async throws {
        _ = try await apiClient.send("/context/off", method: "POST", body: ["room_id": roomID, "code": code], timeout: 45)
    }
    
    func turnOn(roomID: String) async throws {
        _ = try await apiClient.send("/context/on", method: "POST", body: ["room_id": roomID])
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

nonisolated extension Date {
    /// A day such as "2026-12-20": midnight where the user is, so that it shows as that day.
    init?(witlyDay: String) {
        let parts = witlyDay.split(separator: "-").map { Int($0) }
        guard parts.count == 3 else { return nil }
        let components = DateComponents(calendar: .init(identifier: .gregorian), year: parts[0], month: parts[1], day: parts[2])
        guard components.isValidDate, let date = components.date else { return nil }
        self = date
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

private nonisolated struct OffChatsResponse: Decodable {
    struct Chat: Decodable {
        let roomID: String
        
        enum CodingKeys: String, CodingKey {
            case roomID = "room_id"
        }
    }
    
    let chats: [Chat]
}

private nonisolated struct OffCheckResponse: Decodable {
    let code: String
    let things: Int
    let media: [String: Int]
    let aboutYou: Int
    let askAnswers: Int
    
    enum CodingKeys: String, CodingKey {
        case code, things, media
        case aboutYou = "about_you"
        case askAnswers = "ask_answers"
    }
}

private nonisolated struct DescribeResponse: Decodable {
    let text: String
}

private nonisolated struct BriefResponse: Decodable {
    let brief: SectionsResponse<String>
}

private nonisolated struct BriefsResponse: Decodable {
    struct Chat: Decodable {
        let roomID: String
        let brief: SectionsResponse<String>
        
        enum CodingKeys: String, CodingKey {
            case brief
            case roomID = "room_id"
        }
    }
    
    let briefs: [Chat]
    let notIncluded: [String]
    
    enum CodingKeys: String, CodingKey {
        case briefs
        case notIncluded = "not_included"
    }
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
        let id: String?
        let title: String?
        let text: String
        let date: String?
        let basis: String
        let sources: [Source]
        let lastSeen: Double?
        
        enum CodingKeys: String, CodingKey {
            case id, title, text, date, basis, sources
            case lastSeen = "last_seen"
        }
        
        func line(_ source: (Source) -> WitlyContextSource) -> WitlyContextLine {
            .init(title: title.flatMap { $0.isEmpty ? nil : $0 }, text: text, date: date.flatMap(Date.init(witlyDay:)),
                  isGuess: basis == "inferred", sources: sources.map(source),
                  lastSeen: lastSeen.map { Date(timeIntervalSince1970: $0 / 1000) })
        }
    }
    
    let sections: [String: [Line]]
}

private nonisolated extension SectionsResponse<String> {
    /// The lines of one chat, which can be forgotten one by one when they have an `id`.
    func lines(ofRoom roomID: String) -> WitlyContextSections {
        .init(sections: sections.mapValues { $0.map { line in
            var result = line.line { .init(roomID: roomID, eventID: $0) }
            result.memoryID = line.id
            return result
        } })
    }
}
