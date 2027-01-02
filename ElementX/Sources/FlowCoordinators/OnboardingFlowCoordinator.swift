//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation
import SwiftState

enum OnboardingFlowCoordinatorAction {
    case requestPresentation(animated: Bool)
    case dismiss
    case logoutWithoutConfirmation
    /// WITLY SEAM (account-deletion)
    case witlyDeleteAccount
    /// WITLY SEAM (start-fresh)
    case witlyStartFresh
}

class OnboardingFlowCoordinator: FlowCoordinatorProtocol {
    private let userSession: UserSessionProtocol
    private let appLockService: AppLockServiceProtocol
    private let analyticsService: AnalyticsServiceProtocol
    private let appMediator: AppMediatorProtocol
    private let userSettings: UserSettings
    private let userIndicatorController: UserIndicatorControllerProtocol
    private let windowManager: WindowManagerProtocol
    private var isNewLogin: Bool
    
    private var navigationStackCoordinator: NavigationStackCoordinator!
    
    enum State: StateType {
        case initial
        case identityConfirmation
        case identityConfirmed
        case appLockSetup
        case analyticsPrompt
        case notificationPermissions
        case finished
    }
    
    enum Event: EventType {
        case next
        case nextSkippingIdentityConfirmed
    }
    
    private let stateMachine: StateMachine<State, Event>
    private var cancellables = Set<AnyCancellable>()
    
    // periphery: ignore - used to store the coordinator to avoid deallocation
    private var appLockFlowCoordinator: AppLockSetupFlowCoordinator?
    // periphery: ignore - used to store the coordinator to avoid deallocation
    private var encryptionResetFlowCoordinator: EncryptionResetFlowCoordinator?
    
    private let actionsSubject: PassthroughSubject<OnboardingFlowCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<OnboardingFlowCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    private var verificationStateCancellable: AnyCancellable?
    
    /// WITLY SEAM (start-fresh)
    private weak var witlyIdentityPage: IdentityConfirmationScreenCoordinator?
    
    /// One-shot, in-memory read of `WitlyFirstInstallVerificationSignal` taken at init — see
    /// `persistWitlyFirstInstallVerificationIfConfirmed` for how it's used (and always re-checked
    /// against live state before acting on it).
    private let isGenuinelyVerifiedWitlyFirstInstall: Bool
    
