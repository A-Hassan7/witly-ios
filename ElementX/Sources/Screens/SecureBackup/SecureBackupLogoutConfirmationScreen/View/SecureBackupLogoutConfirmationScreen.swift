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

struct SecureBackupLogoutConfirmationScreen: View {
    @Bindable var context: SecureBackupLogoutConfirmationScreenViewModel.Context
    
    @State private var navigationBarHeight: CGFloat = .zero
    @State private var contentHeight: CGFloat = .zero
    @State private var buttonsHeight: CGFloat = .zero
    // WITLY SEAM (sheet height)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var witlyHeightOnItsSide: CGFloat = .zero
    
    // WITLY SEAM (dialog buttons): less of it with large text on a small iPhone.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var topPadding: CGFloat {
        WitlyDialogButtons.topPadding(UIConstants.titleTopPaddingToNavigationBar, at: dynamicTypeSize, isSmallPhone: WitlyDialogButtons.isOnSmallPhone)
    }
    
    private let spacing = 16.0
    
    private var mode: SecureBackupLogoutConfirmationScreenViewMode {
        context.viewState.mode
    }
    
    /// WITLY SEAM (sheet height): the buttons would cover the whole question.
    private var witlyIsOnItsSide: Bool {
        mode == .confirmationOnly && verticalSizeClass == .compact
    }
    
    /// The height of the sheet when it is only as tall as its content, which is how the question is shown.
    private var fittedSheetHeight: CGFloat {
        navigationBarHeight + topPadding + contentHeight + spacing + buttonsHeight + UIConstants.actionButtonBottomPadding
    }
    
    var body: some View {
        Group { // WITLY SEAM (sheet height)
            if witlyIsOnItsSide {
                WitlyLogOutQuestionOnItsSide(context: context, height: $witlyHeightOnItsSide)
            } else {
                FullscreenDialog(topPadding: topPadding, spacing: spacing, witlyButtons: .scrollOnSmallPhone, witlyFades: true) { // WITLY SEAM (dialog buttons)
                    content
                } bottomContent: {
                    buttons
                }
            }
        }
        .toolbar { toolbar }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .toolbarVisibility(witlyIsOnItsSide ? .hidden : .visible, for: .navigationBar) // WITLY SEAM (sheet height)
        .witlyReadsSheetBar($navigationBarHeight) // WITLY SEAM (sheet height)
        // WITLY SEAM (sheet height): without a close button, "Cancel" can be below the screen on an iPhone on its side.
        .witlySheetHeight(witlyIsOnItsSide ? witlyHeightOnItsSide : mode.isInitial ? fittedSheetHeight : nil, standsLowOnItsSide: !mode.showsCloseButton)
        .presentationDragIndicator(mode.showsCloseButton ? .automatic : .visible)
        .alert(item: $context.alertInfo)
    }
    
    private var content: some View {
        VStack(spacing: 16) {
            VStack(spacing: 24) {
                TitleAndIcon(title: context.viewState.title,
                             subtitle: context.viewState.subtitle,
                             icon: context.viewState.icon.keyPath,
                             iconStyle: context.viewState.icon.style) // WITLY SEAM (no Element links)
                    .padding(.horizontal, 8)
                
                if mode.isInitial {
                    AccountInfoCardView(userProfile: context.viewState.userProfile,
                                        mediaProvider: context.mediaProvider)
                }
            }
            .readHeight($contentHeight)
            
            backupProgress
        }
    }
    
    @ViewBuilder
    private var backupProgress: some View {
        if case let .waitingToStart(hasStalled) = mode {
            Spacer()
            ProgressView()
            
            if hasStalled {
                Text(L10n.commonPleaseCheckInternetConnection)
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textPrimary)
            }
        } else if case let .backupOngoing(progress) = mode {
            Spacer()
            ProgressView(value: progress)
        }
    }
    
    private var buttons: some View {
        VStack(spacing: 16) {
            switch mode {
            case .confirmationOnly:
                WitlySteadyButton(L10n.actionRemove, role: .destructive) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .logout)
                }
                .buttonStyle(.compound(.primary))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
                
                WitlySteadyButton(L10n.actionCancel) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .cancel)
                }
                .buttonStyle(.compound(.tertiary))
            case .saveRecoveryKey:
                // WITLY SEAM (log-out question)
                WitlySteadyButton(role: .destructive) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .logout)
                } label: {
                    witlyLogOutLabel
                }
                .buttonStyle(.compound(.primary))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
                
                WitlySteadyButton(L10n.screenSignoutSaveRecoveryKeyActionCheck) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .checkRecoveryKey)
                }
                .buttonStyle(.compound(.secondary))
                
                WitlySteadyButton(L10n.screenSignoutSaveRecoveryKeyActionGenerate) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .generateRecoveryKey)
                }
                .buttonStyle(.compound(.tertiary))
            case .noRecovery:
                // WITLY SEAM (log-out question)
                WitlySteadyButton { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .generateRecoveryKey)
                } label: {
                    Label(L10n.bannerSetUpRecoverySubmit, icon: \.key)
                }
                .buttonStyle(.compound(.primary))
                
                WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .logout)
                }
                .buttonStyle(.compound(.tertiary))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
            case .waitingToStart, .backupOngoing:
                // WITLY SEAM (log-out question)
                WitlySteadyButton(UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .logout)
                }
                .buttonStyle(.compound(.primary))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
            case .offline:
                // WITLY SEAM (log-out question)
                WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutOfflineStay) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .cancel)
                }
                .buttonStyle(.compound(.primary))
                
                WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { // WITLY SEAM (slow scroll)
                    context.send(viewAction: .logout)
                }
                .buttonStyle(.compound(.tertiary))
                .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
            }
        }
        .disabled(context.viewState.witlyIsCheckingBackup) // WITLY SEAM (log-out question)
        .readHeight($buttonsHeight)
    }
    
    /// WITLY SEAM (log-out question): with a wheel while it is busy, and as high then as before.
    private var witlyLogOutLabel: some View {
        let isBusy = context.viewState.witlyIsCheckingBackup
        let title = UntranslatedL10n.screenWitlyAccountLogoutTitle
        return Text(title)
            .frame(maxWidth: .infinity)
            .opacity(isBusy ? 0 : 1)
            .accessibilityHidden(isBusy)
            .overlay {
                if isBusy {
                    WitlyMainButtonWords(title: title, isBusy: true)
                        .minimumScaleFactor(0.5)
                }
            }
    }
    
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if mode.showsCloseButton {
            ToolbarItem(placement: .cancellationAction) {
                ToolbarButton(role: .close) { context.send(viewAction: .cancel) }
            }
        }
    }
}

