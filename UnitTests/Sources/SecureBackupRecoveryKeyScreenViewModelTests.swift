//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Testing

@MainActor
struct SecureBackupRecoveryKeyScreenViewModelTests {
    private let recoveryKey = "EsTM njec uHYA yHmh dQdW Nj4o bNRU 9jMN XGMc KUNM UFr5 R8GY"
    
    /// WITLY SEAM (new-code): Element shows it first, and only makes it count afterwards.
    @Test("A new key is shown once it counts, and the page only says so after the user has saved it")
    func newKeyIsNotFinishedUntilTheUserHasConfirmedSavingIt() async throws {
        let (viewModel, secureBackupController) = makeViewModel()
        #expect(viewModel.context.viewState.recoveryKey == nil)
        try await keyIsShown(on: viewModel)
        #expect(secureBackupController.activateRecoveryKeyCallsCount == 1)
        #expect(viewModel.context.alertInfo == nil)
        #expect(!viewModel.context.viewState.isCompleted)
        
        viewModel.context.send(viewAction: .keySaved)
        viewModel.context.send(viewAction: .confirmKeySaved)
        
        #expect(viewModel.context.alertInfo != nil)
        #expect(!viewModel.context.viewState.isCompleted)
        #expect(secureBackupController.activateRecoveryKeyCallsCount == 1)
    }
    
    @Test
    func confirmingTheKeyIsSavedShowsThatItIsActive() async throws {
        let (viewModel, secureBackupController) = makeViewModel()
        #expect(!viewModel.context.viewState.isCompleted)
        #expect(viewModel.context.viewState.title != L10n.screenRecoveryKeySuccessTitle)
        
        try await confirmKeyIsSaved(on: viewModel)
        
        #expect(secureBackupController.activateRecoveryKeyCallsCount == 1)
        #expect(viewModel.context.viewState.isCompleted)
        #expect(viewModel.context.viewState.title == L10n.screenRecoveryKeySuccessTitle)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("Opened by the page that says that no backup runs, it ends once the new key is active, without a page that offers to log out",
          arguments: [SecureBackupRecoveryState.disabled, .enabled, .incomplete])
    func endsOnceSaved(recoveryState: SecureBackupRecoveryState) async throws {
        let (viewModel, _) = makeViewModel(recoveryState: recoveryState, presentationContext: .deviceRemoval, unsentMessages: "2", endsOnceSaved: true)
        try await keyIsShown(on: viewModel)
        var hasEnded = false
        let cancellable = viewModel.actions.sink { _ in hasEnded = true }
        defer { cancellable.cancel() }
        viewModel.context.send(viewAction: .keySaved)
        viewModel.context.send(viewAction: .confirmKeySaved)
        let save = try #require(viewModel.context.alertInfo?.primaryButton.action)
        viewModel.context.alertInfo = nil
        save()
        #expect(hasEnded)
        #expect(viewModel.context.alertInfo == nil)
        #expect(!viewModel.context.viewState.isCompleted)
    }
    
    /// WITLY SEAM (log-out question)
    @Test("When the server has lost the backup the page makes a new key, also where the SDK asks for the one from before", arguments: [true, false])
    func lostBackupMakesANewKey(isBackupLost: Bool) async throws {
        let (viewModel, secureBackupController) = makeViewModel(recoveryState: .incomplete, isBackupLost: isBackupLost)
        if isBackupLost {
            try await keyIsShown(on: viewModel)
        }
        #expect(viewModel.context.viewState.mode == (isBackupLost ? .changeRecovery : .fixRecovery))
        #expect(viewModel.context.viewState.recoveryKey == (isBackupLost ? recoveryKey : nil))
        #expect(secureBackupController.generateRecoveryKeyCalled == isBackupLost)
    }
    
