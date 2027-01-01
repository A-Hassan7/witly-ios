//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDKMocks
import Testing

/// What Log out asks while the backup isn't finished, also when nobody knows about the recovery. Every name is invented.
struct WitlyLogoutBackupTests {
    // MARK: The Log out buttons
    
    @Test("While the backup isn't finished Log out opens the page that waits for it, whatever is known about the recovery and other devices",
          arguments: [SecureBackupRecoveryState.unknown, .incomplete, .settingUp, .enabled], [true, false])
    func unfinishedBackup(recoveryState: SecureBackupRecoveryState, isOnlyDevice: Bool) async {
        let flow = Flow(.init(recoveryState: recoveryState, witlyIsBackedUp: false), isOnlyDevice: isOnlyDevice)
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage)
        #expect(flow.root.alertInfo == nil)
    }
    
    @Test("With an unknown recovery the page also opens when the phone says that there is a code, or can't say", arguments: [true, nil] as [Bool?])
    func unknownRecoveryWithACode(hasCode: Bool?) async {
        let flow = Flow(.init(recoveryState: .unknown, witlyHasCodeOnPhone: hasCode, witlyIsBackedUp: false))
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage)
    }
    
    @Test("When the phone knows that there is no code the question says so, as with a connection")
    func unknownRecoveryWithoutACode() async {
        let flow = Flow(.init(recoveryState: .unknown, witlyHasCodeOnPhone: false, witlyIsBackedUp: false))
        await flow.coordinator.runLogoutFlow()
        #expect(!flow.showsPage)
        #expect(flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogOutNoCode)
    }
    
    @Test("A backup that gives no answer counts as unfinished after a moment")
    func noAnswer() async {
        let flow = Flow(.init(recoveryState: .unknown))
        flow.backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            try? await Task.sleep(for: .seconds(20))
            return .success(())
        }
        let start = ContinuousClock.now
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage)
        #expect(ContinuousClock.now - start < .seconds(5))
    }
    
    @Test("With everything backed up the questions are as before, and Log out logs out",
          arguments: [SecureBackupRecoveryState.unknown, .incomplete, .enabled])
    func finishedBackup(recoveryState: SecureBackupRecoveryState) async throws {
        let flow = Flow(.init(recoveryState: recoveryState), isOnlyDevice: false)
        await flow.coordinator.runLogoutFlow()
        #expect(!flow.showsPage)
        #expect(flow.root.alertInfo?.title == (recoveryState == .enabled ? UntranslatedL10n.screenWitlyLogoutConfirmTitle : L10n.screenSignoutRecoveryDisabledTitle))
        
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        flow.root.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    /// Nothing can be waited for there, and the page would say that the backup carries on.
    @Test("Without a backup that runs, or without a code, the question stays the one that warns",
          arguments: [(SecureBackupRecoveryState.unknown, SecureBackupKeyBackupState.unknown), (.enabled, .unknown), (.enabled, .enabling),
                      (.enabled, .disabling), (.incomplete, .unknown), (.disabled, .enabled)])
    func noBackupToWaitFor(recoveryState: SecureBackupRecoveryState, backupState: SecureBackupKeyBackupState) async {
        let flow = Flow(.init(recoveryState: recoveryState, keyBackupState: backupState, witlyIsBackedUp: false))
        await flow.coordinator.runLogoutFlow()
        #expect(!flow.showsPage)
        #expect(flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(!flow.backup.waitForKeyBackupUploadUploadStateSubjectCalled)
    }
    
    @Test("When something came in while the question stood there, its Log out opens the page instead")
    func changedUnderTheQuestion() async throws {
        let flow = Flow(.init(), isOnlyDevice: false)
        await flow.coordinator.runLogoutFlow()
        let logOut = try #require(flow.root.alertInfo?.primaryButton.action)
        
        flow.backup.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        flow.root.alertInfo = nil
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        logOut()
        try await waitUntil { flow.showsPage }
        try await noLogout.fulfill()
    }
    
    @Test("When the backup has gone while \"Log out of Witly?\" stood there, its Log out warns first, and the warning's logs out")
    func backupGoneUnderTheQuestion() async throws {
        let flow = Flow(.init(), isOnlyDevice: false)
        await flow.coordinator.runLogoutFlow()
        let logOut = try #require(flow.root.alertInfo?.primaryButton.action)
        
        flow.backup.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.unknown).asCurrentValuePublisher()
        flow.root.alertInfo = nil
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        logOut()
        try await waitUntil { flow.root.alertInfo?.title == L10n.screenSignoutKeyBackupDisabledTitle }
        try await noLogout.fulfill()
        
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        flow.root.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    @Test("When the recovery is no longer in order while \"Log out of Witly?\" stood there, its Log out warns first, and the warning's logs out",
          arguments: [SecureBackupRecoveryState.disabled, .incomplete, .unknown])
    func recoveryGoneUnderTheQuestion(recoveryState: SecureBackupRecoveryState) async throws {
        let flow = Flow(.init(), isOnlyDevice: false)
        await flow.coordinator.runLogoutFlow()
        let logOut = try #require(flow.root.alertInfo?.primaryButton.action)
        
        flow.backup.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(recoveryState).asCurrentValuePublisher()
        flow.root.alertInfo = nil
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        logOut()
        try await waitUntil { flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle }
        try await noLogout.fulfill()
        
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        flow.root.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    // MARK: "Forgot PIN?" and "Sign out" on "Confirm your digital identity"
    
    @Test("The warning there says that the backup isn't finished, also when nobody knows about the recovery",
          arguments: [SecureBackupRecoveryState.unknown, .incomplete, .enabled])
    func warningWithAnUnfinishedBackup(recoveryState: SecureBackupRecoveryState) async {
        let client = Self.clientProxy(.init(recoveryState: recoveryState, witlyIsBackedUp: false))
        let check = WitlyLogoutCheck(clientProxy: client)
        #expect(await check.warning(id: 0, isAfterAlert: false) { }?.message == L10n.screenSignoutKeyBackupOngoingSubtitle)
        client.homeserverReachabilityPublisher = .init(.unreachable)
        #expect(await check.warning(id: 0, isAfterAlert: false) { }?.message == L10n.screenSignoutKeyBackupOfflineSubtitle)
    }
    
    @Test("With an unknown recovery and everything backed up the warning there is as before, and says so when there is no code",
          arguments: [true, false, nil] as [Bool?])
    func warningWithAnUnknownRecovery(hasCode: Bool?) async {
        let client = Self.clientProxy(.init(recoveryState: .unknown, witlyHasCodeOnPhone: hasCode))
        let warning = await WitlyLogoutCheck(clientProxy: client).warning(id: 0, isAfterAlert: false) { }
        #expect(warning?.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(warning?.message == (hasCode == false ? UntranslatedL10n.screenWitlyLogOutNoCode : L10n.screenSignoutKeyBackupDisabledSubtitle))
        #expect(client.isOnlyDeviceLeftCallsCount == (hasCode == false ? 0 : 1))
    }
    
    private nonisolated enum Page: CaseIterable {
        case confirm, reset
    }
    
    /// What "Sign out" on both pages asks, and whether it signed out.
    private final class SignOut {
        let client: ClientProxyMock
        let indicators = UserIndicatorControllerMock()
        private(set) var isSignedOut = false
        private var confirm: IdentityConfirmationScreenViewModel?
        private var reset: EncryptionResetScreenViewModel?
        private var cancellable: AnyCancellable?
        
        convenience init(_ page: Page, _ backup: SecureBackupControllerMock.Configuration) {
            self.init(page, backup: SecureBackupControllerMock(backup))
        }
        
        init(_ page: Page, backup: SecureBackupControllerMock) {
            client = WitlyLogoutBackupTests.clientProxy(.init())
            client.secureBackupController = backup
            switch page {
            case .confirm:
                let viewModel = IdentityConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: client)), userSettings: .mock(),
                                                                    witlyIndicators: indicators)
                cancellable = viewModel.actionsPublisher.sink { [weak self] in
                    if $0 == .logoutWithoutConfirmation { self?.isSignedOut = true }
                }
                viewModel.context.send(viewAction: .logout)
                confirm = viewModel
            case .reset:
                let viewModel = EncryptionResetScreenViewModel(clientProxy: client, userIndicatorController: indicators)
                cancellable = viewModel.actionsPublisher.sink { [weak self] in
                    if case .logoutWithoutConfirmation = $0 { self?.isSignedOut = true }
                }
                viewModel.context.send(viewAction: .signOut)
                reset = viewModel
            }
        }
        
        var title: String? {
            confirm?.context.alertInfo?.title ?? reset?.context.alertInfo?.title
        }
        
        var message: String? {
            confirm?.context.alertInfo?.message ?? reset?.context.alertInfo?.message
        }
        
        /// As SwiftUI does it: the question goes, and its action runs.
        func tapLogOut() {
            let action = confirm?.context.alertInfo?.primaryButton.action ?? reset?.context.alertInfo?.primaryButton.action
            confirm?.context.alertInfo = nil
            reset?.context.alertInfo = nil
            action?()
        }
    }
    
    @Test("\"Sign out\" on both pages says that the backup isn't finished, and its Log out logs out", arguments: Page.allCases)
    private func signOutWithAnUnfinishedBackup(page: Page) async throws {
        let signOut = SignOut(page, .init(witlyIsBackedUp: false))
        try await waitUntil { signOut.message == L10n.screenSignoutKeyBackupOngoingSubtitle }
        #expect(!signOut.isSignedOut)
        signOut.tapLogOut()
        try await waitUntil { signOut.isSignedOut }
        #expect(signOut.title == nil, "It doesn't ask twice.")
    }
    
    @Test("While \"Sign out\" on both pages looks at the backup, \"Loading…\" shows after a moment, and it goes when the question comes",
          arguments: Page.allCases)
    private func signOutShowsThatItLooks(page: Page) async throws {
        let (look, lookIsOver) = AsyncStream<Void>.makeStream()
        defer { lookIsOver.finish() }
        let backup = SecureBackupControllerMock(.init())
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in look { }
            return .success(())
        }
        let signOut = SignOut(page, backup: backup)
        try await waitUntil { backup.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        let shown = try #require(signOut.indicators.submitIndicatorDelayReceivedArguments)
        #expect(shown.indicator.title == L10n.commonLoading)
        #expect(shown.indicator.type == .modal)
        #expect(shown.indicator.persistent)
        #expect(shown.delay == .milliseconds(300))
        #expect(!signOut.indicators.retractIndicatorWithIdCalled)
        #expect(signOut.title == nil)
        
        lookIsOver.finish()
        try await waitUntil { signOut.title != nil && signOut.indicators.retractIndicatorWithIdCalled }
        #expect(signOut.indicators.retractIndicatorWithIdReceivedId == shown.indicator.id)
        #expect(signOut.indicators.submitIndicatorDelayCallsCount == 1)
    }
    
    @Test("\"Sign out\" on both pages warns without a code, and its Log out logs out", arguments: Page.allCases)
    private func signOutWithoutACode(page: Page) async throws {
        let signOut = SignOut(page, .init(recoveryState: .disabled))
        try await waitUntil { signOut.message == UntranslatedL10n.screenWitlyLogOutNoCode }
        signOut.tapLogOut()
        try await waitUntil { signOut.isSignedOut }
    }
    
    @Test("When something came in while \"Log out of Witly?\" stood on one of both pages, its Log out warns first, and the warning's logs out",
          arguments: Page.allCases)
    private func signOutChangedUnderTheQuestion(page: Page) async throws {
        let signOut = SignOut(page, .init())
        try await waitUntil { signOut.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle }
        signOut.client.secureBackupController = SecureBackupControllerMock(.init(witlyIsBackedUp: false))
        signOut.tapLogOut()
        try await waitUntil { signOut.message == L10n.screenSignoutKeyBackupOngoingSubtitle }
        #expect(!signOut.isSignedOut)
        signOut.tapLogOut()
        try await waitUntil { signOut.isSignedOut }
    }
    
    // MARK: What the phone knows
    
    @Test("What the last sync left on the phone says whether there is a code",
          arguments: [(#"{"key":"invented"}"#, true), ("{}", false), (nil, false)] as [(String?, Bool)])
    func codeOnThePhone(content: String?, hasCode: Bool) async {
        let client = ClientSDKMock(.init())
        client.accountDataEventTypeReturnValue = content
        #expect(await WitlyBackupChoice(client: client).hasCodeOnPhone() == hasCode)
        #expect(client.accountDataEventTypeReceivedEventType == "m.secret_storage.default_key")
    }
    
    @Test("When the phone can't read it nobody knows")
    func codeOnThePhoneCannotBeRead() async {
        let client = ClientSDKMock(.init())
        client.accountDataEventTypeThrowableError = ClientProxyMockError.generic
        #expect(await WitlyBackupChoice(client: client).hasCodeOnPhone() == nil)
    }
    
    // MARK: - Private
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    private static func clientProxy(_ backup: SecureBackupControllerMock.Configuration, isOnlyDevice: Bool = true) -> ClientProxyMock {
        let clientProxy = ClientProxyMock(.init(userID: "@user:one.example.com", deviceID: "instbackup"))
        clientProxy.secureBackupController = SecureBackupControllerMock(backup)
        clientProxy.isOnlyDeviceLeftReturnValue = .success(isOnlyDevice)
        return clientProxy
    }
    
    /// The Log out of a signed-in app.
    private struct Flow {
        let root = NavigationRootCoordinator()
        let coordinator: UserSessionFlowCoordinator
        let backup: SecureBackupControllerMock
        
        /// "Do you have your recovery code?", which waits for the backup or says that it isn't finished.
        var showsPage: Bool {
            let tabs = root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
            return (tabs?.sheetCoordinator as? NavigationStackCoordinator)?.rootCoordinator is SecureBackupLogoutConfirmationScreenCoordinator
        }
        
        init(_ configuration: SecureBackupControllerMock.Configuration, isOnlyDevice: Bool = true) {
            let clientProxy = WitlyLogoutBackupTests.clientProxy(configuration, isOnlyDevice: isOnlyDevice)
            backup = SecureBackupControllerMock(configuration)
            clientProxy.secureBackupController = backup
            let userSession = UserSessionMock(.init(clientProxy: clientProxy))
            coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: root,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: .init(userSession: userSession,
                                                                           availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                                           bugReportService: BugReportServiceMock(.init()),
                                                                           timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                                           emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                                           linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                                           appMediator: AppMediatorMock(.init()),
                                                                           analytics: AnalyticsServiceMock(.init()),
                                                                           userIndicatorController: UserIndicatorControllerMock(),
                                                                           stateMachineFactory: StateMachineFactory()))
            coordinator.start()
        }
    }
}

private extension UserSessionFlowCoordinatorAction {
    var isLogout: Bool {
        if case .logout = self { true } else { false }
    }
}
