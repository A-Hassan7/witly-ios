//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The colour of the clock, and of all else in the status bar, on a page that is the same in light and dark.
///
/// iOS asks the window on top, which is the one for notices. It is there all the time and covers the whole screen, so what a page asks for
/// itself, as with `toolbarColorScheme`, does nothing.
enum WitlyClock {
    private static var pages: Set<ObjectIdentifier> = []
    
    /// Otherwise iOS chooses.
    static var isDark: Bool {
        !pages.isEmpty
    }
    
    /// - Parameter page: something that lives as long as the page. It has to take its wish back before it goes.
    static func setDark(_ isDark: Bool, for page: AnyObject) {
        let wasDark = self.isDark
        if isDark {
            pages.insert(ObjectIdentifier(page))
        } else {
            pages.remove(ObjectIdentifier(page))
        }
        guard self.isDark != wasDark else { return }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.rootViewController?.setNeedsStatusBarAppearanceUpdate()
            }
        }
    }
}

/// What the window for notices shows, in place of a plain `UIHostingController`.
final class WitlyNoticeWindowContent<Content: View>: UIHostingController<Content> {
    override var preferredStatusBarStyle: UIStatusBarStyle {
        WitlyClock.isDark ? .darkContent : super.preferredStatusBarStyle
    }
}

extension ProcessInfo {
    /// UI tests have no status bar, except with `WITLY_CLOCK=1`.
    static var witlyHidesClock: Bool {
        isRunningUITests && witlySetting("WITLY_CLOCK") != "1"
    }
}
