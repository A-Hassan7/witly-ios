//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Recovery code. What it offers in each state is what `SecureBackupScreen` offers, through the same view model.
struct WitlyRecoveryScreen: View {
    @Environment(\.openURL) private var openURL
    @Bindable var context: SecureBackupScreenViewModel.Context
    let clientProxy: ClientProxyProtocol
    var recoveryStorage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore()
    
    /// Witly made a code, but could not make sure that it is saved on this phone. Then nothing here says that it is.
    @State private var isNotConfirmed = false
    
    private var state: SecureBackupRecoveryState {
        context.viewState.recoveryState
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.recovery.title) {
            // There is no code without a backup.
            if state == .incomplete || context.viewState.keyBackupState != .unknown {
                recovery
            }
            if state != .incomplete {
                backup
            }
        }
        .onAppear { checkStorage() }
        .onChange(of: state) { checkStorage() }
        .task(id: isNotConfirmed) {
            // A new or entered code is saved while its sheet is still open, and nothing tells this page.
            while isNotConfirmed, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                checkStorage()
            }
        }
        .alert(item: $context.alertInfo)
    }
    
    // MARK: - The code
    
    @ViewBuilder
    private var recovery: some View {
        switch state {
        case .enabled:
            hero(UntranslatedL10n.screenWitlySecurityCodeSaved)
            WitlyBoardGroup(foot: UntranslatedL10n.screenWitlySecurityNewCodeFoot) {
                WitlyRecoveryCodeRevealRow(client: clientProxy, isRedesigned: true)
                WitlyBoardRow(icon: .compound(\.restart), title: UntranslatedL10n.screenWitlySecurityNewCode, leads: false) {
                    context.send(viewAction: .recoveryKey)
                }
                .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
            }
        case .disabled:
            hero(UntranslatedL10n.screenWitlySecuritySaveCode, action: UntranslatedL10n.screenWitlySecurityGetCode)
        case .incomplete:
            hero(UntranslatedL10n.screenWitlySettingsNeedsEnterCode, message: UntranslatedL10n.screenWitlySettingsNeedsEnterCodeNote,
                 action: UntranslatedL10n.screenWitlySecurityHaveCode)
        default:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityLabel(L10n.commonLoading)
        }
    }
    
    /// - Parameter action: what the button says that opens the page of the code.
    private func hero(_ title: String, message: String = UntranslatedL10n.screenWitlySecurityMessage, action: String? = nil) -> some View {
        WitlyPageHero(title: isNotConfirmed ? UntranslatedL10n.screenWitlySettingsCodeNotConfirmed : title,
                      message: isNotConfirmed ? notConfirmedMessage : message) {
            WitlyRecoverySeal()
        } action: {
            if let action {
                WitlyMainButton(title: action) { context.send(viewAction: .recoveryKey) }
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
            }
        }
    }
    
    /// Names only what the page of the code can do in this state.
    private var notConfirmedMessage: String {
        state == .incomplete ? UntranslatedL10n.screenWitlySecurityNotConfirmedEnter : UntranslatedL10n.screenWitlySecurityNotConfirmedChange
    }
    
    private func checkStorage() {
        isNotConfirmed = clientProxy.deviceID.map { recoveryStorage.isStoragePending(for: clientProxy.userID, deviceID: $0) } ?? false
    }
    
    // MARK: - The backup
    
    private var backup: some View {
        WitlyBoardGroup(title: UntranslatedL10n.screenWitlySecurityBackup, foot: UntranslatedL10n.screenWitlySecurityBackupFoot) {
            WitlyToggleRow(icon: .system(.checkmarkShield), title: UntranslatedL10n.screenWitlySecurityBackupToggle, isOn: $context.keyStorageEnabled)
                .onChange(of: context.keyStorageEnabled) { _, newValue in
                    context.send(viewAction: .keyStorageToggled(newValue))
                }
                .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.keyStorage)
            WitlyBoardRow(icon: .compound(\.popOut), title: UntranslatedL10n.screenWitlySecurityBackupLearn, leads: false) {
                openURL(context.viewState.chatBackupDetailsURL)
            }
        }
    }
}

private struct WitlyRecoverySeal: View {
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        CompoundIcon(\.key, size: .custom(48), relativeTo: WitlyTokens.Fonts.message)
            .foregroundStyle(accent.text)
            .padding(20)
            .background(accent.tint, in: .circle)
            .accessibilityHidden(true)
    }
}

/// The code itself, under the row that shows it. `WitlyRecoveryCodeRevealRow` says when, and hides it.
struct WitlyShownRecoveryCode: View {
    let code: WitlyRecoveryCode
    let onHide: () -> Void
    
    var body: some View {
        VStack(spacing: WitlyTokens.Space.insideRowVertical) {
            Text(UntranslatedL10n.screenWitlySecurityCodeMessage)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
            Text(code.rawValue)
                .font(WitlyTokens.Fonts.body.monospaced().weight(.semibold))
                .foregroundStyle(WitlyTokens.ink)
                .frame(maxWidth: .infinity)
                .padding(WitlyTokens.Space.screenEdge)
                .background(WitlyTokens.paper, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
            WitlyMainButton(title: UntranslatedL10n.screenWitlySecurityHideCode, action: onHide)
            Text(UntranslatedL10n.screenWitlySecurityHideCodeFoot)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
        .padding(.bottom, WitlyTokens.Space.insideRowHorizontal)
        .privacySensitive()
    }
}
