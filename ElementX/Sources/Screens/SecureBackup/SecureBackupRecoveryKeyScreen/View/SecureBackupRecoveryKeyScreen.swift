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

struct SecureBackupRecoveryKeyScreen: View {
    @Bindable var context: SecureBackupRecoveryKeyScreenViewModel.Context
    @FocusState private var focused
    private let textFieldIdentifier = "textFieldIdentifier"
    
    var body: some View {
        FullscreenDialog(witlyButtons: witlyButtons, witlyFades: witlyButtons == .scrollOnSmallPhone) { // WITLY SEAM (dialog buttons)
            ScrollViewReader { reader in
                mainContent
                    .onChange(of: focused) { _, newValue in
                        guard newValue == true else { return }
                        reader.scrollTo(textFieldIdentifier)
                    }
            }
        } bottomContent: {
            footer
        }
        .toolbar { toolbar }
        .toolbar(.visible, for: .navigationBar)
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .navigationBarBackButtonHidden(context.viewState.hidesBackButton) // WITLY SEAM (log-out question)
        .presentationDetents([.large]) // When pushed on to a smaller sheet.
        .interactiveDismissDisabled()
        .alert(item: $context.alertInfo)
        .onChange(of: context.viewState.witlyKeyProblem) { _, problem in // WITLY SEAM (new-code)
            if let problem {
                AccessibilityNotification.Announcement(problem).post()
            }
        }
        .onChange(of: context.viewState.witlyIsCodeReplaced) { // WITLY SEAM (new-code)
            AccessibilityNotification.Announcement([context.viewState.title, context.viewState.subtitle].compactMap(\.self).joined(separator: ". ")).post()
        }
    }
    
    /// WITLY SEAM (dialog buttons): the same before and after a code was entered. Only a page without a text field has the fades.
    private var witlyButtons: WitlyDialogButtons {
        switch context.viewState.mode {
        case .setupRecovery, .changeRecovery, .unknown: .scrollOnSmallPhone
        case .fixRecovery, .checkRecovery: .scrollWithLargeText
        }
    }
    
    private var mainContent: some View {
        VStack(spacing: 48) {
            header
            
            if !context.viewState.isCompleted {
                switch context.viewState.mode {
                case _ where context.viewState.witlyNoNewCode != nil: // WITLY SEAM (new-code)
                    EmptyView()
                case .setupRecovery, .changeRecovery:
                    generateRecoveryKeySection
                case .fixRecovery:
                    confirmRecoveryKeySection
                case .checkRecovery:
                    checkRecoveryKeySection
                case .unknown:
                    EmptyView()
                }
            }
        }
    }
    
    private var header: some View {
        VStack(spacing: 16) {
            BigIcon(icon: context.viewState.icon, style: context.viewState.iconStyle)
            
            Text(context.viewState.title)
                .foregroundColor(.compound.textPrimary)
                .font(.compound.headingMDBold)
                .multilineTextAlignment(.center)
            
            if let subtitle = context.viewState.subtitle {
                Text(subtitle)
                    .foregroundColor(.compound.textSecondary)
                    .font(.compound.bodyMD)
                    .multilineTextAlignment(.center)
            }
            
            if let notice = context.viewState.completionNotice {
                Text(notice)
                    .foregroundColor(.compound.textSecondary)
                    .font(.compound.bodyMD)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
            }
        }
    }
    
    @ViewBuilder
    private var footer: some View {
        switch context.viewState.mode {
        case _ where context.viewState.isCompleted:
            completedActionButtons
        case _ where context.viewState.witlyNoNewCode != nil: // WITLY SEAM (new-code)
            witlyNoNewCodeButtons
        case _ where context.viewState.witlyIsCodeFound: // WITLY SEAM (new-code)
            witlyCodeFoundButton
        case .setupRecovery, .changeRecovery:
            recoveryCreatedActionButtons
        case .fixRecovery:
            incompleteVerificationActionButtons
        case .checkRecovery:
            checkActionButtons
        case .unknown:
            EmptyView()
        }
    }
    
