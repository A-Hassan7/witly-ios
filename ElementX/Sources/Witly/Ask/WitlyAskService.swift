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
                    let streamKey = try await apiClient.postQuestion(question, roomID: roomID, history: history, area: area)
                    try await readAnswer(streamKey: streamKey, into: continuation)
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
    private func readAnswer(streamKey: String, into continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws {
        for connection in 1...Self.maxConnections {
            do {
                for try await rawEvent in streamClient.rawEvents(streamKey: streamKey, idleTimeout: Self.idleTimeout) {
                    guard let event = try WitlyAskEvent(rawEvent) else { continue }
                    continuation.yield(event)
                    if case .answer = event {
                        return
                    }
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

nonisolated extension AGChatAPIClient {
    private struct AskResponse: Decodable {
        let streamKey: String
        
        enum CodingKeys: String, CodingKey {
            case streamKey = "stream_key"
        }
    }
    
    /// Returns the key of the stream that will bring the answer.
    func postQuestion(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) async throws -> String {
        var body: [String: Any] = ["question": question, "history": history.map(\.jsonObject)]
        if let roomID {
            body["room_id"] = roomID
        }
        if let area {
            body["area"] = area.jsonObject
        }
        let response: AskResponse = try await request("/ask", method: "POST", body: body)
        return response.streamKey
    }
}