// MARK: - Previews

@available(iOS 26.0, *)
struct SecureBackupLogoutConfirmationScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = makeViewModel(mode: .confirmationOnly)
    static let saveRecoveryKeyViewModel = makeViewModel(mode: .saveRecoveryKey)
    static let noRecoveryViewModel = makeViewModel(mode: .noRecovery)
    static let waitingViewModel = makeViewModel(mode: .waitingToStart(hasStalled: false))
    static let ongoingViewModel = makeViewModel(mode: .backupOngoing(progress: 0.5))
    static let offlineViewModel = makeViewModel(mode: .offline)
    
    static var previews: some View {
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: viewModel.context)
        }
        .previewDisplayName("Confirmation")
        
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: saveRecoveryKeyViewModel.context)
        }
        .previewDisplayName("Save Recovery Key")
        
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: noRecoveryViewModel.context)
        }
        .previewDisplayName("No recovery")
        
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: waitingViewModel.context)
        }
        .previewDisplayName("Waiting")
        .snapshotPreferences(expect: waitingViewModel.context.observe(\.viewState.mode).map { $0 == .waitingToStart(hasStalled: false) })
        
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: ongoingViewModel.context)
        }
        .previewDisplayName("Ongoing")
        .snapshotPreferences(expect: ongoingViewModel.context.observe(\.viewState.mode).map { $0 == .backupOngoing(progress: 0.5) })
        
        // Uses the same view model as Waiting but with a different expectation.
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: waitingViewModel.context)
        }
        .previewDisplayName("Stalled")
        .snapshotPreferences(expect: waitingViewModel.context.observe(\.viewState.mode).map { $0 == .waitingToStart(hasStalled: true) })
        
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: offlineViewModel.context)
        }
        .previewDisplayName("Offline")
        .snapshotPreferences(expect: offlineViewModel.context.observe(\.viewState.mode).map { $0 == .offline })
    }
    
    static func makeViewModel(mode: SecureBackupLogoutConfirmationScreenViewMode) -> SecureBackupLogoutConfirmationScreenViewModel {
        let clientProxy = ClientProxyMock(.init(homeserverReachability: mode == .offline ? .unreachable : .reachable))
        let secureBackupController = SecureBackupControllerMock()
        secureBackupController.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled).asCurrentValuePublisher()
        
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { uploadStateSubject in
            if case .backupOngoing = mode {
                uploadStateSubject.send(.uploading(uploadedKeyCount: 50, totalKeyCount: 100))
            }
            
            return .success(())
        }
        clientProxy.secureBackupController = secureBackupController
        
        // The later modes are reached by attempting to log out from the first one.
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: mode.isInitial ? mode : .saveRecoveryKey)
        
        if !mode.isInitial {
            viewModel.context.send(viewAction: .logout)
        }
        
        return viewModel
    }
}
