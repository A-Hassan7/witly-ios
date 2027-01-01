//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the page of the recovery code says about it, and what its button does. Nil while Matrix doesn't know how recovery is, and
/// while Witly tries for the first time to set it up: there is nothing to say yet, and a key that the user makes would compete with it.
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
    ///   - saveState: whether the code that Witly made is certainly saved. If not, nothing here says that it is.
    ///   - savedCopy: Matrix also calls recovery set up where this phone has no code that works.
    init?(state: SecureBackupRecoveryState, saveState: WitlyRecoverySaveCheck.State, savedCopy: WitlySavedRecoveryCode.Copy) {
        guard saveState != .settingUp else { return nil }
        let isNotConfirmed = saveState == .notConfirmed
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
    
    private init(title: String, message: String, action: String) {
        self.title = title
        self.message = message
        self.action = action
    }
    
    /// The server has lost the backup, so the code from before opens nothing there.
    static let lostBackup = WitlyRecoverySummary(title: UntranslatedL10n.screenWitlyLogoutNoBackupTitle,
                                                 message: UntranslatedL10n.screenWitlySecurityLostBackupMessage,
                                                 action: UntranslatedL10n.screenWitlySecurityNewCode)
}

/// Recovery code. What it offers in each state is what `SecureBackupScreen` offers, through the same view model.
struct WitlyRecoveryScreen: View {
    @Bindable var context: SecureBackupScreenViewModel.Context
    let clientProxy: ClientProxyProtocol
    var recoveryStorage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore()
    var checkSavedCopy: (ClientProxyProtocol) async -> WitlySavedRecoveryCode.Copy = { await WitlySavedRecoveryCode(clientProxy: $0)?.copy() ?? .unknown }
    
    @State private var saveState = WitlyRecoverySaveCheck.State.settled
    @State private var savedCopy = WitlySavedRecoveryCode.Copy.unknown
    /// How often `SecureBackupController` has said how recovery is, which it also does once a new code is saved. Each time the
    /// code may be another one.
    @State private var recoveryNews = 0
    
    private var state: SecureBackupRecoveryState {
        context.viewState.recoveryState
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.recovery.title) {
            if context.viewState.witlyIsBackupLost {
                hero(.lostBackup)
            } else if state == .incomplete || context.viewState.keyBackupState != .unknown { // There is no code without a backup.
                recovery
            } else if state == .enabled {
                // No backup runs, and nobody can tell why. Only a new code makes one that it opens, so nothing says that the code is saved.
                WitlyBoardGroup(foot: UntranslatedL10n.screenWitlySecurityNewCodeFoot) { newCode }
            }
            // Nobody switches off a backup that is lost. It comes back with the new one.
            if state != .incomplete, !context.viewState.witlyIsBackupLost {
                backup
            }
        }
        .onAppear { checkSaveState() }
        .task {
            for await state in clientProxy.secureBackupController.recoveryState.values {
                checkSaveState()
                if state != .settingUp {
                    recoveryNews += 1
                }
            }
        }
        .task(id: recoveryNews) {
            let copy = await checkSavedCopy(clientProxy)
            guard !Task.isCancelled else { return }
            savedCopy = copy
        }
        .alert(item: $context.alertInfo)
    }
    
    // MARK: - The code
    
    @ViewBuilder
    private var recovery: some View {
        if let summary = WitlyRecoverySummary(state: state, saveState: saveState, savedCopy: savedCopy) {
            hero(summary)
            if summary.hasCode {
                WitlyBoardGroup(foot: UntranslatedL10n.screenWitlySecurityNewCodeFoot) {
                    if summary.canShowCode {
                        WitlyRecoveryCodeRevealRow(client: clientProxy, isRedesigned: true)
                    }
                    newCode
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityLabel(L10n.commonLoading)
        }
    }
    
    private var newCode: some View {
        WitlyBoardRow(icon: .compound(\.restart), title: UntranslatedL10n.screenWitlySecurityNewCode, leads: false) {
            context.send(viewAction: .recoveryKey)
        }
        .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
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
    
    private func checkSaveState() {
        saveState = WitlyRecoverySaveCheck(clientProxy: clientProxy, storage: recoveryStorage).state
    }
    
    // MARK: - The backup
    
    private var backup: some View {
        WitlyBoardGroup(title: UntranslatedL10n.screenWitlySecurityBackup, foot: UntranslatedL10n.screenWitlySecurityBackupFoot) {
            WitlyToggleRow(icon: .system(.checkmarkShield), title: UntranslatedL10n.screenWitlySecurityBackupToggle, isOn: $context.keyStorageEnabled)
                .onChange(of: context.keyStorageEnabled) { _, newValue in
                    context.send(viewAction: .keyStorageToggled(newValue))
                }
                .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.keyStorage)
        }
    }
}

/// The same on today's page of Element.
struct WitlyLostBackupSection: View {
    let onNewCode: () -> Void
    
    private let summary = WitlyRecoverySummary.lostBackup
    
    var body: some View {
        Section {
            ListRow(kind: .custom {
                VStack(alignment: .leading, spacing: 8) {
                    Text(summary.title ?? "")
                        .font(.compound.bodyLGSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(summary.message)
                        .font(.compound.bodySM)
                        .foregroundStyle(.compound.textSecondary)
                }
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, ListRowPadding.vertical)
                .accessibilityElement(children: .combine)
            })
            ListRow(label: .action(title: summary.action ?? "", icon: \.key), kind: .button(action: onNewCode))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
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
