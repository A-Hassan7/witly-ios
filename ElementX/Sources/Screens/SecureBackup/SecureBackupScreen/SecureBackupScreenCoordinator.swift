//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct SecureBackupScreenCoordinatorParameters {
    let userSettings: UserSettings
    let clientProxy: ClientProxyProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
}

enum SecureBackupScreenCoordinatorAction {
    case manageRecoveryKey
    case disableKeyBackup
}

final class SecureBackupScreenCoordinator: CoordinatorProtocol {
    private var viewModel: SecureBackupScreenViewModelProtocol
    private let clientProxy: ClientProxyProtocol
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<SecureBackupScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: SecureBackupScreenCoordinatorParameters) {
        clientProxy = parameters.clientProxy
        viewModel = SecureBackupScreenViewModel(secureBackupController: parameters.clientProxy.secureBackupController,
                                                userIndicatorController: parameters.userIndicatorController,
                                                chatBackupDetailsURL: parameters.userSettings.app.chatBackupDetailsURL) { [clientProxy] in
            WitlyRecoverySaveCheck(clientProxy: clientProxy).state != .notConfirmed // WITLY SEAM (new-code)
        }
    }
    
    func start() {
        viewModel.actions.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .manageRecoveryKey:
                actionsSubject.send(.manageRecoveryKey)
            case .disableKeyBackup:
                actionsSubject.send(.disableKeyBackup)
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        // WITLY SEAM (you pages): the redesign's page over the same view model, once it is on.
        if WitlyRedesign.showsBoard {
            return AnyView(WitlyRecoveryScreen(context: viewModel.context, clientProxy: clientProxy))
        }
        return AnyView(SecureBackupScreen(context: viewModel.context, recoveryCodeClient: clientProxy))
    }
}
