//
// Copyright 2025 Element Creations Ltd.
// Copyright 2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import AVKit
import Combine
import Compound
import SwiftState
import SwiftUI

enum UserSessionFlowCoordinatorAction {
    case logout
    case clearCache
    /// Logout and disable App Lock without any confirmation. The user forgot their PIN.
    case forceLogout
    /// WITLY SEAM (sign-out): like `forceLogout`, with the reason.
    case witlySignOut(WitlyLogoutIntent)
}

class UserSessionFlowCoordinator: FlowCoordinatorProtocol {
    enum HomeTab: Hashable { case chats, spaces, search }
    
    private let navigationRootCoordinator: NavigationRootCoordinator
    private let navigationTabCoordinator: NavigationTabCoordinator<HomeTab>
    private let appLockService: AppLockServiceProtocol
    private let flowParameters: CommonFlowParameters
    // periphery:ignore - retaining purpose
    private let presenceService: PresenceService
    
    private var userSession: UserSessionProtocol {
        flowParameters.userSession
    }
    
    private let onboardingFlowCoordinator: OnboardingFlowCoordinator
    private let onboardingStackCoordinator: NavigationStackCoordinator
    private let chatsTabFlowCoordinator: ChatsTabFlowCoordinator
    private let chatsTabDetails: NavigationTabCoordinator<HomeTab>.TabDetails
    private let spacesTabFlowCoordinator: SpacesTabFlowCoordinator
    private let spacesTabDetails: NavigationTabCoordinator<HomeTab>.TabDetails
    
    private let searchScreenCoordinator: SearchScreenCoordinator?
    private let searchTabNavigationStackCoordinator: NavigationStackCoordinator?
    private let searchTabDetails: NavigationTabCoordinator<HomeTab>.TabDetails?
    
    private var settingsFlowCoordinator: SettingsFlowCoordinator?
    
    // WITLY SEAM: signs out when the Witly account behind this session was deleted, see PATCHES.md.
    private lazy var witlyDeletedAccountWatcher = WitlyDeletedAccountWatcher { [weak self] in
        self?.actionsSubject.send(.witlySignOut($0))
    }
    
    // WITLY SEAM (saved-code): finishes confirming this device if that was cut off.
    private let witlyUnfinishedRecovery: WitlyUnfinishedRecovery?
    // WITLY SEAM (first-device): sets recovery up once the account's first device is verified.
    private let witlyRecoverySetup: WitlyRecoverySetup?
    
    // WITLY SEAM (account-deletion): the server going away is expected then, and the deletion screen says how it ends.
    let witlyIsDeletingAccountSubject = CurrentValueSubject<Bool, Never>(false)
    private let witlyAcceptedDeletion: WitlyAcceptedDeletion
    /// Over everything else while the app goes on with a deletion it was closed during.
    private var witlyResumedDeletionCoordinator: WitlyAccountDeletionScreenCoordinator?
    
    // WITLY SEAM (assistant): Ask Witly's sheet, and the ways from there into the app. See PATCHES.md.
    private lazy var witlyAssistantNavigator = WitlyAssistantNavigator(assistant: flowParameters.witlyAssistant,
                                                                       userSession: userSession,
                                                                       navigationTabCoordinator: navigationTabCoordinator,
                                                                       userIndicatorController: flowParameters.userIndicatorController,
                                                                       diagnosticsURL: flowParameters.appSettings.bugReportSentryURL,
                                                                       canReport: flowParameters.bugReportService.isEnabled) { [weak self] route in
        self?.handleAppRoute(route, animated: true)
    } showCredits: { [weak self] in
        self?.handleAppRoute(.settings, animated: true)
        self?.settingsFlowCoordinator?.presentWitlyCredits() // WITLY SEAM (board)
    } forceLogout: { [weak self] in
        self?.actionsSubject.send(.forceLogout) // WITLY SEAM (knows)
    }
    
    enum State: StateType {
        /// The state machine hasn't started.
        case initial
        /// The root screen for this flow.
        case tabBar
        /// Showing the settings screen.
        case settingsScreen
    }
    
    enum Event: EventType {
        /// The flow is being started.
        case start
        
        /// Request presentation of the settings screen.
        case showSettingsScreen
        /// The settings screen has been dismissed.
        case dismissedSettingsScreen
    }
    
