//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftState

enum SecureBackupLogoutFlowCoordinatorAction {
    /// The user changed their mind about removing the device.
    case cancel
    /// WITLY SEAM (new-code): the user wants to see the new recovery key first.
    case witlyShowCode
    /// The device can now be removed.
    case logout
}

struct SecureBackupLogoutFlowCoordinatorParameters {
    let userSession: UserSessionProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    let navigationStackCoordinator: NavigationStackCoordinator
    /// Whether the user has another verified device, to decide if they need to be warned about anything.
    let hasOtherVerifiedDevice: Bool
    // WITLY SEAM (log-out question)
    let witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never>
    var witlyHasOtherDevice = false
    var witlyHasNoBackup = false
    var witlyHasNoCodeOnPhone = false
}

/// Confirms the user wants to log out, warning them about anything they could lose and letting them check or create a recovery key first.
class SecureBackupLogoutFlowCoordinator: FlowCoordinatorProtocol {
    private let userSession: UserSessionProtocol
    private let userIndicatorController: UserIndicatorControllerProtocol
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let hasOtherVerifiedDevice: Bool
    // WITLY SEAM (log-out question)
    private let witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never>
    private let witlyHasOtherDevice: Bool
    private let witlyHasNoBackup: Bool
    private let witlyHasNoCodeOnPhone: Bool
    private var witlyStartsBackup = false
    
    enum State: StateType {
        /// The state machine hasn't started.
        case initial
        /// The root screen for this flow.
        case confirmationScreen
        /// Generating a new recovery key, or checking the existing one.
        case recoveryKeyScreen
    }
    
    enum Event: EventType {
        /// The flow is being started.
        case start
        
        /// The user wants to generate a new recovery key.
        case generateRecoveryKey
        /// The user wants to check their existing recovery key.
        case checkRecoveryKey
        /// The recovery key screen is no longer shown.
        case finishedRecoveryKey
    }
    
    private let stateMachine: StateMachine<State, Event>
    private var cancellables: Set<AnyCancellable> = []
    
