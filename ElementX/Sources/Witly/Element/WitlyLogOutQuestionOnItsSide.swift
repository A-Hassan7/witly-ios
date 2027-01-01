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

/// The buttons of the page while Witly can't connect. "Log out anyway" comes up where "Log out" was, so it takes no tap for a second.
struct WitlyLogOutOfflineButtons: View {
    @Environment(\.witlyFinger) private var finger
    @Environment(\.witlyTapRestTime) private var restTime
    @Environment(\.scenePhase) private var scenePhase
    
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    
    @State private var rest = WitlyTapRest()
    
    /// The second counts from when nothing lies over them.
    private var isSeen: Bool {
        scenePhase == .active && context.viewState.bindings.alertInfo == nil
    }
    
    var body: some View {
        Group {
            if finger == nil {
                // Where they stay in place nothing else watches the finger, and the rest needs that.
                buttons.witlySteadyButtons()
            } else {
                buttons
            }
        }
        .onAppear { rest.began() }
        .task(id: isSeen) {
            guard isSeen else { return }
            // Until they are drawn.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            rest.shown(for: restTime)
        }
    }
    
    private var buttons: some View {
        VStack(spacing: 16) {
            WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutOfflineStay) { context.send(viewAction: .cancel) }
                .buttonStyle(.compound(.primary))
            WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { context.send(viewAction: .logout) }
                .buttonStyle(.compound(.tertiary))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
                .environment(\.witlyTapRest, rest)
        }
    }
}
