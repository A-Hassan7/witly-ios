//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct SecureBackupRecoveryKeyScreenCoordinatorParameters {
    let secureBackupController: SecureBackupControllerProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    let isModallyPresented: Bool
    /// Whether the screen is for checking the existing recovery key, rather than following the recovery state.
    var isCheckingKey = false
    var presentationContext = SecureBackupRecoveryKeyScreenPresentationContext.standard
    var witlyEndsOnceSaved = false // WITLY SEAM (log-out question): without the page that says that the new key is active.
    /// WITLY SEAM (log-out question, new-code): back to the page before, which doesn't go on. There is no backup that the right key opens, or no
    /// new key. Only while removing the device.
    var witlyGoesBack: () -> Void = { }
    var witlyUnsentMessages: () async -> String? = { nil } // WITLY SEAM (unsent-messages)
    var witlyEntrance = WitlyNewCodeEntrance.askedFor // WITLY SEAM (new-code)
}

enum SecureBackupRecoveryKeyScreenCoordinatorAction {
    case complete
}

final class SecureBackupRecoveryKeyScreenCoordinator: SecureBackupRecoveryKeyCoordinatorProtocol {
    private var viewModel: SecureBackupRecoveryKeyScreenViewModelProtocol
    private let witlyGoesBack: () -> Void // WITLY SEAM (log-out question)
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<SecureBackupRecoveryKeyScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupRecoveryKeyScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: SecureBackupRecoveryKeyScreenCoordinatorParameters) {
        witlyGoesBack = parameters.witlyGoesBack // WITLY SEAM (log-out question)
        viewModel = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: parameters.secureBackupController,
                                                           userIndicatorController: parameters.userIndicatorController,
                                                           isModallyPresented: parameters.isModallyPresented,
                                                           isCheckingKey: parameters.isCheckingKey,
                                                           presentationContext: parameters.presentationContext,
                                                           witlyEndsOnceSaved: parameters.witlyEndsOnceSaved,
                                                           witlyEntrance: parameters.witlyEntrance,
                                                           witlyUnsentMessages: parameters.witlyUnsentMessages)
    }
    
    func start() {
        viewModel.actions.sink { [weak self] action in
            MXLog.info("Coordinator: received view model action: \(action)")
            
            guard let self else { return }
            switch action {
            case .complete:
                self.actionsSubject.send(.complete)
            case .witlyBackupIsGone, .witlyClosedWithoutCode: // WITLY SEAM (log-out question, new-code)
                witlyGoesBack()
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(SecureBackupRecoveryKeyScreen(context: viewModel.context))
    }
}
