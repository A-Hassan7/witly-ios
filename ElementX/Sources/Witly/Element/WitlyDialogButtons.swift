//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Where the buttons of Element's `FullscreenDialog` are. Where all of a page fits, buttons that scroll look the same, as they stand at the lower
/// edge either way. Buttons that stay in place stopped the app for good on an iPhone SE with iOS 27.3, after one slow pull that started on them: it
/// pulled the sheet itself up (`witlyTakesPulls`). So on a small iPhone those that stay take the pull.
///
/// It goes by the page, the text size and the iPhone and not by what fits: the page before a log-out also stopped where nothing seemed to scroll,
/// and with another layout in the middle of typing a text field loses the keyboard.
nonisolated enum WitlyDialogButtons {
    /// They scroll at every text size, on every iPhone. For a page with two text fields, which then moves to the one in use.
    case scroll
    /// They scroll with large text. Otherwise they stay in place, above the keyboard.
    case scrollWithLargeText
    /// On an iPhone as small as the SE they scroll at every text size. Not for a page with a text field.
    case scrollOnSmallPhone
    /// As in Element's app, where they scroll from the first accessibility size on.
    case stay
    
    func scroll(at size: DynamicTypeSize, isSmallPhone: Bool) -> Bool {
        switch self {
        case .scroll: true
        case .scrollWithLargeText: size >= .xLarge
        case .scrollOnSmallPhone: size >= .xLarge || isSmallPhone
        case .stay: false
        }
    }
    
    /// Whether buttons that stay in place take a pull, so that it doesn't pull at the sheet. The same for as long as a page is there, or a text
    /// field in it would lose the keyboard. The lock page is never a sheet.
    func takePulls(isSmallPhone: Bool) -> Bool {
        isSmallPhone && self != .stay
    }
    
    /// With large text a small iPhone has no room to spare above the icon.
    static func topPadding(_ usual: CGFloat, at size: DynamicTypeSize, isSmallPhone: Bool) -> CGFloat {
        isSmallPhone && size >= .xLarge ? max(0, usual - 24) : usual
    }
    
    /// Such as the SE, however it is held. A larger one with Display Zoom doesn't count, though it can be as low as 693 and narrower than an SE.
    /// Nobody has tried yet whether the app stops there.
    static func isSmallPhone(_ screen: CGSize, isPhone: Bool) -> Bool {
        isPhone && max(screen.width, screen.height) <= 667
    }
    
    @MainActor static let isOnSmallPhone = isSmallPhone(UIScreen.main.bounds.size, isPhone: UIDevice.current.userInterfaceIdiom == .phone)
}

/// The space around the dots on the page that asks for the PIN. With the X at the top a small iPhone has 52 points too little for the
/// page, and "Forgot PIN?" lay over the row with the 0.
struct WitlyPINPageSpace: Equatable {
    var top: CGFloat = UIConstants.titleTopPaddingToNavigationBar
    var between: CGFloat = 32
    var belowDots: CGFloat = 16
    
    /// - Parameter hasClose: whether the page has the X, as before What Witly knows. The app lock has none, and fits.
    init(hasClose: Bool, isSmallPhone: Bool) {
        guard hasClose, isSmallPhone else { return }
        top = 0
        between = 20
        belowDots = 0
    }
    
    /// All of it, with the two spaces between the three parts of the page.
    var height: CGFloat {
        top + 2 * between + belowDots
    }
}

extension View {
    /// For what scrolls in a `FullscreenDialog`, buttons and all. Only for a page without a text field, or it fades above the keyboard, and at the
    /// top, where the page can scroll to the field.
    @ViewBuilder
    func witlyDialogFades(_ fades: Bool) -> some View {
        if fades {
            witlyFadesWhereCut(height: 40, alsoAtTop: true)
        } else {
            self
        }
    }
    
    /// For the buttons of a `FullscreenDialog` that stay in place. They scroll then, so a slow pull must not press them either.
    @ViewBuilder
    func witlyDialogButtonsTakePulls(_ takePulls: Bool) -> some View {
        if takePulls {
            witlySteadyButtons().witlyTakesPulls()
        } else {
            self
        }
    }
}
