//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The switches that testers have in Witly Dev.
final class WitlyMadeUpDevSwitchesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "devSwitches"
    }
    
    override var view: AnyView {
        let defaults = UserDefaults(suiteName: "witly-made-up-dev-switches") ?? .standard
        return AnyView(WitlyDevSwitchesScreen(switches: .init(defaults: defaults, bundleID: "uk.agchat.witly.dev")))
    }
}
#endif
