//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated protocol WitlyAskServiceProtocol: Sendable {
    /// Asks a question. The stream ends after the answer and throws a `WitlyAskError` if there is none.
    func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error>
    /// What became of a question that was sent before. This only reads, so it costs no credits however often it is done.
    /// - Parameter history: what was said before it, to send it once more if the server never got it and it was asked a moment ago. Nil for
    /// only looking, when the user isn't there to see it.
    func answer(to question: WitlyKeptQuestion, history: [WitlyAskTurn]?) -> AsyncThrowingStream<WitlyAskEvent, Error>
}

nonisolated extension WitlyAskServiceProtocol {
    func answer(to question: WitlyKeptQuestion, history: [WitlyAskTurn]?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { $0.finish(throwing: WitlyAskError.failed) }
    }
}

/// `POST /ask`, then the answer over `GET /ai/stream/{stream_key}`, and `GET /ask/questions/{question_id}` for what became of a question
/// when there is no stream ("An answer that was missed" in AGChat's `docs/mobile-integration.md`).
nonisolated struct WitlyAskService: WitlyAskServiceProtocol {
    /// What is sent for a question.
    fileprivate struct Question {
        let text: String
        let ids: WitlyAskIDs
        let roomID: String?
        let history: [WitlyAskTurn]
        var area: WitlyArea?
    }
    
    /// Without `networkConnectionLost`, unlike `isWitlyOffline`: the question may have been taken by then.
    private static let offlineCodes: Set<URLError.Code> = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff]
    
    private let apiClient: AGChatAPIClient
    private let streamClient: WitlyAIStreamClient
    private let patience: WitlyAskPatience
    
    init(apiClient: AGChatAPIClient, streamClient: WitlyAIStreamClient = WitlyAIStreamClient(), patience: WitlyAskPatience = .init()) {
        self.apiClient = apiClient
        self.streamClient = streamClient
        self.patience = patience
    }
    
    func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        stream { continuation in
            let askedAt = patience.now()
            let request = try await send(.init(text: question, ids: ids, roomID: roomID, history: history, area: area), isKnown: false, into: continuation)
            continuation.yield(.taken(request))
            guard try await !readAnswer(to: request, into: continuation) else { return }
            // An older server doesn't know the question by this ID.
            guard request.isQuestion(ids.questionID) else { throw WitlyAskError.failed }
            try await findAnswer(to: ids.questionID, askedAt: askedAt, sendingAgain: nil, into: continuation)
        }
    }
    
    func answer(to question: WitlyKeptQuestion, history: [WitlyAskTurn]?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        stream { continuation in
            if let request = question.request, try await readAnswer(to: request, into: continuation) {
                return
            }
            guard let questionID = question.questionID, question.request?.isQuestion(questionID) != false else { throw WitlyAskError.failed }
            let again = history.map { history in
                Question(text: question.question, ids: .init(conversationID: question.conversationID, questionID: questionID),
                         roomID: question.roomID, history: history)
            }
            try await findAnswer(to: questionID, askedAt: question.askedAt, lastSentAt: question.lastSentAt, sendingAgain: again, into: continuation)
        }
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
    
    /// Sends a question until the server says what it does with it. When its answer to that is lost, the question may have been taken, so
    /// the same one is sent again: the server then returns its first answer, and neither asks nor charges twice.
    /// - Parameter isKnown: it was sent before, so it may have been taken already.
    private func send(_ question: Question, isKnown: Bool,
                      into continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws -> WitlyAskRequest {
        let startedAt = patience.now()
        var mayBeTaken = isKnown
        var retry = 0
        while true {
            let waited = patience.now().timeIntervalSince(startedAt)
            do {
                var request = try await apiClient.postQuestion(question)
                request.askedAt -= waited
                return request
            } catch let error as URLError where error.code != .cancelled {
                guard mayBeTaken || !Self.offlineCodes.contains(error.code) else { throw WitlyAskError.offline }
                guard waited < WitlyAskPatience.lifetime else { throw WitlyAskError.undecided }
            } catch let error as AGChatAPIError where error.isWithoutAnswer {
                guard waited < WitlyAskPatience.lifetime else { throw WitlyAskError.undecided }
            } catch let error as AGChatAPIError where error.isServerFailure {
                guard waited < WitlyAskPatience.arrivalLimit else { throw WitlyAskError.undecided }
            } catch let error as AGChatAPIError where mayBeTaken && [429, 503].contains(error.status) {
                // The first one may still be on its way to being taken, and counts as another question until it is.
                guard waited < WitlyAskPatience.arrivalLimit else { throw error }
            }
            WitlyLog.info("ask: no answer to the question itself, sending the same one again")
            mayBeTaken = true
            let isEarly = try await patience.wait(patience.delay(beforeRetry: retry))
            retry = isEarly ? 0 : retry + 1
            continuation.yield(.sentAgain(at: patience.now()))
        }
    }
    
    /// Asks what became of a question, and reads its answer if it is still being made.
    /// - Parameter lastSentAt: when it was sent once more, if it was. It can still arrive for a while after that.
    private func findAnswer(to questionID: String, askedAt: Date, lastSentAt: Date? = nil, sendingAgain question: Question?,
                            into continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws {
        // One from a while ago isn't sent again: the user doesn't expect it to cost credits any more.
        let question = patience.isOver(askedAt: askedAt) ? nil : question
        while true {
            var request: WitlyAskRequest
            if let status = try await status(of: questionID, sentAt: lastSentAt ?? askedAt, waitsForArrival: question == nil) {
                switch status.state {
                case .answered:
                    continuation.yield(.saved(orElse: .failed))
                    return
                case .failed:
                    // In rare cases the answer was saved before it failed.
                    continuation.yield(.saved(orElse: .init(code: status.error?.code)))
                    return
                case .answering:
                    request = .init(streamKey: status.streamKey, requestID: status.requestID, askedAt: patience.now())
                }
            } else if let question {
                continuation.yield(.sentAgain(at: patience.now()))
                request = try await send(question, isKnown: true, into: continuation)
            } else {
                continuation.yield(.unknown)
                return
            }
            continuation.yield(.taken(request))
            if try await readAnswer(to: request, into: continuation) {
                return
            }
            _ = try await patience.wait(WitlyAskPatience.longestDelay)
        }
    }
    
    /// Nil if the server doesn't know the question.
    /// - Parameter waitsForArrival: one that was just sent can still arrive.
    private func status(of questionID: String, sentAt: Date, waitsForArrival: Bool) async throws -> WitlyAskQuestionStatus? {
        let startedAt = patience.now()
        var retry = 0
        while true {
            do {
                return try await apiClient.questionStatus(id: questionID)
            } catch let error as AGChatAPIError where error.status == 404 {
                guard waitsForArrival, patience.canStillArrive(sentAt: sentAt) else { return nil }
            } catch {
                guard !(error is CancellationError), patience.now().timeIntervalSince(startedAt) < WitlyAskPatience.lifetime else { throw WitlyAskError.undecided }
            }
            let isEarly = try await patience.wait(patience.delay(beforeRetry: retry))
            retry = isEarly ? 0 : retry + 1
        }
    }
    
    /// False once the stream has nothing more, without an answer.
    ///
    /// The answer is still made when the connection is lost, and iOS closes it when the app is in the background for a while.
    /// So the stream is opened again for as long as the server can have the answer, which sends every event from the start.
    private func readAnswer(to request: WitlyAskRequest, into continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation) async throws -> Bool {
        var retry = 0
        while !patience.isOver(askedAt: request.askedAt) {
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
                        return true
                    }
                    continuation.yield(event)
                }
            } catch let error as URLError {
                WitlyLog.info("ask: stream interrupted (\(error.code.rawValue)), opening it again")
            } catch let error as WitlyAIStreamError {
                // The server doesn't know the question, or keeps nothing of it any more.
                guard error.status != 404, !(error.isSilence && !hasEvents && patience.isAnswerDue(request)) else { return false }
                WitlyLog.info("ask: stream without an answer, opening it again")
            }
            if patience.now().timeIntervalSince(openedAt) > 30 {
                retry = 0
            }
            let isEarly = try await patience.wait(patience.delay(beforeRetry: retry))
            retry = isEarly ? 0 : retry + 1
        }
        return false
    }
    
    private static func askError(for error: Error) -> WitlyAskError {
        if let error = error as? WitlyAskError {
            return error
        }
        let error = error as? AGChatAPIError
        guard error?.isConversationEnded != true else { return .ended }
        return switch error?.status {
        case 402: error?.helpLimit.map(WitlyAskError.helpLimit) ?? .outOfCredits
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
    
    /// Whether the server knows the question by the ID that the app gave it. It then saves the answer with its conversation.
    func isQuestion(_ questionID: String) -> Bool {
        requestID?.lowercased() == questionID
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

/// What became of a question. It never holds the answer.
nonisolated struct WitlyAskQuestionStatus: Sendable, Decodable {
    enum State: String, Sendable, Decodable {
        case answering, answered, failed
    }
    
    struct Failure: Sendable, Decodable {
        let code: String
    }
    
    let requestID: String
    let streamKey: String
    let state: State
    let error: Failure?
    
    enum CodingKeys: String, CodingKey {
        case error
        case requestID = "request_id"
        case streamKey = "stream_key"
        case state = "status"
    }
}

private nonisolated extension AGChatAPIError {
    /// A timeout, or something that was no answer.
    var isWithoutAnswer: Bool {
        status == -1
    }
    
    /// It doesn't say what was done by then. 503 is the server's own word for "not now".
    var isServerFailure: Bool {
        (500...599).contains(status) && status != 503
    }
}

private nonisolated extension AGChatAPIClient {
    func postQuestion(_ question: WitlyAskService.Question) async throws -> WitlyAskRequest {
        var body: [String: Any] = ["question": question.text, "history": question.history.map(\.jsonObject),
                                   "conversation_id": question.ids.conversationID, "question_id": question.ids.questionID]
        if let roomID = question.roomID {
            body["room_id"] = roomID
        }
        if let area = question.area {
            body["area"] = area.jsonObject
        }
        return try await request("/ask", method: "POST", body: body)
    }
    
    func questionStatus(id: String) async throws -> WitlyAskQuestionStatus {
        try await request("/ask/questions/\(id)", method: "GET")
    }
}
