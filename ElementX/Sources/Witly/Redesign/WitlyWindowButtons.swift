//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// How far the system's buttons of an iPad window reach into the page from its left edge. 0 without them.
    @Entry var witlyWindowButtons: CGFloat = 0
}

extension View {
    /// For a page with a title of its own in place of a navigation bar: its title then starts to the right of the window's buttons,
    /// see `WitlyWindowButtons`. Not for something that scrolls, as only the page itself always reaches into that corner.
    func witlyFindsWindowButtons() -> some View {
        modifier(WitlyWindowButtonsFinder())
    }
    
    /// Starts the line with the title to the right of the window's buttons.
    /// - Parameter margin: where it starts without them.
    func witlyClearsWindowButtons(margin: CGFloat) -> some View {
        modifier(WitlyWindowButtonsClearance(margin: margin))
    }
}

enum WitlyWindowButtons {
    static let beforeTitle: CGFloat = 8
    
    /// How much further right a title starts than usual, on the same line.
    /// - Parameters:
    ///   - buttons: `witlyWindowButtons`.
    ///   - margin: where the title starts without them.
    static func titleOffset(buttons: CGFloat, margin: CGFloat) -> CGFloat {
        buttons > 0 ? max(0, buttons + beforeTitle - margin) : 0
    }
    
    /// - Parameter overlap: what the corner of the window takes of the page. In a wide window the page starts below the bar at the
    /// top, and so below the buttons. A round corner alone, such as of a sheet, takes less than they do.
    nonisolated static func reach(overlap: CGSize) -> CGFloat {
        overlap.height > 6 && overlap.width >= 44 ? overlap.width : 0
    }
}

private struct WitlyWindowButtonsClearance: ViewModifier {
    @Environment(\.witlyWindowButtons) private var buttons
    
    let margin: CGFloat
    
    func body(content: Content) -> some View {
        content.padding(.leading, WitlyWindowButtons.titleOffset(buttons: buttons, margin: margin))
    }
}

private struct WitlyWindowButtonsFinder: ViewModifier {
    @State private var reach: CGFloat = 0
    
    private var buttons: CGFloat {
        #if DEBUG
        if let madeUp = ProcessInfo.witlySetting("WITLY_WINDOW_BUTTONS").flatMap(Double.init) {
            return madeUp
        }
        #endif
        return reach
    }
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyWindowButtons, buttons)
            .onGeometryChange(for: CGFloat.self) { geometry in
                guard #available(iOS 26, *) else { return 0 }
                // Zero while the window fills the screen without its buttons.
                return WitlyWindowButtons.reach(overlap: geometry.containerCornerInsets.topLeading)
            } action: { reach = $0 }
    }
}
