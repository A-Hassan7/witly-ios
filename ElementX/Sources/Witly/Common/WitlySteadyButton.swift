//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// The finger on the buttons of a sheet, from `witlySteadyButtons()`. Nil where a button has nothing to fear from a scroll.
    @Entry var witlyFinger: WitlyFinger?
    /// For buttons that come up where another one was. Nil takes every tap.
    @Entry var witlyTapRest: WitlyTapRest?
    /// Longer in a UI test, which needs more than a second for a tap.
    @Entry var witlyTapRestTime = WitlyTapRest.time
    /// The same for Send below a popular meme or GIF.
    @Entry var witlyPopularRestTime = WitlyRestTime.popular
    /// The `WitlySteadyButton`s take no press and keep their look, from `witlyPauses`.
    @Entry fileprivate var witlyIsPaused = false
    /// For the style of a button: how it looks, where that isn't whether it can be pressed.
    @Entry var witlyLooksEnabled: Bool?
}

/// While something that was tapped goes on, such as Send.
enum WitlyPause {
    /// Mostly it is over by then, and nothing has to look busy. It is also longer than a button fades back from a press.
    nonisolated static let patience: Duration = .milliseconds(500)
    /// How long it all takes to fade after that.
    static let fade: TimeInterval = 0.15
}

extension View {
    /// For what scrolls in a sheet. Without it a slow pull at a sheet as high as its content presses the button under the finger: nothing
    /// scrolls, the sheet follows the finger, and SwiftUI presses the button when the finger lifts (Apple's FB18927179). It goes inside
    /// the `ScrollView`, and the buttons in it are `WitlySteadyButton`, as the shared ones are, such as `WitlyMainButton`.
    /// Buttons outside of the `ScrollView` don't need it.
    /// - Parameter hasSwitch: whether a segmented `Picker` is in it. There is no tap gesture around it then, as one can keep the picker from
    ///   taking taps. So every button in it has to be a `WitlySteadyButton`: a plain one isn't even safe from a quick pull.
    func witlySteadyButtons(hasSwitch: Bool = false) -> some View {
        modifier(WitlySteadyButtons(hasSwitch: hasSwitch))
    }
    
    /// For a page that can't be used while something goes on. From the first moment it takes no tap, and VoiceOver says that its buttons are off, but
    /// they only look so once it takes long: a page that turned grey just before it closed flickered. A button keeps its look only if it is a
    /// `WitlySteadyButton` with a style of ours. `.plain` fades at once, so take `WitlyRestingButtonStyle` in its place.
    /// - Parameter isShown: it takes longer than `WitlyPause.patience`.
    func witlyPauses(_ isPaused: Bool, isShown: Bool) -> some View {
        environment(\.witlyIsPaused, isPaused && !isShown)
            .disabled(isPaused && isShown)
            .allowsHitTesting(!isPaused)
            // What is said once it is over comes at once.
            .animation(isShown ? .easeOut(duration: WitlyPause.fade) : nil, value: isShown)
    }
    
    /// For the style of a button: fainter while it is pressed, but not if a `WitlyTapRest` keeps it from taking that press. The plain style
    /// doesn't know of that, so a button with a `witlyTapRest` needs a style with this, such as `WitlyRestingButtonStyle`.
    /// - Parameter isHeld: it looks so whatever the finger does.
    func witlyPressed(_ isPressed: Bool, isHeld: Bool = false, opacity: Double) -> some View {
        modifier(WitlyPressedLook(isPressed: isPressed, isHeld: isHeld, opacity: opacity))
    }
    
    /// Off while `witlyPauses` says so, with the look from before. Every `WitlySteadyButton` has it. It is also needed around one that is
    /// a single element for VoiceOver, which goes by what is outside of it.
    func witlyIsOffInPause() -> some View {
        modifier(WitlyOffInPause())
    }
}

private struct WitlyOffInPause: ViewModifier {
    @Environment(\.witlyIsPaused) private var isPaused
    @Environment(\.witlyLooksEnabled) private var looksEnabled
    @Environment(\.isEnabled) private var isEnabled
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyLooksEnabled, isPaused ? looksEnabled ?? isEnabled : nil)
            .disabled(isPaused)
    }
}

private struct WitlyPressedLook: ViewModifier {
    let isPressed: Bool
    let isHeld: Bool
    let opacity: Double
    
    @Environment(\.witlyFinger) private var finger
    @Environment(\.witlyTapRest) private var rest
    
    func body(content: Content) -> some View {
        content.opacity(isHeld || isPressed && rest?.showsPress(of: finger) != false ? opacity : 1)
    }
}

/// A button that a finger presses only if it stays where it is, wherever `witlySteadyButtons()` is around it. Anywhere else it is
/// a usual button. The look comes from its `buttonStyle`, as for any other. One that deletes something or turns it off has the role
/// `.destructive`: under a fade it takes no tap before its title can be read (`WitlyButtonTitle`).
struct WitlySteadyButton<Label: View>: View {
    @Environment(\.witlyFinger) private var finger
    @Environment(\.witlyTapRest) private var rest
    @Environment(\.witlyIsPaused) private var isPaused
    @Environment(\.isEnabled) private var isEnabled
    
    @State private var title = WitlyButtonTitle()
    
    private let role: ButtonRole?
    private let action: () -> Void
    private let label: Label
    
    init(role: ButtonRole? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }
    
    private var redTitle: WitlyButtonTitle? {
        role == .destructive ? title : nil
    }
    
    private var placedLabel: some View {
        label
            .witlyPlacesButtonTitle()
            .environment(\.witlyButtonTitle, redTitle)
    }
    
    var body: some View {
        button.witlyIsOffInPause()
    }
    
    @ViewBuilder
    private var button: some View {
        if let finger {
            Button(role: role, action: finger.pressing(after: rest, title: redTitle, action)) { placedLabel }
                // VoiceOver and others need no finger, so what the last one did doesn't matter to them. A rest does.
                .accessibilityAction(.default) {
                    if isEnabled, !isPaused, rest?.takesPressWithoutFinger() != false {
                        action()
                    }
                }
        } else {
            Button(role: role, action: action) { label }
        }
    }
}

/// In place of the plain style, for a button with a `witlyTapRest`: a press that isn't taken doesn't show. It is fainter while it is inactive too.
struct WitlyRestingButtonStyle: ButtonStyle {
    /// It goes on looking pressed, as what it does isn't over yet.
    var isHeld = false
    
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.witlyLooksEnabled) private var looksEnabled
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .witlyPressed(configuration.isPressed, isHeld: isHeld, opacity: 0.6)
            .opacity(looksEnabled ?? isEnabled ? 1 : 0.5)
    }
}

extension WitlySteadyButton where Label == Text {
    init(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}

private struct WitlySteadyButtons: ViewModifier {
    let hasSwitch: Bool
    
    @State private var finger = WitlyFinger()
    
    func body(content: Content) -> some View {
        withTapGesture(content)
            .background { WitlyFingerMoveWatch(finger: finger) }
            .environment(\.witlyFinger, finger)
    }
    
    @ViewBuilder
    private func withTapGesture(_ content: Content) -> some View {
        if hasSwitch {
            content
        } else {
            // Enough for a quick pull. After half a second of rest it isn't, so each button also asks the finger.
            content.simultaneousGesture(TapGesture())
        }
    }
}
