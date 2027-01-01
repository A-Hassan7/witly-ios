//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct IdentityConfirmationScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let userSettings: UserSettings
    let witlyIndicators: UserIndicatorControllerProtocol // WITLY SEAM (log-out question)
}

enum IdentityConfirmationScreenCoordinatorAction {
    case otherDevice
    case recoveryKey
    /// Only possible in debug builds.
    case skip
    case reset(hasConfirmationOptions: Bool)
    case logoutWithoutConfirmation
    /// WITLY SEAM (account-deletion)
    case witlyDeleteAccount
    /// WITLY SEAM (account-deletion): they don't have what the page offers.
    case witlyLostCode(WitlyLostCode)
}

final class IdentityConfirmationScreenCoordinator: CoordinatorProtocol {
    private let viewModel: IdentityConfirmationScreenViewModelProtocol
    private let witlyUserSession: UserSessionProtocol // WITLY SEAM (identity-reset)
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<IdentityConfirmationScreenCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<IdentityConfirmationScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: IdentityConfirmationScreenCoordinatorParameters) {
        witlyUserSession = parameters.userSession // WITLY SEAM (identity-reset)
        viewModel = IdentityConfirmationScreenViewModel(userSession: parameters.userSession,
                                                        userSettings: parameters.userSettings,
                                                        witlySavedCode: WitlySavedRecoveryCode(clientProxy: parameters.userSession.clientProxy), // WITLY SEAM (saved-code)
                                                        witlyReplaceMissingIdentity: { await WitlyMissingIdentity.replace(for: parameters.userSession.clientProxy) }, // WITLY SEAM (identity-reset)
                                                        witlyLookForWayIn: { await WitlyIdentityWayIn.look(for: parameters.userSession.clientProxy) }, // WITLY SEAM (identity-reset)
                                                        witlyIndicators: parameters.witlyIndicators) // WITLY SEAM (log-out question)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            guard let self else { return }
            
            MXLog.info("Coordinator: received view model action: \(action)")
            switch action {
            case .otherDevice:
                actionsSubject.send(.otherDevice)
            case .recoveryKey:
                actionsSubject.send(.recoveryKey)
            case .skip:
                actionsSubject.send(.skip)
            case .reset(let hasConfirmationOptions):
                actionsSubject.send(.reset(hasConfirmationOptions: hasConfirmationOptions))
            case .logoutWithoutConfirmation:
                actionsSubject.send(.logoutWithoutConfirmation)
            case .witlyDeleteAccount:
                actionsSubject.send(.witlyDeleteAccount)
            case .witlyLostCode(let lost):
                actionsSubject.send(.witlyLostCode(lost))
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        #if DEBUG || WITLY_DEV // WITLY SEAM (identity-reset): for testers.
        AnyView(IdentityConfirmationScreen(context: viewModel.context).modifier(WitlyStartFreshTest(clientProxy: witlyUserSession.clientProxy)))
        #else
        AnyView(IdentityConfirmationScreen(context: viewModel.context))
        #endif
    }
}
