//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// The finger on the buttons of a sheet, from `witlySteadyButtons()`. Nil where a button has nothing to fear from a scroll.
    @Entry var witlyFinger: WitlyFinger?
}

extension View {
    /// For what scrolls in a sheet. Without it a slow pull at a sheet as high as its content presses the button under the finger: nothing
    /// scrolls, the sheet follows the finger, and SwiftUI presses the button when the finger lifts (Apple's FB18927179). It goes inside
    /// the `ScrollView`, and the buttons in it are `WitlySteadyButton`, as the shared ones are, such as `WitlyMainButton`.
    /// Buttons outside of the `ScrollView` don't need it.
    func witlySteadyButtons() -> some View {
        modifier(WitlySteadyButtons())
    }
}

/// A button that a finger presses only if it stays where it is, wherever `witlySteadyButtons()` is around it. Anywhere else it is
/// a usual button. The look comes from its `buttonStyle`, as for any other.
struct WitlySteadyButton<Label: View>: View {
    @Environment(\.witlyFinger) private var finger
    @Environment(\.isEnabled) private var isEnabled
    
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Label
    
    init(role: ButtonRole? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }
    
    var body: some View {
        if let finger {
            Button(role: role, action: finger.pressing(action)) { label }
                // VoiceOver and others need no finger, so what the last one did doesn't matter to them.
                .accessibilityAction(.default) {
                    if isEnabled {
                        action()
                    }
                }
        } else {
            Button(role: role, action: action) { label }
        }
    }
}

extension WitlySteadyButton where Label == Text {
    init(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}

private struct WitlySteadyButtons: ViewModifier {
    @State private var finger = WitlyFinger()
    
    func body(content: Content) -> some View {
        content
            // Enough for a quick pull. After half a second of rest it isn't, so each button also asks the finger.
            .simultaneousGesture(TapGesture())
            .background { WitlyFingerMoveWatch(finger: finger) }
            .environment(\.witlyFinger, finger)
    }
}
