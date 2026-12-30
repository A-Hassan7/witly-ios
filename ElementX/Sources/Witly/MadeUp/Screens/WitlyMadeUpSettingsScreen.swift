//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The app with settings open.
final class WitlyMadeUpSettingsScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "settings"
    }
    
    override var route: AppRoute? {
        .settings
    }
}
#endif
