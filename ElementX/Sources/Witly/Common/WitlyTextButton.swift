//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A button of the redesign that is only text, under or beside the main button, which is `WitlyMainButton`. One that stands alone is
/// `WitlyQuietButton`. It has the user's colour unless it deletes something, and is grey while it is inactive. As wide as what it stands in,
/// unless it is small.
struct WitlyTextButton: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    
    let title: String
    /// Among text, such as under an answer.
    var isSmall = false
    /// For what deletes something.
    var isDestructive = false
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Text(title)
                .font(isSmall ? WitlyTokens.Fonts.note.weight(.semibold) : WitlyTokens.Fonts.bodyStrong)
                .multilineTextAlignment(isSmall ? .leading : .center)
                .foregroundStyle(color(isEnabled: isEnabled, accent: accent))
                .padding(.vertical, isSmall ? 0 : 8)
                .frame(maxWidth: isSmall ? nil : .infinity, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        // The plain style would make the grey fainter.
        .buttonStyle(WitlyBoardPressedStyle())
    }
    
    func color(isEnabled: Bool, accent: WitlyAccent) -> Color {
        if !isEnabled {
            WitlyTokens.muted
        } else {
            isDestructive ? WitlyTokens.danger : accent.text
        }
    }
}
