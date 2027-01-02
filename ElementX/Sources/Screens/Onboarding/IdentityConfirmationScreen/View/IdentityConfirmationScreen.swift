//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

struct IdentityConfirmationScreen: View {
    @Bindable var context: IdentityConfirmationScreenViewModel.Context
    
    var shouldShowSkipButton: Bool {
        #if DEBUG
        !ProcessInfo.isRunningTests
        #else
        false
        #endif
    }
    
    var body: some View {
        FullscreenDialog {
            if context.viewState.isUnverified {
                screenHeader
            }
        } bottomContent: {
            if context.viewState.isUnverified {
                actionButtons
            }
        }
        .overlay {
            if !context.viewState.isUnverified {
                ProgressView()
            }
        }
        .toolbar { toolbar }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled()
        .alert(item: $context.alertInfo) // WITLY SEAM (log-out question)
    }
    
    // MARK: - Private
    
    private var screenHeader: some View {
        VStack(spacing: 0) {
            TitleAndIcon(title: witlyTitle, // WITLY SEAM (account-deletion, saved-code)
                         subtitle: witlySubtitle,
                         icon: \.lockSolid,
                         iconStyle: .defaultSolid) // WITLY SEAM (no Element links)
                .padding(.horizontal, 8)
            
            // WITLY SEAM (identity-reset): "Try again" found nothing new.
            if let message = witlyCheckedAgainMessage {
                Text(message)
                    .font(.compound.bodyMD)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.compound.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.top, 16)
                    .accessibilityIdentifier(WitlyLockedAccountA11yIdentifiers.checkedAgain)
                    .onAppear { AccessibilityNotification.Announcement(message).post() }
            }
            
            AccountInfoCardView(userProfile: context.viewState.userProfile,
                                mediaProvider: context.mediaProvider)
                .padding(.top, 24)
        }
        .onChange(of: context.viewState.witlySaysCodeHasChanged) { _, hasChanged in // WITLY SEAM (saved-code)
            if hasChanged {
                AccessibilityNotification.Announcement("\(witlyTitle). \(witlySubtitle)").post()
            }
        }
    }
    
    /// WITLY SEAM (account-deletion, saved-code)
    private var witlyTitle: String {
        if context.viewState.witlyIsLocked {
            UntranslatedL10n.screenWitlyLockedAccountTitle
        } else if context.viewState.witlySaysCodeHasChanged {
            UntranslatedL10n.screenWitlyCodeChangedTitle
        } else if context.viewState.witlyAsksForCode {
            UntranslatedL10n.screenWitlySavedCodeTitle
        } else {
            L10n.screenIdentityConfirmationTitle
        }
    }
    
    private var witlySubtitle: String {
        if context.viewState.witlyIsLocked {
            UntranslatedL10n.screenWitlyLockedAccountMessage
        } else if context.viewState.witlySaysCodeHasChanged {
            UntranslatedL10n.screenWitlyCodeChangedSaved
        } else if context.viewState.witlyAsksForCode {
            UntranslatedL10n.screenWitlySavedCodeSubtitle
        } else {
            L10n.screenIdentityConfirmationSubtitle
        }
    }
    
    /// WITLY SEAM (identity-reset)
    private var witlyCheckedAgainMessage: String? {
        guard context.viewState.witlyOffersCheckAgain else { return nil }
        return switch context.viewState.witlyCheckedAgain {
        case .unchanged: UntranslatedL10n.screenWitlyLockedAccountUnchanged
        case .noAnswer: UntranslatedL10n.screenWitlyLockedAccountNoAnswer
        case nil: nil
        }
    }
    
    private var actionButtons: some View {
        VStack(spacing: 16) {
            if let availableActions = context.viewState.availableActions, context.viewState.witlySavedCode != .trying { // WITLY SEAM (saved-code)
                let hasChanged = context.viewState.witlySaysCodeHasChanged
                let isSecond = context.viewState.witlySavedCode == .failed // Another button is the first one then.
                if hasChanged { // The one way that the text speaks of comes first.
                    witlyRecoveryCodeButton(isOutlined: false)
                } else if context.viewState.witlySavedCode == .failed {
                    Text(UntranslatedL10n.screenWitlySavedCodeFailed)
                        .font(.compound.bodyMD)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.compound.textPrimary)
                    
                    Button(UntranslatedL10n.screenWitlySavedCodeRetry) {
                        context.send(viewAction: .witlyRetrySavedCode)
                    }
                    .buttonStyle(.compound(.primary))
                }
                
                // WITLY SEAM (saved-code): only what works is offered, Element disables the other buttons instead.
                if availableActions.contains(.interactiveVerification) {
                    Button {
                        context.send(viewAction: .otherDevice)
                    } label: {
                        Label(L10n.screenIdentityConfirmationUseAnotherDevice, icon: \.devices)
                    }
                    .witlyButtonStyle(isOutlined: isSecond)
                }
                
                if availableActions.contains(.recovery), !hasChanged {
                    witlyRecoveryCodeButton(isOutlined: isSecond)
                }
                
                if context.viewState.witlyOffersReset { // WITLY SEAM (identity-reset)
                    Button(L10n.screenIdentityConfirmationCannotConfirm) {
                        context.send(viewAction: .reset)
                    }
                    .buttonStyle(.compound(availableActions.isEmpty ? .primary : .secondary))
                } else if context.viewState.witlyOffersCheckAgain {
                    if context.viewState.witlyIsLocked { // WITLY SEAM (start-fresh)
                        Button(UntranslatedL10n.screenWitlyStartFreshTitle) {
                            context.send(viewAction: .witlyStartFresh)
                        }
                        .buttonStyle(.compound(.primary))
                        .accessibilityIdentifier(WitlyLockedAccountA11yIdentifiers.startFresh)
                    }
                    
                    Button(L10n.actionTryAgain) {
                        context.send(viewAction: .witlyCheckAgain)
                    }
                    .witlyButtonStyle(isOutlined: context.viewState.witlyIsLocked)
                    
                    if context.viewState.witlyIsLocked { // WITLY SEAM (account-deletion)
                        Button(L10n.actionDeleteAccount, role: .destructive) {
                            context.send(viewAction: .witlyDeleteAccount)
                        }
                        .buttonStyle(.compound(.tertiary))
                        .accessibilityIdentifier(WitlyLockedAccountA11yIdentifiers.delete)
                    }
                } else if let lost = context.viewState.witlyLostCode { // WITLY SEAM (account-deletion)
                    Button(lost.question) {
                        context.send(viewAction: .witlyLostCode)
                    }
                    .buttonStyle(.compound(.tertiary))
                    .accessibilityIdentifier(WitlyLostCodeA11yIdentifiers.question)
                }
            } else {
                Button { /* Placeholder button, there is no action */ } label: {
                    Label {
                        Text(L10n.commonLoading)
                    } icon: {
                        ProgressView()
                            .tint(.compound.iconOnSolidPrimary)
                    }
                }
                .buttonStyle(.compound(.primary))
                .disabled(true)
            }
            
            WitlyItWasntMeButton() // WITLY SEAM (start-fresh): only after another device started fresh
            
            if shouldShowSkipButton {
                Button("\(L10n.actionSkip) 🙉") {
                    context.send(viewAction: .skip)
                }
                .buttonStyle(.compound(.tertiary))
            }
        }
    }
    
    private func witlyRecoveryCodeButton(isOutlined: Bool) -> some View {
        Button(L10n.screenIdentityConfirmationUseRecoveryKey) {
            context.send(viewAction: .recoveryKey)
        }
        .witlyButtonStyle(isOutlined: isOutlined)
    }
    
    @ToolbarContentBuilder
    var toolbar: some ToolbarContent {
        ToolbarItem(placement: .destructiveAction) {
            Button(L10n.screenIdentityConfirmationSignOut) {
                context.send(viewAction: .logout)
            }
        }
    }
}