    private var incompleteVerificationActionButtons: some View {
        VStack(spacing: 16) {
            WitlySteadyButton { // WITLY SEAM (slow scroll)
                context.send(viewAction: .confirmKey)
            } label: {
                Text(context.viewState.witlyIsCodeReplaced ? L10n.screenIdentityConfirmationUseRecoveryKey : L10n.actionConfirm) // WITLY SEAM (new-code)
            }
            .buttonStyle(.compound(.primary))
            .disabled(context.confirmationRecoveryKey.isEmpty)
            .accessibilityIdentifier(A11yIdentifiers.secureBackupRecoveryKeyScreen.confirm)
        }
    }
    
    private var checkActionButtons: some View {
        // WITLY SEAM (slow scroll, new-code)
        WitlySteadyButton(context.viewState.witlyIsCodeReplaced ? L10n.screenIdentityConfirmationUseRecoveryKey : L10n.actionContinue) {
            context.send(viewAction: .submitCheckedKey)
        }
        .buttonStyle(.compound(.primary))
        .disabled(context.confirmationRecoveryKey.isEmpty || context.viewState.keyValidity == .checking)
        .accessibilityIdentifier(A11yIdentifiers.secureBackupRecoveryKeyScreen.confirm)
    }
    
    private var completedActionButtons: some View {
        WitlySteadyButton(context.viewState.completionButtonTitle) { // WITLY SEAM (slow scroll)
            context.send(viewAction: .complete)
        }
        .buttonStyle(.compound(.primary))
        .accessibilityIdentifier(A11yIdentifiers.secureBackupRecoveryKeyScreen.finish)
    }
    
    /// WITLY SEAM (new-code)
    @ViewBuilder
    private var witlyNoNewCodeButtons: some View {
        if context.viewState.witlyNoNewCode == .unseen {
            WitlySteadyButton(UntranslatedL10n.screenWitlySecurityShowCode) { context.send(viewAction: .witlyShowCode) }
                .buttonStyle(.compound(.primary))
        } else {
            VStack(spacing: 16) {
                WitlySteadyButton(L10n.actionTryAgain) { context.send(viewAction: .witlyTryAgain) }
                    .buttonStyle(.compound(.primary))
                WitlySteadyButton(L10n.actionCancel) { context.send(viewAction: .cancel) }
                    .buttonStyle(.compound(.secondary))
            }
        }
    }
    
