//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A button of the redesign that stands alone on a page or a card and isn't its main action, such as "Close" or "Check again".
/// It has a quiet fill and no line. The main action is `WitlyMainButton`, and what stands under or beside that is only text,
/// `WitlyTextButton`: so one button of a sheet has a fill. Two answers of the same weight are both quiet buttons, with an `answerHeight`.
struct WitlyQuietButton: View {
    let title: String
    /// On a group of rows, a tile or anything else in `WitlyTokens.soft`, where the usual fill can't be seen.
    var isOnSoft = false
    /// For one of several answers of which none may stand out: the text has no colour, and the button is at least this high.
    /// On a card it has the colour of the page.
    var answerHeight: CGFloat?
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(title, action: action)
            .buttonStyle(WitlyQuietButtonStyle(isOnSoft: isOnSoft, answerHeight: answerHeight))
    }
}

/// How `WitlyQuietButton` looks, for a button with another label.
struct WitlyQuietButtonStyle: ButtonStyle {
    var isOnSoft = false
    var answerHeight: CGFloat?
    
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
            .frame(maxWidth: .infinity, minHeight: answerHeight ?? 48)
            // Where there is no room, a frame with only a least height is lower than what is in it.
            .fixedSize(horizontal: false, vertical: answerHeight != nil)
            .background(colors.fill, in: shape)
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.68 : 1)
    }
    
    /// An answer can have several lines with large text, and the first and the last would stick out of a capsule.
    private var shape: AnyShape {
        answerHeight == nil ? AnyShape(.capsule) : AnyShape(.rect(cornerRadius: 27))
    }
    
    func colors(isEnabled: Bool, accent: WitlyAccent) -> (text: Color, fill: Color) {
        let text = answerHeight == nil ? accent.text : WitlyTokens.ink
        let fillOnSoft = answerHeight == nil ? WitlyTokens.field : WitlyTokens.paper
        return (isEnabled ? text : WitlyTokens.muted, isOnSoft ? fillOnSoft : WitlyTokens.soft)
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
            WitlyQuietButton(title: "It was me", answerHeight: 52) { }
        }
        .padding()
        .background(WitlyTokens.paper)
    }
}
