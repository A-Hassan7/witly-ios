//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For what stays where it is in a sheet of full height, beside something that scrolls. A finger that pulls here scrolls it, and it stays in
    /// its place all the same. Without this the finger pulls at the sheet itself, which then goes up over the status bar. On an iPhone SE with
    /// iOS 27.3 one slow pull stopped the app for good: the sheet and the safe area of what is in it changed each other without end. Pulling down
    /// moves the sheet as before. What this can't reach, a navigation bar and a text field that keeps the finger, is up to `WitlySheetPull`.
    ///
    /// It is as high as before. Buttons in it need `witlySteadyButtons()`, before this, and have to be `WitlySteadyButton`, as they scroll now.
    /// - Parameter isOn: false while the sheet is low and can be pulled up by this. Not another view, so a text field in it keeps the keyboard.
    func witlyTakesPulls(_ isOn: Bool = true) -> some View {
        ScrollView {
            VStack(spacing: 0) { self }.witlyStaysWhileItScrolls()
        }
        .witlyOnlyTakesPulls(isOn)
        // As high as what is in it.
        .fixedSize(horizontal: false, vertical: true)
    }
    
    /// The same for a page in such a sheet on which nothing scrolls. It fills the room there is.
    func witlyPageTakesPulls(_ isOn: Bool = true) -> some View {
        GeometryReader { geometry in
            ScrollView {
                frame(height: geometry.size.height).witlyStaysWhileItScrolls()
            }
            .witlyOnlyTakesPulls(isOn)
        }
    }
    
    private func witlyStaysWhileItScrolls() -> some View {
        visualEffect { content, geometry in
            content.offset(y: -geometry.frame(in: .scrollView(axis: .vertical)).minY)
        }
    }
    
    private func witlyOnlyTakesPulls(_ isOn: Bool) -> some View {
        scrollDisabled(!isOn)
            // It has to bounce, as all of it fits. Only what scrolls takes the finger.
            .scrollBounceBehavior(.automatic)
            .scrollDismissesKeyboard(.never)
    }
}