    init(isNewLogin: Bool,
         appLockService: AppLockServiceProtocol,
         navigationStackCoordinator: NavigationStackCoordinator,
         flowParameters: CommonFlowParameters,
         firstInstallVerificationSignal: WitlyFirstInstallVerificationSignal = .shared) {
        self.isNewLogin = isNewLogin
        userSession = flowParameters.userSession
        self.appLockService = appLockService
        analyticsService = flowParameters.analytics
        appMediator = flowParameters.appMediator
        userSettings = flowParameters.userSession.userSettings
        userIndicatorController = flowParameters.userIndicatorController
        windowManager = flowParameters.windowManager
        
        self.navigationStackCoordinator = navigationStackCoordinator
        
        // Consumed once, here, so it can only ever apply to this one coordinator instance (see
        // `WitlyFirstInstallVerificationSignal`'s doc comment) — never a later app launch or a
        // different (e.g. second) device/session.
        isGenuinelyVerifiedWitlyFirstInstall = isNewLogin && firstInstallVerificationSignal.take(session: flowParameters.userSession as AnyObject)
        
        stateMachine = .init(state: .initial)
        
        configureStateMachine()
        
        // Verification can change as part of the onboarding flow by verifying with
        // another device, using a recovery key or by resetting one's crypto identity.
        // It can also happen that onboarding started before it had a chance to update,
        // usually seen when registering a new account.
        // Handle all those cases here instead of spreading them throughout the code.
        verificationStateCancellable = userSession.sessionSecurityStatePublisher
            .map(\.verificationState)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in
                guard let self,
                      value == .verified,
                      stateMachine.state == .identityConfirmation else { return }
                
                userSettings.account.hasRunIdentityConfirmationOnboarding = true
                stateMachine.tryEvent(.nextSkippingIdentityConfirmed)
            }
    }
    
    var shouldStart: Bool {
        guard stateMachine.state == .initial, !ProcessInfo.isRunningIntegrationTests else {
            return false
        }
        
        return isNewLogin || requiresVerification || requiresAppLockSetup || requiresAnalyticsSetup || requiresNotificationsSetup
    }
    
    func start(animated: Bool) {
        guard shouldStart else {
            fatalError("This flow coordinator shouldn't have been started")
        }
        
        persistWitlyFirstInstallVerificationIfConfirmed()
        
        actionsSubject.send(.requestPresentation(animated: !isNewLogin))
        
        stateMachine.tryEvent(.next)
    }
    
    /// If this coordinator was created immediately after a first-install Witly session that the
    /// bounded post-restore check (`WitlyFirstInstallVerificationSignal`) observed as `.verified`,
    /// and the live SDK state **still** genuinely reports `.verified` right now (re-checked here,
    /// at the actual routing decision point — the signal alone is never treated as proof), persist
    /// that the same way Element's own QR-login and Classic-app-secrets-import paths already do
    /// (see `AuthenticationService.loginWithQRCode`/`verifyClientIfPossible`): mark identity
    /// confirmation as already satisfied, so `requiresVerification` below — completely
    /// unmodified — naturally skips the identity confirmation screen both now and on every future
    /// launch, exactly as it already would have after a real walk-through of that screen.
    ///
    /// Never flips the flag for anything else: a second device, a bootstrap that failed or hasn't
    /// finished within the bounded wait, or an account reset all leave this a no-op, falling
    /// through to the normal verification path with no bypass and no suppressed backup warning.
    private func persistWitlyFirstInstallVerificationIfConfirmed() {
        guard isGenuinelyVerifiedWitlyFirstInstall,
              userSession.sessionSecurityStatePublisher.value.verificationState == .verified,
              !userSession.userSettings.account.hasRunIdentityConfirmationOnboarding else { return }
        
        userSession.userSettings.account.hasRunIdentityConfirmationOnboarding = true
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        fatalError()
    }
    
    func clearRoute(animated: Bool) {
        fatalError()
    }
    
    /// WITLY SEAM (start-fresh): another device changed the account, so what the first page offers may be wrong by now. It asks once more, and
    /// the pages over it close.
    func witlyLookAgain() {
        guard stateMachine.state == .identityConfirmation, let witlyIdentityPage else { return }
        navigationStackCoordinator.pop(to: witlyIdentityPage, animated: false)
        witlyIdentityPage.witlyLookAgain()
    }
    
    // MARK: - Private
    
    private var requiresVerification: Bool {
        // We want to make sure onboarding finishes but also every time the user becomes unverified (e.g. account reset)
        !userSettings.account.hasRunIdentityConfirmationOnboarding || userSession.sessionSecurityStatePublisher.value.verificationState == .unverified
    }
    
    private var requiresAppLockSetup: Bool {
        userSettings.app.appLockIsMandatory && !appLockService.isEnabled
    }
    
    private var requiresAnalyticsSetup: Bool {
        analyticsService.shouldShowAnalyticsPrompt
    }
    
    private var requiresNotificationsSetup: Bool {
        !userSettings.app.hasRunNotificationPermissionsOnboarding
    }
    
    private func configureStateMachine() {
        stateMachine.addRoute(.init(fromState: .finished, toState: .initial))
        stateMachine.addRouteMapping { [weak self] event, fromState, _ in
            guard let self else {
                return nil
            }
            
            switch (fromState, requiresVerification, requiresAppLockSetup, requiresAnalyticsSetup, requiresNotificationsSetup) {
            case (.initial, true, _, _, _):
                return .identityConfirmation
            case (.initial, false, true, _, _):
                return .appLockSetup
            case (.initial, false, false, true, _):
                return .analyticsPrompt
            case (.initial, false, false, false, true):
                return .notificationPermissions
            case (.initial, false, false, false, false):
                return .finished
                
            case (.identityConfirmation, _, _, _, _):
                if event == .nextSkippingIdentityConfirmed {
                    // Used when the verification state has updated to verified
                    // after starting the onboarding flow
                    switch (requiresAppLockSetup, requiresAnalyticsSetup, requiresNotificationsSetup) {
                    case (true, _, _):
                        return .appLockSetup
                    case (false, true, _):
                        return .analyticsPrompt
                    case (false, false, true):
                        return .notificationPermissions
                    case (false, false, false):
                        return .finished
                    }
                } else {
                    return .identityConfirmed
                }
            case (.identityConfirmed, _, true, _, _):
                return .appLockSetup
            case (.identityConfirmed, _, false, true, _):
                return .analyticsPrompt
            case (.identityConfirmed, _, false, false, true):
                return .notificationPermissions
            case (.identityConfirmed, _, false, false, false):
                return .finished
                
            case (.appLockSetup, _, _, true, _):
                return .analyticsPrompt
            case (.appLockSetup, _, _, false, true):
                return .notificationPermissions
            case (.appLockSetup, _, _, false, false):
                return .finished
                
            case (.analyticsPrompt, _, _, _, true):
                return .notificationPermissions
            case (.analyticsPrompt, _, _, _, false):
                return .finished
                
            case (.notificationPermissions, _, _, _, _):
                return .finished
                
            default:
                return nil
            }
        }
        
        stateMachine.addAnyHandler(.any => .any) { [weak self] context in
            guard let self else { return }
            
            switch (context.fromState, context.event, context.toState) {
            case (_, _, .identityConfirmation):
                presentIdentityConfirmationScreen()
            case (_, _, .identityConfirmed):
                presentIdentityConfirmedScreen()
            case (_, _, .appLockSetup):
                presentAppLockSetupFlow()
            case (_, _, .analyticsPrompt):
                presentAnalyticsPromptScreen()
            case (_, _, .notificationPermissions):
                presentNotificationPermissionsScreen()
            case (_, _, .finished):
                isNewLogin = false
                userSettings.app.hasSignedInBefore = true
                actionsSubject.send(.dismiss)
                stateMachine.tryState(.initial)
            case (.finished, _, .initial):
                break
            default:
                fatalError("Unknown transition: \(context)")
            }
            
            if let event = context.event {
                MXLog.info("Transitioning from `\(context.fromState)` to `\(context.toState)` with event `\(event)`")
            } else {
                MXLog.info("Transitioning from \(context.fromState)` to `\(context.toState)`")
            }
        }
        
        stateMachine.addErrorHandler { context in
            fatalError("Unexpected transition: \(context)")
        }
    }
    
    private func presentIdentityConfirmationScreen() {
        let parameters = IdentityConfirmationScreenCoordinatorParameters(userSession: userSession, userSettings: userSettings,
                                                                         witlyIndicators: userIndicatorController) // WITLY SEAM (log-out question)
        
        let coordinator = IdentityConfirmationScreenCoordinator(parameters: parameters)
        witlyIdentityPage = coordinator // WITLY SEAM (start-fresh)
        coordinator.actionsPublisher.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .otherDevice:
                presentSessionVerificationScreen()
            case .recoveryKey:
                presentRecoveryKeyScreen()
            case .skip:
                userSettings.account.hasRunIdentityConfirmationOnboarding = true
                stateMachine.tryEvent(.nextSkippingIdentityConfirmed)
            case .reset(let hasConfirmationOptions):
                Task { await startEncryptionResetFlow(hasConfirmationOptions: hasConfirmationOptions) }
            case .logoutWithoutConfirmation:
                actionsSubject.send(.logoutWithoutConfirmation)
            case .witlyDeleteAccount:
                actionsSubject.send(.witlyDeleteAccount)
            case .witlyStartFresh: // WITLY SEAM (start-fresh)
                actionsSubject.send(.witlyStartFresh)
            case .witlyLostCode(let lost):
                witlyPresentLostCodeScreen(lost)
            }
        }
        .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    /// WITLY SEAM (account-deletion)
    private func witlyPresentLostCodeScreen(_ lost: WitlyLostCode) {
        let coordinator = WitlyLostCodeScreenCoordinator(lost: lost, userSession: userSession)
        coordinator.actionsPublisher.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .recoveryKey:
                presentRecoveryKeyScreen()
            case .otherDevice:
                presentSessionVerificationScreen()
            case .startFresh: // WITLY SEAM (start-fresh)
                actionsSubject.send(.witlyStartFresh)
            case .deleteAccount:
                actionsSubject.send(.witlyDeleteAccount)
            }
        }
        .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    private func presentSessionVerificationScreen() {
        // WITLY SEAM (emoji check): making it can have failed. Then the page says that the check didn't work, and "Try again" makes it.
        let sessionVerificationController = WitlyLateVerificationController.controller(of: userSession.clientProxy)
        
        let parameters = SessionVerificationScreenCoordinatorParameters(sessionVerificationControllerProxy: sessionVerificationController,
                                                                        flow: .deviceInitiator,
                                                                        userSession: userSession)
        
        let coordinator = SessionVerificationScreenCoordinator(parameters: parameters)
        
        coordinator.actions
            .sink { action in
                switch action {
                case .done:
                    break // Moving to next state is handled by the global session verification listener
                }
            }
            .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    private func presentRecoveryKeyScreen() {
        let parameters = SecureBackupRecoveryKeyScreenCoordinatorParameters(secureBackupController: userSession.clientProxy.secureBackupController,
                                                                            userIndicatorController: userIndicatorController,
                                                                            isModallyPresented: false,
                                                                            witlyEntrance: .never) // WITLY SEAM (new-code)
        
        let coordinator = userSession.userHooks.recoveryKeyScreenHook.makeCoordinator(parameters: parameters, isCheckingKey: false)
        
        coordinator.actions
            .sink { action in
                switch action {
                case .complete:
                    break // Moving to next state is Handled by the global session verification listener
                }
            }
            .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    /// Treats a failure as the user having encrypted rooms, so the warning is never softer than it should be.
    private func hasEncryptedRooms() async -> Bool {
        let indicatorID = "\(Self.self)-EncryptedRooms"
        userIndicatorController.submitIndicator(.init(id: indicatorID, type: .modal, title: L10n.commonLoading, persistent: true), delay: .milliseconds(200))
        defer { userIndicatorController.retractIndicatorWithId(indicatorID) }
        
        guard case let .success(hasEncryptedRooms) = await userSession.clientProxy.hasEncryptedRooms() else {
            return true
        }
        return hasEncryptedRooms
    }
    
    private func startEncryptionResetFlow(hasConfirmationOptions: Bool) async {
        let mode = await WitlyIdentityReset.mode(hasConfirmationOptions: hasConfirmationOptions, // WITLY SEAM (identity-reset)
                                                 hasEncryptedRooms: hasEncryptedRooms)
        
        let resetNavigationStackCoordinator = NavigationStackCoordinator()
        let coordinator = EncryptionResetFlowCoordinator(parameters: .init(userSession: userSession,
                                                                           appMediator: appMediator,
                                                                           userIndicatorController: userIndicatorController,
                                                                           navigationStackCoordinator: resetNavigationStackCoordinator,
                                                                           windowManger: windowManager,
                                                                           mode: mode))
        
        coordinator.actionsPublisher.sink { [weak self] action in
            guard let self else { return }
            switch action {
            case .logoutWithoutConfirmation:
                navigationStackCoordinator.setSheetCoordinator(nil)
                actionsSubject.send(.logoutWithoutConfirmation)
            case .resetComplete:
                // Moving to next state is handled by the global session verification listener
                navigationStackCoordinator.setSheetCoordinator(nil)
            case .cancel:
                navigationStackCoordinator.setSheetCoordinator(nil)
            }
        }
        .store(in: &cancellables)
        
        encryptionResetFlowCoordinator = coordinator
        coordinator.start()
        
        navigationStackCoordinator.setSheetCoordinator(resetNavigationStackCoordinator) { [weak self] in
            self?.encryptionResetFlowCoordinator = nil
        }
    }
    
    private func presentIdentityConfirmedScreen() {
        let coordinator = IdentityConfirmedScreenCoordinator()
        coordinator.actionsPublisher
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .done:
                    stateMachine.tryEvent(.next)
                }
            }
            .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    private func presentAppLockSetupFlow() {
        let coordinator = AppLockSetupFlowCoordinator(presentingFlow: .onboarding,
                                                      appLockService: appLockService,
                                                      navigationStackCoordinator: navigationStackCoordinator)
        coordinator.actions.sink { [weak self] action in
            guard let self else { return }
            switch action {
            case .complete:
                appLockFlowCoordinator = nil
                stateMachine.tryEvent(.next)
            case .forceLogout:
                fatalError("The PIN creation flow should not fail.")
            }
        }
        .store(in: &cancellables)
        
        appLockFlowCoordinator = coordinator
        coordinator.start()
    }
    
    private func presentAnalyticsPromptScreen() {
        let coordinator = AnalyticsPromptScreenCoordinator(analytics: analyticsService, termsURL: userSettings.app.analyticsTermsURL)
        
        coordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .done:
                    stateMachine.tryEvent(.next)
                }
            }
            .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    private func presentNotificationPermissionsScreen() {
        let coordinator = NotificationPermissionsScreenCoordinator(parameters: .init(notificationService: userSession.notificationService))
        
        coordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                switch action {
                case .done:
                    userSettings.app.hasRunNotificationPermissionsOnboarding = true
                    stateMachine.tryEvent(.next)
                }
            }
            .store(in: &cancellables)
        
        presentCoordinator(coordinator)
    }
    
    private func presentCoordinator(_ coordinator: CoordinatorProtocol, dismissalCallback: (() -> Void)? = nil) {
        if navigationStackCoordinator.rootCoordinator == nil {
            navigationStackCoordinator.setRootCoordinator(coordinator, dismissalCallback: dismissalCallback)
        } else {
            navigationStackCoordinator.push(coordinator, dismissalCallback: dismissalCallback)
        }
    }
}