    /// WITLY SEAM (new-code): Element stays on the page with the key that doesn't count.
    @Test("When the server refuses a new key the page says that something went wrong, shows no key, and closes")
    func failingToActivateTheKeyClosesTheScreen() async throws {
        let (viewModel, _) = makeViewModel(activation: .failure(.failedActivatingRecoveryKey))
        let failed = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alertInfo)) { $0?.title == L10n.commonError }
        try await failed.fulfill()
        #expect(viewModel.context.viewState.recoveryKey == nil)
        #expect(!viewModel.context.viewState.isCompleted)
        
        let closed = deferFulfillment(viewModel.actions) { $0 == .complete }
        viewModel.context.alertInfo?.primaryButton.action?()
        try await closed.fulfill()
    }
    
    @Test
    func completingTheScreenIsReported() async throws {
        let (viewModel, _) = makeViewModel()
        try await confirmKeyIsSaved(on: viewModel)
        
        let deferred = deferFulfillment(viewModel.actions) { _ in true }
        viewModel.context.send(viewAction: .complete)
        try await deferred.fulfill()
    }
    
    @Test
    func completionButtonTitleDependsOnThePresentationContext() {
        let (standard, _) = makeViewModel(presentationContext: .standard)
        let (deviceRemoval, _) = makeViewModel(presentationContext: .deviceRemoval)
        
        #expect(standard.context.viewState.completionButtonTitle == L10n.actionDone)
        #expect(deviceRemoval.context.viewState.completionButtonTitle == UntranslatedL10n.screenWitlyAccountLogoutTitle) // WITLY SEAM (log-out question)
    }
    
    /// WITLY SEAM (log-out question): Element goes on to remove the device at once, and has no way back.
    @Test(arguments: [true, false])
    func removingTheDeviceAsksFirstAndHasAWayBack(isCheckingKey: Bool) async throws {
        let (viewModel, _) = makeViewModel(isCheckingKey: isCheckingKey, presentationContext: .deviceRemoval)
        if isCheckingKey {
            let checked = deferFulfillment(viewModel.context.observe(\.viewState.isCompleted)) { $0 }
            viewModel.context.confirmationRecoveryKey = recoveryKey
            viewModel.context.send(viewAction: .submitCheckedKey)
            try await checked.fulfill()
        } else {
            try await confirmKeyIsSaved(on: viewModel)
        }
        #expect(!viewModel.context.viewState.hidesBackButton)
        #expect(viewModel.context.viewState.title == "Your recovery code is ready")
        #expect(viewModel.context.viewState.subtitle == "You’ll need it to open your old messages when you sign in again.")
        
        let notYet = deferFailure(viewModel.actions, timeout: .milliseconds(300)) { _ in true }
        viewModel.context.send(viewAction: .complete)
        try await notYet.fulfill()
        let alert = try #require(viewModel.context.alertInfo)
        #expect(alert.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(alert.secondaryButton?.role == .cancel)
        
        let deferred = deferFulfillment(viewModel.actions) { $0 == .complete }
        alert.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    /// WITLY SEAM (log-out question): the recovery can turn incomplete while a log-out is open, for example from another device.
    @Test
    func confirmingAKeyDuringALogoutAsksFirst() async throws {
        let (viewModel, secureBackupController) = makeViewModel(recoveryState: .incomplete, presentationContext: .deviceRemoval)
        secureBackupController.confirmRecoveryKeyReturnValue = .success(())
        #expect(viewModel.context.viewState.mode == .fixRecovery)
        
        let notYet = deferFailure(viewModel.actions, timeout: .milliseconds(300)) { _ in true }
        let confirmed = deferFulfillment(viewModel.context.observe(\.viewState.isCompleted)) { $0 }
        viewModel.context.confirmationRecoveryKey = recoveryKey
        viewModel.context.send(viewAction: .confirmKey)
        try await confirmed.fulfill()
        try await notYet.fulfill()
        #expect(viewModel.context.viewState.title == UntranslatedL10n.screenWitlyLogoutCodeReadyTitle)
        #expect(!viewModel.context.viewState.hidesBackButton)
        
        let asked = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alertInfo)) { $0 != nil }
        viewModel.context.send(viewAction: .complete)
        try await asked.fulfill()
        let alert = try #require(viewModel.context.alertInfo)
        #expect(alert.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        
        let deferred = deferFulfillment(viewModel.actions) { $0 == .complete }
        alert.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    /// WITLY SEAM (unsent-messages): in the same question, so that there is only one.
    @Test
    func removingTheDeviceNamesUnsentMessages() async throws {
        let (viewModel, _) = makeViewModel(presentationContext: .deviceRemoval, unsentMessages: "Two are left.")
        try await confirmKeyIsSaved(on: viewModel)
        
        let asked = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alertInfo)) { $0?.message == "Two are left." }
        let notYet = deferFailure(viewModel.actions, timeout: .milliseconds(300)) { _ in true }
        viewModel.context.send(viewAction: .complete)
        try await asked.fulfill()
        try await notYet.fulfill()
        #expect(viewModel.context.alertInfo?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
        
        let deferred = deferFulfillment(viewModel.actions) { $0 == .complete }
        viewModel.context.alertInfo?.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    /// WITLY SEAM (log-out question)
    @Test
    func outsideOfALogoutTheFinishedPageOnlyHasItsButton() async throws {
        let (viewModel, _) = makeViewModel()
        #expect(!viewModel.context.viewState.hidesBackButton)
        try await confirmKeyIsSaved(on: viewModel)
        #expect(viewModel.context.viewState.hidesBackButton)
    }
    
    @Test(arguments: [SecureBackupRecoveryState.disabled, .enabled])
    func keyIsGeneratedStraightAway(recoveryState: SecureBackupRecoveryState) async throws {
        let (viewModel, secureBackupController) = makeViewModel(recoveryState: recoveryState)
        try await keyIsShown(on: viewModel)
        
        #expect(viewModel.context.viewState.recoveryKey == recoveryKey)
        #expect(secureBackupController.generateRecoveryKeyCallsCount == 1)
        #expect(secureBackupController.activateRecoveryKeyCallsCount == 1) // WITLY SEAM (new-code)
    }
    
    @Test
    func keyIsNotGeneratedWhenConfirmingAnExistingOne() {
        let (viewModel, secureBackupController) = makeViewModel(recoveryState: .incomplete)
        
        #expect(viewModel.context.viewState.recoveryKey == nil)
        #expect(!secureBackupController.generateRecoveryKeyCalled)
    }
    
    // MARK: - Checking the key
    
    @Test
    func checkingStartsWithoutAnyVerdict() {
        let (viewModel, _) = makeViewModel(isCheckingKey: true)
        
        #expect(viewModel.context.viewState.mode == .checkRecovery)
        #expect(viewModel.context.viewState.keyValidity == .unchecked)
    }
    
    @Test
    func correctKeyShowsTheSuccessScreen() async throws {
        let (viewModel, _) = makeViewModel(isCheckingKey: true, checkResult: .success(()))
        #expect(!viewModel.context.viewState.isCompleted)
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.isCompleted)) { $0 }
        viewModel.context.confirmationRecoveryKey = recoveryKey
        viewModel.context.send(viewAction: .submitCheckedKey)
        try await deferred.fulfill()
        
        #expect(viewModel.context.viewState.title == L10n.screenRecoveryKeyCheckSuccessTitle)
    }
    
    /// WITLY SEAM (log-out question)
    /// WITLY SEAM (new-code): without an answer the page says that it couldn't check the key.
    @Test("A right key isn't called ready when the server has no backup, or doesn't say, and during a log-out the page behind says so",
          arguments: [false, nil] as [Bool?], [SecureBackupRecoveryKeyScreenPresentationContext.standard, .deviceRemoval])
    func correctKeyWithoutABackup(isBackupOnServer: Bool?, presentationContext: SecureBackupRecoveryKeyScreenPresentationContext) async throws {
        let (viewModel, _) = makeViewModel(isCheckingKey: true, presentationContext: presentationContext, isBackupOnServer: isBackupOnServer)
        var actions = [SecureBackupRecoveryKeyScreenViewModelAction]()
        let cancellable = viewModel.actions.sink { actions.append($0) }
        defer { cancellable.cancel() }
        viewModel.context.confirmationRecoveryKey = recoveryKey
        viewModel.context.send(viewAction: .submitCheckedKey)
        for _ in 0..<300 where actions.isEmpty && viewModel.context.alertInfo == nil && viewModel.context.viewState.keyValidity != .witlyNotChecked {
            try await Task.sleep(for: .milliseconds(10))
        }
        let isSaidBehind = isBackupOnServer == false && presentationContext == .deviceRemoval
        #expect(actions == (isSaidBehind ? [.witlyBackupIsGone] : []))
        #expect((viewModel.context.alertInfo == nil) == (isSaidBehind || isBackupOnServer == nil))
        #expect(!viewModel.context.viewState.isCompleted)
        #expect(viewModel.context.viewState.keyValidity == (isBackupOnServer == nil ? .witlyNotChecked : .unchecked), "The key isn't wrong.")
    }
    
    @Test
    func incorrectKeyIsFlaggedAndDoesNotComplete() async throws {
        let (viewModel, _) = makeViewModel(isCheckingKey: true, checkResult: .failure(.failedConfirmingRecoveryKey))
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.keyValidity)) { $0 == .invalid }
        viewModel.context.confirmationRecoveryKey = "Not the key"
        viewModel.context.send(viewAction: .submitCheckedKey)
        try await deferred.fulfill()
        
        #expect(!viewModel.context.viewState.isCompleted)
    }
    
    @Test
    func keyIsOnlyCheckedWhenSubmitted() {
        let secureBackupController = SecureBackupControllerMock()
        secureBackupController.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled).asCurrentValuePublisher()
        let viewModel = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: secureBackupController,
                                                               userIndicatorController: UserIndicatorControllerMock(),
                                                               isModallyPresented: false,
                                                               isCheckingKey: true)
        
        viewModel.context.confirmationRecoveryKey = recoveryKey
        viewModel.context.send(viewAction: .checkedKeyChanged)
        
        #expect(secureBackupController.checkRecoveryKeyCallsCount == 0)
        #expect(viewModel.context.viewState.keyValidity == .unchecked)
    }
    
    @Test
    func clearingTheKeyRemovesTheVerdict() async throws {
        let (viewModel, _) = makeViewModel(isCheckingKey: true, checkResult: .failure(.failedConfirmingRecoveryKey))
        
        let invalid = deferFulfillment(viewModel.context.observe(\.viewState.keyValidity)) { $0 == .invalid }
        viewModel.context.confirmationRecoveryKey = "Not the key"
        viewModel.context.send(viewAction: .submitCheckedKey)
        try await invalid.fulfill()
        
        viewModel.context.confirmationRecoveryKey = ""
        viewModel.context.send(viewAction: .checkedKeyChanged)
        
        #expect(viewModel.context.viewState.keyValidity == .unchecked)
    }
    
    // MARK: - Helpers
    
    private func keyIsShown(on viewModel: SecureBackupRecoveryKeyScreenViewModel) async throws {
        try await deferFulfillment(viewModel.context.observe(\.viewState.recoveryKey)) { $0 != nil }.fulfill()
    }
    
    private func confirmKeyIsSaved(on viewModel: SecureBackupRecoveryKeyScreenViewModel) async throws {
        try await keyIsShown(on: viewModel)
        viewModel.context.send(viewAction: .keySaved)
        viewModel.context.send(viewAction: .confirmKeySaved)
        
        let deferred = deferFulfillment(viewModel.context.observe(\.viewState.isCompleted)) { $0 }
        viewModel.context.alertInfo?.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    private func makeViewModel(recoveryState: SecureBackupRecoveryState = .enabled,
                               isCheckingKey: Bool = false,
                               presentationContext: SecureBackupRecoveryKeyScreenPresentationContext = .standard,
                               unsentMessages: String? = nil,
                               endsOnceSaved: Bool = false,
                               isBackupOnServer: Bool? = true,
                               isBackupLost: Bool? = nil,
                               activation: Result<Void, SecureBackupControllerError> = .success(()),
                               checkResult: Result<Void, SecureBackupControllerError> = .success(())) -> (SecureBackupRecoveryKeyScreenViewModel, SecureBackupControllerMock) {
        let secureBackupController = SecureBackupControllerMock()
        secureBackupController.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(recoveryState).asCurrentValuePublisher()
        secureBackupController.generateRecoveryKeyReturnValue = recoveryKey
        secureBackupController.activateRecoveryKeyReturnValue = activation
        secureBackupController.checkRecoveryKeyReturnValue = checkResult
        secureBackupController.witlyIsBackupOnServerReturnValue = isBackupOnServer // WITLY SEAM (log-out question)
        secureBackupController.witlyIsBackupLost = isBackupLost // WITLY SEAM (log-out question)
        
        let viewModel = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: secureBackupController,
                                                               userIndicatorController: UserIndicatorControllerMock(),
                                                               isModallyPresented: false,
                                                               isCheckingKey: isCheckingKey,
                                                               presentationContext: presentationContext,
                                                               witlyEndsOnceSaved: endsOnceSaved) { unsentMessages }
        
        return (viewModel, secureBackupController)
    }
}
