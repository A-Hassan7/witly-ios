//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// A mood that Witly has reply ideas in. The server sends any number of them, and new ones without a new app: AGChat's
/// `docs/mobile-integration.md`, "Moods". `WitlyCatalogPrompt` reads them.
nonisolated struct WitlyMood: Identifiable, Hashable, Sendable, Decodable {
    let id: String
    let name: String
    let emoji: String
}

// The server doesn't send a mood or a shape with a reply yet, so the names of these fields are assumed. They are written down in
// `WitlyAIStreamClient.parse` and here, and nowhere else.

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
