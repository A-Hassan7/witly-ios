//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What can be counted about an idea or a creation. The raw values are the server's.
nonisolated enum WitlyIdeaEvent: String, Codable, CaseIterable, Sendable {
    /// An idea came into view.
    case shown
    /// The user tapped an idea.
    case tapped
    /// What was asked for on this phone is done.
    case made
    /// The user sent it in a chat.
    case sent
    case good
    case notFunny = "not_funny"
    
    var isRating: Bool {
        self == .good || self == .notFunny
    }
}

/// Counts what happens with ideas and creations, to tell whether they are any good. Only numbers: a call has a kind and an
/// event, and never an id, a chat or a word. "Count what happens with an idea" in AGChat's `docs/mobile-integration.md`.
final class WitlyIdeaCounts {
    /// What it counts as. The raw values are the server's.
    nonisolated enum Kind: String, Sendable {
        case meme, image, video
        case popularMeme = "popular_meme"
        case popularGIF = "popular_gif"
        /// A meme that the user put a photo in. Only what was made is one, never an idea.
        case memeWithPerson = "meme_with_person"
    }
    
    /// The events that ideas had. An idea is gone with its round, so this needs no longer memory.
    private var counted: Set<String> = []
    private let send: (Kind, WitlyIdeaEvent) async throws -> Void
    
    /// - Parameter send: does nothing while counting is off.
    init(send: @escaping (Kind, WitlyIdeaEvent) async throws -> Void = { _, _ in }) {
        self.send = send
    }
    
    convenience init(apiClient: AGChatAPIClient) {
        self.init { kind, event in
            _ = try await apiClient.send("/idea-counts", method: "POST", body: ["kind": kind.rawValue, "event": event.rawValue])
        }
    }
    
    /// Adds one. Nothing waits for it, and it is never sent again: the server can't tell a repeat from another one, and a
    /// missing number does less harm than one too many.
    @discardableResult
    func count(_ event: WitlyIdeaEvent, of kind: Kind) -> Task<Void, Never> {
        Task { [send] in try? await send(kind, event) }
    }
    
    /// Ideas that are in view. Each counts once, however often it comes into view.
    func shown(_ ideas: [WitlyIdea]) {
        ideas.forEach { countOnce(.shown, of: $0) }
    }
    
    func tapped(_ idea: WitlyIdea) {
        countOnce(.tapped, of: idea)
    }
    
    /// For a popular meme or GIF, which has no creation that would count it.
    func sent(_ idea: WitlyIdea) {
        countOnce(.sent, of: idea)
    }
    
    private func countOnce(_ event: WitlyIdeaEvent, of idea: WitlyIdea) {
        guard counted.insert("\(event.rawValue) \(idea.id)").inserted else { return }
        count(event, of: idea.format.countedKind)
    }
}

extension WitlyIdea.Format {
    var countedKind: WitlyIdeaCounts.Kind {
        switch self {
        case .meme: .meme
        case .image: .image
        case .video: .video
        case .popularMeme: .popularMeme
        case .popularGIF: .popularGIF
        }
    }
    
    /// What Make is asked for. Nil for one that people know, which is found and not made.
    var kind: WitlyCreationKind? {
        switch self {
        case .meme: .meme
        case .image: .image
        case .video: .video
        case .popularMeme, .popularGIF: nil
        }
    }
    
    /// What to search for its words. Nil for one that is made.
    var popularKind: WitlyKlipyKind? {
        switch self {
        case .popularMeme: .meme
        case .popularGIF: .gif
        case .meme, .image, .video: nil
        }
    }
}

extension WitlyCreation {
    var countedKind: WitlyIdeaCounts.Kind {
        switch kind {
        case .meme: photoIDs?.isEmpty == false ? .memeWithPerson : .meme
        case .image: .image
        case .video: .video
        }
    }
}
