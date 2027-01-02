//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct HomeScreenRecoveryKeyConfirmationBanner: View {
    enum State { case setUpRecovery, recoveryOutOfSync, witlyStoragePending, witlyBackupLost, witlyStartBackup, witlyBackupLostWithoutCode, witlyKeepCode, witlyUnseenCode }
    let state: State
    var context: HomeScreenViewModel.Context
    
    var title: String {
        switch state {
        case .setUpRecovery: L10n.bannerSetUpRecoveryTitle
        case .recoveryOutOfSync: L10n.confirmRecoveryKeyBannerTitle
        case .witlyStoragePending: "Recovery setup isn’t finished"
        case .witlyBackupLost, .witlyStartBackup, .witlyBackupLostWithoutCode: UntranslatedL10n.screenWitlyLogoutNoBackupTitle // WITLY SEAM (lost-backup)
        // WITLY SEAM (kept-code), also below
        case .witlyKeepCode: UntranslatedL10n.screenWitlyInboxKeepCodeTitle
        case .witlyUnseenCode: UntranslatedL10n.screenWitlyInboxUnseenCodeTitle
        }
    }
    
    var message: String {
        switch state {
        case .setUpRecovery: L10n.bannerSetUpRecoveryContent
        case .recoveryOutOfSync: L10n.confirmRecoveryKeyBannerMessage
        case .witlyStoragePending: "Witly hasn’t confirmed that your recovery code is saved. Don’t rely on this device to recover chats yet."
        case .witlyBackupLost: UntranslatedL10n.screenWitlySecurityLostBackupCard
        case .witlyStartBackup: UntranslatedL10n.screenWitlySecurityLostBackupCodeCard
        case .witlyBackupLostWithoutCode: WitlyLostBackup.noCode.message
        case .witlyKeepCode: UntranslatedL10n.screenWitlyInboxKeepCodeMessage
        case .witlyUnseenCode: UntranslatedL10n.screenWitlyInboxUnseenCodeMessage
        }
    }
    
    var actionTitle: String? {
        switch state {
        case .setUpRecovery: L10n.bannerSetUpRecoverySubmit
        case .recoveryOutOfSync: L10n.confirmRecoveryKeyBannerPrimaryButtonTitle
        case .witlyStoragePending: nil
        case .witlyBackupLost, .witlyBackupLostWithoutCode: UntranslatedL10n.screenWitlySecurityNewCode
        case .witlyStartBackup: UntranslatedL10n.screenWitlySecurityLostBackupStart
        case .witlyKeepCode, .witlyUnseenCode: UntranslatedL10n.screenWitlySecurityShowCode
        }
    }
    
    var primaryAction: HomeScreenViewAction? {
        switch state {
        case .setUpRecovery: .setupRecovery
        case .recoveryOutOfSync: .confirmRecoveryKey
        case .witlyStoragePending: nil
        case .witlyBackupLost, .witlyStartBackup, .witlyBackupLostWithoutCode: .witlyShowRecovery
        case .witlyKeepCode, .witlyUnseenCode: .witlyShowCode
        }
    }
    
    var primaryButton: AnnouncementView.ButtonDetails? {
        guard let actionTitle, let primaryAction else { return nil }
        return .init(title: actionTitle,
                     accessibilityIdentifier: A11yIdentifiers.homeScreen.recoveryKeyConfirmationBannerContinue) {
            context.send(viewAction: primaryAction)
        }
    }
    
    var secondaryButton: AnnouncementView.ButtonDetails? {
        guard state == .recoveryOutOfSync, WitlyIdentityReset.isOffered else { return nil } // WITLY SEAM (identity-reset)
        return .init(title: L10n.confirmRecoveryKeyBannerSecondaryButtonTitle) { context.send(viewAction: .resetEncryption) }
    }
    
    var dismissAction: (() -> Void)? {
        switch state {
        case .setUpRecovery: { context.send(viewAction: .skipRecoveryKeyConfirmation) }
        case .witlyKeepCode, .witlyUnseenCode: { context.send(viewAction: .witlyCloseCodeReminder) }
        case .recoveryOutOfSync, .witlyStoragePending, .witlyBackupLost, .witlyStartBackup, .witlyBackupLostWithoutCode: nil
        }
    }
    
    var body: some View {
        AnnouncementView(title: title,
                         message: message,
                         primaryButton: primaryButton,
                         secondaryButton: secondaryButton,
                         dismissAction: dismissAction)
    }
}

struct HomeScreenRecoveryKeyConfirmationBanner_Previews: PreviewProvider, TestablePreview {
    static let viewModel = makeViewModel()
    
    static var previews: some View {
        HomeScreenRecoveryKeyConfirmationBanner(state: .setUpRecovery,
                                                context: viewModel.context)
            .padding(.horizontal, 16)
            .previewDisplayName("Set up recovery")
        HomeScreenRecoveryKeyConfirmationBanner(state: .recoveryOutOfSync,
                                                context: viewModel.context)
            .padding(.horizontal, 16)
            .previewDisplayName("Out of sync")
        // WITLY SEAM (lost-backup)
        HomeScreenRecoveryKeyConfirmationBanner(state: .witlyBackupLost,
                                                context: viewModel.context)
            .padding(.horizontal, 16)
            .previewDisplayName("Lost backup")
    }
    
    static func makeViewModel() -> HomeScreenViewModel {
        let clientProxy = ClientProxyMock(.init(userID: "@alice:example.com",
                                                roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loading))))
        
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        
        return HomeScreenViewModel(userSession: userSession,
                                   availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                   selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                   analyticsService: AnalyticsServiceMock(.init()),
                                   bugReportService: BugReportServiceMock(.init()),
                                   userIndicatorController: UserIndicatorControllerMock())
    }
}
