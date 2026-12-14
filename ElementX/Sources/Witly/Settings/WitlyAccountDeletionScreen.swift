//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyAccountDeletionA11yIdentifiers {
    static let settingsRow = "witly-account-delete"
    static let confirmationField = "witly-account-delete-confirmation"
    static let deleteButton = "witly-account-delete-submit"
}

struct WitlyAccountDeletionScreen: View {
    @Bindable var context: WitlyAccountDeletionScreenViewModelType.Context
    
    var body: some View {
        Form {
            switch context.viewState.step {
            case .explain: explainSection
            case .reauthenticate: reauthenticateSections
            case .confirm: confirmSection
            case .deleting: deletingSection
            case .unavailable: unavailableSection
            case .outcomeUnknown: outcomeUnknownSection
            case .deletionPending: deletionPendingSection
            }
            
            if let message = context.viewState.failure?.message {
                Section {
                    Text(message)
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .padding(.horizontal, ListRowPadding.horizontal)
                        .padding(.vertical, 8)
                }
            }
        }
        .compoundList()
        .navigationTitle(L10n.actionDeleteAccount)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(context.viewState.step == .deleting)
    }
    
    // MARK: - Steps
    
    private var explainSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionExplainTitle), kind: .label)
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionExplainBody)
            ListRow(label: .action(title: L10n.actionContinue, icon: \.delete, role: .destructive),
                    details: .isWaiting(context.viewState.isWorking),
                    kind: .button { context.send(viewAction: .begin) })
                .disabled(context.viewState.isWorking)
        }
    }
    
    @ViewBuilder
    private var reauthenticateSections: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionReauthTitle), kind: .label)
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionReauthMessage)
        }
        
        if context.viewState.methods.count > 1 {
            Section {
                ForEach(context.viewState.methods, id: \.self) { method in
                    ListRow(label: .plain(title: method.title),
                            details: context.viewState.selectedMethod == method ? .icon(Image(systemName: "checkmark")) : nil,
                            kind: .button { context.send(viewAction: .selectMethod(method)) })
                }
            }
        }
        
        if let method = context.viewState.selectedMethod {
            Section {
                methodInput(for: method)
            }
        }
    }
    
    @ViewBuilder
    private func methodInput(for method: WitlyReauthMethod) -> some View {
        if method.isOAuth {
            ListRow(label: .plain(title: method.title),
                    details: .isWaiting(context.viewState.isWorking),
                    kind: .button { context.send(viewAction: .submitReauthentication) })
                .disabled(context.viewState.isWorking)
        } else if case .password = method {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionPassword),
                    kind: .secureField(text: $context.secret))
            submitRow(UntranslatedL10n.screenWitlyAccountDeletionVerify, isEnabled: !context.secret.isEmpty)
        } else if context.viewState.isCodeSent {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionCode),
                    kind: .textField(text: $context.secret))
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
            submitRow(UntranslatedL10n.screenWitlyAccountDeletionVerify, isEnabled: !context.secret.isEmpty)
        } else {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionSendCode),
                    details: .isWaiting(context.viewState.isWorking),
                    kind: .button { context.send(viewAction: .sendCode) })
                .disabled(context.viewState.isWorking)
        }
    }
    
    private func submitRow(_ title: String, isEnabled: Bool) -> some View {
        ListRow(label: .plain(title: title),
                details: .isWaiting(context.viewState.isWorking),
                kind: .button { context.send(viewAction: .submitReauthentication) })
            .disabled(!isEnabled || context.viewState.isWorking)
    }
    
    private var confirmSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionConfirmTitle), kind: .label)
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionConfirmMessage)
            ListRow(label: .plain(title: WitlyAccountDeletionScreenViewState.confirmationPhrase),
                    kind: .textField(text: $context.confirmation))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.confirmationField)
            ListRow(label: .action(title: UntranslatedL10n.screenWitlyAccountDeletionDeleteButton,
                                   icon: \.delete,
                                   role: .destructive),
                    kind: .button { context.send(viewAction: .submitDeletion) })
                .disabled(!context.viewState.canSubmitDeletion)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.deleteButton)
        }
    }
    
    private var deletingSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionDeleting),
                    details: .isWaiting(true),
                    kind: .label)
        }
    }
    
    private var unavailableSection: some View {
        Section {
            ListRow(label: .action(title: L10n.actionClose, icon: \.close),
                    kind: .button { context.send(viewAction: .close) })
        }
    }
    
    private var outcomeUnknownSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownTitle), kind: .label)
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownMessage)
            ListRow(label: .action(title: L10n.actionClose, icon: \.close),
                    kind: .button { context.send(viewAction: .close) })
        }
    }
    
    private var deletionPendingSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionPendingTitle), kind: .label)
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionPendingMessage)
            ListRow(label: .action(title: L10n.actionClose, icon: \.close),
                    kind: .button { context.send(viewAction: .close) })
        }
    }
    
    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyMD)
            .foregroundColor(.compound.textSecondary)
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 8)
    }
}

