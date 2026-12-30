//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the redesign has ready but doesn't show yet. A step that needs a switch adds it in an extension in a file of its own.
enum WitlyRedesign {
    /// The bottom bar with Chats, Ask Witly and You (`WitlyTabs`). Off in the normal app. A debug build can be started with `WITLY_BAR=1`.
    static let showsBar = isOn("WITLY_BAR")
    
    /// Whether a debug build was started with this variable set to `1`, or whether it is on in Witly Dev (`WitlyDevSwitches`).
    /// Never in a release build of the normal app.
    nonisolated static func isOn(_ variable: String) -> Bool {
        #if DEBUG
        if let setting = ProcessInfo.witlySetting(variable) {
            return setting == "1"
        }
        #endif
        #if WITLY_DEV
        return WitlyDevSwitches.atStart.contains(variable)
        #else
        return false
        #endif
    }
}