    private let stateMachine: StateMachine<State, Event>
    private var cancellables: Set<AnyCancellable> = []
    
    private let actionsSubject: PassthroughSubject<UserSessionFlowCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<UserSessionFlowCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(isNewLogin: Bool,
         navigationRootCoordinator: NavigationRootCoordinator,
         appLockService: AppLockServiceProtocol,
         flowParameters: CommonFlowParameters,
         witlyAcceptedDeletion: WitlyAcceptedDeletion? = nil) { // WITLY SEAM (account-deletion)
        self.navigationRootCoordinator = navigationRootCoordinator
        self.appLockService = appLockService
        self.flowParameters = flowParameters
        self.witlyAcceptedDeletion = witlyAcceptedDeletion ?? .init(userID: flowParameters.userSession.clientProxy.userID)
        witlyRecoverySetup = WitlyRecoverySetup(userSession: flowParameters.userSession) // WITLY SEAM (first-device)
        witlyUnfinishedRecovery = WitlyUnfinishedRecovery(userSession: flowParameters.userSession, setup: witlyRecoverySetup) // WITLY SEAM (saved-code)
        presenceService = PresenceService(clientProxy: flowParameters.userSession.clientProxy,
                                          appSettings: flowParameters.appSettings)
        
        navigationTabCoordinator = NavigationTabCoordinator()
        navigationRootCoordinator.setRootCoordinator(navigationTabCoordinator)
        
        let chatsSplitCoordinator = NavigationSplitCoordinator(placeholderCoordinator: PlaceholderScreenCoordinator(hideBrandChrome: flowParameters.appSettings.hideBrandChrome))
        chatsTabFlowCoordinator = ChatsTabFlowCoordinator(navigationSplitCoordinator: chatsSplitCoordinator,
                                                          flowParameters: flowParameters)
        chatsTabDetails = .init(tag: HomeTab.chats, title: L10n.screenHomeTabChats, icon: \.chat, selectedIcon: \.chatSolid)
        chatsTabDetails.navigationSplitCoordinator = chatsSplitCoordinator
        
        let spacesSplitCoordinator = NavigationSplitCoordinator(placeholderCoordinator: PlaceholderScreenCoordinator(hideBrandChrome: flowParameters.appSettings.hideBrandChrome))
        spacesTabFlowCoordinator = SpacesTabFlowCoordinator(navigationSplitCoordinator: spacesSplitCoordinator,
                                                            flowParameters: flowParameters)
        spacesTabDetails = .init(tag: HomeTab.spaces, title: L10n.screenHomeTabSpaces, icon: \.space, selectedIcon: \.spaceSolid)
        spacesTabDetails.navigationSplitCoordinator = spacesSplitCoordinator
        
        if flowParameters.appSettings.globalSearchEnabled, #available(iOS 26.0, *) {
            let searchCoordinator = SearchScreenCoordinator(parameters: .init(roomSummaryProvider: flowParameters.userSession.clientProxy.alternateRoomSummaryProvider,
                                                                              clientProxy: flowParameters.userSession.clientProxy,
                                                                              mediaProvider: flowParameters.userSession.mediaProvider,
                                                                              userIndicatorController: flowParameters.userIndicatorController))
            let searchStackCoordinator = NavigationStackCoordinator()
            searchStackCoordinator.setRootCoordinator(searchCoordinator)
            
            searchScreenCoordinator = searchCoordinator
            searchTabNavigationStackCoordinator = searchStackCoordinator
            searchTabDetails = .init(tag: HomeTab.search, title: UntranslatedL10n.screenHomeTabSearch, icon: \.search, selectedIcon: \.search, isSearch: true)
        } else {
            searchScreenCoordinator = nil
            searchTabNavigationStackCoordinator = nil
            searchTabDetails = nil
        }
        
        onboardingStackCoordinator = NavigationStackCoordinator()
        onboardingFlowCoordinator = OnboardingFlowCoordinator(isNewLogin: isNewLogin,
                                                              appLockService: appLockService,
                                                              navigationStackCoordinator: onboardingStackCoordinator,
                                                              flowParameters: flowParameters)
        
