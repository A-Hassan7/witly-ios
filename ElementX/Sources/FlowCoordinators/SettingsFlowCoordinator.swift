//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

enum SettingsFlowCoordinatorAction {
    case addAccount
    case switchAccount(userID: String)
    
    case dismiss
    case clearCache
    case runLogoutFlow // WITLY SEAM (own-devices): the session flow finds out about other devices itself.
    /// Logout without a confirmation. The account was deactivated.
    case accountDeactivated
    /// Logout without a confirmation. The user forgot their PIN.
    case forceLogout
    /// WITLY SEAM (account-deletion): whether an account deletion is under way.
    case witlyIsDeletingAccount(Bool)
    /// WITLY SEAM (sign-out): like `forceLogout`, with the reason.
    case witlySignOut(WitlyLogoutIntent)
}

class SettingsFlowCoordinator: FlowCoordinatorProtocol {
    private let appLockService: AppLockServiceProtocol
    private let isInSecondaryWindow: Bool
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let flowParameters: CommonFlowParameters
    
    private var userSettings: UserSettings {
        flowParameters.userSession.userSettings
    }
    
    // periphery:ignore - retaining purpose
    private var appLockSetupFlowCoordinator: AppLockSetupFlowCoordinator?
    private var bugReportFlowCoordinator: BugReportFlowCoordinator?
    // periphery:ignore - retaining purpose
    private var encryptionSettingsFlowCoordinator: EncryptionSettingsFlowCoordinator?
    // periphery:ignore - retaining purpose
    private var linkNewDeviceFlowCoordinator: LinkNewDeviceFlowCoordinator?
    private var witlyPlatformsFlowCoordinator: WitlyPlatformsFlowCoordinator? // WITLY SEAM
    // periphery:ignore - retaining purpose
    private var witlyKnowsFlowCoordinator: WitlyKnowsFlowCoordinator? // WITLY SEAM (knows)
    private weak var witlyBoardCoordinator: WitlyBoardCoordinator? // WITLY SEAM (board)
    private var witlyAccountDeletionCoordinator: WitlyAccountDeletionScreenCoordinator? // WITLY SEAM (account-deletion)
    /// WITLY SEAM (tabs): shows the deletion page instead of pushing it, for a stack that the user could leave.
    var witlyShowAccountDeletion: (() -> Void)?
    /// WITLY SEAM (logout-run): whether Log out was tapped and its question isn't there yet.
    var witlyIsCheckingLogout = CurrentValuePublisher<Bool, Never>(false)
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<SettingsFlowCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SettingsFlowCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(appLockService: AppLockServiceProtocol,
         isInSecondaryWindow: Bool,
         navigationStackCoordinator: NavigationStackCoordinator,
         flowParameters: CommonFlowParameters) {
        self.appLockService = appLockService
        self.isInSecondaryWindow = isInSecondaryWindow
        self.navigationStackCoordinator = navigationStackCoordinator
        self.flowParameters = flowParameters
    }
    
    func start(animated: Bool) {
        fatalError("Unavailable")
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        MXLog.info("Handling app route: \(appRoute)")
        
        switch appRoute {
        case .settings:
            presentSettingsScreen(animated: animated)
        case .chatBackupSettings:
            startEncryptionSettingsFlow()
        default:
            break
        }
    }
    
    func clearRoute(animated: Bool) {
        fatalError("Unavailable")
    }
    
    // MARK: - Private
    
