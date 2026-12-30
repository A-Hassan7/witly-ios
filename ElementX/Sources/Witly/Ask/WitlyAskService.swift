//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated protocol WitlyAskServiceProtocol: Sendable {
    /// Asks a question. The stream ends after the answer and throws a `WitlyAskError` if there is none.
    func ask(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error>
}

/// `POST /ask`, then the answer over `GET /ai/stream/{stream_key}` (docs/witly/ask-witly.md in AGChat).
nonisolated struct WitlyAskService: WitlyAskServiceProtocol {
    /// An answer may take 150 seconds, during which the stream can be silent.
    private static let idleTimeout: TimeInterval = 170
    private static let maxConnections = 4
    /// Without `networkConnectionLost`, unlike `isWitlyOffline`: the question may have been taken by then, and asking it again
    /// would cost credits twice.
    private static let offlineCodes: Set<URLError.Code> = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff]
    
    private let apiClient: AGChatAPIClient
    private let streamClient: WitlyAIStreamClient
    private let reconnectDelay: Duration
    
    init(apiClient: AGChatAPIClient, streamClient: WitlyAIStreamClient = WitlyAIStreamClient(), reconnectDelay: Duration = .seconds(1)) {
        self.apiClient = apiClient
        self.streamClient = streamClient
        self.reconnectDelay = reconnectDelay
    }
    
    func ask(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request: WitlyAskRequest
                    do {
                        request = try await apiClient.postQuestion(question, roomID: roomID, history: history, area: area)
                    } catch let error as URLError where Self.offlineCodes.contains(error.code) {
                        // Only here: once the question was taken, asking it again costs credits again.
                        throw WitlyAskError.offline
                    }
                    try await readAnswer(to: request, into: continuation)
                    continuation.finish()
                } catch {
                    WitlyLog.warning("ask: failed: \(type(of: error))")
                    continuation.finish(throwing: Self.askError(for: error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
    
    // MARK: - Private
    
    /// iOS closes the connection when the app is in the background for a while. The answer is still made then,
    /// so the stream is opened again, which sends every event from the start.
    private func readAnswer(to request: WitlyAskRequest, into continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws {
        for connection in 1...Self.maxConnections {
            do {
                for try await rawEvent in streamClient.rawEvents(streamKey: request.streamKey, idleTimeout: Self.idleTimeout) {
                    guard let event = try WitlyAskEvent(rawEvent) else { continue }
                    if case .answer(var answer) = event {
                        answer.requestID = request.requestID
                        continuation.yield(.answer(answer))
                        return
                    }
                    continuation.yield(event)
                }
            } catch let error as URLError where connection < Self.maxConnections {
                WitlyLog.info("ask: stream interrupted (\(error.code.rawValue)), opening it again")
            }
            try await Task.sleep(for: reconnectDelay)
        }
        throw WitlyAskError.failed
    }
    
    private static func askError(for error: Error) -> WitlyAskError {
        if let error = error as? WitlyAskError {
            return error
        }
        return switch (error as? AGChatAPIError)?.status {
        case 402: .outOfCredits
        case 429: .busy
        case 503: .unavailable
        default: .failed
        }
    }
}

/// A question that was taken.
nonisolated struct WitlyAskRequest: Sendable, Decodable {
    /// Of the stream that will bring the answer. Never logged.
    let streamKey: String
    var requestID: String?
    
    enum CodingKeys: String, CodingKey {
        case streamKey = "stream_key"
        case requestID = "request_id"
    }
}

nonisolated extension AGChatAPIClient {
    func postQuestion(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) async throws -> WitlyAskRequest {
        var body: [String: Any] = ["question": question, "history": history.map(\.jsonObject)]
        if let roomID {
            body["room_id"] = roomID
        }
        if let area {
            body["area"] = area.jsonObject
        }
        return try await request("/ask", method: "POST", body: body)
    }
}
