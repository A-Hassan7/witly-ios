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

enum EncryptionSettingsFlowCoordinatorAction: Equatable {
    /// The flow is complete.
    case complete
    /// WITLY SEAM (lost-backup): from the page for a lost code. The pages that follow ask before anything is deleted.
    case witlyDeleteAccount
}

struct EncryptionSettingsFlowCoordinatorParameters {
    let userSession: UserSessionProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    let navigationStackCoordinator: NavigationStackCoordinator
    var witlyShowsCode = false // WITLY SEAM (new-code): at once, and "I've saved it" closes the page.
}

class EncryptionSettingsFlowCoordinator: FlowCoordinatorProtocol {
    private let userSession: UserSessionProtocol
    private let userSettings: UserSettings
    private let userIndicatorController: UserIndicatorControllerProtocol
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let witlyShowsCode: Bool // WITLY SEAM (new-code)
    private weak var witlyLostCodePage: WitlyLostCodeScreenCoordinator? // WITLY SEAM (lost-backup)
    
    enum State: StateType {
        /// The state machine hasn't started.
        case initial
        /// The root screen for this flow.
        case secureBackupScreen
        /// The user is managing their recovery key.
        case recoveryKeyScreen
        /// The user is disabling key backups.
        case keyBackupScreen
    }
    
    enum Event: EventType {
        /// The flow is being started.
        case start
        
        /// The user would like to manage their recovery key.
        case manageRecoveryKey
        /// WITLY SEAM (lost-backup): the user has a recovery key and wants to enter it.
        case witlyEnterRecoveryKey
        /// The user finished managing their recovery key.
        case finishedManagingRecoveryKey
        
        /// The user doesn't want to use key backup any more.
        case disableKeyBackup
        /// The key backup screen was dismissed.
        case finishedDisablingKeyBackup
    }
    
    private let stateMachine: StateMachine<State, Event>
    private var cancellables: Set<AnyCancellable> = []
    
