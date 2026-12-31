//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Sending a location, or a live one, from a chat. Witly doesn't offer it for now, whatever the key for maps says.
///
/// `true` alone isn't enough to have it back: the app also doesn't declare that it uses the location in the background, and iOS
/// stops an app that does so without saying it. See PATCHES.md, "no-location".
nonisolated enum WitlyLocationSharing {
    static let isOffered = false
}

nonisolated extension MapTilerConfiguration {
    /// Without its key while a location isn't offered, so that a chat does all it does in an app without one. It doesn't lead to
    /// Element's map either, which asks for the user's location for something that the question of iOS doesn't name.
    var witlyInChats: Self {
        WitlyLocationSharing.isOffered ? self : .init(baseURL: baseURL, apiKey: nil, lightStyleID: lightStyleID, darkStyleID: darkStyleID)
    }
}
