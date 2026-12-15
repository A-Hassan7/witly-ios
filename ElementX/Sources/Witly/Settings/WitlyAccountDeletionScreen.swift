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
    
    /// Explain, verify and confirm share one page, as in the design; the other steps are status screens.
    private var isGuidedStep: Bool {
        switch context.viewState.step {
        case .explain, .reauthenticate, .confirm: true
        case .deleting, .unavailable, .outcomeUnknown, .deletionPending: false
        }
    }
    
    var body: some View {
        Group {
            if isGuidedStep {
                guidedLayout
            } else {
                stepForm
            }
        }
        .navigationTitle(L10n.actionDeleteAccount)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(context.viewState.step == .deleting)
    }
    
    private var stepForm: some View {
        Form {
            switch context.viewState.step {
            case .deleting: deletingSection
            case .unavailable: unavailableSection
            case .outcomeUnknown: outcomeUnknownSection
            case .deletionPending: deletionPendingSection
            case .explain, .reauthenticate, .confirm: EmptyView()
            }
            
            if let message = context.viewState.failure?.message {
                Section {
                    failureText(message)
                }
            }
        }
        .compoundList()
    }
    
    // MARK: - Guided page
    
    private var guidedLayout: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                warningCard
                verifySection
                Divider()
                confirmSection
                
                if let message = context.viewState.failure?.message {
                    failureText(message)
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.compound.bgCanvasDefault)
    }
    
    private var warningCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningTitle)
                .font(.compound.bodyLGSemibold)
                .foregroundColor(.compound.textCriticalPrimary)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningBody)
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textPrimary)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningNote)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.compound.bgCriticalSubtle, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
    
    private var verifySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(UntranslatedL10n.screenWitlyAccountDeletionVerifyHeader)
            guidedText(UntranslatedL10n.screenWitlyAccountDeletionVerifyMessage)
            verifyControls
        }
    }
    
    @ViewBuilder
    private var verifyControls: some View {
        switch context.viewState.step {
        case .explain:
            Button(UntranslatedL10n.screenWitlyAccountDeletionVerifyButton) {
                context.send(viewAction: .begin)
            }
            .buttonStyle(.compound(.secondary))
            .disabled(context.viewState.isWorking)
        case .reauthenticate:
            reauthenticationControls
        default:
            Label(UntranslatedL10n.screenWitlyAccountDeletionVerifyButton, icon: \.checkCircleSolid)
                .font(.compound.bodyLGSemibold)
                .foregroundColor(.compound.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
    }
    
    @ViewBuilder
    private var reauthenticationControls: some View {
        if context.viewState.methods.count > 1 {
            ForEach(context.viewState.methods, id: \.self) { method in
                Button {
                    context.send(viewAction: .selectMethod(method))
                } label: {
                    HStack(spacing: 8) {
                        Text(method.title)
                        if context.viewState.selectedMethod == method {
                            CompoundIcon(\.checkCircleSolid)
                        }
                    }
                }
                .buttonStyle(.compound(.secondary))
                .accessibilityAddTraits(context.viewState.selectedMethod == method ? .isSelected : [])
            }
        }
        
        if let method = context.viewState.selectedMethod {
            methodInput(for: method)
        }
    }
    
    @ViewBuilder
    private func methodInput(for method: WitlyReauthMethod) -> some View {
        if method.isOAuth {
            Button(method.title) { context.send(viewAction: .submitReauthentication) }
                .buttonStyle(.compound(.secondary))
                .disabled(context.viewState.isWorking)
        } else if case .password = method {
            SecureField(UntranslatedL10n.screenWitlyAccountDeletionPassword, text: $context.secret)
                .textFieldBackground()
            submitButton(UntranslatedL10n.screenWitlyAccountDeletionVerify,
                         isEnabled: !context.secret.isEmpty)
        } else if context.viewState.isCodeSent {
            TextField(UntranslatedL10n.screenWitlyAccountDeletionCode, text: $context.secret)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .textFieldBackground()
            submitButton(UntranslatedL10n.screenWitlyAccountDeletionVerify,
                         isEnabled: !context.secret.isEmpty)
        } else {
            Button(UntranslatedL10n.screenWitlyAccountDeletionSendCode) {
                context.send(viewAction: .sendCode)
            }
            .buttonStyle(.compound(.secondary))
            .disabled(context.viewState.isWorking)
        }
    }
    
    private func submitButton(_ title: String, isEnabled: Bool) -> some View {
        Button(title) { context.send(viewAction: .submitReauthentication) }
            .buttonStyle(.compound(.secondary))
            .disabled(!isEnabled || context.viewState.isWorking)
    }
    
    private var confirmSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(UntranslatedL10n.screenWitlyAccountDeletionConfirmHeader)
            guidedText(UntranslatedL10n.screenWitlyAccountDeletionConfirmMessage)
            
            TextField(UntranslatedL10n.screenWitlyAccountDeletionConfirmPlaceholder,
                      text: $context.confirmation)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .textFieldBackground()
                .disabled(context.viewState.step != .confirm)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.confirmationField)
            
            Button(UntranslatedL10n.screenWitlyAccountDeletionDeleteButton) {
                context.send(viewAction: .submitDeletion)
            }
            .buttonStyle(.compound(.primary))
            .disabled(!context.viewState.canSubmitDeletion)
            .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.deleteButton)
            
            Button(L10n.actionCancel) { context.send(viewAction: .close) }
                .buttonStyle(.compound(.secondary))
        }
    }
    
    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodySMSemibold)
            .foregroundColor(.compound.textSecondary)
            .textCase(.uppercase)
            .accessibilityAddTraits(.isHeader)
    }
    
    private func failureText(_ message: String) -> some View {
        Text(message)
            .font(.compound.bodyMD)
            .foregroundColor(.compound.textCriticalPrimary)
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 8)
    }
    
    // MARK: - Status steps
    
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
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownTitle),
                    kind: .label)
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownMessage)
            ListRow(label: .action(title: L10n.actionClose, icon: \.close),
                    kind: .button { context.send(viewAction: .close) })
        }
    }
    
    private var deletionPendingSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionPendingTitle),
                    kind: .label)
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
    
    private func guidedText(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyMD)
            .foregroundColor(.compound.textSecondary)
    }
}

