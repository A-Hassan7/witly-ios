//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Which of the other apps the made-up phone has.
extension WitlyMadeUp {
    /// All three. `WITLY_APPS=none` is a phone without them, and `WITLY_APPS=whatsapp,slack` one with these two.
    static var appOpener: WitlyAppOpener {
        guard let names = ProcessInfo.witlySetting("WITLY_APPS") else { return appOpener(installed: Set(WitlyPlatformIdentity.selectable)) }
        return appOpener(installed: Set(names.split(separator: ",").compactMap { WitlyPlatformIdentity(rawValue: String($0)) }))
    }
    
    /// Opens the iPhone's Settings instead, so that a tap can be seen to leave Witly.
    static func appOpener(installed: Set<WitlyPlatformIdentity>) -> WitlyAppOpener {
        .init { installed.contains($0.platform) } open: { _ in
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return false }
            return await UIApplication.shared.open(url)
        }
    }
}
#endif
