//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The main button of a page or a sheet in the redesign: as wide as it can be, in the colour the user chose, or `isCompact` in
/// a message in the middle of a page, where it is a little smaller. While it is inactive it is grey. Today's screens have `WitlyPrimaryButton`.
struct WitlyMainButton: View {
    let title: String
    /// The name of a symbol before the title.
    var icon: String?
    var isBusy = false
    /// Only as wide as its title, which still wraps where it doesn't fit.
    var isCompact = false
    /// Grey as if it was inactive, though a tap still says what is missing.
    var isIncomplete = false
    /// It goes on looking pressed, as what it does isn't over yet.
    var isHeld = false
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            WitlyMainButtonLabel(title: title, icon: icon, isBusy: isBusy, isCompact: isCompact)
        }
        .buttonStyle(WitlyMainButtonStyle(isCompact: isCompact, isIncomplete: isIncomplete, isHeld: isHeld))
    }
}

/// What stands on a main button, also on one that deletes: the title, and a wheel before it while it is busy. It is as high then as before,
/// or what is above the button would move.
struct WitlyMainButtonLabel: View {
    let title: String
    var icon: String?
    var isBusy = false
    /// Such a button is as wide as its title, so that has to stay a plain text.
    var isCompact = false
    
    var body: some View {
        WitlyMainButtonWords(title: title, icon: icon, isCompact: isCompact)
            .frame(maxWidth: isCompact ? nil : .infinity)
            .opacity(isBusy ? 0 : 1)
            .accessibilityHidden(isBusy)
            .overlay {
                if isBusy {
                    WitlyMainButtonWords(title: title, icon: icon, isBusy: true, isCompact: isCompact)
                        // Where the wheel leaves the title too little room for as few lines.
                        .minimumScaleFactor(0.5)
                }
            }
    }
}

/// The wheel takes the place of the icon and is as wide, or the title would move.
///
/// At the accessibility sizes the title gets smaller until its longest word fits beside the wheel, or "everything" would break within the word.
struct WitlyMainButtonWords: View {
    let title: String
    var icon: String?
    var isBusy = false
    var isCompact = false
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .accessibilityHidden(true)
                    .opacity(isBusy ? 0 : 1)
                    .overlay {
                        if isBusy {
                            ProgressView().fixedSize()
                        }
                    }
            } else if isBusy {
                ProgressView()
            }
            if dynamicTypeSize.isAccessibilitySize, !isCompact {
                WitlyWholeWords(text: title, alignment: .center)
            } else {
                Text(title)
            }
        }
    }
}

/// How `WitlyMainButton` looks, for a button with another label or a role. Use it as it is: `.plain`, or an opacity on top,
/// would make an inactive button too faint to read.
struct WitlyMainButtonStyle: ButtonStyle {
    /// For the button that deletes or blocks.
    var isDestructive = false
    var isCompact = false
    var isIncomplete = false
    var isHeld = false
    
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.witlyLooksEnabled) private var looksEnabled
    @Environment(\.witlyAccent) private var accent
    
    func makeBody(configuration: Configuration) -> some View {
        let colors = colors(isEnabled: (looksEnabled ?? isEnabled) && !isIncomplete, accent: accent)
        configuration.label
            .witlyMainButtonSize(isCompact: isCompact)
            .foregroundStyle(colors.text)
            .tint(colors.text)
            .background(colors.fill, in: shape)
            .contentShape(shape)
            .witlyPressed(configuration.isPressed, isHeld: isHeld, opacity: 0.68)
    }
    
    /// Round ends for a single line. With more lines a capsule would be so round that the first and the last one stick out of it.
    private var shape: RoundedRectangle {
        .init(cornerRadius: 27)
    }
    
    func colors(isEnabled: Bool, accent: WitlyAccent) -> (text: Color, fill: Color) {
        if !isEnabled {
            (WitlyTokens.onInactive, WitlyTokens.inactive)
        } else if isDestructive {
            (.white, WitlyTokens.destroy)
        } else {
            (accent.onFill, accent.fill)
        }
    }
}

extension View {
    /// Makes a title as large as `WitlyMainButton` with it. Also for what keeps the button's room before it comes.
    func witlyMainButtonSize(isCompact: Bool = false) -> some View {
        font(isCompact ? WitlyTokens.Fonts.bodyStrong : WitlyTokens.Fonts.mainButton)
            .multilineTextAlignment(.center)
            // A page without room must not cut a long title. It takes the lines that it needs.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .frame(maxWidth: isCompact ? nil : .infinity, minHeight: isCompact ? 48 : 53)
            // The fill too: where there is no room, a frame with only a least height is lower than what is in it.
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Previews

struct WitlyMainButton_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 12) {
            WitlyMainButton(title: "Save") { }
            WitlyMainButton(title: "Save") { }.disabled(true)
            WitlyMainButton(title: "Save", isBusy: true) { }.disabled(true)
            WitlyMainButton(title: "Save", isIncomplete: true) { }
            WitlyMainButton(title: "Try again", isCompact: true) { }
            WitlyMainButton(title: "Connect another app") { }.frame(width: 150)
            Button("Forget everything") { }.buttonStyle(WitlyMainButtonStyle(isDestructive: true))
        }
        .padding()
        .background(WitlyTokens.paper)
    }
}
