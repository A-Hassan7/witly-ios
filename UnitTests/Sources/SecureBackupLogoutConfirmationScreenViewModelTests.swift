//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Testing

@MainActor
struct SecureBackupLogoutConfirmationScreenViewModelTests {
    private var viewModel: SecureBackupLogoutConfirmationScreenViewModel
    private var context: SecureBackupLogoutConfirmationScreenViewModel.Context {
        viewModel.context
    }
    
    private var clientProxy: ClientProxyMock
    private var secureBackupController: SecureBackupControllerMock
    private var reachabilitySubject: CurrentValueSubject<HomeserverReachability, Never>
    
    init() {
        secureBackupController = SecureBackupControllerMock()
        // WITLY SEAM (log-out question): after a failure the page asks whether there still is a backup, and which code counts.
        secureBackupController.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled).asCurrentValuePublisher()
        secureBackupController.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled).asCurrentValuePublisher()
        secureBackupController.witlyIsBackupOnServerReturnValue = true
        
        reachabilitySubject = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
        
        clientProxy = ClientProxyMock(.init())
        clientProxy.secureBackupController = secureBackupController
        clientProxy.homeserverReachabilityPublisher = reachabilitySubject.asCurrentValuePublisher()
        
        viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                  mode: .saveRecoveryKey)
    }
    
    @Test("The screen starts in the mode it was created with, showing the user's profile")
    func initialState() {
        #expect(context.viewState.mode == .saveRecoveryKey)
        #expect(context.viewState.userProfile == clientProxy.userProfilePublisher.value)
    }
    
    @Test("The screen starts in the right mode based on the user's recovery options",
          arguments: [(true, SecureBackupRecoveryState.enabled, SecureBackupLogoutConfirmationScreenViewMode.confirmationOnly),
                      (true, .disabled, .confirmationOnly),
                      (false, .enabled, .saveRecoveryKey),
                      (false, .incomplete, .noRecovery),
                      (false, .disabled, .noRecovery)])
    func modeFromRecoveryOptions(hasOtherVerifiedDevice: Bool,
                                 recoveryState: SecureBackupRecoveryState,
                                 expectedMode: SecureBackupLogoutConfirmationScreenViewMode) {
        let mode = SecureBackupLogoutConfirmationScreenViewMode(hasOtherVerifiedDevice: hasOtherVerifiedDevice,
                                                                recoveryState: recoveryState)
        #expect(mode == expectedMode)
    }
    
    /// WITLY SEAM (own-devices)
    @Test(arguments: [true, false])
    func onlyAnAnswerMakesThisTheOnlyDevice(isGuess: Bool) {
        let client = ClientProxyMock(.init(userID: "@guess:example.com", deviceID: "instguess"))
        client.secureBackupController = secureBackupController
        client.homeserverReachabilityPublisher = reachabilitySubject.asCurrentValuePublisher()
        WitlyOwnDevices.setIsGuess(isGuess, userID: "@guess:example.com", deviceID: "instguess")
        defer { WitlyOwnDevices.setIsGuess(false, userID: "@guess:example.com", deviceID: "instguess") }
        
        let state = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: client)), mode: .saveRecoveryKey).context.viewState
        
        #expect(state.title == L10n.screenSignoutSaveRecoveryKeyTitle)
        #expect(state.subtitle == (isGuess ? L10n.screenSignoutOtherVerifiedDeviceDialogContent : L10n.screenSignoutSaveRecoveryKeySubtitle))
    }
    
    /// WITLY SEAM (own-devices)
    @Test
    func aBackupThatIsGoneStopsTheLogoutOnce() async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        let alert = deferFulfillment(context.observe(\.alertInfo)) { $0?.id == .backupUploadFailed }
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        context.send(viewAction: .logout)
        try await alert.fulfill()
        try await noLogout.fulfill()
        
        // The user can still decide to go on.
        let logout = deferFulfillment(viewModel.actions) { _ in true }
        context.send(viewAction: .logout)
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Offline the page says why it doesn't log out, without an error on top, and a second tap still does")
    func offlineFromTheStart() async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        reachabilitySubject.send(.unreachable)
        
        let noAlert = deferFailure(context.observe(\.alertInfo), timeout: .seconds(1)) { $0 != nil }
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        context.send(viewAction: .logout)
        try await noAlert.fulfill()
        try await noLogout.fulfill()
        #expect(context.viewState.mode == .offline)
        // It has tried twice, as before.
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 2)
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.send(viewAction: .logout)
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Only the page without a connection has our own title and text")
    func wordsWithoutAConnection() {
        var state = context.viewState
        for mode in [SecureBackupLogoutConfirmationScreenViewMode.waitingToStart(hasStalled: false), .waitingToStart(hasStalled: true), .backupOngoing(progress: 0.5)] {
            state.mode = mode
            #expect(state.title == L10n.screenSignoutKeyBackupOngoingTitle)
            #expect(state.subtitle == L10n.screenSignoutKeyBackupOngoingSubtitle)
        }
        state.mode = .offline
        #expect(state.title == UntranslatedL10n.screenWitlyLogoutOfflineTitle)
        #expect(state.subtitle == UntranslatedL10n.screenWitlyLogoutOfflineMessage)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("The error goes once the app knows that it is offline")
    func offlineAfterTheError() async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        let alert = deferFulfillment(context.observe(\.alertInfo)) { $0?.id == .backupUploadFailed }
        context.send(viewAction: .logout)
        try await alert.fulfill()
        
        let offline = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .offline }
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        reachabilitySubject.send(.unreachable)
        try await offline.fulfill()
        #expect(context.alertInfo == nil)
        try await noLogout.fulfill()
    }
    
    /// WITLY SEAM (log-out question): the server still counts as reachable when the app was opened without a connection.
    @Test("Back online the page asks again and backs up at once, and the next tap logs out once its own backup is done", arguments: [true, false])
    func backOnline(isNetwork: Bool) async throws {
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(isNetwork ? .unreachable : .reachable)
        reachabilitySubject.send(isNetwork ? .reachable : .unreachable)
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: .saveRecoveryKey, witlyNetwork: network.asCurrentValuePublisher())
        let context = viewModel.context
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        context.send(viewAction: .logout)
        try await waitUntil { context.viewState.mode == .offline }
        #expect(context.viewState.mode == .offline)
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 2)
        // Until that one has failed too.
        try await deferFailure(viewModel.actions, timeout: .milliseconds(500)) { _ in true }.fulfill()
        
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .success(())
        let asks = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .saveRecoveryKey }
        let notByItself = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        network.send(.reachable)
        reachabilitySubject.send(.reachable)
        try await asks.fulfill()
        try await notByItself.fulfill()
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 3)
        
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        let waits = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .waitingToStart(hasStalled: false) }
        let notYet = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        context.send(viewAction: .logout)
        try await waits.fulfill()
        // One more tap while it waits changes nothing.
        context.send(viewAction: .logout)
        try await notYet.fulfill()
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 4)
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        backupIsDone.finish()
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("A tap from offline, or from before it, doesn't log out once the connection is back", arguments: [true, false])
    func aTapFromOfflineDoesNotCountLater(isOfflineFromTheStart: Bool) async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        if isOfflineFromTheStart {
            reachabilitySubject.send(.unreachable)
        }
        context.send(viewAction: .logout)
        try await waitUntil { secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        reachabilitySubject.send(.unreachable)
        try await waitUntil { context.viewState.mode == .offline }
        
        let asks = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .saveRecoveryKey }
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        reachabilitySubject.send(.reachable)
        try await asks.fulfill()
        backupIsDone.finish()
        try await noLogout.fulfill()
    }
    
    /// WITLY SEAM (log-out question): the backup can get through a moment before the app knows that the connection is back.
    @Test("A tap from offline is over after a moment, also while the page still says so")
    func aTapFromOfflineEnds() async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        reachabilitySubject.send(.unreachable)
        let notYet = deferFailure(viewModel.actions, timeout: .seconds(2)) { _ in true }
        context.send(viewAction: .logout)
        try await waitUntil { context.viewState.witlyIsCheckingBackup }
        #expect(context.viewState.witlyIsCheckingBackup)
        #expect(context.viewState.mode == .saveRecoveryKey)
        try await notYet.fulfill()
        #expect(context.viewState.mode == .offline)
        #expect(!context.viewState.witlyIsCheckingBackup)
        
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        backupIsDone.finish()
        try await noLogout.fulfill()
        #expect(context.viewState.mode == .offline)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Offline with nothing left to back up the page asks first, as nobody can tell whether the server still has the backup")
    func offlineWithEverythingBackedUp() async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .success(())
        reachabilitySubject.send(.unreachable)
        let notYet = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        context.send(viewAction: .logout)
        try await waitUntil { context.alertInfo?.id == .witlyNoBackup }
        try await notYet.fulfill()
        #expect(context.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(context.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
        #expect(!secureBackupController.witlyIsBackupOnServerCalled)
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.alertInfo?.primaryButton.action?()
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Offline the question stays and is busy until it is clear that nothing is left to back up, and nothing says that the backup isn't finished")
    func offlineNothingIsSaidBeforeTheLogout() async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        reachabilitySubject.send(.unreachable)
        // Longer than the page waits, as the log-out itself takes a while too.
        let neverOffline = deferFailure(context.observe(\.viewState.mode), timeout: .seconds(2)) { $0 != .saveRecoveryKey }
        context.send(viewAction: .logout)
        try await waitUntil { secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        #expect(context.viewState.witlyIsCheckingBackup)
        
        backupIsDone.finish()
        try await waitUntil { context.alertInfo?.id == .witlyNoBackup }
        #expect(!context.viewState.witlyIsCheckingBackup)
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.alertInfo?.primaryButton.action?()
        try await logout.fulfill()
        try await neverOffline.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("When the connection is back before that is clear, the page asks again and that tap doesn't log out")
    func backOnlineWhileItIsBusy() async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        reachabilitySubject.send(.unreachable)
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(2)) { _ in true }
        let noOtherPage = deferFailure(context.observe(\.viewState.mode), timeout: .seconds(2)) { $0 != .saveRecoveryKey }
        context.send(viewAction: .logout)
        try await waitUntil { context.viewState.witlyIsCheckingBackup }
        #expect(context.viewState.witlyIsCheckingBackup)
        
        reachabilitySubject.send(.reachable)
        try await waitUntil { !context.viewState.witlyIsCheckingBackup }
        #expect(!context.viewState.witlyIsCheckingBackup)
        backupIsDone.finish()
        try await noLogout.fulfill()
        try await noOtherPage.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("A tap that still looks for unsent messages doesn't log out on the page without a connection", arguments: [true, false])
    func aTapStillLookingForUnsentMessages(isOfflineFromTheStart: Bool) async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        defer { backupIsDone.finish() }
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .failure(.failedUploadingForBackup)
        }
        if isOfflineFromTheStart {
            reachabilitySubject.send(.unreachable)
        }
        context.send(viewAction: .logout)
        try await waitUntil { secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        
        let (look, lookIsOver) = AsyncStream<Void>.makeStream()
        clientProxy.witlyUnsentMessageCountClosure = {
            for await _ in look { }
            return 0
        }
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(2)) { _ in true }
        context.send(viewAction: .logout)
        try await waitUntil { clientProxy.witlyUnsentMessageCountCallsCount == 2 }
        reachabilitySubject.send(.unreachable)
        try await waitUntil { context.viewState.mode == .offline }
        lookIsOver.finish()
        try await noLogout.fulfill()
        #expect(context.viewState.mode == .offline)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("The question about unsent messages from before closes when the page says that Witly can't connect")
    func theQuestionFromBeforeCloses() async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        defer { backupIsDone.finish() }
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .failure(.failedUploadingForBackup)
        }
        context.send(viewAction: .logout)
        try await waitUntil { secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        clientProxy.witlyUnsentMessageCountReturnValue = 2
        context.send(viewAction: .logout)
        try await waitUntil { context.alertInfo?.id == .witlyUnsentMessages }
        
        reachabilitySubject.send(.unreachable)
        try await waitUntil { context.viewState.mode == .offline }
        #expect(context.alertInfo == nil)
        
        // There it is asked again.
        context.send(viewAction: .logout)
        try await waitUntil { context.alertInfo?.id == .witlyUnsentMessages }
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Once the log-out is sent the page stays as it is, whatever the connection does", arguments: [true, false])
    func nothingChangesAfterTheLogout(isOffline: Bool) async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .success(())
        reachabilitySubject.send(isOffline ? .unreachable : .reachable)
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.send(viewAction: .logout)
        if isOffline {
            try await waitUntil { context.alertInfo?.id == .witlyNoBackup }
            context.alertInfo?.primaryButton.action?()
        }
        try await logout.fulfill()
        let mode = context.viewState.mode
        #expect(mode == (isOffline ? .saveRecoveryKey : .waitingToStart(hasStalled: false)))
        
        // Longer than the two seconds after which the page asks to check the connection.
        let noChange = deferFailure(context.observe(\.viewState.mode), timeout: .milliseconds(2500)) { $0 != mode }
        reachabilitySubject.send(isOffline ? .reachable : .unreachable)
        try await noChange.fulfill()
        #expect(!context.viewState.witlyIsCheckingBackup)
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("When the backup fails back online too, the page says so and one more tap logs out")
    func theBackupStillFailsBackOnline() async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { uploadState in
            uploadState.send(.error)
            return .failure(.failedUploadingForBackup)
        }
        reachabilitySubject.send(.unreachable)
        context.send(viewAction: .logout)
        try await waitUntil { context.viewState.mode == .offline }
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 2)
        let asks = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .saveRecoveryKey }
        reachabilitySubject.send(.reachable)
        try await asks.fulfill()
        
        let alert = deferFulfillment(context.observe(\.alertInfo)) { $0?.id == .backupUploadFailed }
        let notYet = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        context.send(viewAction: .logout)
        try await alert.fulfill()
        try await notYet.fulfill()
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.send(viewAction: .logout)
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Opened while nobody knows about the recovery the page follows once that is known, and a tap from before doesn't count",
          arguments: [true, false])
    func followsTheRecovery(isBackedUp: Bool) async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        defer { backupIsDone.finish() }
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.unknown)
        let viewModel = makeViewModel(following: recoveryState)
        let context = viewModel.context
        #expect(context.viewState.mode == .saveRecoveryKey)
        context.send(viewAction: .logout)
        try await waitUntil { context.viewState.mode == .waitingToStart(hasStalled: false) }
        
        let noLogout = deferFailure(viewModel.actions, timeout: .seconds(1)) { $0.isLogout }
        recoveryState.send(.disabled)
        if isBackedUp {
            try await waitUntil { context.viewState.mode == .noRecovery }
            backupIsDone.finish()
        }
        try await noLogout.fulfill()
        #expect(context.viewState.mode == .noRecovery)
        #expect(context.viewState.witlyQuestionReturns == 1)
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.send(viewAction: .logout)
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (log-out question): the buttons move then, so they rest.
    @Test("A recovery that gets known changes only the buttons about the code, and they rest", arguments: [SecureBackupRecoveryState.enabled, .incomplete])
    func followsAKnownRecovery(known: SecureBackupRecoveryState) async throws {
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.unknown)
        let viewModel = makeViewModel(following: recoveryState)
        recoveryState.send(known)
        try await waitUntil { viewModel.context.viewState.witlyQuestionReturns == 1 }
        #expect(viewModel.context.viewState.mode == .saveRecoveryKey)
        #expect(viewModel.context.viewState.witlyOffersCodeCheck == (known == .enabled))
        #expect(viewModel.context.viewState.witlyOffersNewCode == (known == .enabled))
    }
    
    /// WITLY SEAM (log-out question)
    @Test("The page opens with \"Get a new code\" only while the recovery is in order, and with the check also while only the app doesn't know that",
          arguments: [(SecureBackupRecoveryState.enabled, true, true), (.unknown, true, false), (.incomplete, false, false), (.settingUp, false, false)])
    func buttonsAboutTheCode(state: SecureBackupRecoveryState, offersCheck: Bool, offersNewCode: Bool) {
        let viewModel = makeViewModel(following: .init(state))
        #expect(viewModel.context.viewState.witlyOffersCodeCheck == offersCheck)
        #expect(viewModel.context.viewState.witlyOffersNewCode == offersNewCode)
        #expect(viewModel.context.viewState.witlyQuestionReturns == 0, "Nothing has moved yet.")
    }
    
    /// WITLY SEAM (log-out question): without one the check would call the right code incorrect, and a new code would end in an error.
    @Test("The buttons about the code come with the connection and go with it, \"Get a new code\" only with a recovery in order",
          arguments: [SecureBackupRecoveryState.unknown, .enabled])
    func codeButtonsNeedAConnection(state: SecureBackupRecoveryState) async throws {
        reachabilitySubject.send(.unreachable)
        let viewModel = makeViewModel(following: .init(state))
        #expect(!viewModel.context.viewState.witlyOffersCodeCheck)
        #expect(!viewModel.context.viewState.witlyOffersNewCode)
        reachabilitySubject.send(.reachable)
        try await waitUntil { viewModel.context.viewState.witlyOffersCodeCheck }
        #expect(viewModel.context.viewState.witlyOffersNewCode == (state == .enabled))
        #expect(viewModel.context.viewState.witlyQuestionReturns == 1)
        reachabilitySubject.send(.unreachable)
        try await waitUntil { !viewModel.context.viewState.witlyOffersCodeCheck }
        #expect(viewModel.context.viewState.witlyQuestionReturns == 2)
        #expect(!viewModel.context.viewState.witlyOffersNewCode)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("After a new code that failed half-way the page says again what it said before", arguments: [SecureBackupRecoveryState.disabled, .enabled])
    func aNewCodeFailsHalfWay(before: SecureBackupRecoveryState) async throws {
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(before)
        let mode: SecureBackupLogoutConfirmationScreenViewMode = before == .disabled ? .noRecovery : .saveRecoveryKey
        let viewModel = makeViewModel(following: recoveryState, mode: mode)
        recoveryState.send(.settingUp)
        try await waitUntil { !viewModel.context.viewState.witlyOffersNewCode && viewModel.context.viewState.mode == .saveRecoveryKey }
        recoveryState.send(before)
        try await waitUntil { viewModel.context.viewState.mode == mode && viewModel.context.viewState.witlyOffersNewCode }
        #expect(viewModel.context.viewState.witlyOffersCodeCheck == (before == .enabled))
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Back online without a code the page says that there is none, and with a new one the log-out waits for the backup")
    func backOnlineWithoutACode() async throws {
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        reachabilitySubject.send(.unreachable)
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.unknown)
        let viewModel = makeViewModel(following: recoveryState)
        let context = viewModel.context
        context.send(viewAction: .logout)
        try await waitUntil { context.viewState.mode == .offline }
        recoveryState.send(.disabled)
        try await Task.sleep(for: .milliseconds(200))
        #expect(context.viewState.mode == .offline, "It says so until the connection is back.")
        reachabilitySubject.send(.reachable)
        try await waitUntil { context.viewState.mode == .noRecovery }
        
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .success(())
        let calls = secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        let cancellable = viewModel.actions.sink { action in
            if case .generateRecoveryKey(let continuation) = action {
                continuation.yield()
                recoveryState.send(.enabled)
            }
        }
        defer { cancellable.cancel() }
        context.send(viewAction: .generateRecoveryKey)
        try await logout.fulfill()
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount > calls)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("With another device the page doesn't say that this is the only one")
    func anotherDevice() {
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: .saveRecoveryKey, witlyHasOtherDevice: true)
        #expect(viewModel.context.viewState.subtitle == L10n.screenSignoutOtherVerifiedDeviceDialogContent)
    }
    
    /// WITLY SEAM (unsent-messages): a message that was never sent exists only on this phone.
    /// Without an answer of the SDK the question has no number.
    @Test(arguments: [SecureBackupLogoutConfirmationScreenViewMode.saveRecoveryKey, .noRecovery], [2, nil] as [Int?])
    func unsentMessagesAreNamedBeforeTheDeviceGoes(mode: SecureBackupLogoutConfirmationScreenViewMode, unsent: Int?) async throws {
        clientProxy.witlyUnsentMessageCountReturnValue = unsent
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .success(())
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: mode)
        
        let asked = deferFulfillment(viewModel.context.observe(\.alertInfo)) { $0?.id == .witlyUnsentMessages }
        let notYet = deferFailure(viewModel.actions, timeout: .seconds(1)) { _ in true }
        viewModel.context.send(viewAction: .logout)
        try await asked.fulfill()
        try await notYet.fulfill()
        let alert = try #require(viewModel.context.alertInfo)
        #expect(alert.message == (unsent == nil ? UntranslatedL10n.screenWitlyLogoutMaybeUnsent : UntranslatedL10n.screenWitlyLogoutUnsent(2)))
        #expect(alert.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
        #expect(alert.secondaryButton?.title == L10n.actionCancel)
        // With Cancel the page is as it was.
        #expect(viewModel.context.viewState.mode == mode)
        #expect(!secureBackupController.waitForKeyBackupUploadUploadStateSubjectCalled)
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        alert.primaryButton.action?()
        try await logout.fulfill()
    }
    
    /// WITLY SEAM (unsent-messages): the page stays open while the keys are backed up, and its button is there again.
    @Test
    func unsentMessagesAreNamedOnlyOnce() async throws {
        clientProxy.witlyUnsentMessageCountReturnValue = 2
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        
        let asked = deferFulfillment(context.observe(\.alertInfo)) { $0?.id == .witlyUnsentMessages }
        context.send(viewAction: .logout)
        try await asked.fulfill()
        let failed = deferFulfillment(context.observe(\.alertInfo)) { $0?.id == .backupUploadFailed }
        context.alertInfo?.primaryButton.action?()
        try await failed.fulfill()
        
        let logout = deferFulfillment(viewModel.actions) { $0.isLogout }
        context.send(viewAction: .logout)
        try await logout.fulfill()
        #expect(clientProxy.witlyUnsentMessageCountCallsCount == 1)
    }
    
    @Test("Logging out with a recovery key shows the backup progress once it has stalled")
    func ongoingState() async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream() // WITLY SEAM (log-out question)
        defer { backupIsDone.finish() }
        #expect(context.viewState.mode == .saveRecoveryKey)
        
        try await confirmation { confirmation in
            secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { stateSubject in
                try? await Task.sleep(for: .seconds(4))
                stateSubject.send(.uploading(uploadedKeyCount: 50, totalKeyCount: 100))
                confirmation()
                // WITLY SEAM (log-out question): once it is done the page no longer changes.
                for await _ in backup { }
                return .success(())
            }
            
            let deferredWaiting = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .waitingToStart(hasStalled: false) }
            context.send(viewAction: .logout)
            _ = try await deferredWaiting.fulfill()
            
            // Wait for the 2-second timeout.
            let deferredHasStalled = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .waitingToStart(hasStalled: true) }
            _ = try await deferredHasStalled.fulfill()
            
            try await deferFulfillment(context.observe(\.viewState.mode)) { $0 == .backupOngoing(progress: 0.5) }.fulfill()
        }
    }
    
    @Test("Losing the connection during the backup switches to the offline mode")
    func offlineState() async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream() // WITLY SEAM (log-out question)
        defer { backupIsDone.finish() }
        #expect(context.viewState.mode == .saveRecoveryKey)
        
        try await confirmation { confirmation in
            secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { stateSubject in
                try? await Task.sleep(for: .seconds(4))
                stateSubject.send(.uploading(uploadedKeyCount: 50, totalKeyCount: 100))
                confirmation()
                // WITLY SEAM (log-out question): once it is done the page no longer changes.
                for await _ in backup { }
                return .success(())
            }
            
            let deferredWaiting = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .waitingToStart(hasStalled: false) }
            context.send(viewAction: .logout)
            try await deferredWaiting.fulfill()
            
            // Wait for the 2-second timeout.
            let deferredHasStalled = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .waitingToStart(hasStalled: true) }
            try await deferredHasStalled.fulfill()
            
            try await deferFulfillment(context.observe(\.viewState.mode)) { $0 == .backupOngoing(progress: 0.5) }.fulfill()
        }
        
        let deferred = deferFulfillment(context.observe(\.viewState.mode)) { $0 == .offline }
        reachabilitySubject.send(.unreachable)
        try await deferred.fulfill()
    }
    
    @Test("Removing the device logs out straight away when there are no keys to back up",
          arguments: [SecureBackupLogoutConfirmationScreenViewMode.confirmationOnly, .noRecovery])
    func logoutWithNothingToBackUp(mode: SecureBackupLogoutConfirmationScreenViewMode) async throws {
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: mode)
        #expect(viewModel.context.viewState.mode == mode)
        
        let deferred = deferFulfillment(viewModel.actions) { $0.isLogout }
        viewModel.context.send(viewAction: .logout)
        try await deferred.fulfill()
        
        // There are no keys to wait for, and the question stays as it is.
        #expect(viewModel.context.viewState.mode == mode)
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 0)
    }
    
    @Test("Cancelling is forwarded to the coordinator")
    func cancel() async throws {
        let deferred = deferFulfillment(viewModel.actions) { $0.isCancel }
        context.send(viewAction: .cancel)
        try await deferred.fulfill()
    }
    
    @Test("Generating a recovery key is forwarded to the coordinator")
    func generateRecoveryKey() async throws {
        secureBackupController.recoveryState = .init(.enabled) // WITLY SEAM (new-code)
        let deferred = deferFulfillment(viewModel.actions) { $0.isGenerateRecoveryKey }
        context.send(viewAction: .generateRecoveryKey)
        #expect(context.alertInfo?.id == .witlyNewCode) // WITLY SEAM (new-code): it asks before the code from before stops working.
        context.alertInfo?.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    @Test("Checking the recovery key is forwarded to the coordinator")
    func checkRecoveryKey() async throws {
        let deferred = deferFulfillment(viewModel.actions) { $0.isCheckRecoveryKey }
        context.send(viewAction: .checkRecoveryKey)
        try await deferred.fulfill()
    }
    
    @Test("Continuing with a new recovery key waits for the backup before logging out")
    func logoutAfterNewRecoveryKey() async throws {
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                      mode: .noRecovery)
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in .success(()) }
        secureBackupController.recoveryState = .init(.disabled) // WITLY SEAM (new-code): then nothing is asked before.
        clientProxy.witlyUnsentMessageCountReturnValue = 2 // WITLY SEAM (unsent-messages): the recovery key screen has asked.
        
        let deferredLogout = deferFulfillment(viewModel.actions) { $0.isLogout }
        let deferredContinuation = deferFulfillment(viewModel.actions) { action in
            if case let .generateRecoveryKey(continuation) = action {
                continuation.yield()
                return true
            }
            return false
        }
        viewModel.context.send(viewAction: .generateRecoveryKey)
        try await deferredContinuation.fulfill()
        try await deferredLogout.fulfill()
        
        // Unlike removing the device without a recovery key, the new keys have to be uploaded.
        #expect(secureBackupController.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1)
    }
    
    /// WITLY SEAM (log-out question): as the app opens it.
    private func makeViewModel(following recoveryState: CurrentValueSubject<SecureBackupRecoveryState, Never>,
                               mode: SecureBackupLogoutConfirmationScreenViewMode = .saveRecoveryKey) -> SecureBackupLogoutConfirmationScreenViewModel {
        secureBackupController.recoveryState = recoveryState.asCurrentValuePublisher()
        return .init(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: mode, witlyFollowsRecovery: true)
    }
    
    /// WITLY SEAM (log-out question)
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

private extension SecureBackupLogoutConfirmationScreenViewModelAction {
    var isCancel: Bool {
        switch self {
        case .cancel: true
        default: false
        }
    }
    
    var isCheckRecoveryKey: Bool {
        switch self {
        case .checkRecoveryKey: true
        default: false
        }
    }
    
    var isGenerateRecoveryKey: Bool {
        switch self {
        case .generateRecoveryKey: true
        default: false
        }
    }
    
    var isLogout: Bool {
        switch self {
        case .logout: true
        default: false
        }
    }
}
