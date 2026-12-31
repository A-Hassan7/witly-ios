//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The two pages after a sign-up, which are Element's.
final class WitlyMadeUpAnalyticsQuestionScreen: WitlyMadeUpScreen {
    private let viewModel = AnalyticsPromptScreenViewModel(termsURL: nil)
    
    override class var name: String {
        "analyticsQuestion"
    }
    
    override var view: AnyView {
        AnyView(AnalyticsPromptScreen(context: viewModel.context))
    }
}

final class WitlyMadeUpNotificationsQuestionScreen: WitlyMadeUpScreen {
    private let viewModel = NotificationPermissionsScreenViewModel(notificationService: NotificationServiceMock(.init()))
    
    override class var name: String {
        "notificationsQuestion"
    }
    
    override var view: AnyView {
        AnyView(NotificationPermissionsScreen(context: viewModel.context))
    }
}

/// Log out on the only device, with a recovery code.
final class WitlyMadeUpLogOutOnlyDeviceScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupLogoutConfirmationScreenViewModel = {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.secureBackupController = SecureBackupControllerMock(.init())
        return .init(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .saveRecoveryKey)
    }()
    
    override class var name: String {
        "logOutOnlyDevice"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) { [viewModel] in
            ElementNavigationStack {
                SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            }
        })
    }
}

/// The page after it, once the code was checked.
final class WitlyMadeUpLogOutCodeCheckedScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupRecoveryKeyScreenViewModel = {
        let viewModel = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: SecureBackupControllerMock(.init()),
                                                               userIndicatorController: UserIndicatorControllerMock(),
                                                               isModallyPresented: false,
                                                               isCheckingKey: true,
                                                               presentationContext: .deviceRemoval)
        viewModel.context.send(viewAction: .confirmKey)
        return viewModel
    }()
    
    override class var name: String {
        "logOutCodeChecked"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) { [viewModel] in
            ElementNavigationStack {
                SecureBackupRecoveryKeyScreen(context: viewModel.context)
            }
        })
    }
}

/// Slack's sign-in once it has to start over. The button asks first.
final class WitlyMadeUpSlackStartOverScreen: WitlyMadeUpScreen {
    private let viewModel: WitlyOnboardingConnectViewModel = {
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareSlackBridge: { }, isSlackLoginEnabled: true)
        viewModel.state.platform = .slack
        viewModel.state.phase = .slackStartOverRequired
        viewModel.state.errorMessage = UntranslatedL10n.screenWitlySlackErrorInterrupted
        return viewModel
    }()
    
    override class var name: String {
        "slackStartOver"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSlackStartOverView(viewModel: viewModel))
    }
}

private struct WitlyMadeUpSlackStartOverView: View {
    @State var viewModel: WitlyOnboardingConnectViewModel
    
    var body: some View {
        WitlyOnboardingConnectScreen(context: viewModel.context)
    }
}
#endif
