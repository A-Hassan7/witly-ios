//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// An event as the homeserver has it, which for an encrypted one is what stands beside the ciphertext. The SDK only hands out what
/// was inside.
nonisolated struct WitlyOuterEvent: Equatable {
    /// The mark of our bridges on what is to stay silent, such as old messages and small lines.
    var hasNoAlertMark = false
    var isEdit = false
    /// Deleted for everyone.
    var isDeleted = false
    var sentAt: Date?
    
    var rings: Bool {
        !hasNoAlertMark && !isEdit && !isDeleted
    }
}

/// Asks the user's own homeserver what the SDK doesn't say about a notification. Nothing of this is logged, and without an answer a
/// message alerts as if there were nothing to know.
nonisolated struct WitlyAlertServer: Sendable {
    let homeserver: String
    let accessToken: String
    /// For the whole answer to one request. The extension has 30 seconds for everything.
    var timeLimit: TimeInterval = 4
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // The request carries the access token, so it only ever goes to the homeserver itself.
        try await WitlyAlertServer.session.data(for: $0, delegate: RejectRedirects())
    }
    
    /// Without a cache, as answers hold what people wrote where a chat isn't encrypted.
    private static let session = URLSession(configuration: .ephemeral)
    
    init(homeserver: String, accessToken: String) {
        self.homeserver = homeserver
        self.accessToken = accessToken
    }
    
    init(session: Session) {
        self.init(homeserver: session.homeserverUrl, accessToken: session.accessToken)
    }
    
    /// Nil if the homeserver didn't answer.
    func event(_ eventID: String, in roomID: String) async -> WitlyOuterEvent? {
        let event: Event? = await answer(to: ["rooms", roomID, "event", eventID])
        return event?.outerEvent
    }
    
    /// Those of the newest notifications of the account that were read, on any device. Nil if the homeserver didn't answer.
    func readEventIDs() async -> Set<String>? {
        let newest: Notifications? = await answer(to: ["notifications"], query: [.init(name: "limit", value: "100")])
        return newest.map { Set($0.notifications.filter(\.isRead).map(\.event.id)) }
    }
    
    /// Which of these notifications are for a message that was deleted for everyone.
    /// - Parameter limit: How many it asks about, each with a request. The newest first.
    func deleted(of alerts: [WitlyDeliveredAlert], limit: Int) async -> [WitlyDeliveredAlert] {
        await withTaskGroup(of: WitlyDeliveredAlert?.self) { group in
            for alert in alerts.sorted(by: { $0.date > $1.date }).prefix(limit) {
                group.addTask {
                    await event(alert.eventID, in: alert.roomID)?.isDeleted == true ? alert : nil
                }
            }
            return await group.reduce(into: [WitlyDeliveredAlert]()) { deleted, alert in
                if let alert {
                    deleted.append(alert)
                }
            }
        }
    }
    
    // MARK: - Private
    
    private func answer<Answer: Decodable>(to path: [String], query: [URLQueryItem] = []) async -> Answer? {
        guard var url = URL(string: homeserver), url.scheme == "https" else { return nil }
        url.append(path: "_matrix/client/v3")
        for part in path {
            // An ID can have a slash in it.
            url.append(component: part)
        }
        if !query.isEmpty {
            url.append(queryItems: query)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeLimit
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        guard let (data, response) = try? await sendInTime(request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Answer.self, from: data)
    }
    
    /// The limit of a `URLRequest` starts again with every byte.
    private func sendInTime(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await withThrowingTaskGroup(of: (Data, URLResponse).self) { group in
            defer { group.cancelAll() }
            group.addTask { try await send(request) }
            group.addTask {
                try await Task.sleep(for: .seconds(timeLimit))
                throw URLError(.timedOut)
            }
            guard let first = try await group.next() else { throw URLError(.unknown) }
            return first
        }
    }
    
    private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
    
    private struct Notifications: Decodable {
        let notifications: [Entry]
        
        struct Entry: Decodable {
            let isRead: Bool
            let event: EventID
            
            enum CodingKeys: String, CodingKey {
                case isRead = "read"
                case event
            }
        }
        
        struct EventID: Decodable {
            let id: String
            
            enum CodingKeys: String, CodingKey {
                case id = "event_id"
            }
        }
    }
    
    /// Anybody in a chat can write what they like into these fields, so one that isn't as it should be counts as missing.
    private struct Event: Decodable {
        let outerEvent: WitlyOuterEvent
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let content = try? container.decode(Content.self, forKey: .content)
            let unsigned = try? container.nestedContainer(keyedBy: CodingKeys.self, forKey: .unsigned)
            let time = try? container.decode(Double.self, forKey: .time)
            outerEvent = .init(hasNoAlertMark: content?.hasNoAlertMark ?? false,
                               isEdit: content?.isEdit ?? false,
                               isDeleted: unsigned?.contains(.deletion) ?? false,
                               sentAt: time.map { Date(timeIntervalSince1970: $0 / 1000) })
        }
        
        enum CodingKeys: String, CodingKey {
            case content, unsigned
            case time = "origin_server_ts"
            case deletion = "redacted_because"
        }
    }
    
    private struct Content: Decodable {
        let hasNoAlertMark: Bool
        let isEdit: Bool
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            hasNoAlertMark = (try? container.decode(Bool.self, forKey: .noAlert)) ?? false
            isEdit = (try? container.decode(Relation.self, forKey: .relation))?.type == "m.replace"
        }
        
        enum CodingKeys: String, CodingKey {
            case noAlert = "uk.agchat.no_alert"
            case relation = "m.relates_to"
        }
    }
    
    private struct Relation: Decodable {
        let type: String
        
        enum CodingKeys: String, CodingKey {
            case type = "rel_type"
        }
    }
}
