//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Remove this device from your account?" on an iPhone on its side. In Element's page the two buttons stay in place over what scrolls, and
/// there they cover the whole question. Here nothing does: the icon is left out, the buttons are side by side, and all of it scrolls
/// where large text needs more than the screen has.
struct WitlyLogOutQuestionOnItsSide: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    /// That of all of it, for the sheet.
    @Binding var height: CGFloat
    
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    Text(context.viewState.title)
                        .font(.compound.headingMDBold)
                        .foregroundStyle(.compound.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(context.viewState.subtitle)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                AccountInfoCardView(userProfile: context.viewState.userProfile, mediaProvider: context.mediaProvider)
                buttons
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
        }
        .witlyFadesWhereCut(height: 40)
        .witlyScrollsBelowGrabber(on: .compound.bgCanvasDefault)
    }
    
    @ViewBuilder
    private var buttons: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 16) {
                remove
                cancel
            }
        } else {
            HStack(spacing: 12) {
                cancel
                remove
            }
        }
    }
    
    private var remove: some View {
        WitlySteadyButton(L10n.actionRemove, role: .destructive) { context.send(viewAction: .logout) }
            .buttonStyle(.compound(.primary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
    }
    
    private var cancel: some View {
        WitlySteadyButton(L10n.actionCancel) { context.send(viewAction: .cancel) }
            .buttonStyle(.compound(.tertiary))
    }
}