    private let actionsSubject: PassthroughSubject<SecureBackupLogoutFlowCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<SecureBackupLogoutFlowCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: SecureBackupLogoutFlowCoordinatorParameters) {
        userSession = parameters.userSession
        userIndicatorController = parameters.userIndicatorController
        navigationStackCoordinator = parameters.navigationStackCoordinator
        hasOtherVerifiedDevice = parameters.hasOtherVerifiedDevice
        witlyNetwork = parameters.witlyNetwork
        witlyHasOtherDevice = parameters.witlyHasOtherDevice
        witlyHasNoBackup = parameters.witlyHasNoBackup
        witlyHasNoCodeOnPhone = parameters.witlyHasNoCodeOnPhone
        
        stateMachine = .init(state: .initial)
        configureStateMachine()
    }
    
    func start(animated: Bool) {
        stateMachine.tryEvent(.start)
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        // There aren't any routes to this flow, so always clear the stack.
        clearRoute(animated: animated)
    }
    
    func clearRoute(animated: Bool) {
        switch stateMachine.state {
        case .initial, .confirmationScreen:
            break
        case .recoveryKeyScreen:
            navigationStackCoordinator.popToRoot(animated: animated)
        }
    }
    
    // MARK: - Private
    
    private func configureStateMachine() {
        stateMachine.addRoutes(event: .start, transitions: [.initial => .confirmationScreen]) { [weak self] _ in
            self?.presentConfirmationScreen()
        }
        
        stateMachine.addRoutes(event: .generateRecoveryKey, transitions: [.confirmationScreen => .recoveryKeyScreen]) { [weak self] context in
            guard let continuation = context.userInfo as? SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation else {
                fatalError("Expected a continuation in the userInfo.")
            }
            self?.presentRecoveryKeyScreen(isCheckingKey: false, continuation: continuation)
        }
        stateMachine.addRoutes(event: .checkRecoveryKey, transitions: [.confirmationScreen => .recoveryKeyScreen]) { [weak self] context in
            guard let continuation = context.userInfo as? SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation else {
                fatalError("Expected a continuation in the userInfo.")
            }
            self?.presentRecoveryKeyScreen(isCheckingKey: true, continuation: continuation)
        }
        stateMachine.addRoutes(event: .finishedRecoveryKey, transitions: [.recoveryKeyScreen => .confirmationScreen])
        
        stateMachine.addErrorHandler { context in
            fatalError("Unexpected transition: \(context)")
        }
    }
    
    private func presentConfirmationScreen() {
        let recoveryState = userSession.clientProxy.secureBackupController.recoveryState.value
        // WITLY SEAM (log-out question): while it isn't known, or not in order, the page doesn't say that there is no code.
        let witlyHasNoCode = recoveryState == .disabled || recoveryState == .unknown && witlyHasNoCodeOnPhone
        let mode = witlyHasNoBackup ? .witlyNoBackup : SecureBackupLogoutConfirmationScreenViewMode(hasOtherVerifiedDevice: hasOtherVerifiedDevice,
                                                                                                    recoveryState: witlyHasNoCode ? .disabled : .enabled)
        
        let parameters = SecureBackupLogoutConfirmationScreenCoordinatorParameters(userSession: userSession, mode: mode, witlyNetwork: witlyNetwork,
                                                                                   witlyHasOtherDevice: witlyHasOtherDevice,
                                                                                   witlyFollowsRecovery: !hasOtherVerifiedDevice,
                                                                                   witlyHasNoCodeOnPhone: witlyHasNoCodeOnPhone)
        let coordinator = SecureBackupLogoutConfirmationScreenCoordinator(parameters: parameters)
        
        coordinator.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .cancel:
                    actionsSubject.send(.cancel)
                case .checkRecoveryKey(let continuation):
                    stateMachine.tryEvent(.checkRecoveryKey, userInfo: continuation)
                case .generateRecoveryKey(let continuation):
                    witlyStartsBackup = false // WITLY SEAM (log-out question)
                    stateMachine.tryEvent(.generateRecoveryKey, userInfo: continuation)
                case .witlyStartBackup(let continuation): // WITLY SEAM (log-out question)
                    witlyStartsBackup = true
                    stateMachine.tryEvent(.generateRecoveryKey, userInfo: continuation)
                case .witlyShowCode: // WITLY SEAM (new-code)
                    actionsSubject.send(.witlyShowCode)
                case .logout:
                    actionsSubject.send(.logout)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.setRootCoordinator(coordinator)
    }
    
    private func presentRecoveryKeyScreen(isCheckingKey: Bool,
                                          continuation: SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation) {
        let parameters = SecureBackupRecoveryKeyScreenCoordinatorParameters(secureBackupController: userSession.clientProxy.secureBackupController,
                                                                            userIndicatorController: userIndicatorController,
                                                                            isModallyPresented: false,
                                                                            isCheckingKey: isCheckingKey,
                                                                            presentationContext: .deviceRemoval,
                                                                            // WITLY SEAM (log-out question): there the new backup is waited for first.
                                                                            witlyEndsOnceSaved: !isCheckingKey && witlyStartsBackup,
                                                                            // Without a code that works the page behind doesn't go on.
                                                                            witlyGoesBack: { [navigationStackCoordinator] in
                                                                                navigationStackCoordinator.popToRoot(animated: true)
                                                                            },
                                                                            // WITLY SEAM (unsent-messages)
                                                                            witlyUnsentMessages: { [clientProxy = userSession.clientProxy] in
                                                                                await WitlyLogoutCheck.unsentMessages(clientProxy)
                                                                            })
        let coordinator: SecureBackupRecoveryKeyCoordinatorProtocol = userSession.userHooks.recoveryKeyScreenHook.makeCoordinator(parameters: parameters,
                                                                                                                                  isCheckingKey: isCheckingKey)
        
        coordinator.actions
            .sink { [weak self] action in
                switch action {
                case .complete:
                    // Yield first, popping the screen finishes the continuation and would drop the value.
                    continuation.yield()
                    self?.navigationStackCoordinator.popToRoot(animated: true)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator) { [stateMachine] in
            // Leaving the screen without a new key ends the wait for one.
            continuation.finish()
            stateMachine.tryEvent(.finishedRecoveryKey)
        }
    }
}