        var tabs: [NavigationTabCoordinator<HomeTab>.Tab] = [
            .init(coordinator: chatsSplitCoordinator, details: chatsTabDetails)
        ]
        if WitlyInbox.showsSpacesTab {
            tabs.append(.init(coordinator: spacesSplitCoordinator, details: spacesTabDetails))
        }
        if let searchTabNavigationStackCoordinator, let searchTabDetails {
            tabs.append(.init(coordinator: searchTabNavigationStackCoordinator, details: searchTabDetails))
        }
        navigationTabCoordinator.setTabs(tabs)
        
        stateMachine = flowParameters.stateMachineFactory.makeUserSessionFlowStateMachine(state: .initial)
        configureStateMachine()
        
        setupObservers()
    }
    
    func start(animated: Bool) {
        stateMachine.tryEvent(.start)
    }
    
    func stop() {
        chatsTabFlowCoordinator.stop()
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        MXLog.info("Handling app route: \(appRoute)")
        
        switch appRoute {
        case .accountProvisioningLink, .oAuthCallback:
            break // We always ignore these flows when logged in.
        case .settings, .chatBackupSettings:
            witlyAssistantNavigator.dismissSheet(animated: false) // WITLY SEAM (assistant)
            if ProcessInfo.processInfo.isiOSAppOnMac, flowParameters.windowManager.secondaryWindowsEnabled {
                startSettingsFlow(detached: true)
            } else {
                if stateMachine.state != .settingsScreen {
                    stateMachine.tryEvent(.showSettingsScreen)
                }
                settingsFlowCoordinator?.handleAppRoute(appRoute, animated: animated)
            }
        case .call(let roomID, let isVoiceCall):
            Task { await presentCallScreen(roomID: roomID, isVoiceCall: isVoiceCall) }
        case .roomList, .room, .roomAlias, .childRoom, .childRoomAlias,
             .roomDetails, .roomMemberDetails, .userProfile,
             .event, .eventOnRoomAlias, .childEvent, .childEventOnRoomAlias,
             .share, .transferOwnership, .thread:
            clearPresentedSheets(animated: animated) // Make sure the presented route is visible.
            chatsTabFlowCoordinator.handleAppRoute(appRoute, animated: animated)
            if navigationTabCoordinator.selectedTab != .chats {
                navigationTabCoordinator.selectedTab = .chats
            }
        case .search:
            // Switch to the dedicated search tab when it's available (iOS 26 + flag), otherwise ignore.
            if searchTabNavigationStackCoordinator != nil {
                navigationTabCoordinator.selectedTab = .search
            }
        }
    }
    
    func clearRoute(animated: Bool) {
        clearPresentedSheets(animated: animated)
        chatsTabFlowCoordinator.clearRoute(animated: animated)
    }
    
    /// Clearing routes is more complicated than it first seems. When passing routes
    /// to the chats flow we can't clear all routes as e.g. childRoom/childEvent etc
    /// expect to push into the existing stack. But we do need to hide any sheets that
    /// might cover up the presented route. BUT! We probably shouldn't dismiss onboarding
    /// or verification flows until they're complete… This needs more thought before we
    /// codify it all into the state machine.
    private func clearPresentedSheets(animated: Bool) {
        witlyAssistantNavigator.dismissSheet(animated: animated) // WITLY SEAM (assistant)
        switch stateMachine.state {
        case .initial, .tabBar:
            break
        case .settingsScreen:
            navigationTabCoordinator.setSheetCoordinator(nil, animated: animated)
        }
    }
    
    func isDisplayingRoomScreen(withRoomID roomID: String) -> Bool {
        guard navigationTabCoordinator.selectedTab == .chats else { return false }
        return chatsTabFlowCoordinator.isDisplayingRoomScreen(withRoomID: roomID)
    }
    
    // MARK: - Private
    
    private func configureStateMachine() {
        stateMachine.addRoutes(event: .start, transitions: [.initial => .tabBar]) { [weak self] _ in
            guard let self else { return }
            
            chatsTabFlowCoordinator.start()
            spacesTabFlowCoordinator.start()
            witlyAssistantNavigator.start() // WITLY SEAM (assistant)
            witlyResumeAccountDeletion() // WITLY SEAM (account-deletion)
            attemptStartingOnboarding()
        }
        
        stateMachine.addRoutes(event: .showSettingsScreen, transitions: [.tabBar => .settingsScreen]) { [weak self] _ in
            self?.startSettingsFlow(detached: false)
        }
        stateMachine.addRoutes(event: .dismissedSettingsScreen, transitions: [.settingsScreen => .tabBar]) { [weak self] _ in
            self?.settingsFlowCoordinator = nil
        }
        
        stateMachine.addErrorHandler { context in
            fatalError("Unexpected transition: \(context)")
        }
    }
    
    // swiftlint:disable:next function_body_length
    private func setupObservers() {
        chatsTabFlowCoordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .switchToChatsTab:
                    navigationTabCoordinator.selectedTab = .chats
                case .showSettings:
                    handleAppRoute(.settings, animated: true)
                case .showChatBackupSettings:
                    handleAppRoute(.chatBackupSettings, animated: true)
                case .sessionVerification(let flow):
                    presentSessionVerificationScreen(flow: flow)
                case .showCallScreen(let roomProxy, let isVoiceCall):
                    presentCallScreen(roomProxy: roomProxy, voiceOnly: isVoiceCall)
                case .hideCallScreenOverlay:
                    hideCallScreenOverlay()
                case .logout:
                    Task { await self.runLogoutFlow() }
                }
            }
            .store(in: &cancellables)
        
        spacesTabFlowCoordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .presentCallScreen(let roomProxy, let isVoiceCall):
                    presentCallScreen(roomProxy: roomProxy, voiceOnly: isVoiceCall)
                case .verifyUser(let userID):
                    presentSessionVerificationScreen(flow: .userInitiator(userID: userID))
                case .showSettings:
                    stateMachine.tryEvent(.showSettingsScreen)
                }
            }
            .store(in: &cancellables)
        
        userSession.sessionSecurityStatePublisher
            .map(\.verificationState)
            .filter { $0 != .unknown }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                
                attemptStartingOnboarding()
                setupSessionVerificationRequestsObserver()
            }
            .store(in: &cancellables)
        
        WitlyNoSignal.watchPages(over: navigationTabCoordinator, and: chatsTabDetails.navigationSplitCoordinator) // WITLY SEAM (no-signal)
        let reachabilityNotificationID = "io.element.elementx.reachability.notification"
        userSession.clientProxy.homeserverReachabilityPublisher.removeDuplicates()
            .combineLatest(flowParameters.appMediator.networkMonitor.reachabilityPublisher.removeDuplicates(),
                           witlyIsDeletingAccountSubject.removeDuplicates(), // WITLY SEAM (account-deletion)
                           WitlyNoSignal.isShownByInbox.removeDuplicates()) // WITLY SEAM (no-signal)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] homeserverReachability, networkReachability, witlyIsDeletingAccount, witlyInboxSaysSo in
                MXLog.info("Homeserver reachability: \(homeserverReachability)")
                
                guard let self else { return }
                switch (networkReachability, homeserverReachability) {
                case (.unreachable, _) where witlyInboxSaysSo: // WITLY SEAM (no-signal)
                    witlyDeletedAccountWatcher.homeserverRecovered()
                    flowParameters.userIndicatorController.retractIndicatorWithId(reachabilityNotificationID)
                case (.unreachable, _):
                    witlyDeletedAccountWatcher.homeserverRecovered()
                    flowParameters.userIndicatorController.submitIndicator(.init(id: reachabilityNotificationID,
                                                                                 title: L10n.commonOffline,
                                                                                 persistent: true))
                case (.reachable, .unreachable) where !witlyIsDeletingAccount:
                    witlyDeletedAccountWatcher.homeserverBecameUnreachable()
                    flowParameters.userIndicatorController.submitIndicator(.init(id: reachabilityNotificationID,
                                                                                 title: L10n.commonServerUnreachable,
                                                                                 persistent: true))
                // Don't alarm the user while we've intentionally suspended the client.
                case (.reachable, _):
                    witlyDeletedAccountWatcher.homeserverRecovered()
                    flowParameters.userIndicatorController.retractIndicatorWithId(reachabilityNotificationID)
                }
            }
            .store(in: &cancellables)
        
        onboardingFlowCoordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .requestPresentation(let animated):
                    navigationTabCoordinator.setFullScreenCoverCoordinator(onboardingStackCoordinator, animated: animated)
                case .dismiss:
                    navigationTabCoordinator.setFullScreenCoverCoordinator(nil)
                case .logoutConfirmed:
                    actionsSubject.send(.logout)
                }
            }
            .store(in: &cancellables)
        
        flowParameters.elementCallService.actions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] action in
                switch action {
                case .endCall:
                    self?.dismissCallScreenIfNeeded()
                default:
                    break
                }
            }
            .store(in: &cancellables)
        
        searchScreenCoordinator?.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .presentRoom(let roomID, let eventID):
                    if let eventID {
                        handleAppRoute(.event(eventID: eventID, roomID: roomID, via: []), animated: true)
                    } else {
                        handleAppRoute(.room(roomID: roomID, via: []), animated: true)
                    }
                case .cancel:
                    // Return to the tab the user came from, but never back into search.
                    navigationTabCoordinator.selectedTab = navigationTabCoordinator.previousTab == .search ? .chats : navigationTabCoordinator.previousTab ?? .chats
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Onboarding
    
    private func attemptStartingOnboarding() {
        MXLog.info("Attempting to start onboarding")
        
        guard witlyResumedDeletionCoordinator == nil else { return } // WITLY SEAM (account-deletion)
        
        if onboardingFlowCoordinator.shouldStart {
            clearRoute(animated: false)
            onboardingFlowCoordinator.start()
        }
    }
    
    // MARK: - Account deletion (WITLY SEAM)
    
    /// The app was closed after the server accepted the deletion of this account: shows how far it is instead of the inbox.
    private func witlyResumeAccountDeletion() {
        guard witlyAcceptedDeletion.date != nil else { return }
        WitlyLog.info("Going on with an accepted account deletion")
        
        let session = WitlySession()
        let coordinator = WitlyAccountDeletionScreenCoordinator(session: session,
                                                                acceptedDeletion: witlyAcceptedDeletion,
                                                                windowManager: flowParameters.windowManager)
        witlyResumedDeletionCoordinator = coordinator
        witlyIsDeletingAccountSubject.send(true)
        
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .close, .notDeleting:
                    self?.navigationTabCoordinator.setFullScreenCoverCoordinator(nil)
                    self?.witlyResumedDeletionCoordinator = nil
                    self?.witlyIsDeletingAccountSubject.send(false)
                    self?.attemptStartingOnboarding()
                case .accountDeleted:
                    Task { [weak self] in
                        await session.clear()
                        self?.actionsSubject.send(.witlySignOut(.accountDeleted))
                    }
                case .isDeleting(let isDeleting):
                    self?.witlyIsDeletingAccountSubject.send(isDeleting)
                }
            }
            .store(in: &cancellables)
        
        let navigationStackCoordinator = NavigationStackCoordinator()
        navigationStackCoordinator.setRootCoordinator(coordinator)
        navigationTabCoordinator.setFullScreenCoverCoordinator(navigationStackCoordinator, animated: false)
    }
    
    // MARK: - Settings
    
    private func startSettingsFlow(detached: Bool) {
        let navigationStackCoordinator = NavigationStackCoordinator()
        let coordinator = SettingsFlowCoordinator(appLockService: appLockService,
                                                  isInSecondaryWindow: detached,
                                                  navigationStackCoordinator: navigationStackCoordinator,
                                                  flowParameters: flowParameters)
        
        coordinator.actions.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .dismiss:
                navigationTabCoordinator.setSheetCoordinator(nil)
            case .clearCache:
                actionsSubject.send(.clearCache)
            case .runLogoutFlow:
                _ = Task {
                    self.navigationTabCoordinator.setSheetCoordinator(nil)
                    
                    // The sheet needs to be dismissed before the alert can be shown
                    try await Task.sleep(for: .milliseconds(100))
                    await self.runLogoutFlow()
                }
            case .forceLogout:
                actionsSubject.send(.forceLogout)
            case .witlyIsDeletingAccount(let isDeleting):
                witlyIsDeletingAccountSubject.send(isDeleting)
            case .witlySignOut(let intent):
                actionsSubject.send(.witlySignOut(intent))
            }
        }
        .store(in: &cancellables)
        
        coordinator.handleAppRoute(.settings, animated: false)
        
        if detached {
            flowParameters.windowManager.registerCoordinator(navigationStackCoordinator,
                                                             flowCoordinator: coordinator,
                                                             forWindowType: .settings)
        } else {
            settingsFlowCoordinator = coordinator
            
            navigationTabCoordinator.setSheetCoordinator(navigationStackCoordinator) { [weak self] in
                self?.stateMachine.tryEvent(.dismissedSettingsScreen)
            }
        }
    }
    
    // MARK: - Session Verification
    
    private func setupSessionVerificationRequestsObserver() {
        userSession.clientProxy.sessionVerificationController?.actions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] action in
                guard let self, case .receivedVerificationRequest(let details) = action else {
                    return
                }
                
                MXLog.info("Received session verification request")
                
                if details.senderProfile.id == userSession.clientProxy.userID {
                    presentSessionVerificationScreen(flow: .deviceResponder(requestDetails: details))
                } else {
                    presentSessionVerificationScreen(flow: .userResponder(requestDetails: details))
                }
            }
            .store(in: &cancellables)
    }
    
    private func presentSessionVerificationScreen(flow: SessionVerificationScreenFlow) {
        guard let sessionVerificationController = userSession.clientProxy.sessionVerificationController else {
            fatalError("The sessionVerificationController should aways be valid at this point")
        }
        
        let navigationStackCoordinator = NavigationStackCoordinator()
        
        let parameters = SessionVerificationScreenCoordinatorParameters(sessionVerificationControllerProxy: sessionVerificationController,
                                                                        flow: flow,
                                                                        appSettings: flowParameters.appSettings,
                                                                        mediaProvider: userSession.mediaProvider)
        
        let coordinator = SessionVerificationScreenCoordinator(parameters: parameters)
        
        coordinator.actions
            .sink { [weak self] action in
                switch action {
                case .done:
                    self?.navigationTabCoordinator.setSheetCoordinator(nil)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.setRootCoordinator(coordinator)
        
        navigationTabCoordinator.setSheetCoordinator(navigationStackCoordinator)
    }
    
    // MARK: - Calls
    
    private func presentCallScreen(roomID: String, isVoiceCall: Bool) async {
        guard case let .joined(roomProxy) = await userSession.clientProxy.roomForIdentifier(roomID) else {
            return
        }
        
        presentCallScreen(roomProxy: roomProxy, voiceOnly: isVoiceCall)
    }
    
    private func presentCallScreen(roomProxy: JoinedRoomProxyProtocol, voiceOnly: Bool) {
        let colorScheme: ColorScheme = flowParameters.windowManager.mainWindow.traitCollection.userInterfaceStyle == .light ? .light : .dark
        presentCallScreen(configuration: .init(roomProxy: roomProxy,
                                               clientProxy: userSession.clientProxy,
                                               clientID: InfoPlistReader.main.bundleIdentifier,
                                               elementCallBaseURL: flowParameters.appSettings.elementCallBaseURL,
                                               elementCallBaseURLOverride: flowParameters.appSettings.elementCallBaseURLOverride,
                                               voiceOnly: voiceOnly,
                                               colorScheme: colorScheme))
    }
    
    private var callScreenPictureInPictureController: AVPictureInPictureController?
    private func presentCallScreen(configuration: ElementCallConfiguration) {
        guard flowParameters.ongoingCallRoomIDPublisher.value != configuration.callRoomID else {
            MXLog.info("Returning to existing call.")
            callScreenPictureInPictureController?.stopPictureInPicture()
            return
        }
        
        let callScreenCoordinator = CallScreenCoordinator(parameters: .init(elementCallService: flowParameters.elementCallService,
                                                                            configuration: configuration,
                                                                            allowPictureInPicture: true,
                                                                            appSettings: flowParameters.appSettings,
                                                                            analytics: flowParameters.analytics))
        
        callScreenCoordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .pictureInPictureIsAvailable(let controller):
                    callScreenPictureInPictureController = controller
                case .pictureInPictureStarted:
                    MXLog.info("Hiding call for PiP presentation.")
                    navigationTabCoordinator.setOverlayPresentationMode(.minimized)
                case .pictureInPictureStopped:
                    MXLog.info("Restoring call after PiP presentation.")
                    navigationTabCoordinator.setOverlayPresentationMode(.fullScreen)
                case .dismiss:
                    callScreenPictureInPictureController = nil
                    navigationTabCoordinator.setOverlayCoordinator(nil)
                }
            }
            .store(in: &cancellables)
        
        navigationTabCoordinator.setOverlayCoordinator(callScreenCoordinator, animated: true)
        
        flowParameters.analytics.track(screen: .RoomCall)
    }
    
    private func hideCallScreenOverlay() {
        guard let callScreenPictureInPictureController else {
            MXLog.warning("Picture in picture isn't available, dismissing the call screen.")
            dismissCallScreenIfNeeded()
            return
        }
        
        MXLog.info("Starting picture in picture to hide the call screen overlay.")
        callScreenPictureInPictureController.startPictureInPicture()
        navigationTabCoordinator.setOverlayPresentationMode(.minimized)
    }
    
    private func dismissCallScreenIfNeeded() {
        guard navigationTabCoordinator.overlayCoordinator is CallScreenCoordinator else {
            return
        }
        
        navigationTabCoordinator.setOverlayCoordinator(nil)
    }
    
    // MARK: - Logout
    
    func runLogoutFlow() async { // WITLY SEAM (own-devices): not private, for the tests
        let secureBackupController = userSession.clientProxy.secureBackupController
        
        guard case let .success(isLastDevice) = await userSession.clientProxy.isOnlyDeviceLeft() else {
            navigationRootCoordinator.alertInfo = .init(id: .init())
            return
        }
        
        guard isLastDevice else {
            // WITLY SEAM: customer logout wording instead of "Remove this device".
            navigationRootCoordinator.alertInfo = .init(id: .init(),
                                                        title: UntranslatedL10n.screenWitlyLogoutConfirmTitle,
                                                        message: UntranslatedL10n.screenWitlyLogoutConfirmMessage,
                                                        primaryButton: .init(title: UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive) { [weak self] in
                                                            self?.actionsSubject.send(.logout)
                                                        },
                                                        secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
            return
        }
        
        guard secureBackupController.recoveryState.value == .enabled else {
            navigationRootCoordinator.alertInfo = .init(id: .init(),
                                                        title: L10n.screenSignoutRecoveryDisabledTitle,
                                                        message: L10n.screenSignoutRecoveryDisabledSubtitle,
                                                        primaryButton: .init(title: UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive) { [weak self] in
                                                            self?.actionsSubject.send(.logout)
                                                        }, secondaryButton: .init(title: L10n.commonSettings, role: .cancel) { [weak self] in
                                                            self?.chatsTabFlowCoordinator.handleAppRoute(.chatBackupSettings, animated: true)
                                                        })
            return
        }
        
        guard secureBackupController.keyBackupState.value == .enabled else {
            navigationRootCoordinator.alertInfo = .init(id: .init(),
                                                        title: L10n.screenSignoutKeyBackupDisabledTitle,
                                                        message: L10n.screenSignoutKeyBackupDisabledSubtitle,
                                                        primaryButton: .init(title: UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive) { [weak self] in
                                                            self?.actionsSubject.send(.logout)
                                                        }, secondaryButton: .init(title: L10n.commonSettings, role: .cancel) { [weak self] in
                                                            self?.chatsTabFlowCoordinator.handleAppRoute(.chatBackupSettings, animated: true)
                                                        })
            return
        }
        
        presentSecureBackupLogoutConfirmationScreen()
    }
    
    private func presentSecureBackupLogoutConfirmationScreen() {
        let coordinator = SecureBackupLogoutConfirmationScreenCoordinator(parameters: .init(secureBackupController: userSession.clientProxy.secureBackupController,
                                                                                            homeserverReachabilityPublisher: userSession.clientProxy.homeserverReachabilityPublisher))
        
        coordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .cancel:
                    navigationTabCoordinator.setSheetCoordinator(nil)
                case .settings:
                    chatsTabFlowCoordinator.handleAppRoute(.chatBackupSettings, animated: true)
                    navigationTabCoordinator.setSheetCoordinator(nil)
                case .logout:
                    actionsSubject.send(.logout)
                }
            }
            .store(in: &cancellables)
        
        navigationTabCoordinator.setSheetCoordinator(coordinator, animated: true)
    }
}
