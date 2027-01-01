//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A full-width rounded card button for the auth chooser. Compound's button styles are capsules,
/// which doesn't match the brand's 16pt card, so this is the one local primitive. The whole card — including blank trailing space — is the tap target.
struct WitlyAuthChoiceCard: View {
    enum Layout {
        /// Leading icon and name (Google/Apple).
        case provider
        /// Leading icon, name and a trailing chevron (Email & password, Mobile number).
        case entry
    }
    
    enum Icon {
        case google
        case apple
        case system(String)
    }
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let title: String
    let icon: Icon
    let layout: Layout
    /// Unavailable cards are only dimmed; tapping one still explains why it can't sign in yet.
    var isAvailable = true
    var accessibilityHint = ""
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            label
        }
        .buttonStyle(WitlyAuthChoiceCardButtonStyle())
        .foregroundStyle(WitlyTokens.ink)
        .opacity(isAvailable ? 1 : 0.5)
        .accessibilityLabel(title)
        .accessibilityHint(isAvailable ? accessibilityHint : "Not available yet")
    }
    
    /// At the accessibility sizes the words have the whole width under the icon, and no word breaks.
    @ViewBuilder
    private var label: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    WitlyAuthChoiceIcon(icon: icon)
                    Spacer(minLength: 8)
                    chevron
                }
                WitlyWholeWords(text: title)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6)
        } else {
            HStack(alignment: .center, spacing: 12) {
                WitlyAuthChoiceIcon(icon: icon)
                Text(title)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                chevron
            }
        }
    }
    
    @ViewBuilder
    private var chevron: some View {
        if layout == .entry {
            WitlyBoardChevron()
                .flipsForRightToLeftLayoutDirection(true)
        }
    }
}

private struct WitlyAuthChoiceCardButtonStyle: ButtonStyle {
    private static let cornerRadius = WitlyTokens.Radius.textBox
    
    @ScaledMetric(relativeTo: .body) private var minimumHeight: CGFloat = 52
    
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        
        configuration.label
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: minimumHeight)
            .background(WitlyTokens.soft, in: shape)
            .contentShape(.interaction, shape)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// The icon in a fixed, Dynamic Type-scaled slot so titles align across cards.
private struct WitlyAuthChoiceIcon: View {
    let icon: WitlyAuthChoiceCard.Icon
    
    @ScaledMetric(relativeTo: .body) private var slotSize: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var googleSize: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var appleSize: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var systemSize: CGFloat = 20
    
    var body: some View {
        mark
            .frame(width: slotSize, height: slotSize)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var mark: some View {
        switch icon {
        case .google:
            logo("WitlyGoogleMark", size: googleSize)
        case .apple:
            Image(systemName: "apple.logo")
                .resizable()
                .scaledToFit()
                .frame(width: appleSize, height: appleSize)
        case .system(let name):
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .frame(width: systemSize, height: systemSize)
        }
    }
    
    private func logo(_ name: String, size: CGFloat) -> some View {
        Image(name)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

struct WitlyAuthChoiceCard_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        VStack(spacing: 8) {
            WitlyAuthChoiceCard(title: "Continue with Google", icon: .google, layout: .provider) { }
            WitlyAuthChoiceCard(title: "Continue with Apple", icon: .apple, layout: .provider, isAvailable: false) { }
            WitlyAuthChoiceCard(title: "Email & password", icon: .system("envelope"), layout: .entry) { }
        }
        .padding(20)
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
    }
}
