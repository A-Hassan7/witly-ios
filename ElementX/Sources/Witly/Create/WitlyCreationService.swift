//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the user asked for when pressing Make, with the photos already uploaded.
nonisolated struct WitlyCreationOrder: Equatable, Sendable {
    let kind: WitlyCreationKind
    /// Of a meme, what is to be seen in it.
    let prompt: String
    /// What is to be written in a meme. Only a meme has it, and needs it.
    var lettering: String?
    let photoIDs: [String]
    /// Like the first photo when left out. A video with a photo always has the shape of the photo.
    var aspectRatio: String?
    /// Videos only.
    var seconds: Int?
    /// The chat it is for, if any.
    var roomID: String?
    /// The answer of Ask Witly that led to it.
    var requestID: String?
    /// The newest message of the chat when the user asked.
    var afterEventID: String?
    /// The price the user was shown. If it is another one by now, nothing is made: `WitlyCreationProblem.priceFirst` has the new
    /// one. Without it the server charges its price without asking.
    var agreedCredits: Int?
    /// The same each time this order is sent, so that the server makes and charges it once. An older server ignores it.
    var orderID: UUID?
    /// The idea of Witly that this is, unchanged. The server has its words, and knows it again by itself.
    var ideaID: WitlyIdea.ID?
    
    /// The backend refuses a setting that doesn't fit.
    var jsonObject: [String: Any] {
        var object: [String: Any] = ["kind": kind.rawValue, "prompt": prompt, "photo_ids": photoIDs]
        if !photoIDs.isEmpty {
            object["people_agreed"] = true
        }
        object["request_id"] = requestID
        object["agreed_credits"] = agreedCredits
        object["order_id"] = orderID?.uuidString.lowercased()
        if let roomID {
            object["room_id"] = roomID
            object["after_event_id"] = afterEventID
        }
        switch kind {
        case .image: object["aspect_ratio"] = aspectRatio
        case .meme:
            object["aspect_ratio"] = aspectRatio
            object["lettering"] = lettering
        case .video:
            object["seconds"] = seconds
            if photoIDs.isEmpty {
                object["aspect_ratio"] = aspectRatio
            }
        }
        return object
    }
}

nonisolated extension WitlyCreationOrder {
    func hasID(of creation: WitlyCreation) -> Bool {
        if let ideaID {
            return creation.ideaID == ideaID
        }
        return orderID != nil && creation.orderID.flatMap(UUID.init(uuidString:)) == orderID
    }
    
    /// Whether this is what came of it. The backend makes one space of several, and of a line break.
    func isFor(_ creation: WitlyCreation) -> Bool {
        func words(_ text: String?) -> [Substring] {
            (text ?? "").split(whereSeparator: \.isWhitespace)
        }
        return creation.kind == kind && words(creation.prompt) == words(prompt) && words(creation.lettering) == words(lettering)
            && creation.photoIDs.map { $0 == photoIDs } ?? true
    }
}

nonisolated struct WitlyCreationList: Sendable, Decodable {
    let creations: [WitlyCreation]
    /// What can be made now; empty while this is off. Older backends leave it out.
    var kinds: [String]?
    /// The same ones with what the Make sheet needs, in the order to show them, which isn't that of `kinds`. One that this build
    /// can't read is left out. Nil from an older server, which may be able to make things all the same.
    var makeKinds: [WitlyMakeKind]?
    /// Each says which order it came from, if any. Not from an older server.
    var hasOrderIDs = false
    
    var availableKinds: [WitlyCreationKind] {
        guard let kinds else { return WitlyCreationKind.askable }
        return WitlyCreationKind.askable.filter { kinds.contains($0.rawValue) }
    }
}

nonisolated extension WitlyCreationList {
    private enum CodingKeys: String, CodingKey {
        case creations, kinds
        case makeKinds = "kind_details"
    }
    
    /// One that can't be read, such as a kind or status from a newer backend, doesn't take the others with it.
    private struct Entry: Decodable {
        private enum CodingKeys: String, CodingKey {
            case kind
            case orderID = "order_id"
        }
        
        let creation: WitlyCreation?
        /// Also when it is null.
        let hasOrderID: Bool
        
        init(from decoder: Decoder) throws {
            hasOrderID = (try? decoder.container(keyedBy: CodingKeys.self).contains(.orderID)) ?? false
            creation = try? WitlyCreation(from: decoder)
            if creation == nil {
                let kind = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .kind)
                WitlyLog.warning("create: left out one that can't be read, of the kind \(kind ?? "unknown")")
            }
        }
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let entries = try container.decode([Entry].self, forKey: .creations)
        creations = entries.compactMap(\.creation)
        hasOrderIDs = entries.contains(where: \.hasOrderID)
        kinds = try container.decodeIfPresent([String].self, forKey: .kinds)
        makeKinds = container.readable(WitlyMakeKind.self, forKey: .makeKinds)?.filter { $0.price() != nil }
    }
}

nonisolated protocol WitlyCreationServiceProtocol: Sendable {
    func creations() async throws -> WitlyCreationList
    func creation(id: String) async throws -> WitlyCreation
    /// Uploads a JPEG. The backend takes one at a time.
    func upload(_ photo: Data) async throws -> WitlyCreationUpload
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation
    /// Makes one of Witly's ideas, whose words the server has. Safe to repeat: it doesn't start twice. Without a price a video
    /// always throws `price_first`.
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation
    /// Stops it while it is being made. One that has ended stays as it is, so look at the status that comes back.
    func cancel(id: String) async throws -> WitlyCreation
    /// Deletes it, or stops it while it is being made.
    func delete(id: String) async throws
    func file(id: String) async throws -> Data
}

nonisolated struct WitlyCreationUpload: Sendable, Decodable {
    let photoID: String
    let expiresAt: Date
    
    enum CodingKeys: String, CodingKey {
        case photoID = "photo_id"
        case expiresAt = "expires_at"
    }
}

/// The `/create` endpoints (docs/witly/creations.md in AGChat).
nonisolated struct WitlyCreationService: WitlyCreationServiceProtocol {
    let apiClient: AGChatAPIClient
    
    func creations() async throws -> WitlyCreationList {
        try await apiClient.request("/create", method: "GET")
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        try await apiClient.request("/create/\(AGChatAPIClient.pathComponent(id))", method: "GET")
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        let (data, _) = try await apiClient.send("/create/photos", method: "POST", rawBody: photo,
                                                 headers: ["Content-Type": "image/jpeg"], timeout: 125)
        return try AGChatAPIClient.jsonDecoder.decode(WitlyCreationUpload.self, from: data)
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        try await apiClient.request("/create", method: "POST", body: order.jsonObject)
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        try await apiClient.request("/create/ideas/\(AGChatAPIClient.pathComponent(ideaID))", method: "POST",
                                    body: agreedCredits.map { ["agreed_credits": $0] })
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        try await apiClient.request("/create/\(AGChatAPIClient.pathComponent(id))/cancel", method: "POST")
    }
    
    func delete(id: String) async throws {
        _ = try await apiClient.send("/create/\(AGChatAPIClient.pathComponent(id))", method: "DELETE")
    }
    
    func file(id: String) async throws -> Data {
        try await apiClient.send("/create/files/\(AGChatAPIClient.pathComponent(id))", method: "GET", timeout: 120).0
    }
}
