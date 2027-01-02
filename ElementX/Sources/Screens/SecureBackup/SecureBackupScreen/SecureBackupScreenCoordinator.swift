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
    var witlyShowsCode = false // WITLY SEAM (new-code): at once, after Face ID or the passcode.
    var witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never> = .init(.reachable) // WITLY SEAM (lost-backup)
}

enum SecureBackupScreenCoordinatorAction {
    case manageRecoveryKey
    case witlyEnterRecoveryKey // WITLY SEAM (lost-backup)
    case witlyCodeWasKept // WITLY SEAM (new-code): "I've saved it".
    case disableKeyBackup
}

final class SecureBackupScreenCoordinator: CoordinatorProtocol {
    private var viewModel: SecureBackupScreenViewModelProtocol
    private let clientProxy: ClientProxyProtocol
    private let witlyShowsCode: Bool // WITLY SEAM (new-code)
    /// WITLY SEAM (new-code): kept here, so that the code only shows once by itself.
    private lazy var witlyShowing = WitlyCodeShowing(isAsked: witlyShowsCode) { [weak self] in self?.actionsSubject.send(.witlyCodeWasKept) }
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<SecureBackupScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: SecureBackupScreenCoordinatorParameters) {
        clientProxy = parameters.clientProxy
        witlyShowsCode = parameters.witlyShowsCode // WITLY SEAM (new-code)
        viewModel = SecureBackupScreenViewModel(secureBackupController: parameters.clientProxy.secureBackupController,
                                                userIndicatorController: parameters.userIndicatorController,
                                                chatBackupDetailsURL: parameters.userSettings.app.chatBackupDetailsURL,
                                                witlyNetwork: parameters.witlyNetwork, // WITLY SEAM (lost-backup)
                                                witlyServer: parameters.clientProxy.homeserverReachabilityPublisher,
                                                witlyIsCodeCertain: { [clientProxy] in
                                                    WitlyRecoverySaveCheck(clientProxy: clientProxy).isCodeCertain // WITLY SEAM (new-code)
                                                },
                                                witlyIsOnlyDevice: { [clientProxy] in
                                                    await WitlyOwnDevices.isSurelyOnlyDevice(clientProxy) // WITLY SEAM (lost-backup)
                                                })
    }
    
    func start() {
        viewModel.actions.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .manageRecoveryKey:
                actionsSubject.send(.manageRecoveryKey)
            case .witlyEnterRecoveryKey: // WITLY SEAM (lost-backup)
                actionsSubject.send(.witlyEnterRecoveryKey)
            case .disableKeyBackup:
                actionsSubject.send(.disableKeyBackup)
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        // WITLY SEAM (start-fresh): while one isn't finished no code works, and the page leads back to it.
        AnyView(WitlyUnfinishedStartPage(userID: clientProxy.userID, isUnfinished: { [clientProxy] in WitlyStartFreshMark.isLeft(of: clientProxy) }, page: {
            // WITLY SEAM (you pages): the redesign's page over the same view model, once it is on.
            if WitlyRedesign.showsBoard {
                WitlyRecoveryScreen(context: viewModel.context, clientProxy: clientProxy, showing: witlyShowing)
            } else {
                SecureBackupScreen(context: viewModel.context, recoveryCodeClient: clientProxy, witlyShowing: witlyShowing)
            }
        }))
    }
}
