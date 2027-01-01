//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias SecureBackupLogoutConfirmationScreenViewModelType = StateStoreViewModelV2<SecureBackupLogoutConfirmationScreenViewState, SecureBackupLogoutConfirmationScreenViewAction>

class SecureBackupLogoutConfirmationScreenViewModel: SecureBackupLogoutConfirmationScreenViewModelType, SecureBackupLogoutConfirmationScreenViewModelProtocol {
    private let secureBackupController: SecureBackupControllerProtocol
    private let homeserverReachabilityPublisher: CurrentValuePublisher<HomeserverReachability, Never>
    
    private let backupUploadStateSubject: CurrentValueSubject<SecureBackupSteadyState, Never> = .init(.waiting)
    
    @CancellableTask
    private var keyUploadWaitingTask: Task<Void, Never>?
    @CancellableTask
    private var keyUploadStalledTask: Task<Void, Error>?
    @CancellableTask
    private var recoveryKeyTask: Task<Void, Never>?
    
    // WITLY SEAM (unsent-messages)
    private let clientProxy: ClientProxyProtocol
    private var witlyLosesUnsentMessages = false
    @CancellableTask
    private var witlyUnsentMessagesTask: Task<Void, Never>?
    
    private var actionsSubject: PassthroughSubject<SecureBackupLogoutConfirmationScreenViewModelAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupLogoutConfirmationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, mode: SecureBackupLogoutConfirmationScreenViewMode) {
        clientProxy = userSession.clientProxy
        secureBackupController = userSession.clientProxy.secureBackupController
        homeserverReachabilityPublisher = userSession.clientProxy.homeserverReachabilityPublisher
        
        super.init(initialViewState: .init(learnMoreURL: userSession.userSettings.app.encryptionURL,
                                           mode: mode,
                                           userProfile: userSession.clientProxy.userProfilePublisher.value,
                                           witlyMayHaveOtherDevice: WitlyOwnDevices.isGuess(userID: userSession.clientProxy.userID,
                                                                                            deviceID: userSession.clientProxy.deviceID ?? "")),
                   mediaProvider: userSession.mediaProvider)
        
        userSession.clientProxy.userProfilePublisher
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.userProfile, on: self)
            .store(in: &cancellables)
        
        backupUploadStateSubject.combineLatest(homeserverReachabilityPublisher)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] backupState, reachability in
                guard let self, !state.mode.isInitial else { return }
                updateMode(backupState: backupState, reachability: reachability)
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupLogoutConfirmationScreenViewAction) {
        MXLog.info("View model: received view action: \(viewAction)")
        
        switch viewAction {
        case .cancel:
            keyUploadWaitingTask = nil
            witlyUnsentMessagesTask = nil
            actionsSubject.send(.cancel)
        case .checkRecoveryKey:
            requestRecoveryKey { .checkRecoveryKey($0) }
        case .generateRecoveryKey:
            requestRecoveryKey { .generateRecoveryKey($0) }
        case .logout:
            witlyAskAboutUnsentMessages()
        }
    }
    
    // MARK: - Private
    
    /// Asks for the user to be taken through a recovery key screen, and carries on removing the device once they have finished it.
    private func requestRecoveryKey(action: (SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation) -> SecureBackupLogoutConfirmationScreenViewModelAction) {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        actionsSubject.send(action(continuation))
        
        recoveryKeyTask = Task { [weak self] in
            for await _ in stream {
                self?.witlyLosesUnsentMessages = true // WITLY SEAM (unsent-messages): that screen has asked already.
                // The keys now have to be backed up before the device can go.
                self?.state.mode = .saveRecoveryKey
                self?.attemptLogout()
            }
        }
    }
    
    /// WITLY SEAM (unsent-messages): asks once. Without any, Element's page goes on as it is.
    private func witlyAskAboutUnsentMessages() {
        witlyUnsentMessagesTask = nil
        guard !witlyLosesUnsentMessages else { return attemptLogout() }
        
        witlyUnsentMessagesTask = Task { [weak self, clientProxy] in
            let unsent = await WitlyLogoutCheck.unsentMessages(clientProxy)
            guard let self, !Task.isCancelled else { return }
            guard let unsent else { return attemptLogout() }
            state.bindings.alertInfo = .witlyLogOut(id: .witlyUnsentMessages, unsent: unsent) { [weak self] in
                self?.witlyLogOutAnyway()
            }
        }
    }
    
    private func witlyLogOutAnyway() {
        witlyLosesUnsentMessages = true
        witlyUnsentMessagesTask = Task { [weak self] in
            // Otherwise SwiftUI dismisses the alert of a failed backup together with this one.
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled else { return }
            attemptLogout()
        }
    }
    
    private func attemptLogout() {
        if case .saveRecoveryKey = state.mode {
            updateMode(backupState: backupUploadStateSubject.value, reachability: homeserverReachabilityPublisher.value)
            
            keyUploadWaitingTask = Task {
                var result = await secureBackupController.waitForKeyBackupUpload(uploadStateSubject: backupUploadStateSubject)
                
                guard !Task.isCancelled else { return }
                
                if case .failure = result {
                    // Retry the upload first, conditions might have changed.
                    result = await secureBackupController.waitForKeyBackupUpload(uploadStateSubject: backupUploadStateSubject)
                }
                
                guard !Task.isCancelled else { return }
                
                guard case .success = result else {
                    MXLog.error("Aborting logout due to failure waiting for backup upload.")
                    guard homeserverReachabilityPublisher.value != .unreachable else { return } // WITLY SEAM (log-out question): the page says why.
                    state.bindings.alertInfo = .init(id: .backupUploadFailed)
                    return
                }
                
                actionsSubject.send(.logout)
            }
        } else {
            actionsSubject.send(.logout)
        }
    }
    
    private func updateMode(backupState: SecureBackupSteadyState, reachability: HomeserverReachability) {
        switch (backupState, reachability) {
        case (.waiting, .reachable):
            state.mode = .waitingToStart(hasStalled: false)
            showAsStalledAfterTimeout()
        case (.uploading(let uploadedKeyCount, let totalKeyCount), .reachable):
            state.mode = .backupOngoing(progress: Double(uploadedKeyCount) / Double(totalKeyCount))
        case (.error, .reachable):
            break // Nothing to do here, it will be handled with the result.
        case (.done, .reachable):
            state.mode = .backupOngoing(progress: 1.0)
        case (_, .unreachable), (_, .suspended):
            state.mode = .offline
            // WITLY SEAM (log-out question): the backup can fail before the app knows that it is offline.
            if reachability == .unreachable, state.bindings.alertInfo?.id == .backupUploadFailed {
                state.bindings.alertInfo = nil
            }
        }
    }
    
    /// If we stay in the waiting state for more than 2-seconds we ask the user to check their connection.
    private func showAsStalledAfterTimeout() {
        keyUploadStalledTask = Task { [weak self] in
            try await Task.sleep(for: .seconds(2))
            guard let self, case .waitingToStart(hasStalled: false) = state.mode else { return }
            state.mode = .waitingToStart(hasStalled: true)
        }
    }
}
