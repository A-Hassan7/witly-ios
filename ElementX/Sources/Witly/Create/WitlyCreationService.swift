//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the user asked for when pressing Make, with the photos already uploaded.
nonisolated struct WitlyCreationOrder: Equatable, Sendable {
    let kind: WitlyCreationKind
    let prompt: String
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
    
    /// The backend refuses a setting that doesn't fit.
    var jsonObject: [String: Any] {
        var object: [String: Any] = ["kind": kind.rawValue, "prompt": prompt, "photo_ids": photoIDs]
        if !photoIDs.isEmpty {
            object["people_agreed"] = true
        }
        object["request_id"] = requestID
        if let roomID {
            object["room_id"] = roomID
            object["after_event_id"] = afterEventID
        }
        switch kind {
        case .image: object["aspect_ratio"] = aspectRatio
        case .video:
            object["seconds"] = seconds
            if photoIDs.isEmpty {
                object["aspect_ratio"] = aspectRatio
            }
        }
        return object
    }
}

nonisolated struct WitlyCreationList: Sendable, Decodable {
    let creations: [WitlyCreation]
    /// What can be made now; empty while this is off. Older backends leave it out.
    var kinds: [String]?
    
    var availableKinds: [WitlyCreationKind] {
        guard let kinds else { return WitlyCreationKind.allCases }
        return WitlyCreationKind.allCases.filter { kinds.contains($0.rawValue) }
    }
}

nonisolated protocol WitlyCreationServiceProtocol: Sendable {
    func creations() async throws -> WitlyCreationList
    func creation(id: String) async throws -> WitlyCreation
    /// Uploads a JPEG. The backend takes one at a time.
    func upload(_ photo: Data) async throws -> WitlyCreationUpload
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation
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
    
    func delete(id: String) async throws {
        _ = try await apiClient.send("/create/\(AGChatAPIClient.pathComponent(id))", method: "DELETE")
    }
    
    func file(id: String) async throws -> Data {
        try await apiClient.send("/create/files/\(AGChatAPIClient.pathComponent(id))", method: "GET", timeout: 120).0
    }
}
