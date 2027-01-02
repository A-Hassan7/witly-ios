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

/// On "Confirm your digital identity" once nothing is left to confirm with.
enum WitlyLockedAccountA11yIdentifiers {
    static let startFresh = "witly-locked-account-start-fresh"
    static let checkedAgain = "witly-locked-account-checked-again"
    static let delete = "witly-locked-account-delete"
}

struct WitlyAccountDeletionScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var context: WitlyAccountDeletionScreenViewModelType.Context
    /// Without a page to go back to. The other steps have a button of their own.
    var hasCloseButton = false
    
    /// Explain, verify and confirm share one page, as in the design; the other steps are status screens.
    private var isGuidedStep: Bool {
        switch context.viewState.step {
        case .explain, .reauthenticate, .confirm: true
        case .checking, .deleting, .deleted, .unavailable, .outcomeUnknown, .deletionPending: false
        }
    }
    
    var body: some View {
        Group {
            if context.viewState.step == .checking {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.compound.bgSubtleSecondaryLevel0)
            } else if isGuidedStep {
                guidedLayout
            } else {
                stepForm
            }
        }
        .navigationTitle(L10n.actionDeleteAccount)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
        .navigationBarBackButtonHidden(context.viewState.mustStay)
        .toolbar {
            if hasCloseButton, isGuidedStep || context.viewState.step == .checking {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close) { context.send(viewAction: .close) }
                }
            }
        }
        .interactiveDismissDisabled(context.viewState.mustStay)
    }
    
    private var stepForm: some View {
        Form {
            switch context.viewState.step {
            case .deleting: deletingSection
            case .deleted: deletedSection
            case .unavailable: unavailableSection
            case .outcomeUnknown: outcomeUnknownSection
            case .deletionPending: deletionPendingSection
            case .checking, .explain, .reauthenticate, .confirm: EmptyView()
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
                confirmSection
                
                if let message = context.viewState.failure?.message {
                    failureText(message)
                }
                
                Button(L10n.actionCancel) { context.send(viewAction: .close) }
                    .buttonStyle(.compound(.tertiary))
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.compound.bgSubtleSecondaryLevel0)
    }
    
    private var warningCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningTitle)
                .font(.compound.bodyLGSemibold)
                .foregroundColor(.compound.textPrimary)
                .accessibilityAddTraits(.isHeader)
            bullet(UntranslatedL10n.screenWitlyAccountDeletionWarningChats)
            bullet(UntranslatedL10n.screenWitlyAccountDeletionWarningApps)
            bullet(UntranslatedL10n.screenWitlyAccountDeletionWarningKnows)
            bullet(UntranslatedL10n.screenWitlyAccountDeletionWarningCreations)
            bullet(UntranslatedL10n.screenWitlyAccountDeletionWarningCredits)
            bullet(UntranslatedL10n.screenWitlyAccountDeletionWarningAccounts)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningNote)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textSecondary)
                .padding(.top, 6)
        }
        .card()
    }
    
    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "•")
                .foregroundColor(.compound.textSecondary)
                .accessibilityHidden(true)
            Text(text)
                .foregroundColor(.compound.textPrimary)
        }
        .font(.compound.bodyLG)
    }
    
    private var verifySection: some View {
        step(UntranslatedL10n.screenWitlyAccountDeletionStepOne) {
            cardTitle(UntranslatedL10n.screenWitlyAccountDeletionVerifyHeader)
            guidedText(UntranslatedL10n.screenWitlyAccountDeletionVerifyMessage)
            verifyControls
        }
    }
    
    private func step(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(label)
                .padding(.horizontal, ListRowPadding.horizontal)
            VStack(alignment: .leading, spacing: 12, content: content)
                .card()
        }
    }
    
    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyLGSemibold)
            .foregroundColor(.compound.textPrimary)
            .accessibilityAddTraits(.isHeader)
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
        if case .apple = method {
            appleButton(method.title)
        } else if method.isOAuth {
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
    
    /// Apple's own look: black on light, white on dark.
    private func appleButton(_ title: String) -> some View {
        Button { context.send(viewAction: .submitReauthentication) } label: {
            Text(title)
                .font(.compound.bodyLGSemibold)
                .foregroundColor(colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(colorScheme == .dark ? Color.white : .black, in: Capsule())
        }
        .buttonStyle(.plain)
        .opacity(context.viewState.isWorking ? 0.5 : 1)
        .disabled(context.viewState.isWorking)
    }
    
    private func submitButton(_ title: String, isEnabled: Bool) -> some View {
        Button(title) { context.send(viewAction: .submitReauthentication) }
            .buttonStyle(.compound(.secondary))
            .disabled(!isEnabled || context.viewState.isWorking)
    }
    
    private var confirmSection: some View {
        step(UntranslatedL10n.screenWitlyAccountDeletionStepTwo) {
            cardTitle(UntranslatedL10n.screenWitlyAccountDeletionConfirmHeader)
            guidedText(UntranslatedL10n.screenWitlyAccountDeletionConfirmMessage)
            
            TextField(UntranslatedL10n.screenWitlyAccountDeletionConfirmPlaceholder,
                      text: $context.confirmation)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .textFieldBackground()
                .disabled(context.viewState.step != .confirm)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.confirmationField)
            
            Button(UntranslatedL10n.screenWitlyAccountDeletionDeleteButton, role: .destructive) {
                context.send(viewAction: .submitDeletion)
            }
            .buttonStyle(.compound(.primary))
            .disabled(!context.viewState.canSubmitDeletion)
            .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.deleteButton)
        }
    }
    
    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodySMSemibold)
            .foregroundColor(.compound.textSecondary)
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
            bodyText(UntranslatedL10n.screenWitlyAccountDeletionDeletingMessage)
        }
    }
    
    private var deletedSection: some View {
        Section {
            ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountDeletionDeletedTitle),
                    kind: .label)
            Button(UntranslatedL10n.screenWitlyAccountDeletionDeletedButton) { context.send(viewAction: .finish) }
                .buttonStyle(.compound(.primary))
                .padding(ListRowPadding.horizontal)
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
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: 24))
    }
    
    func textFieldBackground() -> some View {
        padding(14)
            .background(Color.compound.bgSubtleSecondaryLevel0, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Text

extension WitlyReauthMethod {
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
        case .unavailable, .homeserverOutdated: UntranslatedL10n.screenWitlyAccountDeletionErrorUnavailable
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
        
        func deletionProgress() async -> WitlyDeletionProgress {
            .running
        }
    }
    
    static let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                               deletionService: PreviewDeletionService(),
                                                               acceptedDeletion: .init(userID: "", defaults: nil))
    
    static let confirmViewModel = {
        let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                            deletionService: PreviewDeletionService(),
                                                            acceptedDeletion: .init(userID: "", defaults: nil))
        viewModel.state.step = .confirm
        viewModel.state.bindings.confirmation =
            WitlyAccountDeletionScreenViewState.confirmationPhrase
        return viewModel
    }()
    
    static let outcomeUnknownViewModel = viewModel(at: .outcomeUnknown)
    static let deletingViewModel = viewModel(at: .deleting)
    static let deletedViewModel = viewModel(at: .deleted)
    static let pendingViewModel = viewModel(at: .deletionPending)
    
    static func viewModel(at step: WitlyAccountDeletionStep) -> WitlyAccountDeletionScreenViewModel {
        let viewModel = WitlyAccountDeletionScreenViewModel(accountService: PreviewAccountService(),
                                                            deletionService: PreviewDeletionService(),
                                                            acceptedDeletion: .init(userID: "", defaults: nil))
        viewModel.state.step = step
        return viewModel
    }
    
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
        
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: deletingViewModel.context)
        }
        .previewDisplayName("Deleting")
        
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: deletedViewModel.context)
        }
        .previewDisplayName("Deleted")
        
        ElementNavigationStack {
            WitlyAccountDeletionScreen(context: pendingViewModel.context)
        }
        .previewDisplayName("Takes long")
    }
}