// MARK: - Text

private extension WitlyReauthMethod {
    var title: String {
        switch self {
        case .google: UntranslatedL10n.screenWitlyAccountDeletionMethodGoogle
        case .apple: UntranslatedL10n.screenWitlyAccountDeletionMethodApple
        case .microsoft: UntranslatedL10n.screenWitlyAccountDeletionMethodMicrosoft
        case .password: UntranslatedL10n.screenWitlyAccountDeletionMethodPassword
        case .emailCode: UntranslatedL10n.screenWitlyAccountDeletionMethodEmailCode
        case .phoneCode: UntranslatedL10n.screenWitlyAccountDeletionMethodPhoneCode
        }
    }
}

extension WitlyAccountDeletionError {
    /// `nil` for outcomes that need no message (a cancelled provider sheet).
    var message: String? {
        switch self {
        case .reauthCancelled: nil
        case .unavailable: UntranslatedL10n.screenWitlyAccountDeletionErrorUnavailable
        case .networkUnavailable: UntranslatedL10n.screenWitlyAccountDeletionErrorNetwork
        case .notSignedIn: UntranslatedL10n.screenWitlyAccountDeletionErrorNotSignedIn
        case .reauthFailed: UntranslatedL10n.screenWitlyAccountDeletionErrorReauthFailed
        case .differentAccount: UntranslatedL10n.screenWitlyAccountDeletionErrorDifferentAccount
        case .challengeRequired, .challengeInvalid, .challengeExpired: UntranslatedL10n.screenWitlyAccountDeletionErrorChallengeExpired
        case .freshAuthRequired: UntranslatedL10n.screenWitlyAccountDeletionErrorFreshAuthRequired
        case .invalidSessionClaims: UntranslatedL10n.screenWitlyAccountDeletionErrorInvalidSessionClaims
        case .reauthUnavailable: UntranslatedL10n.screenWitlyAccountDeletionErrorReauthUnavailable
        case .rejected: UntranslatedL10n.screenWitlyAccountDeletionErrorRejected
        case .challengeUnavailable: UntranslatedL10n.screenWitlyAccountDeletionErrorChallengeUnavailable
        case .outcomeUnknown, .deletionPending: nil // The dedicated screens carry the explanation.
        }
    }
}

// MARK: - Previews

struct WitlyAccountDeletionScreen_Previews: PreviewProvider {
    private struct PreviewAccountService: WitlyAccountServiceProtocol {
        func identity() async throws -> WitlyAccountIdentity {
            WitlyAccountIdentity(user: SupabaseUser(id: "preview", email: "alex@example.com", phone: nil,
                                                    emailConfirmedAt: "2026-01-01T00:00:00Z",
                                                    appMetadata: SupabaseAppMetadata(provider: "google", providers: ["google"])))
        }
        
        func credits() async throws -> WitlyCreditsState {
            .unavailable
        }
    }
    
    private struct PreviewDeletionService: WitlyAccountDeletionServiceProtocol {
        func requestChallenge() async throws -> WitlyDeletionChallenge {
            throw WitlyAccountDeletionError.unavailable
        }
        
        func startReauthentication(_ method: WitlyReauthMethod) async throws { }
        func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential {
            throw WitlyAccountDeletionError.reauthFailed
        }
        
        func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws { }
    }
    
    static let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                               deletionService: PreviewDeletionService())
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: viewModel.context)
        }
    }
}