// MARK: - Previews

@available(iOS 26.0, *)
struct IdentityConfirmationScreen_Previews: PreviewProvider, TestablePreview {
    static var viewModel = makeViewModel()
    static var loadingViewModel = makeViewModel(recoveryState: .unknown)
    static var noOptionsViewModel = makeViewModel(recoveryState: .disabled, hasDevicesToVerifyAgainst: false)
    
    static var previews: some View {
        ElementNavigationStack {
            IdentityConfirmationScreen(context: viewModel.context)
        }
        .previewDisplayName("Actions")
        .snapshotPreferences(expect: viewModel.context.observe(\.viewState.availableActions).map { actions in
            actions?.contains([.interactiveVerification, .recovery]) == true
        })
        
        ElementNavigationStack {
            IdentityConfirmationScreen(context: loadingViewModel.context)
        }
        .previewDisplayName("Loading")
        
        ElementNavigationStack {
            IdentityConfirmationScreen(context: noOptionsViewModel.context)
        }
        .previewDisplayName("No options")
        .snapshotPreferences(expect: noOptionsViewModel.context.observe(\.viewState.availableActions).map { $0 != nil })
    }
    
    static func makeViewModel(recoveryState: SecureBackupRecoveryState = .enabled,
                              hasDevicesToVerifyAgainst: Bool = true) -> IdentityConfirmationScreenViewModel {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(hasDevicesToVerifyAgainst)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = CurrentValuePublisher<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: recoveryState))
        
        return IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(),
                                                   witlyCanDeleteAccount: false) // WITLY SEAM (account-deletion)
    }
}