private extension View {
    func textFieldBackground() -> some View {
        padding(14)
            .background(Color.compound.bgSubtleSecondaryLevel0, in: RoundedRectangle(cornerRadius: 12))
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
        case .challengeRequired, .challengeInvalid, .challengeExpired:
            UntranslatedL10n.screenWitlyAccountDeletionErrorChallengeExpired
        case .freshAuthRequired: UntranslatedL10n.screenWitlyAccountDeletionErrorFreshAuthRequired
        case .invalidSessionClaims:
            UntranslatedL10n.screenWitlyAccountDeletionErrorInvalidSessionClaims
        case .reauthUnavailable: UntranslatedL10n.screenWitlyAccountDeletionErrorReauthUnavailable
        case .rejected: UntranslatedL10n.screenWitlyAccountDeletionErrorRejected
        case .challengeUnavailable:
            UntranslatedL10n.screenWitlyAccountDeletionErrorChallengeUnavailable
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
        func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws
            -> WitlyFreshCredential {
            throw WitlyAccountDeletionError.reauthFailed
        }
        
        func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge)
            async throws
        { }
    }
    
    static let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                               deletionService: PreviewDeletionService())
    
    static let confirmViewModel = {
        let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                            deletionService: PreviewDeletionService())
        viewModel.state.step = .confirm
        viewModel.state.bindings.confirmation =
            WitlyAccountDeletionScreenViewState.confirmationPhrase
        return viewModel
    }()
    
    static let outcomeUnknownViewModel = {
        let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                            deletionService: PreviewDeletionService())
        viewModel.state.step = .outcomeUnknown
        return viewModel
    }()
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: viewModel.context)
        }
        .previewDisplayName("Verify")
        
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: confirmViewModel.context)
        }
        .previewDisplayName("Confirm")
        
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: outcomeUnknownViewModel.context)
        }
        .previewDisplayName("Outcome unknown")
    }
}