    private let actionsSubject: PassthroughSubject<EncryptionSettingsFlowCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<EncryptionSettingsFlowCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: EncryptionSettingsFlowCoordinatorParameters) {
        userSession = parameters.userSession
        userSettings = parameters.userSession.userSettings
        userIndicatorController = parameters.userIndicatorController
        navigationStackCoordinator = parameters.navigationStackCoordinator
        witlyShowsCode = parameters.witlyShowsCode // WITLY SEAM (new-code)
        
        stateMachine = .init(state: .initial)
        configureStateMachine()
    }
    
    func start(animated: Bool) {
        stateMachine.tryEvent(.start)
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        MXLog.info("Handling app route: \(appRoute)")
        
        switch appRoute {
        case .authentication, .accountProvisioningLink, .oAuthCallback:
            break // We always ignore these flows when logged in.
        case .roomList, .room, .roomAlias, .childRoom, .childRoomAlias,
             .roomDetails, .roomMemberDetails, .userProfile, .thread,
             .event, .eventOnRoomAlias, .childEvent, .childEventOnRoomAlias,
             .call, .settings, .share, .transferOwnership,
             .search:
            // These routes aren't in this flow so clear the entire stack.
            clearRoute(animated: animated)
        case .chatBackupSettings:
            popToRootScreen(animated: animated)
        }
    }
    
    func clearRoute(animated: Bool) {
        let fromState = stateMachine.state
        popToRootScreen(animated: animated)
        guard fromState != .initial else { return }
        navigationStackCoordinator.pop(animated: animated) // SecureBackup screen.
    }
    
    func popToRootScreen(animated: Bool) {
        // As we push screens on top of an existing stack, a literal pop to root wouldn't be safe.
        switch stateMachine.state {
        case .initial, .secureBackupScreen:
            break
        case .recoveryKeyScreen:
            navigationStackCoordinator.setSheetCoordinator(nil, animated: animated) // RecoveryKey screen.
        case .keyBackupScreen:
            navigationStackCoordinator.setSheetCoordinator(nil, animated: animated) // KeyBackup screen.
        }
        witlyCloseLostCodePage(animated: animated) // WITLY SEAM (lost-backup)
    }
    
    // MARK: - Private
    
    private func configureStateMachine() {
        stateMachine.addRoutes(event: .start, transitions: [.initial => .secureBackupScreen]) { [weak self] _ in
            self?.presentSecureBackupScreen()
        }
        
        stateMachine.addRoutes(event: .manageRecoveryKey, transitions: [.secureBackupScreen => .recoveryKeyScreen]) { [weak self] _ in
            self?.presentRecoveryKeyScreen()
        }
        // WITLY SEAM (lost-backup)
        stateMachine.addRoutes(event: .witlyEnterRecoveryKey, transitions: [.secureBackupScreen => .recoveryKeyScreen]) { [weak self] _ in
            self?.presentRecoveryKeyScreen(witlyEntrance: .never)
        }
        stateMachine.addRoutes(event: .finishedManagingRecoveryKey, transitions: [.recoveryKeyScreen => .secureBackupScreen])
        
        stateMachine.addRoutes(event: .disableKeyBackup, transitions: [.secureBackupScreen => .keyBackupScreen]) { [weak self] _ in
            self?.presentKeyBackupScreen()
        }
        stateMachine.addRoutes(event: .finishedDisablingKeyBackup, transitions: [.keyBackupScreen => .secureBackupScreen])
        
        stateMachine.addErrorHandler { context in
            fatalError("Unexpected transition: \(context)")
        }
    }
    
    private func presentSecureBackupScreen(animated: Bool = true) {
        let coordinator = SecureBackupScreenCoordinator(parameters: .init(userSettings: userSettings,
                                                                          clientProxy: userSession.clientProxy,
                                                                          userIndicatorController: userIndicatorController,
                                                                          witlyShowsCode: witlyShowsCode)) // WITLY SEAM (new-code)
        coordinator.actions.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .manageRecoveryKey:
                stateMachine.tryEvent(.manageRecoveryKey)
            case .witlyEnterRecoveryKey: // WITLY SEAM (lost-backup)
                stateMachine.tryEvent(.witlyEnterRecoveryKey)
            case .witlyLostCode: // WITLY SEAM (lost-backup)
                witlyPresentLostCodePage()
            case .witlyCodeWasKept: // WITLY SEAM (new-code): back to where "Log out" was tapped.
                guard witlyShowsCode else { return }
                clearRoute(animated: true)
            case .disableKeyBackup:
                stateMachine.tryEvent(.disableKeyBackup)
            }
        }
        .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator, animated: animated) { [weak self] in
            self?.actionsSubject.send(.complete)
        }
    }
    
    private func presentRecoveryKeyScreen(witlyEntrance: WitlyNewCodeEntrance = .askedFor) { // WITLY SEAM (lost-backup)
        let sheetNavigationStackCoordinator = NavigationStackCoordinator()
        let parameters = SecureBackupRecoveryKeyScreenCoordinatorParameters(secureBackupController: userSession.clientProxy.secureBackupController,
                                                                            userIndicatorController: userIndicatorController,
                                                                            isModallyPresented: true,
                                                                            witlyEntrance: witlyEntrance)
        let coordinator = userSession.userHooks.recoveryKeyScreenHook.makeCoordinator(parameters: parameters, isCheckingKey: false)
        
        coordinator.actions.sink { [weak self] action in
            guard let self else { return }
            switch action {
            case .complete:
                navigationStackCoordinator.setSheetCoordinator(nil)
            }
        }
        .store(in: &cancellables)
        
        sheetNavigationStackCoordinator.setRootCoordinator(coordinator, animated: true)
        
        navigationStackCoordinator.setSheetCoordinator(sheetNavigationStackCoordinator) { [weak self, stateMachine] in
            stateMachine.tryEvent(.finishedManagingRecoveryKey)
            self?.witlyCloseLostCodePage(animated: true) // WITLY SEAM (lost-backup): the page below says how it is now.
        }
    }
    
    /// WITLY SEAM (lost-backup): opening it changes nothing.
    private func witlyPresentLostCodePage() {
        guard witlyLostCodePage == nil, stateMachine.state == .secureBackupScreen else { return } // A second quick tap.
        let coordinator = WitlyLostCodeScreenCoordinator(lost: .code, userSession: userSession)
        coordinator.actionsPublisher.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .recoveryKey:
                guard stateMachine.state == .secureBackupScreen else { return }
                stateMachine.tryEvent(.witlyEnterRecoveryKey)
            case .deleteAccount:
                actionsSubject.send(.witlyDeleteAccount)
            case .otherDevice:
                break // Not offered for `.code`.
            }
        }
        .store(in: &cancellables)
        
        witlyLostCodePage = coordinator
        navigationStackCoordinator.push(coordinator) { [weak self] in
            self?.witlyLostCodePage = nil
        }
    }
    
    /// WITLY SEAM (lost-backup)
    private func witlyCloseLostCodePage(animated: Bool) {
        guard let witlyLostCodePage, navigationStackCoordinator.stackCoordinators.last === witlyLostCodePage else { return }
        navigationStackCoordinator.pop(animated: animated)
    }
    
    private func presentKeyBackupScreen() {
        let sheetNavigationStackCoordinator = NavigationStackCoordinator()
        
        let coordinator = SecureBackupKeyBackupScreenCoordinator(parameters: .init(secureBackupController: userSession.clientProxy.secureBackupController,
                                                                                   userIndicatorController: userIndicatorController))
        
        coordinator.actions.sink { [weak self] action in
            switch action {
            case .done:
                self?.navigationStackCoordinator.setSheetCoordinator(nil)
            }
        }
        .store(in: &cancellables)
        
        sheetNavigationStackCoordinator.setRootCoordinator(coordinator, animated: true)
        
        navigationStackCoordinator.setSheetCoordinator(sheetNavigationStackCoordinator) { [stateMachine] in
            stateMachine.tryEvent(.finishedDisablingKeyBackup)
        }
    }
}
