//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Compound
import SwiftUI

struct SecureBackupScreen: View {
    @Bindable var context: SecureBackupScreenViewModel.Context
    var recoveryCodeClient: ClientProxyProtocol?
    var witlyShowing: WitlyCodeShowing? // WITLY SEAM (new-code)
    
    var body: some View {
        Form {
            // WITLY SEAM (log-out question)
            let isStillChecking = context.viewState.witlyIsStillChecking // WITLY SEAM (new-code)
            if isStillChecking, let unclearCode = context.viewState.witlyUnclearCode {
                WitlyRecoveryNote(title: UntranslatedL10n.screenWitlyNewCodeUnclearTitle, message: unclearCode.stillCheckingMessage)
                if [.enabled, .disabled].contains(context.viewState.recoveryState), context.viewState.witlyLostBackup != .unused {
                    recoveryKeySection
                }
            }
            if let lostBackup = context.viewState.witlyLostBackup, !isStillChecking || context.viewState.recoveryState == .incomplete || lostBackup == .unused {
                if !isStillChecking {
                    WitlyRecoveryNote(title: lostBackup.title, message: lostBackup.message, note: context.viewState.witlyFindCodeNote)
                }
                WitlyLostBackupButtons(lostBackup: lostBackup) { context.send(viewAction: $0.viewAction) }
            } else if context.viewState.recoveryState == .incomplete {
                // Show recovery options for confirming the recovery key and
                // getting access to secrets and implicitly the key backup
                recoveryKeySection
            } else if context.viewState.witlyShowsBackupSwitch || context.viewState.witlyKeepsShownCode { // WITLY SEAM (lost-backup)
                keyBackupSection
                
                // Don't show recovery options until key backup is enabled
                if context.viewState.keyBackupState != .unknown, !isStillChecking {
                    recoveryKeySection
                } else if context.viewState.witlyOffersBothCodes { // WITLY SEAM (lost-backup)
                    WitlyLostBackupButtons(lostBackup: .unsure) { context.send(viewAction: $0.viewAction) }
                }
            } else if context.viewState.witlyCanNotCheckBackup { // WITLY SEAM (lost-backup)
                WitlyRecoveryNote(title: UntranslatedL10n.screenWitlySecurityBackupUncheckedTitle, message: UntranslatedL10n.screenWitlySecurityBackupUncheckedMessage)
                Section {
                    witlyTryAgainRow
                }
            } else if context.viewState.witlyIsLookingForBackup { // WITLY SEAM (lost-backup)
                Section {
                    ListRow(label: .plain(title: L10n.commonLoading), details: .isWaiting(true), kind: .label)
                }
                WitlyLostBackupButtons(lostBackup: .unsure) { context.send(viewAction: $0.viewAction) }
            } else if context.viewState.witlyIsProvingBackup { // WITLY SEAM (lost-backup)
                Section {
                    ListRow(label: .plain(title: L10n.commonLoading), details: .isWaiting(true), kind: .label)
                }
            } else if context.viewState.recoveryState == .unknown, !isStillChecking { // WITLY SEAM (lost-backup)
                recoveryKeySection
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlySecurityTitle)
        .navigationBarTitleDisplayMode(.inline)
        .alert(item: $context.alertInfo)
        .onChange(of: context.viewState.witlyCanNotCheckBackup, initial: true) { _, canNotCheck in
            witlyShowing?.pageCanNotCheck(canNotCheck) // WITLY SEAM (lost-backup)
        }
    }
    
    // MARK: - Private
    
    private var keyBackupSection: some View {
        Section {
            // WITLY SEAM (lost-backup): a code under these rows must not move, so there is room for both texts while it shows.
            let saysUnchecked = context.viewState.witlyKeepsShownCode && context.viewState.witlyCanNotCheckBackup
            ListRow(kind: .custom {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.screenChatBackupKeyBackupTitle)
                            .font(.compound.bodyLGSemibold)
                            .foregroundColor(.compound.textPrimary)
                        
                        Text(keyBackupDescriptionWithLearnMoreLink)
                            .font(.compound.bodySM)
                            .foregroundColor(.compound.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .witlyKeepsPlace(when: saysUnchecked)
                    
                    if context.witlyIsCodeShown {
                        WitlyRecoveryNoteText(title: UntranslatedL10n.screenWitlySecurityBackupUncheckedTitle,
                                              message: UntranslatedL10n.screenWitlySecurityBackupUncheckedMessage)
                            .witlyKeepsPlace(when: !saysUnchecked)
                    }
                }
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, ListRowPadding.vertical)
            })
            
            if context.viewState.witlyKeepsShownCode { // WITLY SEAM (lost-backup)
                ListRow(kind: .custom {
                    keyStorageToggle
                        .witlyKeepsPlace()
                        .overlay { witlyAskingRow }
                })
            } else {
                keyStorageToggle
                    .onChange(of: context.keyStorageEnabled) { _, newValue in
                        context.send(viewAction: .keyStorageToggled(newValue))
                    }
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.keyStorage)
            }
        }
    }
    
    private var keyStorageToggle: some View {
        ListRow(label: .plain(title: L10n.screenChatBackupKeyStorageToggleTitle,
                              description: context.viewState.keyStorageToggleDescription),
                kind: .toggle($context.keyStorageEnabled))
    }
    
    /// WITLY SEAM (lost-backup): in place of the switch, while a code shows.
    @ViewBuilder
    private var witlyAskingRow: some View {
        if context.viewState.witlyCanNotCheckBackup {
            witlyTryAgainRow
        } else {
            ListRow(label: .plain(title: L10n.commonLoading), details: .isWaiting(true), kind: .label)
        }
    }
    
    private var witlyTryAgainRow: some View {
        ListRow(label: .action(title: L10n.actionTryAgain, icon: \.restart), details: .isWaiting(context.viewState.witlyIsTryingAgain),
                kind: .button { context.send(viewAction: .witlyCheckBackup) })
            .disabled(context.viewState.witlyIsTryingAgain)
            .accessibilityIdentifier("witlyCheckBackup")
    }
    
    private var keyBackupDescriptionWithLearnMoreLink: AttributedString {
        // WITLY SEAM (no Element links)
        AttributedString(WitlyWithoutLink.sentence { L10n.screenChatBackupKeyBackupDescription($0) })
    }
    
    private var recoveryKeySection: some View {
        Section {
            switch context.viewState.recoveryState {
            case .enabled:
                if let recoveryCodeClient, context.viewState.witlyUnclearCode == nil { // WITLY SEAM (new-code)
                    WitlyRecoveryCodeRevealRow(client: recoveryCodeClient, showing: witlyShowing, isShown: $context.witlyIsCodeShown,
                                               isWaiting: context.viewState.witlyIsBackupUnproven)
                }
                ListRow(label: .default(title: L10n.screenChatBackupRecoveryActionChange,
                                        description: L10n.screenChatBackupRecoveryActionChangeDescription,
                                        icon: \.key),
                        kind: .navigationLink { context.send(viewAction: .recoveryKey) })
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
            case .disabled:
                ListRow(label: .default(title: L10n.screenChatBackupRecoveryActionSetup,
                                        description: L10n.screenChatBackupRecoveryActionChangeDescription,
                                        icon: \.key),
                        details: .icon(BadgeView(size: 10)),
                        kind: .navigationLink { context.send(viewAction: .recoveryKey) })
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
            case .incomplete:
                ListRow(label: .plain(title: L10n.screenChatBackupRecoveryActionConfirm),
                        details: .icon(BadgeView(size: 10)),
                        kind: .navigationLink { context.send(viewAction: .recoveryKey) })
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
            default:
                ListRow(label: .plain(title: L10n.commonLoading), details: .isWaiting(true), kind: .label)
            }
        } footer: {
            recoveryKeySectionFooter
                .compoundListSectionFooter()
        }
    }
    
    @ViewBuilder
    private var recoveryKeySectionFooter: some View {
        switch context.viewState.recoveryState {
        case .incomplete:
            Text(L10n.screenChatBackupRecoveryActionConfirmDescription)
        default:
            EmptyView()
        }
    }
}