    /// WITLY SEAM (new-code)
    private var witlyCodeFoundButton: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlySecurityCodeKept) { context.send(viewAction: .witlyCodeWasSaved) }
            .buttonStyle(.compound(.primary))
    }
    
    private var recoveryCreatedActionButtons: some View {
        VStack(spacing: 16) {
            if let recoveryKey = context.viewState.recoveryKey {
                ShareLink(item: recoveryKey) {
                    Label(L10n.screenRecoveryKeySaveAction, icon: \.download)
                }
                // WITLY SEAM (slow scroll): one press for both, or "Continue" can stay grey after the code was saved.
                .buttonStyle(WitlySteadyShareStyle { context.send(viewAction: .keySaved) })
            }
            
            WitlySteadyButton { // WITLY SEAM (slow scroll)
                context.send(viewAction: .confirmKeySaved)
            } label: {
                Text(L10n.actionContinue)
            }
            .buttonStyle(.compound(.primary))
            .disabled(context.viewState.recoveryKey == nil || context.viewState.doneButtonEnabled == false)
            .accessibilityIdentifier(A11yIdentifiers.secureBackupRecoveryKeyScreen.done)
        }
    }
    
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if context.viewState.isModallyPresented, !context.viewState.isCompleted, context.viewState.witlyCanLeave { // WITLY SEAM (new-code)
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.actionCancel) {
                    context.send(viewAction: .cancel)
                }
            }
        }
    }
    
    private var generateRecoveryKeySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.commonRecoveryKey)
                .foregroundColor(.compound.textPrimary)
                .font(.compound.bodySMSemibold)
                .padding(.leading, 16)
            
            ZStack {
                RecoveryKeyView(recoveryKey: "", isInvisibleForLayout: true) { }
                
                if let recoveryKey = context.viewState.recoveryKey { // WITLY SEAM (new-code)
                    RecoveryKeyView(recoveryKey: recoveryKey) {
                        context.send(viewAction: .copyKey)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(Color.compound.bgSubtleSecondaryLevel0)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            
            if let subtitle = context.viewState.recoveryKeySubtitle {
                Text(subtitle)
                    .foregroundColor(.compound.textSecondary)
                    .font(.compound.bodySM)
                    .padding(.leading, 16)
            }
        }
    }
    
    private var checkRecoveryKeySection: some View {
        SecureField(L10n.screenRecoveryKeyConfirmKeyPlaceholder, text: $context.confirmationRecoveryKey)
            .focused($focused)
            .witlyDialogField() // WITLY SEAM (dialog buttons)
            .textFieldStyle(.compound(.plain(.secure(hideLabel: L10n.a11yHidePassword, showLabel: L10n.a11yShowPassword)),
                                      labelText: L10n.screenRecoveryKeyCheckKeyTitle,
                                      footerText: context.viewState.witlyKeyProblem, // WITLY SEAM (new-code)
                                      state: context.viewState.witlyIsKeyProblemRed ? .error : .default,
                                      accessibilityIdentifier: A11yIdentifiers.secureBackupRecoveryKeyScreen.recoveryKeyField))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit { context.send(viewAction: .submitCheckedKey) }
            .onChange(of: context.confirmationRecoveryKey) { _, _ in
                context.send(viewAction: .checkedKeyChanged)
            }
            .onAppear { focused = true }
    }
    
    private var confirmRecoveryKeySection: some View {
        SecureField(L10n.screenRecoveryKeyConfirmKeyPlaceholder, text: $context.confirmationRecoveryKey)
            .focused($focused)
            .witlyDialogField() // WITLY SEAM (dialog buttons)
            .textFieldStyle(.compound(.plain(.secure(hideLabel: L10n.a11yHidePassword, showLabel: L10n.a11yShowPassword)),
                                      labelText: L10n.commonRecoveryKey,
                                      // WITLY SEAM (new-code): the same as when a key is checked. Element shows an alert.
                                      footerText: context.viewState.witlyKeyProblem ?? context.viewState.recoveryKeySubtitle,
                                      state: context.viewState.witlyIsKeyProblemRed ? .error : .default,
                                      accessibilityIdentifier: A11yIdentifiers.secureBackupRecoveryKeyScreen.recoveryKeyField))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit {
                context.send(viewAction: .confirmKey)
            }
            .onChange(of: context.confirmationRecoveryKey) { _, _ in context.send(viewAction: .checkedKeyChanged) } // WITLY SEAM (new-code)
            .id(textFieldIdentifier)
    }
}

private struct RecoveryKeyView: View {
    /// The recovery key to show. This can be blank if `isInvisibleForLayout` is `true.`
    let recoveryKey: String
    /// Hides the view, laying it out with the expected key size so that the superview can have a consistent size.
    var isInvisibleForLayout = false
    /// The action performed when tapping the copy button.
    let copyAction: () -> Void
    
    private let placeholderRecoveryKey = Array(repeating: "XXXX", count: 12).joined(separator: " ")
    
    var body: some View {
        HStack(spacing: 8) {
            Text(isInvisibleForLayout ? placeholderRecoveryKey : recoveryKey)
                .foregroundColor(.compound.textSecondary)
                .font(.compound.bodyLG.monospaced())
                .frame(maxWidth: .infinity, alignment: .leading)
            
            Button(action: copyAction) {
                CompoundIcon(\.copy)
            }
            .tint(.compound.iconSecondary)
            .accessibilityLabel(L10n.actionCopy)
            .accessibilityIdentifier(A11yIdentifiers.secureBackupRecoveryKeyScreen.copyRecoveryKey)
        }
        .opacity(isInvisibleForLayout ? 0 : 1)
        .accessibilityHidden(isInvisibleForLayout)
    }
}