    private func presentSettingsScreen(animated: Bool) {
        let settingsScreenCoordinator = SettingsScreenCoordinator(parameters: .init(userSession: flowParameters.userSession,
                                                                                    availableSessionsPublisher: flowParameters.availableSessionsPublisher,
                                                                                    isInSecondaryWindow: isInSecondaryWindow,
                                                                                    userIndicatorController: flowParameters.userIndicatorController))
        
        // WITLY SEAM (board): the Board takes the list's place and sends the same actions. See PATCHES.md.
        let witlyBoardCoordinator = WitlyRedesign.showsBoard ? makeWitlyBoardCoordinator() : nil
        self.witlyBoardCoordinator = witlyBoardCoordinator
        
        (witlyBoardCoordinator?.actions ?? settingsScreenCoordinator.actions)
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .dismiss:
                    actionsSubject.send(.dismiss)
                    
                case .userDetails:
                    presentUserDetailsEditScreen()
                case let .userStatusExpressionPicker(continuation):
                    presentExpressionPicker(expressionPickerContinuation: continuation)
                    
                case .addAccount:
                    actionsSubject.send(.addAccount)
                case .switchAccount(let userID):
                    actionsSubject.send(.switchAccount(userID: userID))
                    
                case let .manageAccount(url):
                    presentAccountManagementURL(url)
                case .linkNewDevice:
                    startLinkNewDeviceFlow()
                case .notifications:
                    presentNotificationSettings()
                case .secureBackup:
                    startEncryptionSettingsFlow()
                case .moderationAndSafety:
                    presentModerationAndSafetySettings()
                case .bugReport:
                    presentBugReport() // WITLY SEAM (quick taps)
                    
                case .logout:
                    actionsSubject.send(.runLogoutFlow)
                case .deactivateAccount:
                    presentDeactivateAccount()
                    
                case .mediaUploadQuality:
                    presentMediaUploadQualitySettings()
                case .appLock:
                    presentAppLockSetupFlow()
                case .locationSharing:
                    presentLocationSharingSettings()
                case .analytics:
                    presentAnalyticsScreen()
                case .labs:
                    presentLabs()
                case .about:
                    presentLegalInformationScreen()
                    
                case .developerOptions:
                    presentDeveloperOptions()
                    
                case .witlyPlatforms(let step):
                    presentWitlyPlatforms(opening: step)
                case .witlyKnows:
                    presentWitlyKnows()
                case .witlyPrivacySecurity:
                    presentWitlyPrivacySecurity()
                case .witlyAppearance:
                    presentWitlyAppearance()
                case .witlyAccountManagement:
                    presentWitlyAccountManagement()
                case .witlyDevices:
                    presentWitlyDevices()
                case .blockedUsers:
                    presentBlockedUsersScreen()
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.setRootCoordinator(witlyBoardCoordinator ?? settingsScreenCoordinator, animated: animated)
    }
    
    // WITLY SEAM (board): see PATCHES.md.
    private func makeWitlyBoardCoordinator() -> WitlyBoardCoordinator {
        WitlyBoardCoordinator(parameters: .init(navigationStackCoordinator: navigationStackCoordinator,
                                                userSession: flowParameters.userSession,
                                                appLockService: appLockService,
                                                analytics: flowParameters.analytics,
                                                assistant: flowParameters.witlyAssistant,
                                                isBugReportServiceEnabled: userSettings.account.bugReportRageshakeConfiguration.publisher.value.isEnabled,
                                                userIndicatorController: flowParameters.userIndicatorController))
    }
    
    // WITLY SEAM (board): "See credits". The Board has a page for them, the list has them under Account.
    /// - Parameter onClose: the page was closed, by the user or with everything else here.
    func presentWitlyCredits(onClose: (() -> Void)? = nil) {
        if let witlyBoardCoordinator {
            witlyBoardCoordinator.openCredits(onClose: onClose)
        } else {
            presentWitlyAccountManagement(onClose: onClose)
        }
    }
    
    // WITLY SEAM (kept-code): the page "Recovery code", with `onClose` as above.
    /// - Parameter showsCode: at once, after Face ID or the passcode. "I've saved it" closes the page then.
    func presentWitlyRecovery(showsCode: Bool = false, onClose: @escaping () -> Void = { }) {
        startEncryptionSettingsFlow(witlyShowsCode: showsCode, witlyOnClose: onClose)
    }
    
