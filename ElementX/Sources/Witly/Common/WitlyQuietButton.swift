//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A button of the redesign that stands alone on a page or a card and isn't its main action, such as "Close" or "Check again".
/// It has a quiet fill and no line. The main action is `WitlyMainButton`, and what stands under or beside that is only text,
/// `WitlyTextButton`: so one button of a sheet has a fill.
struct WitlyQuietButton: View {
    let title: String
    /// On a group of rows, a tile or anything else in `WitlyTokens.soft`, where the usual fill can't be seen.
    var isOnSoft = false
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(title, action: action)
            .buttonStyle(WitlyQuietButtonStyle(isOnSoft: isOnSoft))
    }
}

/// How `WitlyQuietButton` looks, for a button with another label.
struct WitlyQuietButtonStyle: ButtonStyle {
    var isOnSoft = false
    
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.witlyAccent) private var accent
    
    func makeBody(configuration: Configuration) -> some View {
        let colors = colors(isEnabled: isEnabled, accent: accent)
        configuration.label
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(colors.text)
            .tint(colors.text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(colors.fill, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.68 : 1)
    }
    
    func colors(isEnabled: Bool, accent: WitlyAccent) -> (text: Color, fill: Color) {
        (isEnabled ? accent.text : WitlyTokens.muted, isOnSoft ? WitlyTokens.field : WitlyTokens.soft)
    }
}

// MARK: - Previews

struct WitlyQuietButton_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: WitlyTokens.Space.betweenGroups) {
            WitlyQuietButton(title: "Check again") { }
            WitlyQuietButton(title: "Check again") { }.disabled(true)
            WitlyQuietButton(title: "Close", isOnSoft: true) { }
                .padding(WitlyTokens.Space.insideTile)
                .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
        }
        .padding()
        .background(WitlyTokens.paper)
    }
}
