//
// Copyright 2025 Element Creations Ltd.
// Copyright 2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Compound
import SwiftState
import SwiftUI

enum UserSessionFlowCoordinatorAction {
    case addAccount
    case switchAccount(userID: String, animated: Bool)
    case verifyUser(userID: String)
    
    case logout
    case clearCache
    /// Logout without any confirmation. The account was deactivated.
    case accountDeactivated
    /// Logout and disable App Lock without any confirmation. The user forgot their PIN.
    case forceLogout
    /// WITLY SEAM (sign-out): like `forceLogout`, with the reason.
    case witlySignOut(WitlyLogoutIntent)
    /// WITLY SEAM (assistant): the root flow has the chat picker. Element's own shares start there.
    case witlyShareWithoutRoom(ShareExtensionPayload)
    /// WITLY SEAM (onboarding): the first pages are due, and the share sheet is over the tabs that present them.
    case witlyCoverNeedsRoom
    /// WITLY SEAM (onboarding): what `witlyIsCovered` is about has closed.
    case witlyCoverClosed
}

class UserSessionFlowCoordinator: FlowCoordinatorProtocol {
    enum HomeTab: Hashable { case chats, spaces, search, witlyAsk, witlyYou } // WITLY SEAM (tabs)
    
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
    
    private let witlyTabs: WitlyTabs? // WITLY SEAM (tabs): Ask Witly, You and search. Nil while there is no bottom bar.
    private var witlyYouSubscription: AnyCancellable? // WITLY SEAM (tabs)
    private let witlyLogoutRun = WitlyLogoutRun() // WITLY SEAM (logout-run)
    var witlyClock: any Clock<Duration> = ContinuousClock() // WITLY SEAM (log-out question): for the tests
    private let witlySaidByPages: AnyPublisher<WitlyNoSignal.Said, Never> // WITLY SEAM (chat-signal)
    
    private var settingsFlowCoordinator: SettingsFlowCoordinator?
    // periphery:ignore - retaining purpose
    private var secureBackupLogoutFlowCoordinator: SecureBackupLogoutFlowCoordinator?
    
    // WITLY SEAM: signs out when the Witly account behind this session was deleted, see PATCHES.md.
    private lazy var witlyDeletedAccountWatcher = WitlyDeletedAccountWatcher { [weak self] in
        self?.actionsSubject.send(.witlySignOut($0))
    }
    
    // WITLY SEAM (saved-code): finishes confirming this device if that was cut off.
    private let witlyUnfinishedRecovery: WitlyUnfinishedRecovery?
    // WITLY SEAM (first-device): sets recovery up once the account's first device is verified.
    private let witlyRecoverySetup: WitlyRecoverySetup?
    // WITLY SEAM (left-out-devices): accepts the Witly AI device and sends messages that waited because of the user's own devices.
    private let witlyAIDeviceKeeper: WitlyAIDeviceKeeper?
    
    // WITLY SEAM (account-deletion): the server going away is expected then, and the deletion screen says how it ends.
    let witlyIsDeletingAccountSubject = CurrentValueSubject<Bool, Never>(false)
    private let witlyAcceptedDeletion: WitlyAcceptedDeletion
    /// The first pages were done while the account was being deleted over them, so they close with that page.
    private var witlyOnboardingEndsWithDeletion = false
    /// Over everything else: while the app goes on with a deletion it was closed during, and always with the bar.
    private var witlyDeletionCoordinator: WitlyAccountDeletionScreenCoordinator?
    /// From sending the request until the user has read how it ended.
    private var witlyStaysOnDeletion: Bool {
        witlyDeletionCoordinator != nil && witlyIsDeletingAccountSubject.value
    }
    
    // WITLY SEAM (start-fresh): its pages, which nothing opens over and nothing else closes.
    private let witlyStartingFresh: WitlyStartingFresh?
    private let witlyWasThisYou: WitlyWasThisYou?
    private(set) lazy var witlyStartFreshFlow = WitlyStartFreshFlow(flowParameters: flowParameters, startFresh: witlyStartingFresh, wasThisYou: witlyWasThisYou,
                                                                    tabs: navigationTabCoordinator, firstPages: onboardingStackCoordinator) { [weak self] in
        await self?.witlyMakeRoomForStartFresh() ?? false
    } onEnd: { [weak self] in
        self?.witlyStartFreshEnded($0)
    } onAsked: { [weak self] in
        self?.attemptStartingOnboarding()
    }
    
    /// Nothing may open or close a page now.
    private var witlyStaysOnPage: Bool {
        witlyStaysOnDeletion || witlyStartFreshFlow.isOpen
    }
    
    /// It is over the first pages after a sign-in, which stay behind it. Nothing else may open as long as those are there.
    private var witlyIsDeletionOverOnboarding: Bool {
        witlyDeletionCoordinator != nil && onboardingStackCoordinator.fullScreenCoverCoordinator != nil
    }
    
    // WITLY SEAM (assistant): Ask Witly's sheet, and the ways from there into the app. See PATCHES.md.
    private lazy var witlyAssistantNavigator = WitlyAssistantNavigator(assistant: flowParameters.witlyAssistant,
                                                                       userSession: userSession,
                                                                       navigationTabCoordinator: navigationTabCoordinator,
                                                                       userIndicatorController: flowParameters.userIndicatorController,
                                                                       appMediator: flowParameters.appMediator,
                                                                       diagnosticsURL: userSession.userSettings.app.bugReportSentryURL,
                                                                       makeReport: witlyMakeReport,
                                                                       askTab: witlyTabs?.askTab) { [weak self] route in
        guard let self else { return }
        if case .share(let payload) = route, payload.roomID == nil {
            actionsSubject.send(.witlyShareWithoutRoom(payload))
            return
        }
        // WITLY SEAM (tabs): what belongs to the chat that is open over the search stays there. Its reply ideas are asked for in You.
        if case .room(let roomID, _) = route {
            _ = witlyTabs?.showFoundChat(roomID)
        }
        if navigationTabCoordinator.selectedTab == .search, witlyTabs?.foundChat?.handleOwn(route, animated: true) == true {
            if case .event(_, let roomID, _) = route {
                flowParameters.witlyAssistant.openedSourceInOpenChat(roomID)
            }
            return
        }
        if case .event(let eventID, let roomID, _) = route, witlyShowInOpenChat(eventID: eventID, roomID: roomID) {
            return
        }
        handleAppRoute(route, animated: true)
    } showCredits: { [weak self] in
        self?.witlyShowCredits() // WITLY SEAM (board)
    } showRecoveryCode: { [weak self] in
        self?.witlyVisitRecovery() // WITLY SEAM (kept-code)
    } forceLogout: { [weak self] in
        self?.actionsSubject.send(.forceLogout) // WITLY SEAM (knows)
    }
    
