//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Whether the buttons of Element's `FullscreenDialog` scroll with the rest. Where all of it fits this looks the same, as they stand at the
/// lower edge either way. Where it doesn't, buttons that stay in place stopped the app for good on an iPhone SE with iOS 27.3, after one slow pull
/// at the sheet. Why isn't known.
///
/// It goes by the text size and the iPhone and not by what fits: the page before a log-out also stopped where nothing seemed to scroll, and with
/// another layout in the middle of typing a text field loses the keyboard.
nonisolated enum WitlyDialogButtons {
    static func scroll(at size: DynamicTypeSize, isSmallPhone: Bool) -> Bool {
        // On a larger iPhone the button stays above the keyboard at the usual sizes.
        size >= .xLarge || isSmallPhone
    }
    
    /// With large text a small iPhone has no room to spare above the icon.
    static func topPadding(_ usual: CGFloat, at size: DynamicTypeSize, isSmallPhone: Bool) -> CGFloat {
        isSmallPhone && size >= .xLarge ? max(0, usual - 24) : usual
    }
    
    /// Such as the SE, however it is held. The next larger one is 812 high.
    static func isSmallPhone(_ screen: CGSize, isPhone: Bool) -> Bool {
        isPhone && max(screen.width, screen.height) <= 667
    }
    
    @MainActor static let isOnSmallPhone = isSmallPhone(UIScreen.main.bounds.size, isPhone: UIDevice.current.userInterfaceIdiom == .phone)
}
