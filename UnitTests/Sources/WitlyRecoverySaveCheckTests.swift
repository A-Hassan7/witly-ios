//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDK
import MatrixRustSDKMocks
import os
import Testing

/// What the inbox says about recovery while it isn't certain that Witly's own code is saved.
@MainActor
final class WitlyRecoverySaveCheckTests {
    private let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
    private let storage = Storage()
    private let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: .unknown))
    private var isOnFirstTry = false
    private var cancellables = Set<AnyCancellable>()
    
    @Test
    func theBannerSaysThatTheCodeIsNotConfirmed() async throws {
        let inbox = makeInbox()
        try await expect(.show(.setUpRecovery), in: inbox) { self.send(.disabled) }
        
        for state in [SecureBackupRecoveryState.enabled, .disabled, .incomplete] {
            storage.isPending = true
            try await expect(.show(.witlyStoragePending), in: inbox) { self.send(state) }
            storage.isPending = false
            try await expect(.none, in: inbox) { self.send(.enabled) }
        }
    }
    
    @Test(arguments: [true, false])
    func theBannerStaysAwayDuringTheFirstTry(hasMark: Bool) async throws {
        let inbox = makeInbox()
        try await expect(.show(.setUpRecovery), in: inbox) { self.send(.disabled) }
        
        isOnFirstTry = true
        storage.isPending = hasMark
        try await expect(.none, in: inbox) { self.send(.disabled) }
        
        isOnFirstTry = false
        try await expect(hasMark ? .show(.witlyStoragePending) : .show(.setUpRecovery), in: inbox) { self.send(.disabled) }
    }
    
    @Test
    func aDismissedBannerStaysDismissedUnlessTheCodeIsInDoubt() async throws {
        let inbox = makeInbox()
        try await expect(.show(.setUpRecovery), in: inbox) { self.send(.disabled) }
        try await expect(.dismissed, in: inbox) { inbox.context.send(viewAction: .skipRecoveryKeyConfirmation) }
        
        isOnFirstTry = true
        let failure = deferFailure(inbox.context.$viewState, timeout: .milliseconds(300)) { $0.securityBannerMode != .dismissed }
        send(.disabled)
        try await failure.fulfill()
        
        isOnFirstTry = false
        storage.isPending = true
        try await expect(.show(.witlyStoragePending), in: inbox) { self.send(.disabled) }
    }
    
    /// The card would offer to switch the backup on again, and once said that the chats are backed up.
    @Test(arguments: [true, false])
    func theBannerStaysAwayWhileTheUserHasSwitchedTheBackupOff(hasMark: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown))
        clientProxy.secureBackupController = controller
        storage.isPending = hasMark
        let shown = HomeScreenSecurityBannerMode.show(hasMark ? .witlyStoragePending : .setUpRecovery)
        let inbox = makeInbox()
        // Nobody can tell why there is no code.
        try await expect(shown, in: inbox) { self.send(.disabled) }
        
        controller.witlyIsBackupSwitchedOff = true
        try await expect(.none, in: inbox) { self.send(.disabled) }
        controller.witlyIsBackupSwitchedOff = false
        try await expect(shown, in: inbox) { self.send(.disabled) }
    }
    
    /// A card that was put away stays away once the backup is on again.
    @Test
    func aDismissedBannerStaysDismissedWhenTheBackupIsSwitchedOff() async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled))
        clientProxy.secureBackupController = controller
        let inbox = makeInbox()
        try await expect(.show(.setUpRecovery), in: inbox) { self.send(.disabled) }
        try await expect(.dismissed, in: inbox) { inbox.context.send(viewAction: .skipRecoveryKeyConfirmation) }
        
        let failure = deferFailure(inbox.context.$viewState, timeout: .milliseconds(300)) { $0.securityBannerMode != .dismissed }
        for isOff in [true, false] {
            controller.witlyIsBackupSwitchedOff = isOff
            send(.disabled)
        }
        try await failure.fulfill()
    }
    
    /// Whatever the SDK says about the recovery then, and also while nobody is sure that the code is saved.
    @Test("When the server has lost the backup the card says so until it is no longer lost, and its button opens the page Recovery code",
          arguments: [SecureBackupRecoveryState.enabled, .incomplete], [true, false])
    func lostBackup(recoveryState: SecureBackupRecoveryState, hasMark: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: recoveryState, keyBackupState: .unknown))
        clientProxy.secureBackupController = controller
        storage.isPending = hasMark
        let inbox = makeInbox()
        let before: HomeScreenSecurityBannerMode = hasMark ? .show(.witlyStoragePending) : recoveryState == .enabled ? .none : .show(.recoveryOutOfSync)
        try await expect(before, in: inbox) { self.send(recoveryState) }
        
        controller.witlyIsBackupLost = true
        // With a code that is in doubt the card speaks of a new one.
        let says: HomeScreenRecoveryKeyConfirmationBanner.State = hasMark ? .witlyBackupLost : .witlyStartBackup
        try await expect(.show(says), in: inbox) { self.send(recoveryState) }
        let card = HomeScreenRecoveryKeyConfirmationBanner(state: says, context: inbox.context)
        #expect(card.title == "Your messages aren’t being backed up")
        #expect(card.message == (hasMark ? "Get a new recovery code to start your backup again." : "Use your recovery code to start your backup again."))
        #expect(card.primaryButton?.title == (hasMark ? "Get a new code" : "Start backup again"))
        #expect(card.secondaryButton == nil && card.dismissAction == nil)
        
        let opensPage = deferFulfillment(inbox.actions) { action in
            if case .witlyPresentRecovery = action { true } else { false }
        }
        card.primaryButton?.action()
        try await opensPage.fulfill()
        #expect(!controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled, "Only the page makes a code.")
        
        controller.witlyIsBackupLost = false
        storage.isPending = false
        try await expect(.none, in: inbox) { self.send(.enabled) }
    }
    
    @Test("Without a code the card speaks of the lost backup once the server has said that there is none, as the page Recovery code does, but not while a code is in doubt",
          arguments: [true, false])
    func lostBackupWithoutACode(hasMark: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown, witlyIsBackupSwitchedOff: false))
        clientProxy.secureBackupController = controller
        storage.isPending = hasMark
        let inbox = makeInbox()
        let before = HomeScreenSecurityBannerMode.show(hasMark ? .witlyStoragePending : .setUpRecovery)
        try await expect(before, in: inbox) { self.send(.disabled) }
        
        controller.witlyHasBackupOnServer = false
        try await expect(hasMark ? before : .show(.witlyBackupLostWithoutCode), in: inbox) { self.send(.disabled) }
        let card = HomeScreenRecoveryKeyConfirmationBanner(state: .witlyBackupLostWithoutCode, context: inbox.context)
        #expect(card.title == WitlyLostBackup.noCode.title && card.title == "Your messages aren’t being backed up")
        #expect(card.message == WitlyLostBackup.noCode.message && card.message == "Get a recovery code to start your backup again.")
        #expect(card.primaryButton?.title == "Get a new code")
        #expect(card.secondaryButton == nil && card.dismissAction == nil)
        let opensPage = deferFulfillment(inbox.actions) { action in
            if case .witlyPresentRecovery = action { true } else { false }
        }
        card.primaryButton?.action()
        try await opensPage.fulfill()
        #expect(!controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled, "Only the page makes a code.")
        
        // Switched off by the user, and then there again.
        controller.witlyIsBackupSwitchedOff = true
        try await expect(.none, in: inbox) { self.send(.disabled) }
        (controller.witlyIsBackupSwitchedOff, controller.witlyHasBackupOnServer) = (false, true)
        try await expect(before, in: inbox) { self.send(.disabled) }
    }
    
    /// Nothing but the start of the try itself tells the inbox to look again.
    @Test
    func aBannerThatIsThereGoesWhenTheFirstTryStarts() async throws {
        let encryption = EncryptionSDKMock(.init())
        encryption.recoveryStateReturnValue = .disabled
        let controller = SecureBackupController(encryption: encryption)
        clientProxy.secureBackupController = controller
        controller.recoveryState
            .sink { [security] in security.send(.init(verificationState: .verified, recoveryState: $0)) }
            .store(in: &cancellables)
        // Matrix knows that there is no recovery.
        _ = await controller.witlySetUpRecovery(isFirstTry: false) { false }
        
        let inbox = makeInbox(check: .init(clientProxy: clientProxy, storage: storage))
        try await expect(.show(.setUpRecovery), in: inbox) { }
        
        _ = await controller.witlySetUpRecovery(isFirstTry: true) {
            do {
                try await self.expect(.none, in: inbox) { }
            } catch {
                Issue.record("The banner stayed")
            }
            self.storage.isPending = true
            return false
        }
        try await expect(.show(.witlyStoragePending), in: inbox) { }
    }
    
    /// The key that the user entered is saved only after Matrix has taken it.
    @Test
    func theBannerGoesOnceAnEnteredKeyIsSaved() async throws {
        try await expectNoBanner { controller in
            guard case .success = await controller.confirmRecoveryKey("invented key") else {
                Issue.record("The key was refused")
                return
            }
        }
    }
    
    @Test
    func theBannerGoesOnceAChangedKeyIsSaved() async throws {
        let encryption = EncryptionSDKMock(.init())
        // No progress is reported here. In the app it comes before the key is saved, when the warning still has to stay.
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerReturnValue = "invented key"
        try await expectNoBanner(encryption) { controller in
            _ = controller.generateRecoveryKey()
            guard case .success = await controller.activateRecoveryKey() else {
                Issue.record("The key wasn't changed")
                return
            }
        }
    }
    
    // MARK: - Helpers
    
    private final nonisolated class Storage: WitlyRecoveryStoragePendingIndicating {
        private let value = OSAllocatedUnfairLock(initialState: false)
        
        var isPending: Bool {
            get { value.withLock { $0 } }
            set { value.withLock { $0 = newValue } }
        }
        
        func isStoragePending(for userID: String, deviceID: String) -> Bool {
            isPending
        }
        
        func markStoragePending(for userID: String, deviceID: String) throws { }
        
        func clearStoragePending(for userID: String, deviceID: String) { }
    }
    
    private func send(_ recoveryState: SecureBackupRecoveryState) {
        security.send(.init(verificationState: .verified, recoveryState: recoveryState))
    }
    
    /// The warning about the code goes once the user has a key that works, and it is saved.
    private func expectNoBanner(_ encryption: EncryptionSDKMock = .init(.init()), after action: (SecureBackupController) async -> Void) async throws {
        encryption.backupStateReturnValue = .enabled
        let controller = SecureBackupController(encryption: encryption) { [storage] _ in
            storage.isPending = false
        }
        controller.recoveryState
            .sink { [security] in security.send(.init(verificationState: .verified, recoveryState: $0)) }
            .store(in: &cancellables)
        storage.isPending = true
        let inbox = makeInbox()
        try await expect(.show(.witlyStoragePending), in: inbox) { }
        
        await action(controller)
        try await expect(.none, in: inbox) { }
    }
    
    /// Also when it is so already.
    private func expect(_ mode: HomeScreenSecurityBannerMode, in inbox: HomeScreenViewModel, after action: () -> Void) async throws {
        let deferred = deferFulfillment(inbox.context.$viewState) { $0.securityBannerMode == mode }
        action()
        try await deferred.fulfill()
    }
    
    private func makeInbox(check: WitlyRecoverySaveCheck? = nil) -> HomeScreenViewModel {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        return HomeScreenViewModel(userSession: userSession,
                                   availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                   selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                   analyticsService: AnalyticsServiceMock(.init()),
                                   bugReportService: BugReportServiceMock(.init()),
                                   userIndicatorController: UserIndicatorControllerMock(),
                                   witlyRecoverySaveCheck: check ?? .init(clientProxy: clientProxy, storage: storage) { [weak self] in
                                       self?.isOnFirstTry == true
                                   })
    }
}
