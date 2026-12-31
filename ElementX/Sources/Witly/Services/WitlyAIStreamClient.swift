//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// One event parsed from the `GET /ai/stream/{stream_key}` SSE relay. Mirrors the backend's
/// `ai/stream.py` payloads (`{"event": ..., "data": {...}}`) and `ai_worker.py`'s publish calls 1:1.
nonisolated enum WitlyAIStreamEvent: Sendable {
    case suggestion(WitlySuggestion)
    /// A card in a format that this build doesn't know.
    case skippedSuggestion(format: String)
    case done(total: Int, tokensUsed: Int)
    /// A structured failure reported by the backend itself (not a transport error).
    case serverError(code: String, message: String)
}

/// One event as it came over the stream.
nonisolated struct WitlyAIRawStreamEvent: Sendable {
    let name: String
    let data: Data
    
    var isLast: Bool {
        name == "done" || name == "error"
    }
}

nonisolated struct WitlyAIStreamError: Error, Sendable {
    let message: String
    /// What the server answered instead of the stream.
    var status: Int?
    /// The stream was open, and nothing came for as long as it may stay silent.
    var isSilence = false
}

/// Reads the AGChat AI Server-Sent-Events relay (`GET /ai/stream/{stream_key}`).
///
/// That endpoint is intentionally **unauthenticated** (the `stream_key` UUID is itself the
/// capability token, since `EventSource`-style clients can't attach an `Authorization` header — see
/// `docs/project/BACKEND_CONTEXT.md` §7.1), so this client sends no bearer token and doesn't go
/// through `AGChatAPIClient.request(_:)`.
///
/// Line format is exactly two header lines per event (`event: <name>` / `data: <json>`) separated by
/// a blank line, per `app/ai/stream.py`'s `subscribe_sse`.
nonisolated struct WitlyAIStreamClient: Sendable {
    private let urlSession: URLSession
    
    init(urlSession: URLSession = .witly) {
        self.urlSession = urlSession
    }
    
    /// Streams events for `streamKey` until a `done`/`serverError` event, the connection closes, or
    /// the surrounding `Task` is cancelled. Never throws for a *server-reported* failure (that's
    /// delivered as `.serverError`) — the stream only throws on genuine transport failures, so
    /// callers can distinguish "Witly said no" from "the network/request itself failed".
    func stream(streamKey: String) -> AsyncThrowingStream<WitlyAIStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in rawEvents(streamKey: streamKey) {
                        guard let parsed = Self.parse(event) else { continue }
                        continuation.yield(parsed)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
    
    /// The same stream with each event's payload left as it came, for features with events of their own.
    /// Ends after `done` or `error`. The server keeps the events for 5 minutes and always sends them from
    /// the start, so a dropped connection can be picked up again with the same key.
    /// - Parameters:
    ///   - idleTimeout: how long the connection may stay silent.
    ///   - tellsSilence: throws `isSilence` when an open stream stayed silent, instead of the timeout that a bad connection
    ///     gives as well.
    func rawEvents(streamKey: String, idleTimeout: TimeInterval = 60, tellsSilence: Bool = false) -> AsyncThrowingStream<WitlyAIRawStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var isOpen = false
                do {
                    let url = URL(string: "\(WitlyConfig.apiBase)/ai/stream/\(streamKey)")!
                    var request = URLRequest(url: url)
                    request.timeoutInterval = idleTimeout
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    // The key alone gives access to the result, so it is never logged.
                    WitlyLog.verbose("stream: opening")
                    
                    let (bytes, response) = try await urlSession.bytes(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode
                    guard let status, (200..<300).contains(status) else {
                        WitlyLog.warning("stream: failed to open")
                        continuation.finish(throwing: WitlyAIStreamError(message: "Couldn't open the stream.", status: status))
                        return
                    }
                    isOpen = true
                    
                    var pendingEventName: String?
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        
                        if let name = line.dropPrefix("event:") {
                            pendingEventName = name.trimmingCharacters(in: .whitespaces)
                        } else if let data = line.dropPrefix("data:") {
                            let json = data.trimmingCharacters(in: .whitespaces)
                            let event = WitlyAIRawStreamEvent(name: pendingEventName ?? "message", data: Data(json.utf8))
                            pendingEventName = nil
                            continuation.yield(event)
                            if event.isLast {
                                continuation.finish()
                                return
                            }
                        }
                    }
                    // The connection closed without a done/error event (e.g. the 5-minute relay TTL
                    // elapsed) — treat as a soft completion rather than an error.
                    WitlyLog.verbose("stream: closed")
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let error as URLError where error.code == .timedOut && isOpen && tellsSilence {
                    continuation.finish(throwing: WitlyAIStreamError(message: "The stream stayed silent.", isSilence: true))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
    
    static func parse(_ event: WitlyAIRawStreamEvent) -> WitlyAIStreamEvent? {
        guard let object = try? JSONSerialization.jsonObject(with: event.data) as? [String: Any] else {
            return nil
        }
        
        switch event.name {
        case "suggestion":
            // An older server sends no format, and only text. Checked first, as other formats may have no text.
            if let format = object["format"] as? String, WitlySuggestionFormat(rawValue: format) == nil {
                return .skippedSuggestion(format: format)
            }
            guard let index = object["index"] as? Int, let text = object["text"] as? String else {
                return nil
            }
            let expiresAt = (object["expires_at"] as? String).flatMap { try? Date($0, strategy: .iso8601) }
            return .suggestion(.init(id: object["id"] as? String ?? "\(index)", text: text, tone: object["tone"] as? String, expiresAt: expiresAt,
                                     mood: WitlyMood(serverValue: object["mood"]), shape: WitlyReplyShape(serverValue: object["shape"])))
        case "done":
            let total = object["total"] as? Int ?? 0
            let tokensUsed = object["tokens_used"] as? Int ?? 0
            return .done(total: total, tokensUsed: tokensUsed)
        case "error":
            let code = object["code"] as? String ?? "unknown_error"
            let message = object["message"] as? String ?? "Something went wrong."
            return .serverError(code: code, message: message)
        default:
            return nil
        }
    }
}

private extension String {
    /// Returns the remainder of the string after `prefix` if present, else `nil`. Used instead of
    /// `hasPrefix`+`dropFirst` at each call site above.
    ///
    /// Marked `nonisolated` because plain extension methods otherwise inherit this module's default
    /// `MainActor` isolation (Xcode 27/Swift 6.4 — see `PATCHES.md` seams #4/#5 for the same issue
    /// elsewhere) — this one's called from `stream(streamKey:)`'s background `Task`.
    nonisolated func dropPrefix(_ prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}
