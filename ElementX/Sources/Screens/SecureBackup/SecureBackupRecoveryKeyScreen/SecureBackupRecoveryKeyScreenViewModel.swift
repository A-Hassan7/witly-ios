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
         witlyEntrance: WitlyNewCodeEntrance = .askedFor,
         witlyUnsentMessages: @escaping () async -> String? = { nil }) {
        self.secureBackupController = secureBackupController
        self.userIndicatorController = userIndicatorController
        self.witlyUnsentMessages = witlyUnsentMessages
        self.witlyEndsOnceSaved = witlyEndsOnceSaved
        
        let witlyMakesKey = witlyEndsOnceSaved || secureBackupController.witlyIsBackupLost == true // WITLY SEAM (log-out question)
        super.init(initialViewState: .init(isModallyPresented: isModallyPresented,
                                           mode: isCheckingKey ? .checkRecovery : secureBackupController.recoveryState.value.viewMode(witlyMakesKey: witlyMakesKey, witlyEntrance),
                                           presentationContext: presentationContext,
                                           bindings: .init()))
        
        // The user is taken straight to their new key.
        if state.mode == .setupRecovery || state.mode == .changeRecovery {
            // WITLY SEAM (new-code): Element shows it first and makes it count afterwards, also when that fails.
            if let unclear = secureBackupController.witlyUnclearCode {
                state.witlyHadWorkingCode = unclear == .replacesOld
            } else {
                state.witlyHadWorkingCode = secureBackupController.recoveryState.value == .enabled || secureBackupController.witlyIsBackupLost == true
            }
            secureBackupController.recoveryState
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.witlyLookWhetherItCounts() }
                .store(in: &cancellables)
            witlyMakeKey()
        }
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupRecoveryKeyScreenViewAction) {
        MXLog.info("View model: received view action: \(viewAction)")
        
        switch viewAction {
        case .copyKey:
            guard state.recoveryKey != nil else { return } // WITLY SEAM (new-code)
            // WITLY SEAM (element-words): only on this device and for two minutes, as whoever has the code can read the old messages.
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: state.recoveryKey ?? ""]],
                                          options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(120)])
            userIndicatorController.submitIndicator(.init(title: L10n.screenRecoveryKeyCopiedToClipboard)) // WITLY SEAM (element-words)
            state.doneButtonEnabled = true
        case .keySaved:
            state.doneButtonEnabled = true
        case .confirmKey:
            state.keyValidity = .checking // WITLY SEAM (new-code)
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
                    witlyShow(error) // WITLY SEAM (new-code)
                }
                
                hideLoadingIndicator()
            }
        case .cancel:
            witlyCloseWithoutCode() // WITLY SEAM (new-code)
        case .witlyTryAgain: // WITLY SEAM (new-code)
            guard state.witlyNoNewCode != nil else { return }
            witlyMakeKey()
        case .witlyShowCode: // WITLY SEAM (new-code)
            guard state.witlyNoNewCode == .unseen, let code = secureBackupController.witlyTakenCode else { return }
            state.witlyIsCodeFound = true
            state.witlyNoNewCode = nil
            state.recoveryKey = code
        case .witlyCodeWasSaved: // WITLY SEAM (new-code)
            guard state.witlyIsCodeFound, state.recoveryKey != nil else { return }
            Task { [secureBackupController] in await secureBackupController.witlyCodeWasSeen() }
            witlyFinishSaving()
        case .confirmKeySaved:
            state.bindings.alertInfo = .init(id: .init(),
                                             title: L10n.screenRecoveryKeySetupConfirmationTitle,
                                             message: L10n.screenRecoveryKeySetupConfirmationDescription,
                                             primaryButton: .init(title: L10n.actionContinue) { [weak self] in
                                                 self?.witlyFinishSaving()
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
            case .failure(let error):
                witlyShow(error) // WITLY SEAM (new-code)
            }
        }
    }
    
    /// WITLY SEAM (new-code): a code that was replaced is no use any more, so the field is free for the new one.
    private func witlyShow(_ error: SecureBackupControllerError) {
        guard error == .witlyCodeReplaced else {
            state.keyValidity = .init(witlyError: error)
            return
        }
        state.keyValidity = .unchecked
        state.witlyIsCodeReplaced = true
        state.bindings.confirmationRecoveryKey = ""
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
            state.keyValidity = .witlyUnclear // WITLY SEAM (new-code)
        }
    }
    
    /// WITLY SEAM (new-code): a key is only shown once the server has taken it, so nobody saves one that opens nothing.
    private func witlyMakeKey() {
        state.witlyNoNewCode = nil
        Task {
            showLoadingIndicator()
            
            let key = secureBackupController.generateRecoveryKey()
            switch await secureBackupController.activateRecoveryKey() {
            case .success:
                if let code = secureBackupController.witlyTakenCode {
                    state.recoveryKey = code
                    await secureBackupController.witlyCodeWasSeen()
                } else {
                    state.recoveryKey = key
                }
            case .failure(.witlyAnswerLost), .failure(.witlyStillChecking):
                state.witlyNoNewCode = .stillChecking
            case .failure(.witlyNotConnected):
                state.witlyNoNewCode = .notConnected
            case .failure(let error):
                MXLog.error("Failed activating recovery key with error: \(error)")
                witlySayThatItFailed()
            }
            
            hideLoadingIndicator()
        }
    }
    
    /// WITLY SEAM (new-code): the app asks the server by itself once it is connected.
    private func witlyLookWhetherItCounts() {
        guard state.witlyNoNewCode == .stillChecking else { return }
        if secureBackupController.witlyTakenCode != nil {
            state.witlyNoNewCode = .unseen
        } else if secureBackupController.witlyUnclearCode == nil {
            state.witlyNoNewCode = .notTaken // It hasn't taken it, so the one from before goes on.
        }
    }
    
    /// WITLY SEAM (new-code): there is nothing else on the page, so it closes.
    private func witlySayThatItFailed() {
        state.bindings.alertInfo = .init(id: .init(), title: L10n.commonError, message: L10n.errorUnknown,
                                         primaryButton: .init(title: L10n.actionOk) { [weak self] in
                                             self?.witlyCloseWithoutCode()
                                         })
    }
    
    /// WITLY SEAM (new-code): `complete` means that there is a key, and then the device is removed.
    private func witlyCloseWithoutCode() {
        actionsSubject.send(state.presentationContext == .deviceRemoval ? .witlyClosedWithoutCode : .complete)
    }
    
    /// WITLY SEAM (new-code): the key counts since it is shown.
    private func witlyFinishSaving() {
        if witlyEndsOnceSaved {
            // WITLY SEAM (log-out question): the page before goes on, and its "Log out" comes once the backup is finished.
            actionsSubject.send(.complete)
        } else {
            state.isCompleted = true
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
    /// - Parameters:
    ///   - witlyMakesKey: WITLY SEAM (log-out question): the recovery turns incomplete once the SDK notices that the backup is gone.
    ///   - witlyEntrance: WITLY SEAM (new-code): whoever wants to enter a key never gets a new one in its place.
    func viewMode(witlyMakesKey: Bool, _ witlyEntrance: WitlyNewCodeEntrance) -> SecureBackupRecoveryKeyScreenViewMode {
        switch self {
        case _ where witlyEntrance == .never, .enabled where witlyEntrance == .onlyFirst, .incomplete where witlyEntrance == .onlyFirst:
            return .fixRecovery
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

/// WITLY SEAM (new-code)
private extension SecureBackupRecoveryKeyValidity {
    init(witlyError error: SecureBackupControllerError) {
        self = switch error {
        case .failedConfirmingRecoveryKey: .invalid
        case .witlyNotConnected: .witlyNotChecked
        case .witlyBackupStaysClosed: .witlyBackupClosed
        default: .witlyUnclear
        }
    }
}
