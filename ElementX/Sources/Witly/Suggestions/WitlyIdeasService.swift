//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// An idea for a picture joke that fits the chat. It is words only: nothing has been made yet. Its words are never logged.
nonisolated struct WitlyIdea: Identifiable, Equatable, Sendable {
    /// Ideas in any other format are skipped.
    enum Format: String, Sendable {
        case meme
        case image
        case video
        /// One that people know, to be found at KLIPY. It is never made.
        case popularMeme = "popular_meme"
        case popularGIF = "popular_gif"
    }
    
    /// All the words have to fit on the sticker. An idea with more isn't shown, as they are never cut.
    static let maxLength = 70
    
    /// The idea on our server, which keeps it until `expiresAt`.
    let id: String
    let format: Format
    var emoji: String?
    /// The exact words in a meme, what an image or video shows, and what to search for a popular one.
    let words: String
    var expiresAt: Date?
    /// What is to be seen, in full, as Witly describes it to the model that makes it.
    var scene: String?
    /// Which one of its round it is, from 0. Its sticker beside the idea card has its colour by this, and keeps it when another one goes.
    var place = 0
    /// Witly looked for it because the Make sheet was opened without one. Other replies in its round don't take it away.
    var isAsked = false
    
    /// What the Make sheet says for it. A meme has its words besides.
    var prompt: String {
        scene ?? (format == .meme ? "" : words)
    }
    
    var lettering: String {
        format == .meme ? words : ""
    }
    
    func hasEnded(at date: Date) -> Bool {
        expiresAt.map { $0 <= date } ?? false
    }
}

extension WitlyIdea {
    private nonisolated struct Payload: Decodable {
        let id: String
        let format: String
        let emoji: String?
        let scene: String?
        let short_description: String?
        let lettering: String?
        let search: String?
        let expires_at: String?
    }
    
    /// Nil for an idea that this build can't show.
    nonisolated init?(_ event: WitlyAIRawStreamEvent) {
        guard event.name == "suggestion", let payload = try? JSONDecoder().decode(Payload.self, from: event.data) else { return nil }
        guard let format = Format(rawValue: payload.format) else {
            WitlyLog.info("ideas: skipped one with the format \(payload.format)")
            return nil
        }
        let words = switch format {
        case .meme: payload.lettering ?? ""
        case .image, .video: payload.short_description ?? payload.scene ?? ""
        case .popularMeme, .popularGIF: payload.search ?? ""
        }
        guard !words.isEmpty, words.count <= Self.maxLength else {
            WitlyLog.warning("ideas: skipped a \(format) with \(words.count) characters")
            return nil
        }
        self.init(id: payload.id, format: format, emoji: payload.emoji, words: words,
                  expiresAt: payload.expires_at.flatMap { try? Date($0, strategy: .iso8601) }, scene: payload.scene)
    }
}

/// Asks for ideas beside a round of suggested replies. "Ideas for memes, images and videos" in AGChat's `docs/mobile-integration.md`.
nonisolated struct WitlyIdeasService: Sendable {
    /// The server says nothing until it has looked, which it only begins once the replies are done. It gives up after this long.
    private static let idleTimeout: TimeInterval = 300
    
    private let apiClient: AGChatAPIClient
    private let streamClient: WitlyAIStreamClient
    
    init(apiClient: AGChatAPIClient, streamClient: WitlyAIStreamClient) {
        self.apiClient = apiClient
        self.streamClient = streamClient
    }
    
    /// The ideas as they come, the best first. Usually there are none, also because Witly doesn't look every time.
    /// - Parameters:
    ///   - repliesID: the `request_id` of the replies.
    ///   - isRefresh: the user asked for new suggestions, so it doesn't matter when Witly last looked.
    func ideas(besideReplies repliesID: String, isRefresh: Bool) -> AsyncThrowingStream<WitlyIdea, Error> {
        ideas { try await $0.postIdeas(repliesID: repliesID, isRefresh: isRefresh) }
    }
    
    /// The same for the Make sheet, which was opened for this kind. One at most, and of that kind.
    func ideas(for kind: WitlyCreationKind, in roomID: String) -> AsyncThrowingStream<WitlyIdea, Error> {
        ideas { try await $0.postIdeas(roomID: roomID, kind: kind) }
    }
    
    /// Throws when the look failed or its connection closed before Witly had said everything.
    /// - Parameter ask: gives the key of the stream, or nil when Witly doesn't look now.
    private func ideas(ask: @escaping @Sendable (AGChatAPIClient) async throws -> String?) -> AsyncThrowingStream<WitlyIdea, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if let streamKey = try await ask(apiClient) {
                        var isDone = false
                        for try await event in streamClient.rawEvents(streamKey: streamKey, idleTimeout: Self.idleTimeout) {
                            isDone = event.name == "done"
                            guard let idea = WitlyIdea(event) else { continue }
                            continuation.yield(idea)
                        }
                        guard isDone else { throw WitlyAIStreamError(message: "Witly couldn't look for ideas.") }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
