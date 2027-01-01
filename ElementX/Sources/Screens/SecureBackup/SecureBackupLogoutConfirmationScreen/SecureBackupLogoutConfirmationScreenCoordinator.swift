//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct SecureBackupLogoutConfirmationScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let mode: SecureBackupLogoutConfirmationScreenViewMode
    // WITLY SEAM (log-out question)
    let witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never>
    var witlyHasOtherDevice = false
    var witlyFollowsRecovery = false
    var witlyHasNoCodeOnPhone = false
}

enum SecureBackupLogoutConfirmationScreenCoordinatorAction {
    case cancel
    case checkRecoveryKey(SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation)
    case generateRecoveryKey(SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation)
    case witlyStartBackup(SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation) // WITLY SEAM (log-out question)
    case witlyShowCode // WITLY SEAM (new-code)
    case logout
}

final class SecureBackupLogoutConfirmationScreenCoordinator: CoordinatorProtocol {
    private var viewModel: SecureBackupLogoutConfirmationScreenViewModelProtocol
    private let actionsSubject: PassthroughSubject<SecureBackupLogoutConfirmationScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<SecureBackupLogoutConfirmationScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: SecureBackupLogoutConfirmationScreenCoordinatorParameters) {
        viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: parameters.userSession, mode: parameters.mode,
                                                                  witlyNetwork: parameters.witlyNetwork,
                                                                  witlyHasOtherDevice: parameters.witlyHasOtherDevice,
                                                                  witlyFollowsRecovery: parameters.witlyFollowsRecovery,
                                                                  witlyHasNoCodeOnPhone: parameters.witlyHasNoCodeOnPhone)
    }
    
    func start() {
        viewModel.actions.sink { [weak self] action in
            guard let self else { return }
            
            MXLog.info("Coordinator: received view model action: \(action)")
            
            switch action {
            case .cancel:
                actionsSubject.send(.cancel)
            case .checkRecoveryKey(let continuation):
                actionsSubject.send(.checkRecoveryKey(continuation))
            case .generateRecoveryKey(let continuation):
                actionsSubject.send(.generateRecoveryKey(continuation))
            case .witlyStartBackup(let continuation): // WITLY SEAM (log-out question)
                actionsSubject.send(.witlyStartBackup(continuation))
            case .witlyShowCode: // WITLY SEAM (new-code)
                actionsSubject.send(.witlyShowCode)
            case .logout:
                actionsSubject.send(.logout)
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(SecureBackupLogoutConfirmationScreen(context: viewModel.context))
    }
}
