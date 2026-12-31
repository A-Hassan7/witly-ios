//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a page with a text field that is also shown in a sheet: a pull down puts the keyboard away, and only the next one can close the
    /// sheet. By itself one long pull does both. It also works where nothing scrolls, such as on a title above the `ScrollView`. The same goes
    /// for a tap beside the sheet, which an iPad has room for.
    /// - Parameter fieldTop: where the part with the field starts, in the window. A finger that goes down below may only move the cursor.
    func witlyKeyboardGoesFirst(isFocused: FocusState<Bool>.Binding, fieldTop: CGFloat) -> some View {
        modifier(WitlyKeyboardFirstModifier(isFocused: isFocused, fieldTop: fieldTop))
    }
}

private struct WitlyKeyboardFirstModifier: ViewModifier {
    /// The sheet decides whether it closes once the finger has lifted.
    private static let sheetDecision: Duration = .milliseconds(300)
    
    let isFocused: FocusState<Bool>.Binding
    let fieldTop: CGFloat
    
    @State private var finger = WitlyFinger()
    /// Longer than the keyboard is there: until the finger that put it away has lifted.
    @State private var holdsSheet = false
    
    func body(content: Content) -> some View {
        content
            .background { WitlyFingerMoveWatch(finger: finger) }
            .interactiveDismissDisabled(holdsSheet)
            .onChange(of: fieldTop, initial: true) {
                finger.onPull = { [isFocused, fieldTop] start in
                    guard isFocused.wrappedValue, start < fieldTop else { return }
                    isFocused.wrappedValue = false
                }
            }
            .onAppear {
                finger.onTapBeside = { [isFocused] in isFocused.wrappedValue = false }
                finger.onLift = { [weak finger = finger, isFocused, holdsSheet = $holdsSheet] in
                    Task {
                        try? await Task.sleep(for: Self.sheetDecision)
                        guard finger?.isDown != true, !isFocused.wrappedValue else { return }
                        holdsSheet.wrappedValue = false
                    }
                }
            }
            .onChange(of: isFocused.wrappedValue, initial: true) { _, isTyping in
                if isTyping {
                    holdsSheet = true
                } else if !finger.isDownOrJustLifted() {
                    // After a finger `onLift` does it, or the tap that put the keyboard away would close the sheet too.
                    holdsSheet = false
                }
            }
    }
}