    // WITLY SEAM (quick taps): Element's lines from `.bugReport` above, with a guard. See PATCHES.md.
    func presentBugReport() { // Not private, for the tests.
        // A second quick tap. The page needs its coordinator to close after sending.
        guard bugReportFlowCoordinator == nil else { return }
        let coordinator = BugReportFlowCoordinator(parameters: .init(flow: .userSession(flowParameters.userSession),
                                                                     presentationMode: .push(navigationStackCoordinator),
                                                                     bugReportService: flowParameters.bugReportService,
                                                                     bugReportHook: flowParameters.userSession.userHooks.bugReportHook,
                                                                     userIndicatorController: flowParameters.userIndicatorController))
        coordinator.actionsPublisher.sink { [weak self] action in
            switch action {
            case .complete:
                self?.bugReportFlowCoordinator = nil
            }
        }
        .store(in: &cancellables)
        
        bugReportFlowCoordinator = coordinator
        coordinator.start()
    }
    
    // WITLY SEAM: Settings → Connected. All logic lives in Witly/Settings; see PATCHES.md.
    func presentWitlyPlatforms(opening step: WitlyConnectedAppsStep? = nil) { // Not private, for the tests.
        // A second quick tap. The list needs its coordinator for its rows.
        guard witlyPlatformsFlowCoordinator?.hasScreens != true else { return }
        let flowCoordinator = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: navigationStackCoordinator,
                                                            witlySession: WitlySession(),
                                                            matrixDeviceID: flowParameters.userSession.clientProxy.deviceID,
                                                            appsWithChats: flowParameters.userSession.clientProxy.witlyAppsWithChats,
                                                            diagnostics: .live(dsn: userSettings.app.bugReportSentryURL?.absoluteString),
                                                            waitForRecovery: WitlyRecoverySetup.waitInConnectedApps(of: flowParameters.userSession))
        if let witlyBoardCoordinator, userSettings.account.bugReportRageshakeConfiguration.publisher.value.isEnabled { // WITLY SEAM (you pages): see PATCHES.md.
            flowCoordinator.onReport = { [weak witlyBoardCoordinator] in witlyBoardCoordinator?.open(.report) }
        }
        flowCoordinator.userIndicatorController = flowParameters.userIndicatorController // WITLY SEAM (you pages): "Checked just now".
        witlyPlatformsFlowCoordinator = flowCoordinator
        flowCoordinator.start(opening: step)
    }
    
    // WITLY SEAM (knows): Settings → What Witly knows. See PATCHES.md.
    func presentWitlyKnows() { // Not private, for the tests.
        // A second quick tap. The page needs its coordinator for its rows, and to go when the lock closes.
        guard witlyKnowsFlowCoordinator?.hasScreens != true else { return }
        let flowCoordinator = WitlyKnowsFlowCoordinator(navigationStackCoordinator: navigationStackCoordinator,
                                                        knows: flowParameters.witlyAssistant.knows,
                                                        mediaProvider: flowParameters.userSession.mediaProvider)
        witlyKnowsFlowCoordinator = flowCoordinator
        flowCoordinator.open(.list)
    }
    
    // WITLY SEAM (appearance): see PATCHES.md.
    private func presentWitlyAppearance() {
        navigationStackCoordinator.push(WitlyAppearanceScreenCoordinator(parameters: .init(appSettings: userSettings.app)))
    }
    
    // WITLY SEAM: pushes the Privacy & Security parent, then the original screens on top of it so
    // back returns here. See PATCHES.md.
    private func presentWitlyPrivacySecurity() {
        let coordinator = WitlyPrivacySecurityScreenCoordinator(parameters: .init(userSession: flowParameters.userSession,
                                                                                  appSettings: userSettings.app))
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .recoveryCode:
                    self?.startEncryptionSettingsFlow()
                case .screenLock:
                    self?.presentAppLockSetupFlow()
                case .shareAnalytics:
                    self?.presentAnalyticsScreen()
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentLabs() {
        let coordinator = LabsScreenCoordinator(parameters: .init(userSettings: userSettings))
        coordinator.actions
            .sink { [weak self] action in
                switch action {
                case .clearCache:
                    self?.actionsSubject.send(.clearCache)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    private func startEncryptionSettingsFlow(witlyShowsCode: Bool = false, witlyOnClose: (() -> Void)? = nil) { // WITLY SEAM (kept-code)
        // WITLY SEAM (quick taps): a second one does nothing, as the page needs its coordinator for its buttons.
        guard encryptionSettingsFlowCoordinator == nil else { return }
        let coordinator = EncryptionSettingsFlowCoordinator(parameters: .init(userSession: flowParameters.userSession,
                                                                              userIndicatorController: flowParameters.userIndicatorController,
                                                                              navigationStackCoordinator: navigationStackCoordinator,
                                                                              witlyShowsCode: witlyShowsCode, // WITLY SEAM (new-code)
                                                                              witlyNetwork: flowParameters.appMediator.networkMonitor.reachabilityPublisher)) // WITLY SEAM (lost-backup)
        coordinator.actionsPublisher.sink { [weak self] action in
            switch action {
            case .complete:
                // The flow coordinator tidies up the stack, no need to do anything.
                self?.encryptionSettingsFlowCoordinator = nil
                witlyOnClose?() // WITLY SEAM (kept-code)
            }
        }
        .store(in: &cancellables)
        
        encryptionSettingsFlowCoordinator = coordinator
        coordinator.start()
    }
    
    private func presentExpressionPicker(expressionPickerContinuation: ExpressionPickerScreenContinuation) {
        let coordinator = ExpressionPickerScreenCoordinator(parameters: .init(mode: .userStatus,
                                                                              selectedEmojis: [],
                                                                              emojiProvider: flowParameters.emojiProvider,
                                                                              continuation: expressionPickerContinuation))
        coordinator.actions
            .sink { [weak self] action in
                switch action {
                case .dismiss:
                    self?.navigationStackCoordinator.setSheetCoordinator(nil)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.setSheetCoordinator(coordinator)
    }
    
    private func presentUserDetailsEditScreen() {
        let coordinator = UserDetailsEditScreenCoordinator(parameters: .init(userSession: flowParameters.userSession,
                                                                             mediaUploadingPreprocessor: MediaUploadingPreprocessor(userSettings: userSettings),
                                                                             navigationStackCoordinator: navigationStackCoordinator,
                                                                             appMediator: flowParameters.appMediator,
                                                                             userIndicatorController: flowParameters.userIndicatorController))
        coordinator.actions
            .sink { [weak self] action in
                switch action {
                case .dismiss:
                    self?.navigationStackCoordinator.pop()
                }
            }
            .store(in: &cancellables)
        
        coordinator.witlyPage = witlyBoardCoordinator?.profilePage // WITLY SEAM (you pages): see PATCHES.md.
        navigationStackCoordinator.push(coordinator)
    }
    
    private func startLinkNewDeviceFlow() {
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = LinkNewDeviceFlowCoordinator(navigationStackCoordinator: stackCoordinator,
                                                           appLockService: appLockService,
                                                           flowParameters: flowParameters)
        flowCoordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .dismiss:
                    navigationStackCoordinator.setSheetCoordinator(nil)
                case .requestOAuthAuthorisation(let url, let continuation):
                    presentAccountManagementURL(url, continuation: continuation)
                case .forceLogout:
                    actionsSubject.send(.forceLogout)
                }
            }
            .store(in: &cancellables)
        
        linkNewDeviceFlowCoordinator = flowCoordinator
        flowCoordinator.start()
        
        navigationStackCoordinator.setSheetCoordinator(stackCoordinator) { [weak self] in
            self?.linkNewDeviceFlowCoordinator = nil
        }
    }
    
    private func presentAnalyticsScreen() {
        let coordinator = AnalyticsSettingsScreenCoordinator(parameters: .init(userSettings: userSettings,
                                                                               analytics: flowParameters.analytics))
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentAppLockSetupFlow() {
        let coordinator = AppLockSetupFlowCoordinator(presentingFlow: .settings,
                                                      appLockService: appLockService,
                                                      navigationStackCoordinator: navigationStackCoordinator)
        coordinator.actions.sink { [weak self] action in
            guard let self else { return }
            switch action {
            case .complete:
                // The flow coordinator tidies up the stack, no need to do anything.
                appLockSetupFlowCoordinator = nil
            case .forceLogout:
                actionsSubject.send(.forceLogout)
            }
        }
        .store(in: &cancellables)
        
        appLockSetupFlowCoordinator = coordinator
        coordinator.start()
    }
    
    private func presentLegalInformationScreen() {
        navigationStackCoordinator.push(LegalInformationScreenCoordinator(userSettings: userSettings))
    }
    
    private func presentBlockedUsersScreen() {
        let coordinator = BlockedUsersScreenCoordinator(parameters: .init(hideProfiles: userSettings.app.hideIgnoredUserProfiles && witlyBoardCoordinator == nil, // WITLY SEAM (you pages): names.
                                                                          userSession: flowParameters.userSession,
                                                                          userIndicatorController: flowParameters.userIndicatorController))
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentNotificationSettings() {
        let notificationParameters = NotificationSettingsScreenCoordinatorParameters(navigationStackCoordinator: navigationStackCoordinator,
                                                                                     userSession: flowParameters.userSession,
                                                                                     userNotificationCenter: UNUserNotificationCenter.current(),
                                                                                     userIndicatorController: flowParameters.userIndicatorController,
                                                                                     isModallyPresented: false)
        let coordinator = NotificationSettingsScreenCoordinator(parameters: notificationParameters)
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentModerationAndSafetySettings() {
        let parameters = ModerationAndSafetySettingsScreenCoordinatorParameters(userSession: flowParameters.userSession,
                                                                                userIndicatorController: flowParameters.userIndicatorController)
        let coordinator = ModerationAndSafetySettingsScreenCoordinator(parameters: parameters)
        coordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .blockedUsers:
                    presentBlockedUsersScreen()
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentMediaUploadQualitySettings() {
        let parameters = MediaUploadQualitySettingsScreenCoordinatorParameters(userSettings: userSettings,
                                                                               analytics: flowParameters.analytics)
        let coordinator = MediaUploadQualitySettingsScreenCoordinator(parameters: parameters)
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentLocationSharingSettings() {
        let parameters = LocationSharingSettingsScreenCoordinatorParameters(userSettings: userSettings)
        let coordinator = LocationSharingSettingsScreenCoordinator(parameters: parameters)
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentDeveloperOptions() {
        let coordinator = DeveloperOptionsScreenCoordinator(appSettings: userSettings.app,
                                                            screenHook: flowParameters.userSession.userHooks.developerOptionsScreenHook,
                                                            clientProxy: flowParameters.userSession.clientProxy)
        
        coordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .clearCache:
                    actionsSubject.send(.clearCache)
                case .labs: // WITLY SEAM (developer)
                    presentLabs()
                case .moderationAndSafety:
                    presentModerationAndSafetySettings()
                case .mediaUploadQuality:
                    presentMediaUploadQualitySettings()
                case .locationSharing:
                    presentLocationSharingSettings()
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    // WITLY SEAM (devices): see PATCHES.md.
    // The parameters are WITLY SEAM (start-fresh), with `onClose` as above.
    func presentWitlyDevices(asksWhatIsUnknown: Bool = false, onClose: (() -> Void)? = nil) {
        let session = WitlySession()
        let service = AGChatAPIClient(session: session, matrixDeviceID: flowParameters.userSession.clientProxy.deviceID)
        let clientProxy = flowParameters.userSession.clientProxy
        let coordinator = WitlyDevicesScreenCoordinator(ownDeviceID: clientProxy.deviceID, service: service, asksWhatIsUnknown: asksWhatIsUnknown,
                                                        signInAgain: { [weak self] in await self?.witlySignInAgain(toSignOut: $0, session: session) ?? false },
                                                        confirmedDevices: { await (clientProxy as? ClientProxy)?.witlyConfirmedDevices() ?? .noAnswer })
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .signedOutElsewhere:
                    // Reuses the existing teardown to reach sign-in, which also ends this device's Witly session.
                    self?.actionsSubject.send(.witlySignOut(.signInRefused))
                }
            }
            .store(in: &cancellables)
        
        coordinator.redesignedPage = witlyBoardCoordinator?.devicesPage // WITLY SEAM (you pages): see PATCHES.md.
        navigationStackCoordinator.push(coordinator, dismissalCallback: onClose)
    }
    
    /// WITLY SEAM (devices): over Your devices, which goes on after it. The chats stay open.
    private func witlySignInAgain(toSignOut request: WitlyDeviceSignOut, session: WitlySession) async -> Bool {
        await navigationStackCoordinator.witlySignInAgain { onEnd in
            WitlySignInAgainCoordinator(signIn: .init(userID: flowParameters.userSession.clientProxy.userID, session: session),
                                        words: .signInAgain(toSignOut: request), presentationAnchor: flowParameters.windowManager.mainWindow, onEnd: onEnd)
        }
    }
    
    // WITLY SEAM (account) — Account management, with the gated deletion entry (account-deletion).
    // Not private, as Ask Witly links to the AI credits shown there.
    func presentWitlyAccountManagement(onClose: (() -> Void)? = nil) {
        let coordinator = WitlyAccountManagementScreenCoordinator(parameters: .init(accountService: WitlyAccountService(session: WitlySession()),
                                                                                    canDeleteAccount: WitlyConfig.isAccountDeletionEnabled,
                                                                                    isCheckingLogout: witlyIsCheckingLogout)) // WITLY SEAM (logout-run)
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .logout: self?.actionsSubject.send(.runLogoutFlow)
                case .deleteAccount: self?.presentWitlyAccountDeletion()
                }
            }
            .store(in: &cancellables)
        
        coordinator.redesignedPage = witlyBoardCoordinator?.accountPage // WITLY SEAM (you pages): see PATCHES.md.
        navigationStackCoordinator.push(coordinator, dismissalCallback: onClose)
    }
    
    private func presentWitlyAccountDeletion() {
        if let witlyShowAccountDeletion { // WITLY SEAM (tabs)
            return witlyShowAccountDeletion()
        }
        
        let session = WitlySession()
        let coordinator = WitlyAccountDeletionScreenCoordinator(session: session,
                                                                acceptedDeletion: .init(userID: flowParameters.userSession.clientProxy.userID),
                                                                windowManager: flowParameters.windowManager)
        witlyAccountDeletionCoordinator = coordinator
        
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .close:
                    self?.navigationStackCoordinator.pop()
                    self?.witlyAccountDeletionCoordinator = nil
                case .accountDeleted:
                    // Only emitted once the account is deleted and the user has read it. Clears this device's Witly session, then reuses the existing teardown.
                    Task { [weak self] in
                        await session.clear()
                        self?.witlyAccountDeletionCoordinator = nil
                        self?.actionsSubject.send(.witlySignOut(.accountDeleted))
                    }
                case .notDeleting:
                    break // The page explains itself again.
                case .isDeleting(let isDeleting):
                    self?.actionsSubject.send(.witlyIsDeletingAccount(isDeleting))
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator) { [weak self] in
            self?.witlyAccountDeletionCoordinator = nil
        }
    }
    
    private func presentDeactivateAccount() {
        let parameters = DeactivateAccountScreenCoordinatorParameters(clientProxy: flowParameters.userSession.clientProxy,
                                                                      userIndicatorController: flowParameters.userIndicatorController)
        let coordinator = DeactivateAccountScreenCoordinator(parameters: parameters)
        
        coordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .accountDeactivated:
                    actionsSubject.send(.accountDeactivated)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    // MARK: OAuth Account Management
    
    private var accountSettingsPresenter: OAuthAccountSettingsPresenter?
    private func presentAccountManagementURL(_ url: URL, continuation: OAuthAccountSettingsPresenter.Continuation? = nil) {
        // Note to anyone in the future if you come back here to make this open in Safari instead of a WAS.
        // As of iOS 16, there is an issue on the simulator with accessing the cookie but it works on a device. 🤷‍♂️
        accountSettingsPresenter = OAuthAccountSettingsPresenter(accountURL: url,
                                                                 presentationAnchor: flowParameters.windowManager.mainWindow,
                                                                 appMediator: flowParameters.appMediator,
                                                                 userSession: flowParameters.userSession,
                                                                 continuation: continuation)
        accountSettingsPresenter?.start()
    }
}
