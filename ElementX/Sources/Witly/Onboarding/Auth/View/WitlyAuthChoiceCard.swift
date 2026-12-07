//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A full-width rounded card button for the auth chooser. Compound's button styles are capsules,
/// which doesn't match the brand's 16pt card, so this is the one local primitive built from
/// Compound tokens. The whole card — including blank trailing space — is the tap target.
struct WitlyAuthChoiceCard: View {
    enum Layout {
        /// Centered icon + name (Google/Apple/Microsoft).
        case provider
        /// Leading icon, name and a trailing chevron (Email & password, Mobile number, Passkey).
        case entry
    }
    
    enum Icon {
        case google
        case apple
        case microsoft
        case system(String)
    }
    
    let title: String
    let icon: Icon
    let layout: Layout
    /// A short status shown when the card can't sign in yet, e.g. "Not available yet".
    var unavailableStatus: String?
    var accessibilityHint = ""
    let action: () -> Void
    
    private var isAvailable: Bool {
        unavailableStatus == nil
    }
    
    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(WitlyAuthChoiceCardButtonStyle())
        .foregroundColor(isAvailable ? .compound.textPrimary : .compound.textDisabled)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(unavailableStatus ?? accessibilityHint)
    }
    
    @ViewBuilder
    private var label: some View {
        switch layout {
        case .provider:
            VStack(spacing: 2) {
                HStack(spacing: 8) {
                    WitlyAuthChoiceIcon(icon: icon)
                    Text(title)
                        .font(.compound.bodyLGSemibold)
                }
                if let unavailableStatus {
                    Text(unavailableStatus)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        case .entry:
            HStack(spacing: 12) {
                WitlyAuthChoiceIcon(icon: icon)
                Text(title)
                    .font(.compound.bodyLGSemibold)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                CompoundIcon(\.chevronRight, size: .small, relativeTo: .compound.bodyLG)
                    .foregroundColor(.compound.iconSecondary)
                    .flipsForRightToLeftLayoutDirection(true)
            }
        }
    }
}

private struct WitlyAuthChoiceCardButtonStyle: ButtonStyle {
    // The brand card radius; Compound has no card-radius token (its buttons are capsules).
    private static let cornerRadius: CGFloat = 16
    
    @ScaledMetric(relativeTo: .body) private var minimumHeight: CGFloat = 52
    
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        
        configuration.label
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: minimumHeight)
            .background {
                shape.fill(configuration.isPressed ? Color.compound.bgSubtleSecondary : Color.compound.bgCanvasDefault)
                shape.strokeBorder(Color.compound.borderInteractiveSecondary)
            }
            .contentShape(.interaction, shape)
    }
}

/// The icon in a fixed, Dynamic Type-scaled slot so titles align across cards.
private struct WitlyAuthChoiceIcon: View {
    let icon: WitlyAuthChoiceCard.Icon
    
    @ScaledMetric(relativeTo: .body) private var slotSize: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var googleSize: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var microsoftSize: CGFloat = 22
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
        case .microsoft:
            logo("WitlyMicrosoftMark", size: microsoftSize)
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
            WitlyAuthChoiceCard(title: "Continue with Apple", icon: .apple, layout: .provider, unavailableStatus: "Not available yet") { }
            WitlyAuthChoiceCard(title: "Continue with Microsoft", icon: .microsoft, layout: .provider) { }
            WitlyAuthChoiceCard(title: "Email & password", icon: .system("envelope"), layout: .entry) { }
        }
        .padding(20)
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
    }
}
