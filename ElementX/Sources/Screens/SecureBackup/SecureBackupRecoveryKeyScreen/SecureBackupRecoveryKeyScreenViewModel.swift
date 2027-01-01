//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI
import UniformTypeIdentifiers

typealias SecureBackupRecoveryKeyScreenViewModelType = StateStoreViewModelV2<SecureBackupRecoveryKeyScreenViewState, SecureBackupRecoveryKeyScreenViewAction>

class SecureBackupRecoveryKeyScreenViewModel: SecureBackupRecoveryKeyScreenViewModelType, SecureBackupRecoveryKeyScreenViewModelProtocol {
    private let secureBackupController: SecureBackupControllerProtocol
    private let userIndicatorController: UserIndicatorControllerProtocol
    
    @CancellableTask
    private var keyCheckTask: Task<Void, Never>?
    
    private let witlyUnsentMessages: () async -> String? // WITLY SEAM (unsent-messages)
    private let witlyEndsOnceSaved: Bool // WITLY SEAM (log-out question)
    @CancellableTask
    private var witlyLogoutTask: Task<Void, Never>?
    
    private var actionsSubject: PassthroughSubject<SecureBackupRecoveryKeyScreenViewModelAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupRecoveryKeyScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(secureBackupController: SecureBackupControllerProtocol,
         userIndicatorController: UserIndicatorControllerProtocol,
         isModallyPresented: Bool,
         isCheckingKey: Bool = false,
         presentationContext: SecureBackupRecoveryKeyScreenPresentationContext = .standard,
         witlyEndsOnceSaved: Bool = false,
         witlyUnsentMessages: @escaping () async -> String? = { nil }) {
        self.secureBackupController = secureBackupController
        self.userIndicatorController = userIndicatorController
        self.witlyUnsentMessages = witlyUnsentMessages
        self.witlyEndsOnceSaved = witlyEndsOnceSaved
        
        let witlyMakesKey = witlyEndsOnceSaved || secureBackupController.witlyIsBackupLost == true // WITLY SEAM (log-out question)
        super.init(initialViewState: .init(isModallyPresented: isModallyPresented,
                                           mode: isCheckingKey ? .checkRecovery : secureBackupController.recoveryState.value.viewMode(witlyMakesKey: witlyMakesKey),
                                           presentationContext: presentationContext,
                                           bindings: .init()))
        
        // The user is taken straight to their new key, which only becomes active once they confirm having saved it.
        if state.mode == .setupRecovery || state.mode == .changeRecovery {
            state.recoveryKey = secureBackupController.generateRecoveryKey()
        }
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupRecoveryKeyScreenViewAction) {
        MXLog.info("View model: received view action: \(viewAction)")
        
        switch viewAction {
        case .copyKey:
            // WITLY SEAM (element-words): only on this device and for two minutes, as whoever has the code can read the old messages.
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: state.recoveryKey ?? ""]],
                                          options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(120)])
            userIndicatorController.submitIndicator(.init(title: L10n.screenRecoveryKeyCopiedToClipboard)) // WITLY SEAM (element-words)
            state.doneButtonEnabled = true
        case .keySaved:
            state.doneButtonEnabled = true
        case .confirmKey:
            Task {
                showLoadingIndicator()
                
                switch await secureBackupController.confirmRecoveryKey(state.bindings.confirmationRecoveryKey) {
                case .success where state.presentationContext == .deviceRemoval:
                    // WITLY SEAM (log-out question): the finished page asks. Element goes on to remove the device at once.
                    await witlyFinishCheck()
                case .success:
                    showSuccessIndicator(title: L10n.screenRecoveryKeyConfirmSuccess)
                    actionsSubject.send(.complete)
                case .failure(let error):
                    MXLog.error("Failed confirming recovery key with error: \(error)")
                    state.bindings.alertInfo = .init(id: .init(),
                                                     title: L10n.screenRecoveryKeyConfirmErrorTitle,
                                                     message: L10n.screenRecoveryKeyConfirmErrorContent)
                }
                
                hideLoadingIndicator()
            }
        case .cancel:
            actionsSubject.send(.complete)
        case .confirmKeySaved:
            state.bindings.alertInfo = .init(id: .init(),
                                             title: L10n.screenRecoveryKeySetupConfirmationTitle,
                                             message: L10n.screenRecoveryKeySetupConfirmationDescription,
                                             primaryButton: .init(title: L10n.actionContinue) { [weak self] in
                                                 self?.activateKey()
                                             },
                                             secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
        case .complete:
            // WITLY SEAM (log-out question): Element goes on to remove the device at once.
            guard state.presentationContext == .deviceRemoval else {
                actionsSubject.send(.complete)
                return
            }
            witlyLogoutTask = Task { [weak self] in
                let unsent = await self?.witlyUnsentMessages()
                guard let self, !Task.isCancelled else { return }
                state.bindings.alertInfo = .witlyLogOut(id: .init(), unsent: unsent) { [weak self] in
                    self?.actionsSubject.send(.complete)
                }
            }
        case .checkedKeyChanged:
            // Whatever was entered before is no longer what is being checked.
            keyCheckTask = nil
            state.keyValidity = .unchecked
        case .submitCheckedKey:
            checkKey()
        }
    }
    
    private func checkKey() {
        let key = state.bindings.confirmationRecoveryKey
        guard !key.isEmpty else { return }
        
        state.keyValidity = .checking
        
        keyCheckTask = Task { [weak self] in
            guard let self else { return }
            
            let result = await secureBackupController.checkRecoveryKey(key)
            guard !Task.isCancelled else { return }
            
            switch result {
            case .success:
                await witlyFinishCheck() // WITLY SEAM (log-out question)
            case .failure:
                state.keyValidity = .invalid
            }
        }
    }
    
    /// WITLY SEAM (log-out question): a right key opens nothing when the backup is gone, and the SDK doesn't say so. Without an answer of the
    /// server nobody can tell, so the page doesn't say that the key is ready.
    private func witlyFinishCheck() async {
        let isBackupOnServer = await secureBackupController.witlyIsBackupOnServer()
        guard !Task.isCancelled else { return }
        state.keyValidity = .unchecked
        switch isBackupOnServer {
        case true?:
            state.isCompleted = true
        case false? where state.presentationContext == .deviceRemoval:
            actionsSubject.send(.witlyBackupIsGone)
        default:
            state.bindings.alertInfo = .init(id: .init())
        }
    }
    
    private func activateKey() {
        Task {
            showLoadingIndicator()
            
            switch await secureBackupController.activateRecoveryKey() {
            case .success where witlyEndsOnceSaved:
                // WITLY SEAM (log-out question): the page before goes on, and its "Log out" comes once the backup is finished.
                actionsSubject.send(.complete)
            case .success:
                state.isCompleted = true
            case .failure(let error):
                MXLog.error("Failed activating recovery key with error: \(error)")
                state.bindings.alertInfo = .init(id: .init())
            }
            
            hideLoadingIndicator()
        }
    }
    
    private static let loadingIndicatorIdentifier = "\(SecureBackupRecoveryKeyScreenViewModel.self)-Loading"
    
    private func showLoadingIndicator() {
        userIndicatorController.submitIndicator(UserIndicator(id: Self.loadingIndicatorIdentifier,
                                                              type: .modal,
                                                              title: L10n.commonLoading,
                                                              persistent: true))
    }
    
    private func hideLoadingIndicator() {
        userIndicatorController.retractIndicatorWithId(Self.loadingIndicatorIdentifier)
    }
    
    private func showSuccessIndicator(title: String) {
        userIndicatorController.submitIndicator(.init(id: .init(),
                                                      type: .toast(progress: nil),
                                                      title: title,
                                                      icon: \.check,
                                                      persistent: false))
    }
}

private extension SecureBackupRecoveryState {
    /// - Parameter witlyMakesKey: WITLY SEAM (log-out question): the recovery turns incomplete once the SDK notices that the backup is gone.
    func viewMode(witlyMakesKey: Bool) -> SecureBackupRecoveryKeyScreenViewMode {
        switch self {
        case .disabled:
            return .setupRecovery
        case .enabled:
            return .changeRecovery
        case .incomplete where witlyMakesKey:
            return .changeRecovery
        case .incomplete:
            return .fixRecovery
        default:
            return .unknown
        }
    }
}
