//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A button that does something else when a finger rests on it, as a chat in the inbox. The hold is timed and isn't a gesture: the button
/// would keep a long press on it from ever being noticed. `WitlyFingerMoveWatch` has to be in the background of the page.
struct WitlyHoldButton<Label: View>: View {
    let finger: WitlyFinger
    /// What holding it does, for VoiceOver and others that have it as an action.
    let holdName: String
    let onTap: () -> Void
    let onHold: () -> Void
    @ViewBuilder let label: Label
    
    @State private var hold: Task<Void, Never>?
    /// Goes up each time it is held, for the phone to answer.
    @State private var holds = 0
    
    var body: some View {
        Button(action: finger.pressing(onTap)) { label }
            .buttonStyle(WitlyHoldButtonStyle(onPress: pressed))
            .sensoryFeedback(.impact(weight: .heavy), trigger: holds)
            .onDisappear { hold?.cancel() }
            // Without a finger there is none that could scroll or hold.
            .accessibilityAction(.default, onTap)
            .accessibilityAction(named: holdName, onHold)
    }
    
    private func pressed(_ isPressed: Bool) {
        hold?.cancel()
        guard isPressed else { return }
        hold = Task {
            try? await Task.sleep(for: WitlyChatSwipe.holdTime)
            guard !Task.isCancelled, finger.holds() else { return }
            holds += 1
            onHold()
        }
    }
}

private struct WitlyHoldButtonStyle: ButtonStyle {
    let onPress: (Bool) -> Void
    
    func makeBody(configuration: Configuration) -> some View {
        WitlyBoardPressedStyle().makeBody(configuration: configuration)
            .onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
    }
}
