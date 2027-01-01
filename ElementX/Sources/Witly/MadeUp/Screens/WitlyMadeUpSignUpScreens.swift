//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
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

/// Log out on the only device, with a recovery code. With `WITLY_LOG_OUT=codeUnclear` or `codeUnseen` the page speaks of a new one
/// (`WitlyMadeUp.newCodeToLogOutWith`).
class WitlyMadeUpLogOutOnlyDeviceScreen: WitlyMadeUpScreen {
    fileprivate lazy var viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: mode,
                                                                                   witlyHasOtherDevice: hasOtherDevice, witlyFollowsRecovery: followsRecovery,
                                                                                   witlySlowTime: slowTime)
    
    override class var name: String {
        "logOutOnlyDevice"
    }
    
    var clientProxy: ClientProxyMock {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.secureBackupController = WitlyMadeUp.newCodeToLogOutWith ?? SecureBackupControllerMock(.init())
        return clientProxy
    }
    
    var mode: SecureBackupLogoutConfirmationScreenViewMode {
        .saveRecoveryKey
    }
    
    /// Otherwise the recovery counts as in order.
    var followsRecovery: Bool {
        false
    }
    
    /// Or nobody knows.
    var hasOtherDevice: Bool {
        false
    }
    
    /// How long nothing of the backup gets through before the page says so.
    var slowTime: Duration {
        .seconds(5)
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
        return AnyView(WitlyMadeUpLogOutView(viewModel: viewModel))
    }
}

private struct WitlyMadeUpLogOutView: View {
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
                case .checkRecoveryKey, .generateRecoveryKey, .witlyStartBackup, .witlyShowCode:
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

/// The same with a connection, but nothing of the backup gets through. With `WITLY_LOG_OUT=tapped` "Log out" was tapped already, and the page says
/// so at once. With `moves` the backup gets on some seconds later, and everything is backed up after some more.
final class WitlyMadeUpLogOutSlowScreen: WitlyMadeUpLogOutOnlyDeviceScreen {
    override static var name: String {
        "logOutSlow"
    }
    
    override var clientProxy: ClientProxyMock {
        let secureBackupController = SecureBackupControllerMock(.init())
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { uploadState in
            guard ProcessInfo.witlySetting("WITLY_LOG_OUT") == "moves" else {
                try? await Task.sleep(for: .seconds(600))
                return .failure(.failedUploadingForBackup)
            }
            try? await Task.sleep(for: .seconds(12))
            return await WitlyMadeUp.backUp(reporting: uploadState)
        }
        let clientProxy = super.clientProxy
        clientProxy.secureBackupController = secureBackupController
        return clientProxy
    }
    
    override var slowTime: Duration {
        ProcessInfo.witlySetting("WITLY_LOG_OUT") == "tapped" ? .zero : super.slowTime
    }
    
    override var view: AnyView {
        if ProcessInfo.witlySetting("WITLY_LOG_OUT") == "tapped" {
            viewModel.context.send(viewAction: .logout)
        }
        return AnyView(WitlyMadeUpLogOutView(viewModel: viewModel))
    }
}

/// The same while no backup runs on this phone. `logOut` with `WITLY_LOG_OUT=backupOff` has the way through a new code. With
/// `WITLY_LOG_OUT=offline` there is no connection, with `noCode` a new code wouldn't start a backup, and with `hasCode` there is a recovery code, so
/// only messages are lost.
final class WitlyMadeUpLogOutNoBackupScreen: WitlyMadeUpLogOutOnlyDeviceScreen {
    override static var name: String {
        "logOutNoBackup"
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let recoveryState: SecureBackupRecoveryState = switch ProcessInfo.witlySetting("WITLY_LOG_OUT") {
        case "noCode": .unknown
        case "hasCode": .enabled
        default: .disabled
        }
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: recoveryState, keyBackupState: .unknown, witlyNewCodeStartsBackup: true))
        if ProcessInfo.witlySetting("WITLY_LOG_OUT") == "offline" {
            clientProxy.homeserverReachabilityPublisher = .init(.unreachable)
        }
        return clientProxy
    }
    
    override var mode: SecureBackupLogoutConfirmationScreenViewMode {
        .witlyNoBackup
    }
    
    override var followsRecovery: Bool {
        true
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLogOutView(viewModel: viewModel))
    }
}

/// The same without a recovery code, while the backup runs. With `WITLY_LOG_OUT=offline` there is no connection, and with `otherDevice` there may be
/// another device, so the account isn't lost.
final class WitlyMadeUpLogOutNoCodeScreen: WitlyMadeUpLogOutOnlyDeviceScreen {
    override class var name: String {
        "logOutNoCode"
    }
    
    override var mode: SecureBackupLogoutConfirmationScreenViewMode {
        .noRecovery
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
        if ProcessInfo.witlySetting("WITLY_LOG_OUT") == "offline" {
            clientProxy.homeserverReachabilityPublisher = .init(.unreachable)
        }
        return clientProxy
    }
    
    override var followsRecovery: Bool {
        true
    }
    
    override var hasOtherDevice: Bool {
        ProcessInfo.witlySetting("WITLY_LOG_OUT") == "otherDevice"
    }
}

/// "Confirm your digital identity", where "Log out" asks. No backup runs on this phone.
final class WitlyMadeUpConfirmIdentityScreen: WitlyMadeUpScreen {
    private let viewModel: IdentityConfirmationScreenViewModel = {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.secureBackupController = WitlyMadeUp.newCodeToLogOutWith ?? SecureBackupControllerMock(.init(keyBackupState: .unknown))
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = .init(.init(verificationState: .unverified, recoveryState: .enabled))
        return IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock())
    }()
    
    override static var name: String {
        "confirmIdentity"
    }
    
    override var view: AnyView {
        WitlyMadeUp.page(IdentityConfirmationScreen(context: viewModel.context), keeping: viewModel)
    }
}

extension WitlyMadeUp {
    /// A backup that gets on every two seconds, and has everything after ten.
    static func backUp(reporting uploadState: CurrentValueSubject<SecureBackupSteadyState, Never>) async -> Result<Void, SecureBackupControllerError> {
        for count in [20, 40, 60, 80, 100] {
            uploadState.send(.uploading(uploadedKeyCount: count, totalKeyCount: 100))
            try? await Task.sleep(for: .seconds(2))
        }
        uploadState.send(.done)
        return .success(())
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
