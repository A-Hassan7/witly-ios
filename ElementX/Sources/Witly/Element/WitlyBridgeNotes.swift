//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// What the bridge notes about a chat in its `m.bridge` state event.
nonisolated struct WitlyBridgeNote: Equatable, Sendable {
    /// Somebody new wrote, and the user hasn't accepted it in the other app yet.
    var isRequest = false
    /// The person is blocked in the other app, as far as the bridge knows.
    var isBlocked = false
}

/// Reads the bridge's notes, which the SDK doesn't hand out, from the user's own homeserver.
///
/// One sync request asks for this event alone in many chats. It has a connection ID of its own and no position, so it doesn't
/// touch the SDK's sync, and it asks for nothing else, so no key or message that the SDK waits for is taken from it.
nonisolated struct WitlyBridgeNotes: Sendable {
    static let chatsPerRequest = 100
    static let timeLimit: TimeInterval = 10
    
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // The request carries the access token, so it only ever goes to the homeserver itself.
        try await URLSession.witly.data(for: $0, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects())
    }
    
    /// A chat that the homeserver said nothing about is left out. One without a note has an empty one.
    /// Nothing of this is logged.
    func notes(of roomIDs: [String], session: Session) async -> [String: WitlyBridgeNote] {
        var notes = [String: WitlyBridgeNote]()
        for start in stride(from: 0, to: roomIDs.count, by: Self.chatsPerRequest) {
            guard !Task.isCancelled else { break }
            let part = Array(roomIDs[start..<min(start + Self.chatsPerRequest, roomIDs.count)])
            // The others would most likely fail too, each after the time limit.
            guard let answer = await answer(about: part, session: session) else { break }
            for roomID in part {
                notes[roomID] = answer.rooms?[roomID]?.note
            }
        }
        return notes
    }
    
    private func answer(about roomIDs: [String], session: Session) async -> Answer? {
        guard let homeserver = URL(string: session.homeserverUrl), homeserver.scheme == "https" else { return nil }
        
        let url = homeserver.appending(path: "_matrix/client/unstable/org.matrix.simplified_msc3575/sync")
        var request = URLRequest(url: url.appending(queryItems: [.init(name: "timeout", value: "0")]))
        request.httpMethod = "POST"
        request.timeoutInterval = Self.timeLimit
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(Question(roomIDs: roomIDs))
        
        guard let (data, response) = try? await send(request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Answer.self, from: data)
    }
    
    private struct Question: Encodable {
        let connectionID = "witly-notes"
        let chats: [String: Chat]
        
        struct Chat: Encodable {
            let requiredState = [["m.bridge", "*"]]
            let timelineLimit = 0
            
            enum CodingKeys: String, CodingKey {
                case requiredState = "required_state"
                case timelineLimit = "timeline_limit"
            }
        }
        
        enum CodingKeys: String, CodingKey {
            case connectionID = "conn_id"
            case chats = "room_subscriptions"
        }
        
        init(roomIDs: [String]) {
            chats = Dictionary(roomIDs.map { ($0, Chat()) }) { first, _ in first }
        }
    }
    
    private struct Answer: Decodable {
        let rooms: [String: Chat]?
        
        struct Chat: Decodable {
            let events: [Event]
            
            /// A bridge that was set up again can leave its old note behind.
            var note: WitlyBridgeNote {
                events.filter { $0.type == "m.bridge" }.max { $0.time < $1.time }?.note ?? .init()
            }
            
            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                events = try container.decodeIfPresent([Event].self, forKey: .events) ?? []
            }
            
            enum CodingKeys: String, CodingKey {
                case events = "required_state"
            }
        }
        
        struct Event: Decodable {
            let type: String
            let time: Int
            let note: WitlyBridgeNote
            
            /// What is missing or unreadable in a note counts as no.
            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                type = try container.decode(String.self, forKey: .type)
                time = (try? container.decode(Int.self, forKey: .time)) ?? 0
                let channel = try? container.decode(Content.self, forKey: .content).channel
                note = .init(isRequest: channel?.isRequest ?? false, isBlocked: channel?.isBlocked ?? false)
            }
            
            enum CodingKeys: String, CodingKey {
                case type, content
                case time = "origin_server_ts"
            }
        }
        
        struct Content: Decodable {
            let channel: Channel
        }
        
        struct Channel: Decodable {
            let isRequest: Bool?
            let isBlocked: Bool?
            
            enum CodingKeys: String, CodingKey {
                case isRequest = "com.beeper.message_request"
                case isBlocked = "com.beeper.user_blocked"
            }
        }
    }
}
