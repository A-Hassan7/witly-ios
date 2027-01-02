//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias SecureBackupScreenViewModelType = StateStoreViewModelV2<SecureBackupScreenViewState, SecureBackupScreenViewAction>

class SecureBackupScreenViewModel: SecureBackupScreenViewModelType, SecureBackupScreenViewModelProtocol {
    private let secureBackupController: SecureBackupControllerProtocol
    private let userIndicatorController: UserIndicatorControllerProtocol
    
    // WITLY SEAM (new-code)
    private let witlyIsCodeCertain: () -> Bool
    private let witlyIsRedesigned: Bool
    private var witlyIsGoneFromServer = false // WITLY SEAM (lost-backup)
    
    private var actionsSubject: PassthroughSubject<SecureBackupScreenViewModelAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(secureBackupController: SecureBackupControllerProtocol,
         userIndicatorController: UserIndicatorControllerProtocol,
         chatBackupDetailsURL: URL,
         witlyIsRedesigned: Bool = WitlyRedesign.showsBoard,
         witlyIsCodeCertain: @escaping () -> Bool = { true }) {
        self.secureBackupController = secureBackupController
        self.userIndicatorController = userIndicatorController
        self.witlyIsCodeCertain = witlyIsCodeCertain
        self.witlyIsRedesigned = witlyIsRedesigned
        
        super.init(initialViewState: .init(chatBackupDetailsURL: chatBackupDetailsURL,
                                           bindings: SecureBackupScreenViewStateBindings(keyStorageEnabled: secureBackupController.keyBackupState.value.keyStorageToggleState)))
        
        secureBackupController.recoveryState
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.recoveryState, on: self)
            .store(in: &cancellables)
        
        secureBackupController.keyBackupState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self else { return }
                self.state.keyBackupState = state
                self.state.bindings.keyStorageEnabled = state.keyStorageToggleState
            }
            .store(in: &cancellables)
        
        // WITLY SEAM (log-out question): the SDK can go on for long with a backup that the server has lost, so this page asks.
        secureBackupController.recoveryState.map { _ in }
            .merge(with: secureBackupController.keyBackupState.map { _ in })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                self?.witlyFollowBackup()
            }
            .store(in: &cancellables)
        Task { [weak self] in
            let isOnServer = await secureBackupController.witlyIsBackupOnServer()
            self?.witlyIsGoneFromServer = isOnServer == false
            self?.witlyFollowBackup()
        }
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupScreenViewAction) {
        switch viewAction {
        case .recoveryKey:
            witlyManageRecoveryKey() // WITLY SEAM (new-code)
        case .witlyEnterCode: // WITLY SEAM (lost-backup)
            actionsSubject.send(.witlyEnterRecoveryKey)
        case .keyStorageToggled(let enable):
            let keyBackupState = secureBackupController.keyBackupState.value
            switch (keyBackupState, enable) {
            // WITLY SEAM (log-out question): the switch alone would make a backup that the code from before doesn't open.
            case (.unknown, true) where secureBackupController.recoveryState.value == .enabled || secureBackupController.witlyIsBackupLost == true:
                state.bindings.keyStorageEnabled = keyBackupState.keyStorageToggleState
                witlyManageRecoveryKey() // WITLY SEAM (new-code)
            case (.unknown, true):
                state.bindings.keyStorageEnabled = keyBackupState.keyStorageToggleState // Reset the toggle in case enabling fails
                Task { await enableBackup() }
            case (.enabled, false):
                state.bindings.keyStorageEnabled = keyBackupState.keyStorageToggleState // Reset the toggle in case the user cancels
                actionsSubject.send(.disableKeyBackup)
            default:
                break
            }
        }
    }
    
    // MARK: - Private
    
    /// WITLY SEAM (lost-backup, new-code)
    private func witlyFollowBackup() {
        state.witlyLostBackup = .init(secureBackupController, isCodeCertain: witlyIsCodeCertain(), isGoneFromServer: witlyIsGoneFromServer)
        state.witlyUnclearCode = secureBackupController.witlyUnclearCode
    }
    
    /// WITLY SEAM (new-code): the page that follows makes a new code at once.
    private func witlyManageRecoveryKey() {
        guard let question = WitlyNewCodeQuestion(secureBackupController, isCodeCertain: witlyIsCodeCertain()) else {
            return actionsSubject.send(.manageRecoveryKey)
        }
        state.bindings.alertInfo = question.alert(id: .init(), isChange: !witlyIsRedesigned) { [weak self] in
            self?.actionsSubject.send(.manageRecoveryKey)
        }
    }
    
    private func enableBackup() async {
        let loadingIndicatorIdentifier = "SecureBackupScreenLoading"
        userIndicatorController.submitIndicator(.init(id: loadingIndicatorIdentifier, type: .modal, title: L10n.commonLoading, persistent: true))
        switch await secureBackupController.enable() {
        case .success:
            break
        case .failure(let error):
            MXLog.error("Failed enabling key backup with error: \(error)")
            state.bindings.alertInfo = .init(id: .init())
        }
        
        userIndicatorController.retractIndicatorWithId(loadingIndicatorIdentifier)
    }
}

extension SecureBackupKeyBackupState {
    var keyStorageToggleState: Bool {
        switch self {
        case .unknown, .enabling: false
        case .enabled, .disabling: true
        }
    }
}
