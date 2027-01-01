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
    private let witlyClock: any Clock<Duration>
    private let witlySlowTime: Duration
    @CancellableTask
    private var witlySlowTask: Task<Void, Never>?
    private var witlyReportCount = 0
    private var witlyWasSlow = false
    /// Until a backup runs.
    private var witlyHasNoBackup: Bool
    private var witlyBackupCancellable: AnyCancellable?
    /// The recovery turns incomplete once the SDK notices that the backup is gone. A new code still works then, as the phone has all other keys.
    private var witlyHadEveryKey = false
    /// A new code can fail after the server has made the backup, and then no other one starts it.
    private var witlyCanStartBackup = true
    /// Nobody could ask the server whether a new code starts the backup, so that is done once the connection is back. Until then the page stays
    /// as it is without one.
    private var witlyAsksAboutNewCode = false
    @CancellableTask
    private var witlyNewCodeTask: Task<Void, Never>?
    /// What the last sync left on the phone, which counts while the SDK can't say.
    private let witlyHasNoCodeOnPhone: Bool
    /// Cancel under a question doesn't end the wait for the backup. But then the page only asks once that is over.
    private var witlyAsksOnceFinished = false
    /// WITLY SEAM (new-code): what the user has read about the new recovery key before the last tap on "Log out".
    private var witlyReadNewCode: WitlyLogoutCheck.NewCode?
    
    private var actionsSubject: PassthroughSubject<SecureBackupLogoutConfirmationScreenViewModelAction, Never> = .init()
    var actions: AnyPublisher<SecureBackupLogoutConfirmationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, mode: SecureBackupLogoutConfirmationScreenViewMode,
         // WITLY SEAM (log-out question)
         witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never> = .init(.reachable),
         witlyHasOtherDevice: Bool = false, witlyFollowsRecovery: Bool = false, witlyHasNoCodeOnPhone: Bool = false,
         witlyClock: any Clock<Duration> = ContinuousClock(), witlySlowTime: Duration = .seconds(5)) {
        self.witlyNetwork = witlyNetwork
        self.witlyClock = witlyClock
        self.witlySlowTime = witlySlowTime
        witlyHasNoBackup = mode == .witlyNoBackup
        witlyHasNoCode = mode == .noRecovery
        self.witlyFollowsRecovery = witlyFollowsRecovery
        self.witlyHasNoCodeOnPhone = witlyHasNoCodeOnPhone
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
        witlyHadEveryKey = witlyHasNoBackup && witlyRecoveryState == .enabled
        witlyAsksAboutNewCode = witlyReachability != .reachable
        state.witlyOffersCodeCheck = witlyCodeButtons.check
        state.witlyOffersNewCode = witlyCodeButtons.new
        state.witlyIsConnected = witlyIsConnected
        state.witlyLosesAccount = witlyLosesAccount
        state.witlyNewCode = WitlyLogoutCheck.newCode(clientProxy) // WITLY SEAM (new-code)
        
        userSession.clientProxy.userProfilePublisher
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.userProfile, on: self)
            .store(in: &cancellables)
        
        backupUploadStateSubject
            .scan((count: 0, state: SecureBackupSteadyState.waiting)) { (count: $0.count + 1, state: $1) } // WITLY SEAM (log-out question)
            .combineLatest(homeserverReachabilityPublisher, witlyNetwork) // WITLY SEAM (log-out question)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] report, _, _ in
                guard let self, !witlyIsLoggingOut else { return } // WITLY SEAM (log-out question)
                let backupState = report.state
                let hasMoved = witlyHasMoved(report.count, backupState)
                let reachability = witlyReachability
                witlyAskAboutNewCode()
                witlyFollowCodeButtons()
                // WITLY SEAM (log-out question)
                if state.witlyIsCheckingBackup, reachability == .reachable {
                    return witlyAskAgain()
                }
                guard !state.mode.isInitial else { return }
                // WITLY SEAM (log-out question): a tap from offline, or from before it, doesn't count once the connection is back.
                let wasOffline = state.mode == .offline
                guard !wasOffline || reachability != .reachable else { return witlyAskAgain() }
                if reachability == .reachable {
                    guard hasMoved || state.mode != .witlySlowBackup else { return }
                    if hasMoved {
                        witlyBackupMoved()
                    }
                }
                updateMode(backupState: backupState, reachability: reachability)
                if !wasOffline, state.mode == .offline {
                    keyUploadWaitingTask = nil
                    witlySlowTask = nil
                    // WITLY SEAM (log-out question): only "Log out anyway" on that page logs out now, not what was tapped before it.
                    witlyUnsentMessagesTask = nil
                    state.bindings.alertInfo = nil
                }
            }
            .store(in: &cancellables)
        
        witlyFollowBackupAndRecovery() // WITLY SEAM (log-out question)
    }
    
    // MARK: - Public
    
    override func process(viewAction: SecureBackupLogoutConfirmationScreenViewAction) {
        MXLog.info("View model: received view action: \(viewAction)")
        
        switch viewAction {
        case .cancel:
            witlyStopWaiting() // WITLY SEAM (log-out question)
            actionsSubject.send(.cancel)
        case .witlyShowCode: // WITLY SEAM (new-code)
            witlyShowCode()
        case .checkRecoveryKey:
            requestRecoveryKey { .checkRecoveryKey($0) }
        case .generateRecoveryKey:
            witlyAskBeforeNewCode() // WITLY SEAM (new-code)
        case .logout:
            witlyAsksOnceFinished = false // WITLY SEAM (log-out question)
            witlyReadNewCode = state.witlySaysNewCode ?? witlyReadNewCode // WITLY SEAM (new-code)
            witlyAskAboutUnsentMessages()
        }
    }
    
    // MARK: - Private
    
    /// WITLY SEAM (log-out question): the page closes, and nothing may log out behind it.
    private func witlyStopWaiting() {
        keyUploadWaitingTask = nil
        witlyOfflineTapTask = nil
        witlySlowTask = nil
        witlyUnsentMessagesTask = nil
    }
    
    /// WITLY SEAM (new-code)
    private func witlyShowCode() {
        witlyStopWaiting()
        actionsSubject.send(.witlyShowCode)
    }
    
    /// WITLY SEAM (new-code): what a question over this page still has to say, as the page hasn't said it.
    private var witlyUnreadNewCode: WitlyLogoutCheck.NewCode? {
        let newCode = WitlyLogoutCheck.newCode(clientProxy)
        return newCode == witlyReadNewCode ? nil : newCode
    }
    
    /// WITLY SEAM (log-out question)
    private func witlyFollowBackupAndRecovery() {
        if witlyHasNoBackup {
            witlyFollowBackup()
        }
        guard witlyFollowsRecovery else { return }
        secureBackupController.recoveryState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.witlyFollowRecovery() }
            .store(in: &cancellables)
    }
    
    /// WITLY SEAM (new-code): the page that follows makes the code at once.
    private func witlyAskBeforeNewCode() {
        let isCodeCertain = WitlyRecoverySaveCheck(clientProxy: clientProxy).state != .notConfirmed
        guard let question = WitlyNewCodeQuestion(secureBackupController, isCodeCertain: isCodeCertain, isMadeWhenIncomplete: witlyHasNoBackup) else {
            return witlyMakeNewCode()
        }
        // The button says "Get a new code" in both looks.
        state.bindings.alertInfo = question.alert(id: .witlyNewCode, isChange: false) { [weak self] in self?.witlyMakeNewCode() }
    }
    
    private func witlyMakeNewCode() {
        // WITLY SEAM (log-out question)
        let startsBackup = witlyHasNoBackup
        requestRecoveryKey(witlyStartsBackup: startsBackup) { startsBackup ? .witlyStartBackup($0) : .generateRecoveryKey($0) }
    }
    
    /// WITLY SEAM (log-out question): for as long as the page says that there is none.
    private func witlyFollowBackup() {
        witlyBackupCancellable = secureBackupController.keyBackupState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard $0 == .enabled else { return }
                self?.witlyBackupStarted()
            }
    }
    
    /// Asks for the user to be taken through a recovery key screen, and carries on removing the device once they have finished it.
    private func requestRecoveryKey(witlyStartsBackup: Bool = false, action: (SecureBackupLogoutConfirmationScreenRecoveryKeyContinuation) -> SecureBackupLogoutConfirmationScreenViewModelAction) {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        actionsSubject.send(action(continuation))
        
        recoveryKeyTask = Task { [weak self] in
            for await _ in stream {
                // WITLY SEAM (log-out question): a new code that starts the backup doesn't log out.
                if witlyStartsBackup {
                    self?.witlyWaitForNewBackup()
                    continue
                }
                self?.witlyLosesUnsentMessages = true // WITLY SEAM (unsent-messages): that screen has asked already.
                self?.witlyHasNoCode = false // WITLY SEAM (log-out question)
                // The keys now have to be backed up before the device can go.
                self?.state.mode = .saveRecoveryKey
                self?.state.witlyNewCode = nil // WITLY SEAM (new-code)
                self?.attemptLogout()
            }
            guard !Task.isCancelled else { return }
            await self?.witlyCodePageClosed() // WITLY SEAM (log-out question)
        }
    }
    
    /// WITLY SEAM (log-out question): the check of the code can have shown that the backup is gone, and then this page has to say so. After a
    /// new code that failed it looks whether another one would start the backup.
    private func witlyCodePageClosed() async {
        guard !witlyIsLoggingOut, secureBackupController.keyBackupState.value == .unknown else { return }
        if state.mode == .saveRecoveryKey, !state.witlyIsCheckingBackup {
            await witlyBackupIsMissing(isAfterPage: true)
        } else if state.mode == .witlyNoBackup, witlyReachability == .reachable { // Or the button wouldn't come back with the connection.
            let canStartBackup = await WitlyLogoutCheck.newCodeStartsBackup(clientProxy)
            guard !Task.isCancelled, witlyHasNoBackup else { return }
            witlyCanStartBackup = canStartBackup
            witlyFollowCodeButtons()
        }
    }
    
    /// WITLY SEAM (unsent-messages): asks once. Without any, Element's page goes on as it is.
    private func witlyAskAboutUnsentMessages() {
        witlyUnsentMessagesTask = nil
        guard !witlyLosesUnsentMessages else { return attemptLogout() }
        
        witlyUnsentMessagesTask = Task { [weak self, clientProxy] in
            await WitlyLogoutCheck.settleNewCode(clientProxy) // WITLY SEAM (new-code): the connection can be back since the page opened.
            guard self?.witlyFollowNewCode() == true, !Task.isCancelled else { return }
            let unsent = await WitlyLogoutCheck.unsentMessages(clientProxy)
            guard let self, !Task.isCancelled else { return }
            guard unsent != nil || witlyUnreadNewCode != nil else { return attemptLogout() }
            state.bindings.alertInfo = witlyUnsentQuestion(unsent)
        }
    }
    
    /// WITLY SEAM (new-code): the server can have answered since the page opened. Then the page says what is so now, and only the next tap counts.
    /// - Returns: whether the tap goes on.
    private func witlyFollowNewCode() -> Bool {
        let newCode = WitlyLogoutCheck.newCode(clientProxy)
        let hadWords = state.witlySaysNewCode != nil
        state.witlyNewCode = newCode
        let isAnswered = hadWords && newCode == nil && state.mode == .saveRecoveryKey // The usual question says less.
        guard state.mode.witlyAsksFirst, newCode != witlyReadNewCode, !isAnswered, hadWords || newCode != nil else { return true }
        state.witlyQuestionReturns += 1
        return false
    }
    
    private func witlyUnsentQuestion(_ unsent: String?) -> AlertInfo<SecureBackupLogoutConfirmationScreenAlertType> {
        .witlyLogOut(id: .witlyUnsentMessages, newCode: witlyUnreadNewCode, unsent: unsent,
                     showCode: { [weak self] in self?.witlyShowCode() }, // WITLY SEAM (new-code)
                     cancel: { [weak self] in self?.witlyAsksOnceFinished = true }, // WITLY SEAM (log-out question)
                     logOut: { [weak self] in self?.witlyLogOutAnyway() })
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
        // Nothing logs out by itself there, so it just goes on.
        guard !state.witlyWaitsForNewBackup else { return witlyWaitForNewBackup() }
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
        witlySlowTask = nil
        witlyUnsentMessagesTask = nil
        state.witlyIsCheckingBackup = false
        state.witlyWaitsForNewBackup = false
        state.mode = if witlyHasNoBackup {
            .witlyNoBackup
        } else {
            witlyHasNoCode ? .noRecovery : .saveRecoveryKey
        }
        state.witlyNewCode = WitlyLogoutCheck.newCode(clientProxy) // WITLY SEAM (new-code)
        if state.mode != .saveRecoveryKey { // Or an answer to it would log out from this page at once.
            state.bindings.alertInfo = nil
        }
    }
    
    /// WITLY SEAM (log-out question): opened while nobody knew whether there is a recovery code, the page follows once that is known. A tap on
    /// the other question doesn't count then: without a code the messages are lost, however complete the backup is.
    private func witlyFollowRecovery() {
        guard !witlyIsLoggingOut else { return }
        witlyFollowCodeButtons()
        let hasNoCode = witlyRecoveryState == .disabled
        guard hasNoCode != witlyHasNoCode else { return }
        witlyHasNoCode = hasNoCode
        // The page without a connection asks by itself once it is back. And with a new code the log-out goes on, see `requestRecoveryKey`.
        // Without a backup it says what is lost in any case.
        guard !witlyHasNoBackup, state.mode != .offline, hasNoCode || state.mode == .noRecovery else { return }
        witlyAsk()
        state.witlyQuestionReturns += 1
    }
    
    /// WITLY SEAM (log-out question): both need the server. A new code can only be made while the recovery is in order. A check also works while
    /// only the app doesn't know the state. Without a connection, and with a recovery that isn't complete, it could call the right code wrong.
    private var witlyCodeButtons: (check: Bool, new: Bool) {
        guard witlyIsConnected else { return (false, false) }
        let recoveryState = witlyFollowsRecovery ? secureBackupController.recoveryState.value : .enabled
        guard !witlyHasNoBackup else {
            let hasEveryKey = witlyHadEveryKey || secureBackupController.witlyIsBackupLost == true
            return (false, witlyCanStartBackup && ([.enabled, .disabled].contains(recoveryState) || recoveryState == .incomplete && hasEveryKey))
        }
        return ([.enabled, .unknown].contains(recoveryState), [.enabled, .disabled].contains(recoveryState))
    }
    
    /// WITLY SEAM (log-out question): without a code and another device nothing can confirm a new sign-in. Only when both are sure.
    private var witlyLosesAccount: Bool {
        witlyRecoveryState == .disabled && !state.witlyMayHaveOtherDevice
    }
    
    private var witlyRecoveryState: SecureBackupRecoveryState {
        guard witlyFollowsRecovery else { return .enabled }
        let recoveryState = secureBackupController.recoveryState.value
        return recoveryState == .unknown && witlyHasNoCodeOnPhone ? .disabled : recoveryState
    }
    
    private var witlyIsConnected: Bool {
        witlyReachability == .reachable && !(witlyHasNoBackup && witlyAsksAboutNewCode)
    }
    
    /// WITLY SEAM (log-out question): the page that says that no backup runs can have been opened without a connection.
    private func witlyAskAboutNewCode() {
        guard witlyHasNoBackup else { return }
        guard witlyReachability == .reachable else {
            witlyNewCodeTask = nil
            witlyAsksAboutNewCode = true
            return
        }
        guard witlyAsksAboutNewCode, witlyNewCodeTask == nil else { return }
        witlyNewCodeTask = Task { [weak self, clientProxy] in
            let canStartBackup = await WitlyLogoutCheck.newCodeStartsBackup(clientProxy)
            guard let self, !Task.isCancelled else { return }
            witlyNewCodeTask = nil
            witlyAsksAboutNewCode = false
            guard !witlyIsLoggingOut, witlyHasNoBackup else { return }
            witlyCanStartBackup = canStartBackup
            witlyFollowCodeButtons()
        }
    }
    
    /// WITLY SEAM (log-out question): the others move when one comes or goes, so they take no tap for a moment.
    private func witlyFollowCodeButtons() {
        let buttons = witlyCodeButtons
        let isConnected = witlyIsConnected
        // Without a code the page follows by itself once there is one, see `witlyFollowRecovery`.
        let saysWhatIsLost = state.mode == .witlyNoBackup || state.mode == .noRecovery && witlyLosesAccount
        let hasOtherWords = saysWhatIsLost && (isConnected, witlyLosesAccount) != (state.witlyIsConnected, state.witlyLosesAccount)
        state.witlyIsConnected = isConnected
        state.witlyLosesAccount = witlyLosesAccount
        guard hasOtherWords || buttons != (state.witlyOffersCodeCheck, state.witlyOffersNewCode) else { return }
        state.witlyOffersCodeCheck = buttons.check
        state.witlyOffersNewCode = buttons.new
        if state.mode == .saveRecoveryKey || saysWhatIsLost {
            state.witlyQuestionReturns += 1
        }
    }
    
    /// WITLY SEAM (log-out question): whether the backup got on since the last call. The connection changes without that too, and the SDK also
    /// reports that it waits.
    private func witlyHasMoved(_ reportCount: Int, _ backupState: SecureBackupSteadyState) -> Bool {
        defer { witlyReportCount = reportCount }
        guard reportCount != witlyReportCount else { return false }
        return switch backupState {
        case .uploading, .done: true
        case .waiting, .error: false
        }
    }
    
    /// WITLY SEAM (log-out question): the page shows the progress again. What was tapped on the one that warned doesn't count there.
    private func witlyBackupMoved() {
        guard keyUploadWaitingTask != nil else { return }
        witlyWatchBackup()
        guard state.mode == .witlySlowBackup else { return }
        witlyUnsentMessagesTask = nil
        state.bindings.alertInfo = nil
        state.witlyQuestionReturns += 1
    }
    
    /// WITLY SEAM (log-out question): after some time in which nothing got through the page says so. That begins anew with each step of the backup.
    private func witlyWatchBackup() {
        witlySlowTask = Task { [weak self, witlyClock, witlySlowTime] in
            try? await witlyClock.sleep(for: witlySlowTime)
            guard let self, !Task.isCancelled, witlyIsBackingUp else { return }
            witlyShowSlow()
        }
    }
    
    /// WITLY SEAM (log-out question): only while there is a backup that can carry on, as the page says that it does. The wait goes on behind it.
    private func witlyShowSlow() {
        guard !witlyIsLoggingOut, witlyReachability == .reachable, WitlyLogoutCheck.isBackupWorking(clientProxy) else { return }
        witlySlowTask = nil
        keyUploadStalledTask = nil
        witlyUnsentMessagesTask = nil
        state.bindings.alertInfo = nil
        state.mode = .witlySlowBackup
        witlyWasSlow = true
    }
    
    /// WITLY SEAM (log-out question): a new code was saved on the page that says that no backup runs. Then the page shows how the new backup gets
    /// on, and asks once it is finished. It never logs out by itself.
    private func witlyWaitForNewBackup() {
        witlyHasNoBackup = false
        witlyHasNoCode = false
        witlyAsk()
        state.witlyWaitsForNewBackup = true
        attemptLogout()
    }
    
    /// WITLY SEAM (log-out question): the page no longer says that there is none.
    private func witlyBackupStarted() {
        guard witlyHasNoBackup else { return }
        witlyHasNoBackup = false
        witlyBackupCancellable = nil
        witlyHasNoCode = secureBackupController.recoveryState.value == .disabled
        guard state.mode == .witlyNoBackup else { return }
        (state.witlyOffersCodeCheck, state.witlyOffersNewCode) = witlyCodeButtons
        witlyAsk()
        state.bindings.alertInfo = nil
        state.witlyQuestionReturns += 1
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
        witlySlowTask = nil
        witlyUnsentMessagesTask = nil
        state.bindings.alertInfo = nil
        state.witlyIsCheckingBackup = false
        updateMode(backupState: .waiting, reachability: witlyReachability)
    }
    
    /// WITLY SEAM (log-out question): whether a tap has to wait, as the one before it does. When nothing gets through the page changes.
    private var witlyIsBackingUp: Bool {
        state.mode.witlyIsWaiting && keyUploadWaitingTask != nil
    }
    
    private func attemptLogout() {
        guard !witlyIsBackingUp, !state.witlyIsCheckingBackup else { return } // WITLY SEAM (log-out question)
        
        if case .saveRecoveryKey = state.mode {
            witlyAsksOnceFinished = false // WITLY SEAM (log-out question)
            backupUploadStateSubject.send(.waiting) // WITLY SEAM (log-out question): not how the last try ended.
            witlyOfflineTapTask = nil
            if witlyReachability == .reachable {
                updateMode(backupState: backupUploadStateSubject.value, reachability: .reachable)
                witlyWatchBackup()
            } else {
                witlyCheckBackupOffline()
            }
            
            witlyWasSlow = false
            // WITLY SEAM (log-out question): it can take long, so it doesn't keep the page.
            keyUploadWaitingTask = Task { [weak self, secureBackupController, backupUploadStateSubject, witlyClock, witlySlowTime] in
                var result = await secureBackupController.waitForKeyBackupUpload(uploadStateSubject: backupUploadStateSubject)
                
                guard !Task.isCancelled else { return }
                
                if case .failure = result {
                    // Retry the upload first, conditions might have changed.
                    result = await secureBackupController.waitForKeyBackupUpload(uploadStateSubject: backupUploadStateSubject)
                }
                
                guard !Task.isCancelled else { return }
                
                // WITLY SEAM (log-out question)
                while !Task.isCancelled, case .failure = result, self?.witlyTriesAgain() == true {
                    try? await witlyClock.sleep(for: witlySlowTime)
                    guard !Task.isCancelled else { return }
                    result = await secureBackupController.waitForKeyBackupUpload(uploadStateSubject: backupUploadStateSubject)
                }
                
                // WITLY SEAM (log-out question): "Log out anyway" can have been tapped since then.
                guard !Task.isCancelled, let self, !witlyIsLoggingOut else { return }
                guard case .success = result else {
                    MXLog.error("Aborting logout due to failure waiting for backup upload.")
                    await witlyBackupFailed() // WITLY SEAM (log-out question)
                    return
                }
                
                await witlyBackupFinished() // WITLY SEAM (log-out question)
            }
        } else {
            witlyLogOut() // WITLY SEAM (log-out question)
        }
    }
    
    /// WITLY SEAM (log-out question): after a failure the page says that the backup isn't finished, and it is tried again for as long as there is one.
    private func witlyTriesAgain() -> Bool {
        guard !witlyIsLoggingOut, !state.witlyIsCheckingBackup, state.mode != .offline, witlyReachability == .reachable,
              WitlyLogoutCheck.isBackupWorking(clientProxy) else { return false }
        guard state.mode != .witlySlowBackup else { return true }
        let isFirst = !witlyWasSlow
        witlyShowSlow()
        if isFirst {
            state.bindings.alertInfo = .init(id: .backupUploadFailed)
        }
        return true
    }
    
    /// WITLY SEAM (log-out question): the phone has nothing left to back up. That says nothing about the server, which can have lost the backup.
    private func witlyBackupFinished() async {
        witlySlowTask = nil
        guard !state.witlyWaitsForNewBackup, !witlyAsksOnceFinished else { return witlyAskOnceFinished() }
        
        // Without a connection nobody can tell. The app can take the server for reachable then.
        let isOnServer = witlyReachability == .reachable ? await WitlyLogoutCheck.isBackupOnServer(clientProxy) : nil
        guard !Task.isCancelled, !witlyIsLoggingOut else { return }
        switch isOnServer {
        case true?: break
        case false?: return await witlyBackupIsMissing()
        case nil: return await witlyWarn(.unknownBackup)
        }
        
        guard !witlyAsksOnceFinished else { return witlyAskOnceFinished() }
        guard witlyWasSlow || state.bindings.alertInfo?.id == .witlyUnsentMessages else { return witlyLogOut() }
        // The page no longer says that it isn't finished. By now there can be new unsent messages, or a question about them is open.
        keyUploadWaitingTask = nil
        state.mode = .backupOngoing(progress: 1)
        guard !witlyLosesUnsentMessages else { return witlyLogOut() }
        witlyUnsentMessagesTask = Task { [weak self, clientProxy] in
            let unsent = await WitlyLogoutCheck.unsentMessages(clientProxy)
            guard let self, !Task.isCancelled else { return }
            guard unsent != nil || witlyUnreadNewCode != nil else {
                guard !witlyAsksOnceFinished else { return witlyAskOnceFinished() } // Cancel was tapped meanwhile.
                state.bindings.alertInfo = nil
                return witlyLogOut()
            }
            // Over the first question, so that Cancel leaves no page that waits for something.
            witlyAsk()
            state.witlyQuestionReturns += 1
            guard let unsent else { // WITLY SEAM (new-code): the page says it by itself.
                state.bindings.alertInfo = nil
                return
            }
            witlyShow(witlyUnsentQuestion(unsent))
        }
    }
    
    /// WITLY SEAM (log-out question): nothing logs out by itself there.
    private func witlyAskOnceFinished() {
        witlyAsk()
        state.bindings.alertInfo = nil
        state.witlyQuestionReturns += 1
    }
    
    /// WITLY SEAM (log-out question): offline the page says why.
    private func witlyBackupFailed() async {
        guard !state.witlyIsCheckingBackup else { return witlyShowOffline() }
        guard state.mode != .offline, witlyReachability == .reachable else {
            keyUploadWaitingTask = nil
            return
        }
        guard secureBackupController.keyBackupState.value == .unknown else { return await witlyWarn(.unknownBackup) }
        await witlyBackupIsMissing()
    }
    
    /// WITLY SEAM (log-out question): the homeserver has no backup any more, so there is nothing to wait for. The page says so and offers a new
    /// code where one starts a backup. Elsewhere the question before the log-out says what can be lost.
    /// - Parameter isAfterPage: Whether another page has just closed over this one.
    private func witlyBackupIsMissing(isAfterPage: Bool = false) async {
        witlySlowTask = nil
        let newCodeStartsBackup = await WitlyLogoutCheck.newCodeStartsBackup(clientProxy)
        guard !Task.isCancelled, !witlyIsLoggingOut else { return }
        guard newCodeStartsBackup else { return await witlyWarn(.noBackup, isAfterPage: isAfterPage) }
        witlyHasNoBackup = true
        witlyHadEveryKey = witlyRecoveryState == .enabled
        witlyCanStartBackup = true
        witlyAsksAboutNewCode = witlyReachability != .reachable
        (state.witlyOffersCodeCheck, state.witlyOffersNewCode) = witlyCodeButtons
        witlyAsk()
        state.witlyQuestionReturns += 1
        witlyFollowBackup()
    }
    
    /// WITLY SEAM (log-out question): over the first question, and only its "Log out anyway" logs out. So it also names messages that were
    /// never sent, unless the user has said yes to losing them.
    private func witlyWarn(_ words: WitlyLogoutCheck.Words, isAfterPage: Bool = false) async {
        let unsent = witlyLosesUnsentMessages ? nil : await WitlyLogoutCheck.unsentMessages(clientProxy)
        guard !Task.isCancelled, !witlyIsLoggingOut else { return }
        witlyAsk()
        state.witlyQuestionReturns += 1
        witlyShow(.witlyLogOut(id: .witlyNoBackup, words: words, newCode: witlyUnreadNewCode, unsent: unsent,
                               showCode: { [weak self] in self?.witlyShowCode() },
                               logOut: { [weak self] in self?.witlyLogOut() }), isAfterPage: isAfterPage)
    }
    
    /// WITLY SEAM (log-out question): SwiftUI can swallow an alert that comes at once after another one.
    private func witlyShow(_ alert: AlertInfo<SecureBackupLogoutConfirmationScreenAlertType>, isAfterPage: Bool = false) {
        guard isAfterPage || state.bindings.alertInfo != nil else {
            state.bindings.alertInfo = alert
            return
        }
        state.bindings.alertInfo = nil
        witlyUnsentMessagesTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !Task.isCancelled else { return }
            state.bindings.alertInfo = alert
        }
    }
    
    /// WITLY SEAM (log-out question): the page stays as it is until it closes, or it could still say that the backup isn't finished.
    private func witlyLogOut() {
        witlyIsLoggingOut = true
        witlyOfflineTapTask = nil
        witlySlowTask = nil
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
