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
    // WITLY SEAM (log-out question)
    private let witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never>
    @CancellableTask
    private var witlyOfflineTapTask: Task<Void, Never>?
    private var witlyIsLoggingOut = false
    private var witlyHasNoCode: Bool
    private let witlyFollowsRecovery: Bool
    
    private var actionsSubject: PassthroughSubject<SecureBackupLogoutConfirmationScreenViewModelAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupLogoutConfirmationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, mode: SecureBackupLogoutConfirmationScreenViewMode,
         // WITLY SEAM (log-out question)
         witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never> = .init(.reachable),
         witlyHasOtherDevice: Bool = false, witlyFollowsRecovery: Bool = false) {
        self.witlyNetwork = witlyNetwork
        witlyHasNoCode = mode == .noRecovery
        self.witlyFollowsRecovery = witlyFollowsRecovery
        clientProxy = userSession.clientProxy
        secureBackupController = userSession.clientProxy.secureBackupController
        homeserverReachabilityPublisher = userSession.clientProxy.homeserverReachabilityPublisher
        
        super.init(initialViewState: .init(learnMoreURL: userSession.userSettings.app.encryptionURL,
                                           mode: mode,
                                           userProfile: userSession.clientProxy.userProfilePublisher.value,
                                           witlyMayHaveOtherDevice: witlyHasOtherDevice
                                               || WitlyOwnDevices.isGuess(userID: userSession.clientProxy.userID,
                                                                          deviceID: userSession.clientProxy.deviceID ?? "")),
                   mediaProvider: userSession.mediaProvider)
        
        // WITLY SEAM (log-out question)
        state.witlyOffersCodeCheck = witlyCodeButtons.check
        state.witlyOffersNewCode = witlyCodeButtons.new
        
        userSession.clientProxy.userProfilePublisher
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.userProfile, on: self)
            .store(in: &cancellables)
        
        backupUploadStateSubject.combineLatest(homeserverReachabilityPublisher, witlyNetwork) // WITLY SEAM (log-out question)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] backupState, _, _ in
                guard let self, !witlyIsLoggingOut else { return } // WITLY SEAM (log-out question)
                let reachability = witlyReachability
                witlyFollowCodeButtons()
                // WITLY SEAM (log-out question)
                if state.witlyIsCheckingBackup, reachability == .reachable {
                    return witlyAskAgain()
                }
                guard !state.mode.isInitial else { return }
                // WITLY SEAM (log-out question): a tap from offline, or from before it, doesn't count once the connection is back.
                let wasOffline = state.mode == .offline
                guard !wasOffline || reachability != .reachable else { return witlyAskAgain() }
                updateMode(backupState: backupState, reachability: reachability)
                if !wasOffline, state.mode == .offline {
                    keyUploadWaitingTask = nil
                    // WITLY SEAM (log-out question): only "Log out anyway" on that page logs out now, not what was tapped before it.
                    witlyUnsentMessagesTask = nil
                    state.bindings.alertInfo = nil
                }
            }
            .store(in: &cancellables)
        
        guard witlyFollowsRecovery else { return } // WITLY SEAM (log-out question)
        secureBackupController.recoveryState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.witlyFollowRecovery($0) }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupLogoutConfirmationScreenViewAction) {
        MXLog.info("View model: received view action: \(viewAction)")
        
        switch viewAction {
        case .cancel:
            keyUploadWaitingTask = nil
            witlyOfflineTapTask = nil // WITLY SEAM (log-out question)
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
                self?.witlyHasNoCode = false // WITLY SEAM (log-out question)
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
    
    /// WITLY SEAM (log-out question): the server still counts as reachable when the app was opened without a connection.
    private var witlyReachability: HomeserverReachability {
        witlyNetwork.value == .reachable ? homeserverReachabilityPublisher.value : .unreachable
    }
    
    /// WITLY SEAM (log-out question): the connection is back, so the page asks again and the newest keys are backed up at once.
    /// Only the next tap logs out, and waits for the backup as the first one does.
    private func witlyAskAgain() {
        let wasOffline = state.mode == .offline
        witlyAsk()
        if wasOffline {
            state.witlyQuestionReturns += 1
        }
        keyUploadWaitingTask = Task { [secureBackupController] in
            _ = await secureBackupController.waitForKeyBackupUpload(uploadStateSubject: .init(.waiting))
        }
    }
    
    /// WITLY SEAM (log-out question): the first page, as if nothing had been tapped.
    private func witlyAsk() {
        keyUploadWaitingTask = nil
        keyUploadStalledTask = nil
        witlyOfflineTapTask = nil
        witlyUnsentMessagesTask = nil
        state.witlyIsCheckingBackup = false
        state.mode = witlyHasNoCode ? .noRecovery : .saveRecoveryKey
        if witlyHasNoCode { // Or an answer to it would log out from this page at once.
            state.bindings.alertInfo = nil
        }
    }
    
    /// WITLY SEAM (log-out question): opened while nobody knew whether there is a recovery code, the page follows once that is known. A tap on
    /// the other question doesn't count then: without a code the messages are lost, however complete the backup is.
    private func witlyFollowRecovery(_ recoveryState: SecureBackupRecoveryState) {
        guard !witlyIsLoggingOut else { return }
        witlyFollowCodeButtons()
        let hasNoCode = recoveryState == .disabled
        guard hasNoCode != witlyHasNoCode else { return }
        witlyHasNoCode = hasNoCode
        // The page without a connection asks by itself once it is back. And with a new code the log-out goes on, see `requestRecoveryKey`.
        guard state.mode != .offline, hasNoCode || state.mode == .noRecovery else { return }
        witlyAsk()
        state.witlyQuestionReturns += 1
    }
    
    /// WITLY SEAM (log-out question): a new code can only be made while the recovery is in order. A check asks the server, so it also works while
    /// only the app doesn't know the state, but not without a connection. With a recovery that isn't complete it could call the right code wrong.
    private var witlyCodeButtons: (check: Bool, new: Bool) {
        guard witlyFollowsRecovery else { return (true, true) }
        let recoveryState = secureBackupController.recoveryState.value
        return (recoveryState == .enabled || recoveryState == .unknown && witlyReachability == .reachable, recoveryState == .enabled)
    }
    
    /// WITLY SEAM (log-out question): the others move when one comes or goes, so they take no tap for a moment.
    private func witlyFollowCodeButtons() {
        let buttons = witlyCodeButtons
        guard buttons != (state.witlyOffersCodeCheck, state.witlyOffersNewCode) else { return }
        state.witlyOffersCodeCheck = buttons.check
        state.witlyOffersNewCode = buttons.new
        if state.mode == .saveRecoveryKey {
            state.witlyQuestionReturns += 1
        }
    }
    
    /// WITLY SEAM (log-out question): with nothing left to back up that is known at once, also offline, and the tap logs out.
    /// Until then the question stays. After a second the tap is over, or it would log out because the connection is back.
    private func witlyCheckBackupOffline() {
        state.witlyIsCheckingBackup = true
        witlyOfflineTapTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            witlyShowOffline()
        }
    }
    
    /// WITLY SEAM (log-out question): the backup isn't finished, and the page says so.
    private func witlyShowOffline() {
        guard witlyReachability != .reachable else { return witlyAskAgain() }
        witlyOfflineTapTask = nil
        keyUploadWaitingTask = nil
        witlyUnsentMessagesTask = nil
        state.witlyIsCheckingBackup = false
        updateMode(backupState: .waiting, reachability: witlyReachability)
    }
    
    /// WITLY SEAM (log-out question): whether a tap has to wait, as the one before it does. Not when nothing gets through.
    private var witlyIsBackingUp: Bool {
        switch state.mode {
        case .waitingToStart(hasStalled: false), .backupOngoing: keyUploadWaitingTask != nil
        default: false
        }
    }
    
    private func attemptLogout() {
        guard !witlyIsBackingUp, !state.witlyIsCheckingBackup else { return } // WITLY SEAM (log-out question)
        
        if case .saveRecoveryKey = state.mode {
            backupUploadStateSubject.send(.waiting) // WITLY SEAM (log-out question): not how the last try ended.
            witlyOfflineTapTask = nil
            if witlyReachability == .reachable {
                updateMode(backupState: backupUploadStateSubject.value, reachability: .reachable)
            } else {
                witlyCheckBackupOffline()
            }
            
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
                    // WITLY SEAM (log-out question): offline the page says why.
                    guard !state.witlyIsCheckingBackup else { return witlyShowOffline() }
                    keyUploadWaitingTask = nil
                    guard state.mode != .offline, witlyReachability == .reachable else { return }
                    state.bindings.alertInfo = .init(id: .backupUploadFailed)
                    return
                }
                
                witlyLogOut() // WITLY SEAM (log-out question)
            }
        } else {
            witlyLogOut() // WITLY SEAM (log-out question)
        }
    }
    
    /// WITLY SEAM (log-out question): the page stays as it is until it closes, or it could still say that the backup isn't finished.
    private func witlyLogOut() {
        witlyIsLoggingOut = true
        witlyOfflineTapTask = nil
        keyUploadStalledTask = nil
        actionsSubject.send(.logout)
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
            if state.bindings.alertInfo?.id == .backupUploadFailed {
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
