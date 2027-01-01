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
    /// The name of a symbol before the title.
    var icon: String?
    /// Among text, such as under an answer.
    var isSmall = false
    /// For what deletes something.
    var isDestructive = false
    /// For what shouldn't be the first thing one sees.
    var isQuiet = false
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(role: isDestructive ? .destructive : nil, action: action) {
            label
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
    
    private var label: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).accessibilityHidden(true)
            }
            Text(title)
        }
    }
    
    func color(isEnabled: Bool, accent: WitlyAccent) -> Color {
        if !isEnabled || isQuiet {
            WitlyTokens.muted
        } else {
            isDestructive ? WitlyTokens.danger : accent.text
        }
    }
}