    /// WITLY SEAM (assistant): "Report a problem" in the sheet Connected apps over the inbox.
    private var witlyMakeReport: ((NavigationStackCoordinator) -> BugReportFlowCoordinator)? {
        guard userSession.userSettings.account.bugReportRageshakeConfiguration.publisher.value.isEnabled else { return nil }
        return { [flowParameters] stackCoordinator in
            BugReportFlowCoordinator(parameters: .init(flow: .userSession(flowParameters.userSession),
                                                       presentationMode: .push(stackCoordinator),
                                                       bugReportService: flowParameters.bugReportService,
                                                       bugReportHook: flowParameters.userSession.userHooks.bugReportHook,
                                                       userIndicatorController: flowParameters.userIndicatorController))
        }
    }
    
    /// WITLY SEAM (onboarding): the first pages after a sign-in, or a deletion that is under way, are over the chats.
    var witlyIsCovered: Bool {
        guard !witlyIsMakingRoom else { return true }
        // With the bar, a deletion that isn't sent yet makes room for a route, see `clearPresentedSheets`.
        if witlyTabs != nil, witlyDeletionCoordinator != nil, !witlyIsDeletionOverOnboarding {
            return witlyStaysOnDeletion
        }
        return navigationTabCoordinator.fullScreenCoverCoordinator != nil
    }
    
    // WITLY SEAM (emoji check): a request to confirm another device that comes during the first pages after a sign-in.
    private weak var witlyVerificationSheet: NavigationStackCoordinator?
    /// The first pages were done while a verification was open over them, so they close with it.
    private var witlyOnboardingEndsWithVerification = false
    
    private var witlyShowsFirstPages: Bool {
        navigationTabCoordinator.fullScreenCoverCoordinator === onboardingStackCoordinator
    }
    
    private var witlyIsVerifyingOverOnboarding: Bool {
        witlyVerificationSheet != nil && onboardingStackCoordinator.sheetCoordinator === witlyVerificationSheet
    }
    
    /// A page is open that a verification can't be shown over: deleting the account, or resetting the identity.
    var witlyHidesVerification: Bool {
        if witlyShowsFirstPages, onboardingStackCoordinator.sheetCoordinator != nil || onboardingStackCoordinator.fullScreenCoverCoordinator != nil {
            return true
        }
        guard !witlyStartFreshFlow.isOpen else { return true } // WITLY SEAM (start-fresh)
        // With the bar, `clearRoute` closes a deletion that isn't sent yet.
        return witlyDeletionCoordinator != nil && (witlyTabs == nil || witlyStaysOnDeletion)
    }
    