// MARK: - Previews

@available(iOS 26.0, *)
struct SecureBackupScreen_Previews: PreviewProvider, TestablePreview {
    static let bothSetupViewModel = viewModel(keyBackupState: .enabled, recoveryState: .enabled)
    static let onlyKeyBackupSetUpViewModel = viewModel(keyBackupState: .enabled, recoveryState: .disabled)
    static let keyBackupDisabledViewModel = viewModel(keyBackupState: .unknown, recoveryState: .disabled)
    static let recoveryIncompleteViewModel = viewModel(keyBackupState: .enabled, recoveryState: .incomplete)
    
    static var previews: some View {
        ElementNavigationStack {
            SecureBackupScreen(context: bothSetupViewModel.context)
        }
        .snapshotPreferences(expect: bothSetupViewModel.context.observe(\.viewState.keyBackupState).map { $0 == .enabled })
        .previewDisplayName("Both setup")
        
        ElementNavigationStack {
            SecureBackupScreen(context: onlyKeyBackupSetUpViewModel.context)
        }
        .snapshotPreferences(expect: onlyKeyBackupSetUpViewModel.context.observe(\.viewState.keyBackupState).map { $0 == .enabled })
        .previewDisplayName("Only key backup setup")
        
        ElementNavigationStack {
            SecureBackupScreen(context: keyBackupDisabledViewModel.context)
        }
        .snapshotPreferences(expect: keyBackupDisabledViewModel.context.observe(\.viewState.keyBackupState).map { $0 == .unknown })
        .previewDisplayName("Key backup disabled")
        
        ElementNavigationStack {
            SecureBackupScreen(context: recoveryIncompleteViewModel.context)
        }
        .snapshotPreferences(expect: recoveryIncompleteViewModel.context.observe(\.viewState.recoveryState).map { $0 == .incomplete })
        .previewDisplayName("Recovery incomplete")
    }
    
    static func viewModel(keyBackupState: SecureBackupKeyBackupState,
                          recoveryState: SecureBackupRecoveryState) -> SecureBackupScreenViewModelType {
        let backupController = SecureBackupControllerMock()
        backupController.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(keyBackupState).asCurrentValuePublisher()
        backupController.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(recoveryState).asCurrentValuePublisher()
        // WITLY SEAM (lost-backup)
        backupController.witlyHasBackupOnServer = keyBackupState == .enabled ? true : nil
        backupController.witlyIsBackupOnServerReturnValue = backupController.witlyHasBackupOnServer
        
        return SecureBackupScreenViewModel(secureBackupController: backupController,
                                           userIndicatorController: UserIndicatorControllerMock(),
                                           chatBackupDetailsURL: .sharedPublicDirectory)
    }
}
