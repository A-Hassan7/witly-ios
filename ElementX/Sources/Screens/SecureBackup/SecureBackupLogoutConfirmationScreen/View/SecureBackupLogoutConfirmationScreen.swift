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
        verticalSizeClass == .compact
    }
    
    /// WITLY SEAM (sheet height): on its side a page with a close button fills the screen.
    private var witlyHeight: CGFloat? {
        if witlyIsOnItsSide {
            mode.showsCloseButton ? nil : witlyHeightOnItsSide
        } else {
            mode.isInitial ? fittedSheetHeight : nil
        }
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
        .toolbarVisibility(witlyIsOnItsSide && !mode.showsCloseButton ? .hidden : .visible, for: .navigationBar) // WITLY SEAM (sheet height)
        .witlyReadsSheetBar($navigationBarHeight) // WITLY SEAM (sheet height)
        // WITLY SEAM (sheet height): without a close button, "Cancel" can be below the screen on an iPhone on its side.
        .witlySheetHeight(witlyHeight, standsLowOnItsSide: !mode.showsCloseButton)
        .presentationDragIndicator(mode.showsCloseButton ? .automatic : .visible)
        .alert(item: $context.alertInfo)
        .modifier(WitlyLogOutSaysBusy(context: context)) // WITLY SEAM (log-out question)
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
                .accessibilityLabel(L10n.commonLoading) // WITLY SEAM (log-out question)
            
            if hasStalled {
                Text(L10n.commonPleaseCheckInternetConnection)
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textPrimary)
            }
        } else if case let .backupOngoing(progress) = mode {
            Spacer()
            ProgressView(value: progress)
                .accessibilityLabel(L10n.commonLoading) // WITLY SEAM (log-out question)
        }
    }
    
    private var buttons: some View {
        VStack(spacing: 16) {
            switch mode {
            case _ where context.viewState.witlySaysNewCode != nil: // WITLY SEAM (new-code)
                WitlyNewCodeButtons(context: context)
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
                WitlyLogOutButton(isBusy: context.viewState.witlyIsCheckingBackup) {
                    context.send(viewAction: .logout)
                }
                
                if context.viewState.witlyOffersCodeCheck {
                    WitlySteadyButton(L10n.screenSignoutSaveRecoveryKeyActionCheck) { // WITLY SEAM (slow scroll)
                        context.send(viewAction: .checkRecoveryKey)
                    }
                    .buttonStyle(.compound(.secondary))
                }
                
                if context.viewState.witlyOffersNewCode {
                    WitlySteadyButton(L10n.screenSignoutSaveRecoveryKeyActionGenerate) { // WITLY SEAM (slow scroll)
                        context.send(viewAction: .generateRecoveryKey)
                    }
                    .buttonStyle(.compound(.tertiary))
                }
            case .noRecovery where context.viewState.witlyLosesAccount: // WITLY SEAM (log-out question)
                WitlyNoBackupButtons(context: context)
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
                if !context.viewState.witlyWaitsForNewBackup {
                    WitlySteadyButton(UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive) { // WITLY SEAM (slow scroll)
                        context.send(viewAction: .logout)
                    }
                    .buttonStyle(.compound(.primary))
                    .accessibilityValue(L10n.commonLoading)
                    .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
                }
            // WITLY SEAM (log-out question)
            case .offline, .witlySlowBackup:
                WitlyLogOutOfflineButtons(context: context)
            case .witlyNoBackup:
                WitlyNoBackupButtons(context: context)
            }
        }
        .modifier(WitlyLogOutQuestionRest(context: context)) // WITLY SEAM (log-out question)
        .disabled(context.viewState.witlyIsCheckingBackup) // WITLY SEAM (log-out question)
        .readHeight($buttonsHeight)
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
    // WITLY SEAM (log-out question)
    static let slowBackupViewModel = makeViewModel(mode: .witlySlowBackup)
    static let noBackupViewModel = makeViewModel(mode: .witlyNoBackup)
    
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
        
        // WITLY SEAM (log-out question)
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: slowBackupViewModel.context)
        }
        .previewDisplayName("Slow backup")
        .snapshotPreferences(expect: slowBackupViewModel.context.observe(\.viewState.mode).map { $0 == .witlySlowBackup })
        
        ElementNavigationStack {
            SecureBackupLogoutConfirmationScreen(context: noBackupViewModel.context)
        }
        .previewDisplayName("No backup")
    }
    
    static func makeViewModel(mode: SecureBackupLogoutConfirmationScreenViewMode) -> SecureBackupLogoutConfirmationScreenViewModel {
        let clientProxy = ClientProxyMock(.init(homeserverReachability: mode == .offline ? .unreachable : .reachable))
        let secureBackupController = SecureBackupControllerMock()
        secureBackupController.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(mode == .witlyNoBackup ? .unknown : .enabled).asCurrentValuePublisher() // WITLY SEAM (log-out question)
        
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { uploadStateSubject in
            if case .backupOngoing = mode {
                uploadStateSubject.send(.uploading(uploadedKeyCount: 50, totalKeyCount: 100))
            }
            
            // WITLY SEAM (log-out question): offline it fails, and the others are still at it, as the page no longer changes once it is done.
            guard mode != .offline else { return .failure(.failedUploadingForBackup) }
            try? await Task.sleep(for: .seconds(60))
            return .success(())
        }
        clientProxy.secureBackupController = secureBackupController
        
        // The later modes are reached by attempting to log out from the first one.
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: mode.isInitial ? mode : .saveRecoveryKey,
                                                                      // WITLY SEAM (log-out question): or the pages that wait become the slow one.
                                                                      witlySlowTime: mode == .witlySlowBackup ? .zero : .seconds(600))
        
        if !mode.isInitial {
            viewModel.context.send(viewAction: .logout)
        }
        
        return viewModel
    }
}
