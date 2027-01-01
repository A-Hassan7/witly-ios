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
        AnyView(ElementNavigationStack { NotificationPermissionsScreen(context: viewModel.context) })
    }
}

/// Log out on the only device, with a recovery code.
class WitlyMadeUpLogOutOnlyDeviceScreen: WitlyMadeUpScreen {
    fileprivate lazy var viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: mode)
    
    override class var name: String {
        "logOutOnlyDevice"
    }
    
    var clientProxy: ClientProxyMock {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.secureBackupController = SecureBackupControllerMock(.init())
        return clientProxy
    }
    
    var mode: SecureBackupLogoutConfirmationScreenViewMode {
        .saveRecoveryKey
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) { [viewModel] in
            ElementNavigationStack {
                SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            }
        })
    }
}

/// The same without a connection, so "Log out" can't back up the newest keys. With `WITLY_LOG_OUT=tapped` it was tapped already, and
/// with `slow` that takes longer, so "Log out" is busy for a second. Once the page is closed it says whether that logged out.
final class WitlyMadeUpLogOutOfflineScreen: WitlyMadeUpLogOutOnlyDeviceScreen {
    override class var name: String {
        "logOutOffline"
    }
    
    override var clientProxy: ClientProxyMock {
        let secureBackupController = SecureBackupControllerMock(.init())
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        if ProcessInfo.witlySetting("WITLY_LOG_OUT") == "slow" {
            secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
                try? await Task.sleep(for: .seconds(5))
                return .failure(.failedUploadingForBackup)
            }
        }
        let clientProxy = super.clientProxy
        clientProxy.secureBackupController = secureBackupController
        clientProxy.homeserverReachabilityPublisher = .init(.unreachable)
        return clientProxy
    }
    
    override var view: AnyView {
        if ProcessInfo.witlySetting("WITLY_LOG_OUT") == "tapped" {
            viewModel.context.send(viewAction: .logout)
        }
        return AnyView(WitlyMadeUpLogOutOfflineView(viewModel: viewModel))
    }
}

private struct WitlyMadeUpLogOutOfflineView: View {
    let viewModel: SecureBackupLogoutConfirmationScreenViewModel
    
    @State private var isPresented = true
    @State private var isLoggedOut = false
    
    var body: some View {
        WitlyTokens.paper
            .ignoresSafeArea()
            .overlay {
                if !isPresented {
                    Text(isLoggedOut ? "Logged out" : "Still signed in")
                }
            }
            // As `UserSessionFlowCoordinator` does.
            .onReceive(viewModel.actions) { action in
                switch action {
                case .cancel:
                    isPresented = false
                case .logout:
                    isLoggedOut = true
                    isPresented = false
                case .checkRecoveryKey, .generateRecoveryKey:
                    break
                }
            }
            .sheet(isPresented: $isPresented) {
                ElementNavigationStack {
                    SecureBackupLogoutConfirmationScreen(context: viewModel.context)
                }
            }
    }
}

/// The same without a recovery code.
final class WitlyMadeUpLogOutNoCodeScreen: WitlyMadeUpLogOutOnlyDeviceScreen {
    override class var name: String {
        "logOutNoCode"
    }
    
    override var mode: SecureBackupLogoutConfirmationScreenViewMode {
        .noRecovery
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

/// While WhatsApp is being prepared, before anything is asked. No request is sent.
class WitlyMadeUpPreparingWhatsAppScreen: WitlyMadeUpScreen {
    private lazy var viewModel: WitlyOnboardingConnectViewModel = {
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession())
        viewModel.state.platform = platform
        viewModel.state.phase = .preparing
        return viewModel
    }()
    
    override class var name: String {
        "preparingWhatsApp"
    }
    
    var platform: WitlyConnectPlatform {
        .whatsapp
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { [viewModel] in
            WitlyOnboardingConnectScreen(context: viewModel.context)
        })
    }
}

final class WitlyMadeUpPreparingInstagramScreen: WitlyMadeUpPreparingWhatsAppScreen {
    override class var name: String {
        "preparingInstagram"
    }
    
    override var platform: WitlyConnectPlatform {
        .instagram
    }
}

final class WitlyMadeUpPreparingSlackScreen: WitlyMadeUpPreparingWhatsAppScreen {
    override class var name: String {
        "preparingSlack"
    }
    
    override var platform: WitlyConnectPlatform {
        .slack
    }
}
#endif