    /// WITLY SEAM (onboarding): the share sheet is closing, and the first pages come next.
    private var witlyIsMakingRoom = false
    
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
         witlyAcceptedDeletion: WitlyAcceptedDeletion? = nil, // WITLY SEAM (account-deletion)
         witlyStartingFresh: WitlyStartingFresh? = nil, // WITLY SEAM (start-fresh): for the tests
         witlyWasThisYou: WitlyWasThisYou? = nil,
         witlySaidByPages: AnyPublisher<WitlyNoSignal.Said, Never> = WitlyNoSignal.said, // WITLY SEAM (chat-signal)
         witlyShowsBar: Bool = WitlyRedesign.showsBar) { // WITLY SEAM (tabs)
        self.witlySaidByPages = witlySaidByPages // WITLY SEAM (chat-signal)
        self.witlyStartingFresh = witlyStartingFresh // WITLY SEAM (start-fresh)
        self.witlyWasThisYou = witlyWasThisYou
        self.navigationRootCoordinator = navigationRootCoordinator
        self.appLockService = appLockService
        self.flowParameters = flowParameters
        self.witlyAcceptedDeletion = witlyAcceptedDeletion ?? .init(userID: flowParameters.userSession.clientProxy.userID)
        witlyRecoverySetup = WitlyRecoverySetup.forChats(of: flowParameters.userSession) // WITLY SEAM (first-device)
        witlyUnfinishedRecovery = WitlyUnfinishedRecovery(userSession: flowParameters.userSession, setup: witlyRecoverySetup) // WITLY SEAM (saved-code)
        witlyAIDeviceKeeper = WitlyAIDeviceKeeper(userSession: flowParameters.userSession) // WITLY SEAM (left-out-devices)
        presenceService = PresenceService(clientProxy: flowParameters.userSession.clientProxy,
                                          userSettings: flowParameters.userSession.userSettings)
        
        navigationTabCoordinator = NavigationTabCoordinator()
        witlyTabs = witlyShowsBar ? WitlyTabs(userSession: flowParameters.userSession,
                                              assistant: flowParameters.witlyAssistant,
                                              navigationTabCoordinator: navigationTabCoordinator) : nil
        
        let chatsSplitCoordinator = NavigationSplitCoordinator(placeholderCoordinator: witlyShowsBar
            ? WitlyEmptyChatCoordinator() // WITLY SEAM (tabs)
            : SplashScreenCoordinator()) // WITLY SEAM (empty page)
        chatsTabFlowCoordinator = ChatsTabFlowCoordinator(navigationSplitCoordinator: chatsSplitCoordinator,
                                                          flowParameters: flowParameters)
        chatsTabDetails = .init(tag: HomeTab.chats,
                                title: L10n.screenHomeTabChats,
                                icon: \.chat,
                                selectedIcon: \.chatSolid,
                                accessibilityIdentifier: A11yIdentifiers.homeTabs.chats)
        
        chatsTabDetails.navigationSplitCoordinator = chatsSplitCoordinator
        
        let spacesSplitCoordinator = NavigationSplitCoordinator(placeholderCoordinator: PlaceholderScreenCoordinator(hideBrandChrome: flowParameters.userSession.userSettings.app.hideBrandChrome))
        spacesTabFlowCoordinator = SpacesTabFlowCoordinator(navigationSplitCoordinator: spacesSplitCoordinator,
                                                            flowParameters: flowParameters)
        spacesTabDetails = .init(tag: HomeTab.spaces,
                                 title: L10n.screenHomeTabSpaces,
                                 icon: \.space,
                                 selectedIcon: \.spaceSolid,
                                 accessibilityIdentifier: A11yIdentifiers.homeTabs.spaces)
        
        spacesTabDetails.navigationSplitCoordinator = spacesSplitCoordinator
        
        if flowParameters.userSession.userSettings.app.globalSearchEnabled, witlyTabs == nil { // WITLY SEAM (tabs)
            let searchCoordinator = SearchScreenCoordinator(parameters: .init(roomSummaryProvider: flowParameters.userSession.clientProxy.globalSearchSummaryProvider,
                                                                              userSession: flowParameters.userSession,
                                                                              userIndicatorController: flowParameters.userIndicatorController))
            let searchStackCoordinator = NavigationStackCoordinator()
            searchStackCoordinator.setRootCoordinator(searchCoordinator)
            
            searchScreenCoordinator = searchCoordinator
            searchTabNavigationStackCoordinator = searchStackCoordinator
            searchTabDetails = .init(tag: HomeTab.search, title: L10n.screenHomeTabSearch,
                                     icon: \.search,
                                     selectedIcon: \.search,
                                     isSearch: true,
                                     accessibilityIdentifier: A11yIdentifiers.homeTabs.search)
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
        
        navigationTabCoordinator.setTabs(witlyTabs?.tabs(chats: tabs[0]) ?? tabs) // WITLY SEAM (tabs)
        
        stateMachine = flowParameters.stateMachineFactory.makeUserSessionFlowStateMachine(state: .initial)
        configureStateMachine()
        
        setupObservers()
    }
    
    func start(animated: Bool) {
        navigationRootCoordinator.setRootCoordinator(navigationTabCoordinator, animated: animated)
        stateMachine.tryEvent(.start)
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        MXLog.info("Handling app route: \(appRoute)")
        
        guard witlyTabs == nil || !witlyStaysOnPage else { return } // WITLY SEAM (tabs)
        
        switch appRoute {
        case .authentication, .accountProvisioningLink, .oAuthCallback:
            break // We always ignore these flows when logged in.
        case .settings, .chatBackupSettings:
            witlyAssistantNavigator.dismissSheet(animated: false) // WITLY SEAM (assistant)
            if let witlyTabs { // WITLY SEAM (tabs)
                witlyCloseAccountDeletion()
                witlyTabs.showYou { [weak self] in
                    if appRoute != .settings {
                        self?.settingsFlowCoordinator?.handleAppRoute(appRoute, animated: animated)
                    }
                }
            } else if ProcessInfo.processInfo.isiOSAppOnMac, flowParameters.windowManager.secondaryWindowsEnabled {
                startSettingsFlow(detached: true)
            } else {
                if stateMachine.state != .settingsScreen {
                    stateMachine.tryEvent(.showSettingsScreen)
                }
                settingsFlowCoordinator?.handleAppRoute(appRoute, animated: animated)
            }
        case .call:
            break // The root flow hands calls to the ElementCallManager.
        case .roomList, .room, .roomAlias, .childRoom, .childRoomAlias,
             .roomDetails, .roomMemberDetails, .userProfile,
             .event, .eventOnRoomAlias, .childEvent, .childEventOnRoomAlias,
             .share, .transferOwnership, .thread:
            if navigationTabCoordinator.selectedTab == .search, // WITLY SEAM (tabs)
               witlyTabs?.foundChat?.handleLink(appRoute, animated: animated) == true {
                return
            }
            clearPresentedSheets(animated: animated) // Make sure the presented route is visible.
            chatsTabFlowCoordinator.handleAppRoute(appRoute, animated: animated)
            if navigationTabCoordinator.selectedTab != .chats {
                navigationTabCoordinator.selectedTab = .chats
            }
        case .search:
            // Switch to the dedicated search tab when it's available (flag enabled), otherwise ignore.
            if witlyTabs?.hasSearch == true { // WITLY SEAM (tabs)
                clearPresentedSheets(animated: animated)
                navigationTabCoordinator.selectedTab = .search
            } else if searchTabNavigationStackCoordinator != nil {
                navigationTabCoordinator.selectedTab = .search
            }
        }
    }
    
    func clearRoute(animated: Bool) {
        guard witlyTabs == nil || !witlyStaysOnPage else { return } // WITLY SEAM (tabs)
        let witlyEndsSearch = witlyTabs?.isFoundChatInFront == true // WITLY SEAM (tabs)
        clearPresentedSheets(animated: animated)
        if witlyEndsSearch { // WITLY SEAM (tabs): last, as what is open in the tab in front is closed too.
            witlyTabs?.endSearch()
        }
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
        if let witlyTabs { // WITLY SEAM (tabs)
            witlyCloseAccountDeletion()
            witlyTabs.closePresented()
        }
        switch stateMachine.state {
        case .initial, .tabBar:
            break
        case .settingsScreen:
            navigationTabCoordinator.setSheetCoordinator(nil, animated: animated)
        }
    }
    
    /// WITLY SEAM (assistant): a message behind an answer, in the chat that is open in Chats. Only with the bottom bar.
    /// - Returns: false if that is another chat, or none.
    private func witlyShowInOpenChat(eventID: String, roomID: String) -> Bool {
        guard witlyTabs != nil, !witlyStaysOnPage, chatsTabFlowCoordinator.isDisplayingRoomScreen(withRoomID: roomID) else { return false }
        flowParameters.witlyAssistant.openedSourceInOpenChat(roomID)
        clearPresentedSheets(animated: true)
        chatsTabFlowCoordinator.witlyShowInOpenChat(eventID: eventID, roomID: roomID, animated: true)
        navigationTabCoordinator.selectedTab = .chats
        return true
    }
    
    /// WITLY SEAM (assistant): closes what is open over the tabs, as a chat does that opens. The chat picker is a sheet of the
    /// root flow, which can't open over another.
    /// - Returns: whether there was anything.
    func witlyMakeRoom(animated: Bool) -> Bool {
        let isTabCovered = switch navigationTabCoordinator.selectedTab {
        case .witlyAsk, .witlyYou: witlyTabs?.isPageCovered() == true
        case .chats, .spaces, .search, nil: false // What a chat has open closes by itself once a creation is sent.
        }
        guard isTabCovered || navigationTabCoordinator.sheetCoordinator != nil || navigationTabCoordinator.fullScreenCoverCoordinator != nil else {
            return false
        }
        if witlyTabs?.isFoundChatInFront == true {
            // The chat and the search go together once the picker opens, see `clearRoute`.
            witlyAssistantNavigator.dismissSheet(animated: animated)
            witlyCloseAccountDeletion()
        } else {
            clearPresentedSheets(animated: animated)
        }
        // One that a chat leaves open, such as the page about the backup before a log-out.
        navigationTabCoordinator.setSheetCoordinator(nil, animated: animated)
        return true
    }
    
    func isDisplayingRoomScreen(withRoomID roomID: String) -> Bool {
        if navigationTabCoordinator.selectedTab == .search { // WITLY SEAM (tabs)
            return witlyTabs?.foundChat?.isShowing(roomID: roomID) == true
        }
        guard navigationTabCoordinator.selectedTab == .chats else { return false }
        return chatsTabFlowCoordinator.isDisplayingRoomScreen(withRoomID: roomID)
    }
    
    // MARK: - Private
    
    private func configureStateMachine() {
        stateMachine.addRoutes(event: .start, transitions: [.initial => .tabBar]) { [weak self] _ in
            guard let self else { return }
            
            chatsTabFlowCoordinator.start()
            spacesTabFlowCoordinator.start()
            witlyStartTabs() // WITLY SEAM (tabs)
            witlyAssistantNavigator.start() // WITLY SEAM (assistant)
            witlyResumeAccountDeletion() // WITLY SEAM (account-deletion)
            witlyStartFreshFlow.resume() // WITLY SEAM (start-fresh)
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
                case .witlyShowRecovery: // WITLY SEAM (lost-backup)
                    handleAppRoute(.chatBackupSettings, animated: true)
                case .switchAccount(let userID):
                    // Disable animations to stop a weird toolbar transition right next to the interaction.
                    actionsSubject.send(.switchAccount(userID: userID, animated: false))
                case .verifyUser(let userID):
                    actionsSubject.send(.verifyUser(userID: userID))
                case .addAccount:
                    actionsSubject.send(.addAccount)
                }
            }
            .store(in: &cancellables)
        
        spacesTabFlowCoordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .verifyUser(let userID):
                    actionsSubject.send(.verifyUser(userID: userID))
                case .showSettings:
                    stateMachine.tryEvent(.showSettingsScreen)
                case .switchAccount(let userID):
                    // Disable animations to stop a weird toolbar transition right next to the interaction.
                    actionsSubject.send(.switchAccount(userID: userID, animated: false))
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
            }
            .store(in: &cancellables)
        
        WitlyNoSignal.watchPages(over: navigationTabCoordinator, and: chatsTabDetails.navigationSplitCoordinator, under: navigationRootCoordinator) // WITLY SEAM (no-signal, chat-signal)
        WitlyPageSignal.follow(network: flowParameters.appMediator.networkMonitor, clientProxy: userSession.clientProxy) // WITLY SEAM (page-signal)
        let reachabilityNotificationID = "io.element.elementx.reachability.notification"
        userSession.clientProxy.homeserverReachabilityPublisher.removeDuplicates()
            .combineLatest(flowParameters.appMediator.networkMonitor.reachabilityPublisher.removeDuplicates(),
                           witlyIsDeletingAccountSubject.removeDuplicates(), // WITLY SEAM (account-deletion)
                           witlySaidByPages) // WITLY SEAM (no-signal)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] homeserverReachability, networkReachability, witlyIsDeletingAccount, witlySaid in
                MXLog.info("Homeserver reachability: \(homeserverReachability)")
                
                guard let self else { return }
                switch (networkReachability, homeserverReachability) {
                case (.unreachable, _) where witlySaid != .nothing: // WITLY SEAM (no-signal)
                    witlyDeletedAccountWatcher.homeserverRecovered()
                    flowParameters.userIndicatorController.retractIndicatorWithId(reachabilityNotificationID)
                case (.unreachable, _):
                    witlyDeletedAccountWatcher.homeserverRecovered()
                    flowParameters.userIndicatorController.submitIndicator(.init(id: reachabilityNotificationID,
                                                                                 title: WitlyConnectionNotice.offlineTitle(), // WITLY SEAM (chat-signal)
                                                                                 persistent: true))
                case (.reachable, .unreachable) where !witlyIsDeletingAccount && witlySaid == .everything: // WITLY SEAM (chat-signal)
                    witlyDeletedAccountWatcher.homeserverBecameUnreachable()
                    flowParameters.userIndicatorController.retractIndicatorWithId(reachabilityNotificationID)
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
        
        setupSyncingIndicatorObserver()
        
        onboardingFlowCoordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .requestPresentation(let animated):
                    navigationTabCoordinator.setFullScreenCoverCoordinator(onboardingStackCoordinator, animated: animated)
                case .dismiss:
                    guard !(witlyStaysOnDeletion && witlyIsDeletionOverOnboarding) else { // WITLY SEAM (account-deletion)
                        witlyOnboardingEndsWithDeletion = true
                        return
                    }
                    guard !witlyStartFreshFlow.holdsFirstPages() else { return } // WITLY SEAM (start-fresh)
                    guard !witlyIsVerifyingOverOnboarding else { // WITLY SEAM (emoji check): closing it early would cancel it.
                        witlyOnboardingEndsWithVerification = true
                        return
                    }
                    witlyCloseAccountDeletion()
                    navigationTabCoordinator.setFullScreenCoverCoordinator(nil)
                    actionsSubject.send(.witlyCoverClosed) // WITLY SEAM (onboarding)
                case .logoutWithoutConfirmation:
                    actionsSubject.send(.logout)
                case .witlyDeleteAccount: // WITLY SEAM (account-deletion)
                    witlyShowAccountDeletion(isOverOnboarding: true)
                case .witlyStartFresh: // WITLY SEAM (start-fresh)
                    witlyStartFreshFlow.open()
                }
            }
            .store(in: &cancellables)
        
        setupUnreadNotificationsObserver()
        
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
                    // The search screen is also dismissed when leaving the tab, ignore it in that case.
                    guard navigationTabCoordinator.selectedTab == .search else { return }
                    // Return to the tab the user came from, but never back into search.
                    navigationTabCoordinator.selectedTab = navigationTabCoordinator.previousTab == .search ? .chats : navigationTabCoordinator.previousTab ?? .chats
                }
            }
            .store(in: &cancellables)
    }
    
    private func setupSyncingIndicatorObserver() {
        let syncingIndicatorID = "StaleDataIndicator"
        userSession.clientProxy.loadingStatePublisher
            .dropFirst()
            .removeDuplicates()
            .combineLatest(witlySaidByPages.map { $0 == .everything }.removeDuplicates()) // WITLY SEAM (chat-signal)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state, witlyChatSaysSo in
                guard let self else { return }
                switch state {
                case .loading where witlyChatSaysSo: // WITLY SEAM (chat-signal)
                    flowParameters.userIndicatorController.retractIndicatorWithId(syncingIndicatorID)
                case .loading:
                    if userSession.clientProxy.homeserverReachabilityPublisher.value == .reachable,
                       flowParameters.appMediator.networkMonitor.reachabilityPublisher.value == .reachable {
                        flowParameters.userIndicatorController.submitIndicator(.init(id: syncingIndicatorID,
                                                                                     type: .toast(progress: .indeterminate),
                                                                                     title: L10n.commonSyncing,
                                                                                     persistent: true))
                    }
                case .notLoading:
                    flowParameters.userIndicatorController.retractIndicatorWithId(syncingIndicatorID)
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Onboarding
    
    private func attemptStartingOnboarding() {
        MXLog.info("Attempting to start onboarding")
        
        guard !witlyStaysOnPage else { return } // WITLY SEAM (account-deletion, start-fresh)
        guard !witlyOnboardingEndsWithVerification else { return } // WITLY SEAM (emoji check): the pages are still there.
        
        if onboardingFlowCoordinator.shouldStart {
            // WITLY SEAM (start-fresh): "Was this you?" comes before the page for the new code.
            let isConfirmed = userSession.sessionSecurityStatePublisher.value.verificationState == .verified
            guard !witlyStartFreshFlow.asksFirst(isPhoneConfirmed: isConfirmed), !witlyMakeRoomForOnboarding() else { return } // WITLY SEAM (onboarding)
            clearRoute(animated: false)
            onboardingFlowCoordinator.start()
        }
    }
    
    /// WITLY SEAM (onboarding): the app can learn that this device is unconfirmed after a share has opened Element's share
    /// sheet, which can send. It closes, and the first pages open once it is gone, as iOS shows one of the two at a time.
    /// - Returns: Whether they have to wait for that.
    private func witlyMakeRoomForOnboarding() -> Bool {
        guard !witlyIsMakingRoom else { return true }
        guard navigationRootCoordinator.sheetCoordinator != nil else { return false }
        
        actionsSubject.send(.witlyCoverNeedsRoom)
        // Any other sheet, such as a verification, stays.
        guard navigationRootCoordinator.sheetCoordinator == nil else { return false }
        
        witlyIsMakingRoom = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self else { return }
            witlyIsMakingRoom = false
            attemptStartingOnboarding()
            if !witlyIsCovered {
                actionsSubject.send(.witlyCoverClosed) // They aren't due any more.
            }
        }
        return true
    }
    
    // MARK: - Verification over the first pages (WITLY SEAM, emoji check)
    
    /// Shows the verification over the first pages. A sheet of the root stays unseen behind them.
    /// - Returns: Whether the first pages are open. If not, the root shows it.
    func witlyShowVerificationOverOnboarding(_ coordinator: NavigationStackCoordinator, animated: Bool, dismissalCallback: @escaping () -> Void) -> Bool {
        guard witlyShowsFirstPages else { return false }
        
        witlyVerificationSheet = coordinator
        onboardingStackCoordinator.setSheetCoordinator(coordinator, animated: animated) { [weak self] in
            dismissalCallback()
            self?.witlyVerificationOverOnboardingClosed()
        }
        return true
    }
    
    /// - Returns: Whether it was open over the first pages.
    func witlyCloseVerificationOverOnboarding() -> Bool {
        guard witlyIsVerifyingOverOnboarding else { return false }
        onboardingStackCoordinator.setSheetCoordinator(nil)
        return true
    }
    
    private func witlyVerificationOverOnboardingClosed() {
        guard witlyOnboardingEndsWithVerification else { return }
        witlyOnboardingEndsWithVerification = false
        navigationTabCoordinator.setFullScreenCoverCoordinator(nil)
        attemptStartingOnboarding() // The device may be unconfirmed again.
        actionsSubject.send(.witlyCoverClosed)
    }
    
    // MARK: - Account deletion (WITLY SEAM)
    
    /// The app was closed after the server accepted the deletion of this account: shows how far it is instead of the inbox.
    private func witlyResumeAccountDeletion() {
        guard witlyAcceptedDeletion.date != nil else { return }
        WitlyLog.info("Going on with an accepted account deletion")
        witlyIsDeletingAccountSubject.send(true)
        witlyShowAccountDeletion(isResumed: true)
    }
    
    private func witlyCloseAccountDeletion() {
        guard witlyDeletionCoordinator != nil else { return }
        let isOverOnboarding = witlyIsDeletionOverOnboarding
        witlyDeletionCoordinator = nil
        if isOverOnboarding {
            onboardingStackCoordinator.setFullScreenCoverCoordinator(nil)
        }
        if !isOverOnboarding || witlyOnboardingEndsWithDeletion {
            witlyOnboardingEndsWithDeletion = false
            navigationTabCoordinator.setFullScreenCoverCoordinator(nil)
        }
        witlyIsDeletingAccountSubject.send(false)
    }
    
    /// Covers the bar too, as nothing else may be reached until the user has read how it ended.
    /// - Parameter isOverOnboarding: From "Confirm your digital identity", which is there again when the user closes it.
    func witlyShowAccountDeletion(isResumed: Bool = false, isOverOnboarding: Bool = false) { // Not private, for the tests.
        let session = WitlySession()
        let coordinator = WitlyAccountDeletionScreenCoordinator(session: session,
                                                                acceptedDeletion: witlyAcceptedDeletion,
                                                                windowManager: flowParameters.windowManager,
                                                                hasCloseButton: !isResumed)
        witlyDeletionCoordinator = coordinator
        
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .notDeleting where !isResumed:
                    break // The page explains itself again.
                case .close, .notDeleting:
                    self?.witlyCloseAccountDeletion()
                    self?.attemptStartingOnboarding()
                    self?.actionsSubject.send(.witlyCoverClosed) // WITLY SEAM (onboarding)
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
        if isOverOnboarding {
            onboardingStackCoordinator.setFullScreenCoverCoordinator(navigationStackCoordinator)
        } else {
            navigationTabCoordinator.setFullScreenCoverCoordinator(navigationStackCoordinator, animated: !isResumed)
        }
    }
    
    // MARK: - Starting fresh (WITLY SEAM, start-fresh)
    
    /// An interrupted one goes on over everything, but not over a verification, a deletion or what is being shared.
    func witlyMakeRoomForStartFresh() async -> Bool {
        guard witlyMayStartFreshOpen else { return false }
        guard !witlyShowsFirstPages else { return true }
        clearRoute(animated: false)
        // `clearRoute` leaves the page about the backup before a log-out.
        navigationTabCoordinator.setSheetCoordinator(nil, animated: false)
        // Nothing opens over a page that is still closing, and something else can open meanwhile.
        try? await Task.sleep(for: .milliseconds(600))
        return witlyMayStartFreshOpen && navigationTabCoordinator.sheetCoordinator == nil
            && (witlyShowsFirstPages || navigationTabCoordinator.fullScreenCoverCoordinator == nil)
    }
    
    private var witlyMayStartFreshOpen: Bool {
        guard witlyDeletionCoordinator == nil, !witlyIsMakingRoom, navigationRootCoordinator.sheetCoordinator == nil else { return false }
        return !witlyShowsFirstPages || onboardingStackCoordinator.sheetCoordinator == nil && onboardingStackCoordinator.fullScreenCoverCoordinator == nil
    }
    
    private func witlyStartFreshEnded(_ end: WitlyStartFreshModel.End) {
        switch end {
        case .loggedOut:
            actionsSubject.send(.logout)
            return
        case .done, .wayBack: // The notice about the second one is there.
            navigationTabCoordinator.selectedTab = .chats
        case .startedElsewhere, .changed:
            onboardingFlowCoordinator.witlyLookAgain()
        case .closed, .itWasMe, .putOff, .devices:
            break
        }
        attemptStartingOnboarding()
        actionsSubject.send(.witlyCoverClosed)
        if end == .devices {
            witlyShowDevices()
        }
    }
    
    private func witlyShowDevices() {
        guard let witlyTabs else {
            handleAppRoute(.settings, animated: true)
            settingsFlowCoordinator?.presentWitlyDevices(asksWhatIsUnknown: true)
            return
        }
        guard !witlyStaysOnPage else { return }
        witlyTabs.visitYou { [weak self, weak witlyTabs] in
            self?.settingsFlowCoordinator?.presentWitlyDevices(asksWhatIsUnknown: true) { witlyTabs?.visitEnded() }
        }
    }
    
    // MARK: - Settings
    
    /// WITLY SEAM (board): "See credits". With the bar, Back goes to where the user came from.
    private func witlyShowCredits() {
        guard let witlyTabs else {
            handleAppRoute(.settings, animated: true)
            settingsFlowCoordinator?.presentWitlyCredits()
            return
        }
        guard !witlyStaysOnPage else { return }
        witlyAssistantNavigator.dismissSheet(animated: false)
        witlyCloseAccountDeletion()
        witlyTabs.visitYou { [weak self, weak witlyTabs] in
            self?.settingsFlowCoordinator?.presentWitlyCredits { witlyTabs?.visitEnded() }
        }
    }
    
    /// WITLY SEAM (kept-code): from the card in Chats. Back goes to Chats again, as it does from the credits.
    private func witlyVisitRecovery() {
        guard let witlyTabs else { return handleAppRoute(.chatBackupSettings, animated: true) }
        guard !witlyStaysOnPage else { return }
        witlyAssistantNavigator.dismissSheet(animated: false)
        witlyCloseAccountDeletion()
        witlyTabs.visitYou { [weak self, weak witlyTabs] in
            self?.settingsFlowCoordinator?.presentWitlyRecovery { witlyTabs?.visitEnded() }
        }
    }
    
    /// WITLY SEAM (logout-confirm): in You on top of the page Account, where the question before a log-out was, and Back leads there.
    /// The route would start You over.
    private func witlyShowRecovery() {
        guard let witlyTabs else { return handleAppRoute(.chatBackupSettings, animated: true) }
        witlyTabs.afterAlert { [weak self, weak witlyTabs] in
            guard witlyTabs?.isYouInFront == true else {
                self?.handleAppRoute(.chatBackupSettings, animated: true)
                return
            }
            self?.settingsFlowCoordinator?.handleAppRoute(.chatBackupSettings, animated: true)
        }
    }
    
    /// WITLY SEAM (new-code): "Show my code" in the question before a log-out. The code shows at once, and after "I've saved it" the user is back
    /// where they tapped "Log out". Nothing logs out by itself.
    private func witlyShowNewCode() {
        guard let witlyTabs else {
            handleAppRoute(.settings, animated: true)
            settingsFlowCoordinator?.presentWitlyRecovery(showsCode: true)
            return
        }
        witlyTabs.afterAlert { [weak self, weak witlyTabs] in
            guard let self, let witlyTabs, !witlyStaysOnPage else { return }
            guard !witlyTabs.isYouInFront else {
                settingsFlowCoordinator?.presentWitlyRecovery(showsCode: true)
                return
            }
            witlyTabs.visitYou { [weak self, weak witlyTabs] in
                self?.settingsFlowCoordinator?.presentWitlyRecovery(showsCode: true) { witlyTabs?.visitEnded() }
            }
        }
    }
    
    /// WITLY SEAM (tabs): You has what Settings has, from the start and not as a sheet.
    private func witlyStartTabs() {
        guard let witlyTabs else { return }
        witlyTabs.restartYou = { [weak self, weak youStack = witlyTabs.youStack] in
            self?.startSettingsFlow(detached: false, witlyTab: youStack)
        }
        witlyTabs.restartYou()
        witlyTabs.isPageCovered = { [weak self] in
            self?.flowParameters.windowManager.mainWindow?.rootViewController?.presentedViewController != nil
        }
        witlyTabs.startSearch(flowParameters: flowParameters) { [weak self] userID in
            self?.actionsSubject.send(.verifyUser(userID: userID))
        } openInChats: { [weak self] route in
            self?.handleAppRoute(route, animated: true)
        } closeInChats: { [weak self] roomID in
            guard let self, chatsTabFlowCoordinator.isDisplayingRoomScreen(withRoomID: roomID) else { return }
            chatsTabFlowCoordinator.clearRoute(animated: false)
        }
        chatsTabFlowCoordinator.witlySelectedRoomPublisher
            .sink { [weak witlyTabs] roomID in
                if let roomID, witlyTabs?.foundChat?.isShowing(roomID: roomID) == true {
                    witlyTabs?.closeFoundChat()
                }
            }
            .store(in: &cancellables)
    }
    
    private func startSettingsFlow(detached: Bool, witlyTab: NavigationStackCoordinator? = nil) { // WITLY SEAM (tabs)
        let navigationStackCoordinator = witlyTab ?? NavigationStackCoordinator()
        let coordinator = SettingsFlowCoordinator(appLockService: appLockService,
                                                  isInSecondaryWindow: detached,
                                                  navigationStackCoordinator: navigationStackCoordinator,
                                                  flowParameters: flowParameters)
        
        let subscription = coordinator.actions.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .addAccount:
                actionsSubject.send(.addAccount)
            case .switchAccount(let userID):
                actionsSubject.send(.switchAccount(userID: userID, animated: true))
                
            case .dismiss:
                navigationTabCoordinator.setSheetCoordinator(nil)
            case .clearCache:
                actionsSubject.send(.clearCache)
            case .runLogoutFlow, .witlyLogOutAsked: // WITLY SEAM (devices)
                let witlyHasAsked = if case .witlyLogOutAsked = action { true } else { false }
                witlyLogoutRun.start { // WITLY SEAM (logout-run): in place of Element's `Task`, so that a second tap does nothing.
                    self.navigationTabCoordinator.setSheetCoordinator(nil)
                    
                    // The sheet needs to be dismissed before the alert can be shown
                    try await Task.sleep(for: .milliseconds(100))
                    await self.runLogoutFlow(witlyHasAsked: witlyHasAsked)
                }
            case .accountDeactivated:
                actionsSubject.send(.accountDeactivated)
            case .forceLogout:
                actionsSubject.send(.forceLogout)
            case .witlyIsDeletingAccount(let isDeleting):
                witlyIsDeletingAccountSubject.send(isDeleting)
            case .witlySignOut(let intent):
                actionsSubject.send(.witlySignOut(intent))
            }
        }
        if witlyTab != nil { // WITLY SEAM (tabs): You starts over many times.
            witlyYouSubscription = subscription
            coordinator.witlyShowAccountDeletion = { [weak self] in self?.witlyShowAccountDeletion() }
        } else {
            subscription.store(in: &cancellables)
        }
        
        coordinator.witlyIsCheckingLogout = witlyLogoutRun.isRunning // WITLY SEAM (logout-run)
        
        coordinator.handleAppRoute(.settings, animated: false)
        
        if detached {
            flowParameters.windowManager.registerCoordinator(navigationStackCoordinator,
                                                             flowCoordinator: coordinator,
                                                             forWindowType: .settings)
        } else {
            settingsFlowCoordinator = coordinator
            
            guard witlyTab == nil else { return } // WITLY SEAM (tabs)
            navigationTabCoordinator.setSheetCoordinator(navigationStackCoordinator) { [weak self] in
                self?.stateMachine.tryEvent(.dismissedSettingsScreen)
            }
        }
    }
    
    private func setupUnreadNotificationsObserver() {
        guard witlyTabs == nil else { return } // WITLY SEAM (tabs): the design has no number on Chats.
        userSession.notificationService.badgeCountPublisher
            .removeDuplicates()
            .weakAssign(to: \.badgeCount, on: chatsTabDetails)
            .store(in: &cancellables)
    }
    
    // MARK: - Logout
    
    /// WITLY SEAM (logout-confirm): Witly asks with its own alerts and only uses Element's logout screen for the last device.
    /// - Parameter witlyHasAsked: WITLY SEAM (devices): the user has already said yes to a log-out, so without anything to warn of it happens at once.
    func runLogoutFlow(witlyHasAsked: Bool = false) async { // WITLY SEAM (own-devices): not private, for the tests
        let secureBackupController = userSession.clientProxy.secureBackupController
        
        guard case let .success(isLastDevice) = await userSession.clientProxy.isOnlyDeviceLeft() else {
            navigationRootCoordinator.alertInfo = .init(id: .init())
            return
        }
        
        await WitlyLogoutCheck.settleNewCode(userSession.clientProxy) // WITLY SEAM (new-code): what follows depends on the code that counts.
        
        // WITLY SEAM (log-out question): the page of the only device says so when no backup runs and a new code starts one. The server is asked
        // first, as the SDK also reports a backup that is gone.
        await WitlyLogoutCheck.waitWhileBackupChanges(userSession.clientProxy, clock: witlyClock)
        let isBackupOnServer = await WitlyLogoutCheck.isBackupOnServer(userSession.clientProxy)
        let hasNoCode = await WitlyLogoutCheck.recoveryState(userSession.clientProxy) == .disabled
        if isLastDevice, await WitlyLogoutCheck.newCodeStartsBackup(userSession.clientProxy) {
            return startSecureBackupLogoutFlow(hasOtherVerifiedDevice: false, witlyHasNoBackup: true, witlyHasNoCode: hasNoCode)
        }
        
        // WITLY SEAM (unsent-messages): every question names them. The page of the only device looks by itself.
        let unsent = await WitlyLogoutCheck.unsentMessages(userSession.clientProxy)
        // WITLY SEAM (log-out question): none of these questions waits for the backup, so they only come once it has everything, which is known
        // at once. In every other case the page asks. It comes at the end anyway when this is the only device and all is in order.
        if !isLastDevice || !witlyIsInOrder, await WitlyLogoutCheck.isBackupUnfinished(userSession.clientProxy) {
            return startSecureBackupLogoutFlow(hasOtherVerifiedDevice: false, witlyHasOtherDevice: !isLastDevice)
        }
        guard !isLastDevice || !witlyIsInOrder else {
            return startSecureBackupLogoutFlow(hasOtherVerifiedDevice: false)
        }
        
        // WITLY SEAM (own-devices): another device may never have been confirmed, so it only counts with a working backup.
        let recoveryState = await WitlyLogoutCheck.recoveryState(userSession.clientProxy)
        // The last upload can show that the backup is gone.
        let isStillThere = WitlyLogoutCheck.isBackupWorking(userSession.clientProxy) ? isBackupOnServer : await WitlyLogoutCheck.isBackupOnServer(userSession.clientProxy)
        let risk = WitlyLogoutCheck.Risk(isBackupOnServer: isStillThere, recoveryState: recoveryState)
        // WITLY SEAM (log-out question): without a code and another device nobody gets back in, and the page says so.
        if isLastDevice, recoveryState == .disabled, WitlyLogoutCheck.saysLostAccount(userSession.clientProxy, risk: risk, isOffline: witlyIsOffline) {
            return startSecureBackupLogoutFlow(hasOtherVerifiedDevice: false, witlyHasNoBackup: risk == .noBackup, witlyHasNoCode: true)
        }
        let words: WitlyLogoutCheck.Words? = switch risk {
        case .none, .unfinishedBackup: nil
        case .noBackup: .noBackup
        case .unknownBackup: .unknownBackup
        case .noRecovery: .init(title: L10n.screenSignoutRecoveryDisabledTitle,
                                message: WitlyLogoutCheck.message(userSession.clientProxy, isOnlyDevice: isLastDevice, recoveryState: recoveryState))
        }
        
        // WITLY SEAM (logout-confirm): without a code, the page behind this button offers one, but only while the backup is on.
        // It stays "Settings" when there is a code that this device doesn't have, or when that isn't known.
        let offersCode = secureBackupController.recoveryState.value == .disabled && secureBackupController.keyBackupState.value == .enabled
        let settings = AlertInfoButton(title: offersCode ? L10n.bannerSetUpRecoverySubmit : L10n.commonSettings) { [weak self] in
            self?.witlyShowRecovery()
        }
        // WITLY SEAM: customer logout wording instead of "Remove this device".
        let newCode = WitlyLogoutCheck.newCode(userSession.clientProxy) // WITLY SEAM (new-code)
        if witlyHasAsked, words == nil, newCode == nil, unsent == nil, witlyIsInOrder { // WITLY SEAM (devices)
            return actionsSubject.send(.logout)
        }
        navigationRootCoordinator.alertInfo = .witlyLogOut(id: .init(), words: words, newCode: newCode, unsent: unsent, instead: witlyIsInOrder ? nil : settings,
                                                           showCode: { [weak self] in self?.witlyShowNewCode() },
                                                           logOut: { [weak self] in self?.witlyLogOut(isWarned: words != nil) })
    }
    
    /// WITLY SEAM (log-out question)
    private var witlyIsOffline: Bool {
        userSession.clientProxy.homeserverReachabilityPublisher.value != .reachable
            || flowParameters.appMediator.networkMonitor.reachabilityPublisher.value != .reachable
    }
    
    /// WITLY SEAM (log-out question): as far as the phone knows.
    private var witlyIsInOrder: Bool {
        userSession.clientProxy.secureBackupController.recoveryState.value == .enabled && WitlyLogoutCheck.isBackupWorking(userSession.clientProxy)
    }
    
    /// WITLY SEAM (log-out question): the question can have stood there for long, so this looks at the backup once more, and asks again if it
    /// isn't as it was.
    /// - Parameter isWarned: whether the question said that the messages would be lost.
    private func witlyLogOut(isWarned: Bool) {
        witlyLogoutRun.start { [weak self] in
            guard let self else { return }
            await WitlyLogoutCheck.waitWhileBackupChanges(userSession.clientProxy, clock: witlyClock)
            let isBackupOnServer = isWarned ? nil : await WitlyLogoutCheck.isBackupOnServer(userSession.clientProxy)
            let isUnfinished = await WitlyLogoutCheck.isBackupUnfinished(userSession.clientProxy)
            guard isUnfinished || !isWarned && (!witlyIsInOrder || isBackupOnServer != true) else {
                actionsSubject.send(.logout)
                return
            }
            guard let witlyTabs else {
                // Otherwise SwiftUI dismisses what comes now together with the alert.
                try await Task.sleep(for: .milliseconds(500))
                return await runLogoutFlow()
            }
            witlyTabs.afterAlert { [weak self] in
                self?.witlyLogoutRun.start { await self?.runLogoutFlow() }
            }
        }
    }
    
    /// WITLY SEAM (new-code): the page of the only device closes first, as the page with the code can't open while another one is over the app.
    private func witlyShowCodeAfterPage() {
        navigationTabCoordinator.setSheetCoordinator(nil)
        Task { [weak self] in
            if self?.witlyTabs == nil { // `WitlyTabs.afterAlert` waits by itself.
                try? await Task.sleep(for: .milliseconds(500))
            }
            self?.witlyShowNewCode()
        }
    }
    
    /// - Parameter witlyHasOtherDevice: WITLY SEAM (log-out question): then the page doesn't say that this is the only one.
    /// - Parameter witlyHasNoBackup: WITLY SEAM (log-out question): then the page says that no backup runs.
    /// - Parameter witlyHasNoCode: WITLY SEAM (log-out question): as far as the phone knows, while the SDK can't say.
    private func startSecureBackupLogoutFlow(hasOtherVerifiedDevice: Bool, witlyHasOtherDevice: Bool = false, witlyHasNoBackup: Bool = false,
                                             witlyHasNoCode: Bool = false) {
        let sheetNavigationStackCoordinator = NavigationStackCoordinator()
        let coordinator = SecureBackupLogoutFlowCoordinator(parameters: .init(userSession: userSession,
                                                                              userIndicatorController: flowParameters.userIndicatorController,
                                                                              navigationStackCoordinator: sheetNavigationStackCoordinator,
                                                                              hasOtherVerifiedDevice: hasOtherVerifiedDevice,
                                                                              // WITLY SEAM (log-out question)
                                                                              witlyNetwork: flowParameters.appMediator.networkMonitor.reachabilityPublisher,
                                                                              witlyHasOtherDevice: witlyHasOtherDevice,
                                                                              witlyHasNoBackup: witlyHasNoBackup,
                                                                              witlyHasNoCodeOnPhone: witlyHasNoCode))
        
        coordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .cancel:
                    navigationTabCoordinator.setSheetCoordinator(nil)
                case .witlyShowCode: // WITLY SEAM (new-code)
                    witlyShowCodeAfterPage()
                case .logout:
                    actionsSubject.send(.logout)
                }
            }
            .store(in: &cancellables)
        
        secureBackupLogoutFlowCoordinator = coordinator
        coordinator.start()
        navigationTabCoordinator.setSheetCoordinator(sheetNavigationStackCoordinator, animated: true) { [weak self] in
            self?.secureBackupLogoutFlowCoordinator = nil
        }
    }
}
