//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated protocol WitlyAskServiceProtocol: Sendable {
    /// Asks a question. The stream ends after the answer and throws a `WitlyAskError` if there is none.
    func ask(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error>
    /// The answer to a question that was taken before. This only reads, so it costs no credits however often it is done.
    func answer(to request: WitlyAskRequest) -> AsyncThrowingStream<WitlyAskEvent, Error>
}

nonisolated extension WitlyAskServiceProtocol {
    func answer(to request: WitlyAskRequest) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { $0.finish(throwing: WitlyAskError.failed) }
    }
}

/// `POST /ask`, then the answer over `GET /ai/stream/{stream_key}` (docs/witly/ask-witly.md in AGChat).
nonisolated struct WitlyAskService: WitlyAskServiceProtocol {
    /// Without `networkConnectionLost`, unlike `isWitlyOffline`: the question may have been taken by then, and asking it again
    /// would cost credits twice.
    private static let offlineCodes: Set<URLError.Code> = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff]
    
    private let apiClient: AGChatAPIClient
    private let streamClient: WitlyAIStreamClient
    private let patience: WitlyAskPatience
    
    init(apiClient: AGChatAPIClient, streamClient: WitlyAIStreamClient = WitlyAIStreamClient(), patience: WitlyAskPatience = .init()) {
        self.apiClient = apiClient
        self.streamClient = streamClient
        self.patience = patience
    }
    
    func ask(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        stream { continuation in
            let request: WitlyAskRequest
            do {
                request = try await apiClient.postQuestion(question, roomID: roomID, history: history, area: area)
            } catch let error as URLError where Self.offlineCodes.contains(error.code) {
                // Only here: once the question was taken, asking it again costs credits again.
                throw WitlyAskError.offline
            }
            continuation.yield(.taken(request))
            try await readAnswer(to: request, into: continuation)
        }
    }
    
    func answer(to request: WitlyAskRequest) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        stream { try await readAnswer(to: request, into: $0) }
    }
    
    // MARK: - Private
    
    private func stream(_ run: @escaping @Sendable (AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws -> Void)
        -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(continuation)
                    continuation.finish()
                } catch {
                    WitlyLog.warning("ask: failed: \(type(of: error))")
                    continuation.finish(throwing: Self.askError(for: error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
    
    /// The answer is still made when the connection is lost, and iOS closes it when the app is in the background for a while.
    /// So the stream is opened again for as long as the server can have the answer, which sends every event from the start.
    private func readAnswer(to request: WitlyAskRequest, into continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws {
        var retry = 0
        while !patience.isOver(request) {
            let openedAt = patience.now()
            var hasEvents = false
            do {
                for try await rawEvent in streamClient.rawEvents(streamKey: request.streamKey, idleTimeout: patience.silence(for: request),
                                                                 tellsSilence: true) {
                    hasEvents = true
                    guard let event = try WitlyAskEvent(rawEvent) else { continue }
                    if case .answer(var answer) = event {
                        answer.requestID = request.requestID
                        continuation.yield(.answer(answer))
                        return
                    }
                    continuation.yield(event)
                }
            } catch let error as URLError {
                WitlyLog.info("ask: stream interrupted (\(error.code.rawValue)), opening it again")
            } catch let error as WitlyAIStreamError {
                // The server doesn't know the question, or keeps nothing of it any more.
                guard error.status != 404, !(error.isSilence && !hasEvents && patience.isAnswerDue(request)) else { throw WitlyAskError.failed }
                WitlyLog.info("ask: stream without an answer, opening it again")
            }
            if patience.now().timeIntervalSince(openedAt) > 30 {
                retry = 0
            }
            let isEarly = try await patience.wait(patience.delay(beforeRetry: retry))
            retry = isEarly ? 0 : retry + 1
        }
        throw WitlyAskError.failed
    }
    
    private static func askError(for error: Error) -> WitlyAskError {
        if let error = error as? WitlyAskError {
            return error
        }
        let error = error as? AGChatAPIError
        guard error?.isConversationEnded != true else { return .ended }
        return switch error?.status {
        case 402: .outOfCredits
        case 429: .busy
        case 503: .unavailable
        default: .failed
        }
    }
}

/// A question that was taken.
nonisolated struct WitlyAskRequest: Equatable, Sendable, Codable, CustomStringConvertible {
    /// Of the stream that will bring the answer. Never logged.
    let streamKey: String
    var requestID: String?
    /// The server doesn't send it.
    var askedAt = Date.now
    
    enum CodingKeys: String, CodingKey {
        case streamKey = "stream_key"
        case requestID = "request_id"
        case askedAt = "asked_at"
    }
    
    /// Never the key.
    var description: String {
        "WitlyAskRequest(redacted)"
    }
    
    init(streamKey: String, requestID: String? = nil, askedAt: Date = .now) {
        self.streamKey = streamKey
        self.requestID = requestID
        self.askedAt = askedAt
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        streamKey = try container.decode(String.self, forKey: .streamKey)
        requestID = try container.decodeIfPresent(String.self, forKey: .requestID)
        askedAt = try container.decodeIfPresent(Date.self, forKey: .askedAt) ?? .now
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
