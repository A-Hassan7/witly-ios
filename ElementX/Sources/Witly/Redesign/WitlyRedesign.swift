//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the redesign has ready but doesn't show yet.
enum WitlyRedesign {
    /// The bottom bar with Chats, Ask Witly and You. Off in every build. A debug build can be started with `WITLY_BAR=1`.
    static let showsBar: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.environment["WITLY_BAR"] == "1"
        #else
        false
        #endif
    }()
}
