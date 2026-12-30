//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the redesign has ready but doesn't show yet. A step that needs a switch adds it in an extension in a file of its own.
enum WitlyRedesign {
    /// The bottom bar with Chats, Ask Witly and You (`WitlyTabs`). Off in every build. A debug build can be started with `WITLY_BAR=1`.
    static let showsBar = isOn("WITLY_BAR")
    
    /// Whether a debug build was started with this variable set to `1`. Never in a release build.
    nonisolated static func isOn(_ variable: String) -> Bool {
        #if DEBUG
        ProcessInfo.witlySetting(variable) == "1"
        #else
        false
        #endif
    }
}