// MARK: - Previews

@available(iOS 26.0, *)
struct SecureBackupRecoveryKeyScreen_Previews: PreviewProvider, TestablePreview {
    static let key = "EsTM njec uHYA yHmh dQdW Nj4o bNRU 9jMN XGMc KUNM UFr5 R8GY"
    static let setupViewModel = viewModel(recoveryState: .enabled, key: key)
    static let incompleteViewModel = viewModel(recoveryState: .incomplete)
    static let unknownViewModel = viewModel(recoveryState: .unknown)
    static let completedViewModel = viewModel(recoveryState: .enabled, key: key, isCompleted: true)
    static let setupCompletedViewModel = viewModel(recoveryState: .disabled, key: key, isCompleted: true)
    static let checkViewModel = viewModel(recoveryState: .enabled, isCheckingKey: true)
    static let checkInvalidViewModel = viewModel(recoveryState: .enabled, isCheckingKey: true, enteredKey: "Not the key", checkResult: .failure(.failedConfirmingRecoveryKey))
    static let checkCompletedViewModel = viewModel(recoveryState: .enabled, isCheckingKey: true, enteredKey: key)
    
    static var previews: some View {
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: setupViewModel.context)
        }
        .snapshotPreferences(expect: setupViewModel.context.observe(\.viewState.recoveryKey).map { $0 != nil })
        .previewDisplayName("Set up")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: incompleteViewModel.context)
        }
        .previewDisplayName("Incomplete")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: unknownViewModel.context)
        }
        .previewDisplayName("Unknown")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: completedViewModel.context)
        }
        .snapshotPreferences(expect: completedViewModel.context.observe(\.viewState.isCompleted))
        .previewDisplayName("Change completed")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: setupCompletedViewModel.context)
        }
        .snapshotPreferences(expect: setupCompletedViewModel.context.observe(\.viewState.isCompleted))
        .previewDisplayName("Set up completed")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: checkViewModel.context)
        }
        .previewDisplayName("Check")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: checkInvalidViewModel.context)
        }
        .snapshotPreferences(expect: checkInvalidViewModel.context.observe(\.viewState.keyValidity).map { $0 == .invalid })
        .previewDisplayName("Check incorrect")
        
        ElementNavigationStack {
            SecureBackupRecoveryKeyScreen(context: checkCompletedViewModel.context)
        }
        .snapshotPreferences(expect: checkCompletedViewModel.context.observe(\.viewState.isCompleted))
        .previewDisplayName("Check completed")
    }
    
    static func viewModel(recoveryState: SecureBackupRecoveryState,
                          key: String? = nil,
                          isCompleted: Bool = false,
                          isCheckingKey: Bool = false,
                          enteredKey: String? = nil,
                          checkResult: Result<Void, SecureBackupControllerError> = .success(())) -> SecureBackupRecoveryKeyScreenViewModelType {
        let backupController = SecureBackupControllerMock()
        backupController.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(recoveryState).asCurrentValuePublisher()
        
        if let key {
            backupController.generateRecoveryKeyReturnValue = key
        }
        
        backupController.activateRecoveryKeyReturnValue = .success(())
        backupController.checkRecoveryKeyReturnValue = checkResult
        backupController.witlyIsBackupOnServerReturnValue = true // WITLY SEAM (log-out question)
        
        let viewModel = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: backupController,
                                                               userIndicatorController: UserIndicatorControllerMock(),
                                                               isModallyPresented: true,
                                                               isCheckingKey: isCheckingKey)
        
        if let enteredKey {
            viewModel.context.confirmationRecoveryKey = enteredKey
            viewModel.context.send(viewAction: .submitCheckedKey)
        }
        
        if isCompleted, !isCheckingKey {
            viewModel.context.send(viewAction: .confirmKeySaved)
            viewModel.context.alertInfo?.primaryButton.action?()
        }
        
        return viewModel
    }
}
