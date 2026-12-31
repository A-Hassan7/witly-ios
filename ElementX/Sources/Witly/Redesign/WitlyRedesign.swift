//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the redesign has ready but doesn't show yet. A step that needs a switch adds it in an extension in a file of its own.
enum WitlyRedesign {
    /// The bottom bar with Chats, Ask Witly and You (`WitlyTabs`). Off in the normal app. A debug build can be started with `WITLY_BAR=1`.
    static let showsBar = isOn("WITLY_BAR")
    
    /// Whether it is on in Witly Dev (`WitlyDevSwitches`), or whether a debug build was started with it (`setting(for:)`), which goes first.
    /// Never in a release build of the normal app.
    nonisolated static func isOn(_ variable: String) -> Bool {
        #if DEBUG
        if let setting = setting(for: variable) {
            return setting
        }
        #endif
        #if WITLY_DEV
        return WitlyDevSwitches.atStart.contains(variable)
        #else
        return false
        #endif
    }
    
    #if DEBUG
    /// What a debug build was started with: the variable itself as `1` or `0`, or else `WITLY_REDESIGN` for the whole redesign.
    /// That is as "Everything on" and "Everything off" in Witly Dev, but always without what is held back. Nil without either.
    nonisolated static func setting(for variable: String, read: (String) -> String? = { ProcessInfo.witlySetting($0) }) -> Bool? {
        if let setting = read(variable) {
            return setting == "1"
        }
        guard let part = WitlyDevPart.allCases.first(where: { $0.variables.contains(variable) }), let setting = read("WITLY_REDESIGN") else {
            return nil
        }
        return setting == "1" && !part.isHeldBack
    }
    #endif
}
