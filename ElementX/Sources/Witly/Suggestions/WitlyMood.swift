//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

// The shapes that `GET /ai/catalog` (AGChat's `docs/mobile-integration.md`, "Moods") and the stream of replies are about to
// get. The stream's side is still being built, so its names may change: they are written down here and nowhere else.

/// A mood that Witly has reply ideas in. The server sends any number of them, and new ones without a new app.
nonisolated struct WitlyMood: Identifiable, Hashable, Sendable, Decodable {
    let id: String
    let name: String
    let emoji: String
}

/// The moods in the answer of `GET /ai/catalog`, in the order to show them. Any number, also none, as from an older server.
nonisolated struct WitlyMoodList: Equatable, Sendable, Decodable {
    /// The prompt that the replies in a chat come from.
    static let feature = "suggestions/me_wittier"
    
    let moods: [WitlyMood]
    
    private struct Catalog: Decodable {
        struct Prompt: Decodable {
            let feature: String
            let is_default: Bool?
            let moods: [WitlyMood]?
        }
        
        let prompts: [Prompt]
    }
    
    init(from decoder: Decoder) throws {
        let prompts = try Catalog(from: decoder).prompts.filter { $0.feature == Self.feature }
        moods = (prompts.first { $0.is_default == true } ?? prompts.first)?.moods ?? []
    }
}

/// How a reply idea is drawn.
nonisolated enum WitlyReplyShape: String, Sendable {
    case line
    
    /// One that this build doesn't know is drawn as a line.
    init(serverValue: Any?) {
        self = (serverValue as? String).flatMap(Self.init) ?? .line
    }
}

nonisolated extension WitlyMood {
    /// The mood on a reply. It brings its own name and emoji, so one that isn't in the list shows as well.
    init?(serverValue: Any?) {
        guard let object = serverValue as? [String: Any],
              let id = object["id"] as? String, let name = object["name"] as? String, let emoji = object["emoji"] as? String else { return nil }
        self.init(id: id, name: name, emoji: emoji)
    }
}
