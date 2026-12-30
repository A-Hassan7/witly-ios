//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the page of the recovery code says about it, and what its button does. Nil while Matrix doesn't know how recovery is.
struct WitlyRecoverySummary: Equatable {
    /// Nil while nobody can tell whether the code on this phone works.
    let title: String?
    let message: String
    /// What the button says that opens the page where a code is made or entered.
    var action: String?
    /// The rows that show the code and replace it.
    var hasCode = false
    /// Not a code that doesn't work any more.
    var canShowCode = false
    
    /// - Parameters:
    ///   - isNotConfirmed: Witly made a code, but could not make sure that it is saved on this phone. Then nothing here says that it is.
    ///   - savedCopy: Matrix also calls recovery set up where this phone has no code that works.
    init?(state: SecureBackupRecoveryState, isNotConfirmed: Bool, savedCopy: WitlySavedRecoveryCode.Copy) {
        // The text under "Code not confirmed" names only what the button of the same state can do.
        switch state {
        case .enabled:
            hasCode = true
            canShowCode = savedCopy != .missing
            if isNotConfirmed {
                title = UntranslatedL10n.screenWitlySettingsCodeNotConfirmed
                message = UntranslatedL10n.screenWitlySecurityNotConfirmedChange
            } else {
                title = switch savedCopy {
                case .works: UntranslatedL10n.screenWitlySecurityCodeSaved
                case .missing: UntranslatedL10n.screenWitlySecurityCodeNotHere
                case .unknown: nil
                }
                message = savedCopy == .missing ? UntranslatedL10n.screenWitlySecurityCodeNotHereMessage : UntranslatedL10n.screenWitlySecurityMessage
            }
        case .disabled:
            title = isNotConfirmed ? UntranslatedL10n.screenWitlySettingsCodeNotConfirmed : UntranslatedL10n.screenWitlySecuritySaveCode
            message = isNotConfirmed ? UntranslatedL10n.screenWitlySecurityNotConfirmedChange : UntranslatedL10n.screenWitlySecurityMessage
            action = isNotConfirmed ? UntranslatedL10n.screenWitlySecurityNewCode : UntranslatedL10n.screenWitlySecurityGetCode
        case .incomplete:
            title = isNotConfirmed ? UntranslatedL10n.screenWitlySettingsCodeNotConfirmed : UntranslatedL10n.screenWitlySettingsNeedsEnterCode
            message = isNotConfirmed ? UntranslatedL10n.screenWitlySecurityNotConfirmedEnter : UntranslatedL10n.screenWitlySettingsNeedsEnterCodeNote
            action = UntranslatedL10n.screenWitlySecurityHaveCode
        case .unknown, .settingUp:
            return nil
        }
    }
}

/// Recovery code. What it offers in each state is what `SecureBackupScreen` offers, through the same view model.
struct WitlyRecoveryScreen: View {
    @Environment(\.openURL) private var openURL
    @Bindable var context: SecureBackupScreenViewModel.Context
    let clientProxy: ClientProxyProtocol
    var recoveryStorage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore()
    var checkSavedCopy: (ClientProxyProtocol) async -> WitlySavedRecoveryCode.Copy = { await WitlySavedRecoveryCode(clientProxy: $0)?.copy() ?? .unknown }
    
    @State private var isNotConfirmed = false
    @State private var savedCopy = WitlySavedRecoveryCode.Copy.unknown
    /// How often Matrix has said how recovery is. Each time the code may be another one.
    @State private var recoveryNews = 0
    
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
        .task {
            for await state in clientProxy.secureBackupController.recoveryState.values where state != .settingUp {
                checkStorage()
                recoveryNews += 1
            }
        }
        .task(id: recoveryNews) {
            await refreshSavedCopy()
            // A new code is saved only a moment after Matrix has it, and until then the one on this phone is the old one.
            if savedCopy != .works, await (try? Task.sleep(for: .seconds(2))) != nil {
                await refreshSavedCopy()
            }
        }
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
        if let summary = WitlyRecoverySummary(state: state, isNotConfirmed: isNotConfirmed, savedCopy: savedCopy) {
            hero(summary)
            if summary.hasCode {
                WitlyBoardGroup(foot: UntranslatedL10n.screenWitlySecurityNewCodeFoot) {
                    if summary.canShowCode {
                        WitlyRecoveryCodeRevealRow(client: clientProxy, isRedesigned: true)
                    }
                    WitlyBoardRow(icon: .compound(\.restart), title: UntranslatedL10n.screenWitlySecurityNewCode, leads: false) {
                        context.send(viewAction: .recoveryKey)
                    }
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityLabel(L10n.commonLoading)
        }
    }
    
    private func hero(_ summary: WitlyRecoverySummary) -> some View {
        WitlyPageHero(title: summary.title ?? UntranslatedL10n.screenWitlySecurityCodeSaved, message: summary.message, hidesTitle: summary.title == nil) {
            WitlyRecoverySeal()
        } action: {
            if let action = summary.action {
                WitlyMainButton(title: action) { context.send(viewAction: .recoveryKey) }
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
            }
        }
    }
    
    private func checkStorage() {
        isNotConfirmed = clientProxy.deviceID.map { recoveryStorage.isStoragePending(for: clientProxy.userID, deviceID: $0) } ?? false
    }
    
    private func refreshSavedCopy() async {
        let copy = await checkSavedCopy(clientProxy)
        guard !Task.isCancelled else { return }
        savedCopy = copy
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
