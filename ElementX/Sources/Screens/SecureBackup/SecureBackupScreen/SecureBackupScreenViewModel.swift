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
    private var secureBackupController: SecureBackupControllerProtocol
    private let userIndicatorController: UserIndicatorControllerProtocol
    
    // WITLY SEAM (new-code)
    private let witlyIsCodeCertain: () -> Bool
    private let witlyIsRedesigned: Bool
    // WITLY SEAM (lost-backup)
    private let witlyAskAgainTime: Duration
    private let witlyAnswerTime: Duration
    private let witlyIsOnlyDevice: () async -> Bool
    @CancellableTask private var witlyChecking: Task<Void, Never>?
    private var witlyWasOffline = false
    private var witlyTimesOffline = 0
    private var witlyIsAnswered = false
    
    private var actionsSubject: PassthroughSubject<SecureBackupScreenViewModelAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(secureBackupController: SecureBackupControllerProtocol,
         userIndicatorController: UserIndicatorControllerProtocol,
         chatBackupDetailsURL: URL,
         witlyIsRedesigned: Bool = WitlyRedesign.showsBoard,
         witlyAskAgainTime: Duration = .seconds(5),
         witlyAnswerTime: Duration = .seconds(8),
         witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never> = .init(.reachable),
         witlyServer: CurrentValuePublisher<HomeserverReachability, Never> = .init(.reachable),
         witlyIsCodeCertain: @escaping () -> Bool = { true },
         witlyIsOnlyDevice: @escaping () async -> Bool = { false }) {
        self.secureBackupController = secureBackupController
        self.userIndicatorController = userIndicatorController
        self.witlyIsCodeCertain = witlyIsCodeCertain
        self.witlyIsRedesigned = witlyIsRedesigned
        self.witlyAskAgainTime = witlyAskAgainTime
        self.witlyAnswerTime = witlyAnswerTime
        self.witlyIsOnlyDevice = witlyIsOnlyDevice
        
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
        // WITLY SEAM (lost-backup)
        state.witlyIsAskingServer = true
        state.witlyHasNoAnswer = witlyHasNoAnswer
        state.witlyNeedsAnswer = secureBackupController.witlyHasBackupOnServer == nil || secureBackupController.witlyIsAnswerOld == true
        witlyCheckBackup()
        
        // The SDK can say how the recovery is before the server has said anything about the backup.
        secureBackupController.recoveryState
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, state.witlyNeedsAnswer else { return }
                witlyCheckBackup()
            }
            .store(in: &cancellables)
        
        // Without any network the app doesn't try the server, which then still counts as reachable. Suspended isn't offline.
        witlyNetwork.map { $0 == .reachable }.removeDuplicates()
            .merge(with: witlyServer.filter { $0 != .suspended }.map { $0 == .reachable }.removeDuplicates())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.witlyFollowConnection(isConnected: $0) }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupScreenViewAction) {
        switch viewAction {
        case .recoveryKey:
            witlyManageRecoveryKey() // WITLY SEAM (new-code)
        case .witlyEnterCode: // WITLY SEAM (lost-backup)
            actionsSubject.send(.witlyEnterRecoveryKey)
        case .witlyCheckBackup: // WITLY SEAM (lost-backup)
            guard !state.witlyIsTryingAgain else { return }
            state.witlyIsTryingAgain = true
            witlyCheckBackup()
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
        let wasUnused = state.witlyLostBackup == .unused
        state.witlyLostBackup = .init(secureBackupController, isCodeCertain: witlyIsCodeCertain(), includesUnused: true)
        if state.witlyLostBackup == .unused, !wasUnused {
            Task { [weak self, witlyIsOnlyDevice] in
                let isOnlyDevice = await witlyIsOnlyDevice()
                self?.state.witlyIsOnlyDevice = isOnlyDevice
            }
        }
        state.witlyUnclearCode = secureBackupController.witlyUnclearCode
        state.witlyHasNoAnswer = witlyHasNoAnswer
        if state.witlyCanNotCheckBackup || state.witlyIsBackupUnproven, witlyChecking == nil {
            witlyCheckBackup()
        }
    }
    
    /// WITLY SEAM (lost-backup): the backup can have gone meanwhile, so what the server said before doesn't count any more once the connection is back.
    private func witlyFollowConnection(isConnected: Bool) {
        guard isConnected else {
            witlyWasOffline = true
            witlyTimesOffline += 1
            return
        }
        guard witlyWasOffline else { return }
        if !state.witlyCanNotCheckBackup {
            state.witlyIsAskingServer = true
        }
        secureBackupController.witlyIsAnswerOld = true
        state.witlyNeedsAnswer = true
        witlyCheckBackup()
    }
    
    /// WITLY SEAM (lost-backup): an answer from before the connection was gone doesn't count.
    private func witlyHasAnswer(timesOffline: Int) {
        guard timesOffline == witlyTimesOffline else { return }
        witlyWasOffline = false
        witlyIsAnswered = true
        state.keyBackupState = secureBackupController.keyBackupState.value // First, or a backup that is gone would show as on for a moment.
        secureBackupController.witlyIsAnswerOld = false
        state.witlyNeedsAnswer = false
        witlyFollowBackup()
    }
    
    /// WITLY SEAM (lost-backup)
    private var witlyHasNoAnswer: Bool {
        switch secureBackupController.witlyHasBackupOnServer {
        case true: false
        case false: secureBackupController.witlyIsBackupLost == nil
        case nil: true
        }
    }
    
    /// WITLY SEAM (lost-backup): until the server has answered, each time after a longer pause, as the app may not notice that the connection is back.
    /// It only reads.
    private func witlyCheckBackup() {
        witlyIsAnswered = false
        witlyChecking = Task { [weak self, witlyAskAgainTime] in
            var time = witlyAskAgainTime
            while await self?.witlyAskServer() == false {
                try? await Task.sleep(for: time)
                time = min(time * 2, .seconds(60))
            }
        }
    }
    
    /// - Returns: false if the page still can't say anything.
    private func witlyAskServer() async -> Bool {
        guard !Task.isCancelled else { return true }
        // Without a connection the answer can come at once, and then nobody would see that the tap did something.
        let pause = state.witlyIsTryingAgain ? Task { try? await Task.sleep(for: .milliseconds(500)) } : nil
        // And with a bad one the SDK can go on trying for long. What it hears later still counts.
        let ask = ExpiringTaskRunner { @MainActor [weak self, witlyTimesOffline] in
            guard await self?.secureBackupController.witlyIsBackupOnServer() != nil else { return }
            self?.witlyHasAnswer(timesOffline: witlyTimesOffline)
        }
        _ = try? await ask.run(timeout: witlyAnswerTime)
        // Why there is none is another question to the server.
        for _ in 0..<50 where secureBackupController.witlyHasBackupOnServer == false && witlyHasNoAnswer
            && [.enabled, .unknown].contains(secureBackupController.recoveryState.value) && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
        await pause?.value
        guard !Task.isCancelled else { return true } // Another one has begun.
        if !witlyIsAnswered { // Then an older answer doesn't count either, as the backup can have gone since.
            secureBackupController.witlyIsAnswerOld = true
            state.witlyNeedsAnswer = true
        }
        (state.witlyIsAskingServer, state.witlyIsTryingAgain) = (false, false)
        witlyFollowBackup()
        guard state.witlyCanNotCheckBackup || state.witlyIsBackupUnproven else {
            witlyChecking = nil
            return true
        }
        return false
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
