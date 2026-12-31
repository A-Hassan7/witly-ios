//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import os
import Testing

/// The homeserver is a stand-in, and every name and token is invented.
@MainActor
struct WitlyOwnDevicesTests {
    private nonisolated static let ownDevice = "instown"
    private nonisolated static let aiDevice = "WITLYAIAB12CD34EF"
    private nonisolated static let session = Session(accessToken: "invented-token", refreshToken: nil, userId: "@user:one.example.com",
                                                     deviceId: ownDevice, homeserverUrl: "https://one.example.com",
                                                     oauthData: nil, slidingSyncVersion: .unstable)
    
    // MARK: Counting
    
    @Test(arguments: [([ownDevice], true),
                      ([ownDevice, aiDevice], true),
                      ([ownDevice, "instother"], false),
                      ([ownDevice, aiDevice, "instother"], false),
                      // Only looks like it.
                      ([ownDevice, "WITLYAI"], false),
                      ([ownDevice, "WITLYAIAB12CD34EFG"], false)])
    func theAIDeviceIsNotCounted(deviceIDs: [String], isOnlyDevice: Bool) async {
        #expect(await Self.devices(deviceIDs).isOnlyDevice(Self.session) == isOnlyDevice)
    }
    
    @Test
    func withoutAnAnswerThisCountsAsTheOnlyDevice() async {
        var session = Self.session
        session.deviceId = "instsilent"
        func isGuess() -> Bool {
            WitlyOwnDevices.isGuess(userID: session.userId, deviceID: session.deviceId)
        }
        let answers: [(Int, String)] = [(500, #"{"device_keys":{}}"#), (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#),
                                        (200, "not json"), (200, #"{"device_keys":{}}"#)]
        for (status, body) in answers {
            let devices = WitlyOwnDevices { try (Data(body.utf8), Self.response(to: $0, status: status)) }
            #expect(await devices.isOnlyDevice(session), "\(status) \(body)")
            #expect(isGuess())
        }
        let offline = WitlyOwnDevices { _ in throw URLError(.notConnectedToInternet) }
        #expect(await offline.isOnlyDevice(session))
        
        // So a logout doesn't say that it is.
        let client = ClientProxyMock(.init(userID: session.userId, deviceID: session.deviceId))
        client.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .incomplete))
        #expect(isGuess())
        #expect(WitlyLogoutCheck.message(client, isOnlyDevice: true) == L10n.screenSignoutOtherVerifiedDeviceDialogContent)
        
        #expect(await Self.devices([Self.ownDevice, session.deviceId]).isOnlyDevice(session) == false)
        #expect(!isGuess())
        #expect(WitlyLogoutCheck.message(client, isOnlyDevice: true) == L10n.screenSignoutKeyBackupDisabledSubtitle)
    }
    
    @Test
    func theKeyOfEachDeviceIsRead() async {
        let body = #"{"device_keys":{"@user:one.example.com":{"instown":{"keys":{"curve25519:instown":"c","ed25519:instown":"own-key"}},"WITLYAIAB12CD34EF":{"keys":{"ed25519:OTHER":"x"}},"instother":{}}}}"#
        let devices = WitlyOwnDevices { try (Data(body.utf8), Self.response(to: $0)) }
        #expect(await devices.keys(of: Self.session) == [Self.ownDevice: "own-key", Self.aiDevice: "", "instother": ""])
    }
    
    @Test
    func theTokenOnlyGoesToTheHomeserverOverHTTPS() async throws {
        let requests = OSAllocatedUnfairLock(initialState: [URLRequest]())
        let devices = WitlyOwnDevices { request in
            requests.withLock { $0.append(request) }
            throw URLError(.badServerResponse)
        }
        var session = Self.session
        session.deviceId = "instsilent2"
        _ = await devices.isOnlyDevice(session)
        var insecure = session
        insecure.homeserverUrl = "http://one.example.com"
        #expect(await devices.isOnlyDevice(insecure))
        
        let request = try #require(requests.withLock { $0 }.first)
        #expect(requests.withLock { $0.count } == 1)
        #expect(request.url?.absoluteString == "https://one.example.com/_matrix/client/v3/keys/query")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
        #expect(request.httpBody.map { String(decoding: $0, as: UTF8.self) } == #"{"device_keys":{"@user:one.example.com":[]}}"#)
    }
    
    @Test
    func theClientAsksOnlyWhenTheSDKCountsMoreDevices() async throws {
        let client = ClientSDKMock(.init(userID: Self.session.userId, session: Self.session))
        let encryption = EncryptionSDKMock(.init())
        client.encryptionReturnValue = encryption
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        
        encryption.isLastDeviceReturnValue = false
        proxy.witlyOwnDevices = Self.devices([Self.ownDevice, Self.aiDevice])
        #expect(await (try? proxy.isOnlyDeviceLeft().get()) == true)
        proxy.witlyOwnDevices = Self.devices([Self.ownDevice, "instother"])
        #expect(await (try? proxy.isOnlyDeviceLeft().get()) == false)
        
        encryption.isLastDeviceReturnValue = true
        #expect(await (try? proxy.isOnlyDeviceLeft().get()) == true)
    }
    
    // MARK: What a logout says
    
    /// Approved by the owner, word for word.
    private static let noCode = "You don’t have a recovery code yet. If you log out now, you’ll lose access to your encrypted messages, even if you sign back in."
    
    @Test
    func anAIDeviceAndAnUnfinishedRecoveryWarnsAboutTheMessages() async {
        for recovery in [SecureBackupRecoveryState.disabled, .incomplete] {
            let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init(recoveryState: recovery))
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
            #expect(flow.root.alertInfo?.message == (recovery == .disabled ? Self.noCode : L10n.screenSignoutKeyBackupDisabledSubtitle))
            #expect(!flow.showsRecoveryKeyWarning)
            #expect(!flow.showsBackupSettings)
            flow.root.alertInfo?.secondaryButton?.action?()
            #expect(flow.showsBackupSettings)
        }
        let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init(keyBackupState: .unknown))
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo?.title == L10n.screenSignoutKeyBackupDisabledTitle)
        #expect(flow.root.alertInfo?.message?.hasPrefix("This is your only device.") == true)
        flow.root.alertInfo?.secondaryButton?.action?()
        #expect(flow.showsBackupSettings)
    }
    
    @Test
    func anAIDeviceAndAFinishedRecoveryAsksForTheRecoveryKey() async {
        let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init())
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo == nil)
        #expect(flow.showsRecoveryKeyWarning)
    }
    
    @Test
    func aSecondDeviceOfTheUserOnlyAsksForConfirmation() async {
        let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice, "instother"], backup: .init())
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(!flow.showsRecoveryKeyWarning)
    }
    
    /// It may be stuck on "Confirm your digital identity", and then it can't read anything.
    @Test
    func aSecondDeviceDoesNotReplaceAWorkingBackup() async {
        let cases: [(SecureBackupControllerMock.Configuration, String)] = [
            (.init(recoveryState: .disabled), L10n.screenSignoutRecoveryDisabledTitle),
            (.init(recoveryState: .incomplete), L10n.screenSignoutRecoveryDisabledTitle),
            (.init(recoveryState: .unknown), L10n.screenSignoutRecoveryDisabledTitle),
            (.init(keyBackupState: .unknown), L10n.screenSignoutKeyBackupDisabledTitle)
        ]
        for (backup, title) in cases {
            let flow = Flow(deviceIDs: [Self.ownDevice, "instother"], backup: backup)
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == title, "\(backup)")
            #expect(flow.root.alertInfo?.message == (backup.recoveryState == .disabled ? Self.noCode : L10n.screenSignoutOtherVerifiedDeviceDialogContent),
                    "It isn't the only device. \(backup)")
            #expect(!flow.showsRecoveryKeyWarning)
        }
    }
    
    /// The SDK says that everything is in order, but the repair of the identity was cut off while it deleted that backup.
    @Test
    func aBackupThatMayBeGoneWarns() async {
        let device = UUID().uuidString
        let key = WitlyBackupLetGo.key(Self.session.userId, device)
        UserDefaults.standard.set("7", forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        
        for deviceIDs in [[Self.ownDevice], [Self.ownDevice, "instother"]] {
            let flow = Flow(deviceIDs: deviceIDs, backup: .init(), deviceID: device)
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == L10n.screenSignoutKeyBackupDisabledTitle)
            #expect(!flow.showsRecoveryKeyWarning)
        }
        
        let client = ClientProxyMock(.init(userID: Self.session.userId, deviceID: device))
        client.secureBackupController = SecureBackupControllerMock(.init())
        client.isOnlyDeviceLeftReturnValue = .success(true)
        let check = WitlyLogoutCheck()
        check.clientProxy = client
        #expect(await check.warning(id: 0) { }?.title == L10n.screenSignoutRecoveryDisabledTitle)
        
        // The SDK knows that it has none, so its own state counts.
        UserDefaults.standard.set("", forKey: key)
        #expect(await check.warning(id: 0) { } == nil)
    }
    
    // MARK: Forgot PIN
    
    @Test
    func forgotPINWarnsWhenTheMessagesWouldBeLost() async {
        let cases: [(SecureBackupControllerMock.Configuration, Bool)] = [
            (.init(recoveryState: .disabled), true),
            (.init(recoveryState: .incomplete), true),
            (.init(keyBackupState: .unknown), true),
            (.init(), false)
        ]
        // Another device of the user only changes the words.
        for (backup, isLost) in cases {
            for isOnlyDevice in [true, false] {
                let client = ClientProxyMock(.init(userID: Self.session.userId))
                client.isOnlyDeviceLeftReturnValue = .success(isOnlyDevice)
                client.secureBackupController = SecureBackupControllerMock(backup)
                let check = WitlyLogoutCheck()
                check.clientProxy = client
                let warning = await check.warning(id: 0) { }
                #expect(warning?.title == (isLost ? L10n.screenSignoutRecoveryDisabledTitle : nil), "\(isOnlyDevice) \(backup)")
                #expect(warning?.message.map { $0.hasPrefix("This is your only device.") } == (isLost ? isOnlyDevice && backup.recoveryState != .disabled : nil),
                        "\(isOnlyDevice) \(backup)")
            }
        }
    }
    
    @Test
    func forgotPINWaitsForTheKeysOfTheNewestMessages() async {
        let backup = SecureBackupControllerMock(.init())
        let client = ClientProxyMock(.init(userID: Self.session.userId))
        client.secureBackupController = backup
        let check = WitlyLogoutCheck(backupTimeout: .milliseconds(100))
        check.clientProxy = client
        
        backup.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        client.homeserverReachabilityPublisher = CurrentValueSubject<HomeserverReachability, Never>(.unreachable).asCurrentValuePublisher()
        #expect(await check.warning(id: 0) { }?.message == L10n.screenSignoutKeyBackupOfflineSubtitle)
        
        // It takes too long.
        client.homeserverReachabilityPublisher = CurrentValueSubject<HomeserverReachability, Never>(.reachable).asCurrentValuePublisher()
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            try? await Task.sleep(for: .seconds(2))
            return .success(())
        }
        #expect(await check.warning(id: 0) { }?.message == L10n.screenSignoutKeyBackupOngoingSubtitle)
        
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in .success(()) }
        #expect(await check.warning(id: 0) { } == nil)
    }
    
    /// The SDK only notices it while it uploads the last keys.
    @Test
    func forgotPINWarnsWhenTheLastUploadShowsThatTheBackupIsGone() async {
        let backup = SecureBackupControllerMock(.init())
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { [unowned backup] _ in
            backup.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.unknown).asCurrentValuePublisher()
            return .failure(.failedUploadingForBackup)
        }
        let client = ClientProxyMock(.init(userID: Self.session.userId))
        client.secureBackupController = backup
        client.isOnlyDeviceLeftReturnValue = .success(false)
        let check = WitlyLogoutCheck()
        check.clientProxy = client
        #expect(await check.warning(id: 0) { }?.title == L10n.screenSignoutRecoveryDisabledTitle)
    }
    
    @Test(arguments: [SteadyStateError.BackupDisabled(message: ""), .Connection(message: ""), .Lagged(message: ""), nil])
    func aRefusedLastUploadIsNoSuccess(error: SteadyStateError?) async {
        let encryption = EncryptionSDKMock(.init())
        encryption.waitForBackupUploadSteadyStateProgressListenerClosure = { _ in
            if let error {
                throw error
            }
        }
        let result = await SecureBackupController(encryption: encryption).waitForKeyBackupUpload(uploadStateSubject: .init(.waiting))
        if case .success = result {
            #expect(error == nil)
        } else {
            #expect(error != nil)
        }
    }
    
    @Test
    func forgotPINOnTheLockScreenOnlyLogsOutAfterTheWarning() async throws {
        // No session yet, so nothing is known, also not whether there is a recovery code.
        let viewModel = AppLockScreenViewModel(appLockService: AppLockServiceMock.mock())
        let context = viewModel.context
        context.send(viewAction: .forgotPIN)
        
        let warned = deferFulfillment(context.$viewState) { $0.bindings.alertInfo?.id == .witlyLosesMessages }
        let tooEarly = deferFailure(viewModel.actions, timeout: .seconds(1)) { $0 == .forceLogout }
        context.alertInfo?.primaryButton.action?()
        #expect(context.viewState.forcedLogoutIndicator != nil)
        try await warned.fulfill()
        try await tooEarly.fulfill()
        #expect(context.viewState.forcedLogoutIndicator == nil)
        #expect(context.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(context.alertInfo?.message == L10n.screenSignoutOtherVerifiedDeviceDialogContent)
        #expect(context.alertInfo?.secondaryButton?.title == L10n.actionCancel)
        
        let loggedOut = deferFulfillment(viewModel.actions) { $0 == .forceLogout }
        context.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    @Test
    func forgotPINInTheSettingsOnlyLogsOutAfterTheWarning() async throws {
        let viewModel = AppLockSetupPINScreenViewModel(initialMode: .unlock, isMandatory: false, appLockService: AppLockServiceMock.mock())
        let context = viewModel.context
        context.send(viewAction: .forgotPIN)
        
        let warned = deferFulfillment(context.$viewState) { $0.bindings.alertInfo?.id == .witlyLosesMessages }
        let tooEarly = deferFailure(viewModel.actions, timeout: .seconds(1)) { $0 == .forceLogout }
        context.alertInfo?.primaryButton.action?()
        #expect(context.viewState.isLoggingOut)
        try await warned.fulfill()
        try await tooEarly.fulfill()
        #expect(!context.viewState.isLoggingOut, "The user can go back to entering a PIN.")
        
        let loggedOut = deferFulfillment(viewModel.actions) { $0 == .forceLogout }
        context.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    // MARK: - Private
    
    private nonisolated static func response(to request: URLRequest, status: Int = 200) throws -> URLResponse {
        let url = try #require(request.url)
        return try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
    }
    
    private nonisolated static func devices(_ deviceIDs: [String]) -> WitlyOwnDevices {
        WitlyOwnDevices { request in
            let keys = Dictionary(uniqueKeysWithValues: deviceIDs.map { ($0, ["algorithms": ["m.megolm.v1.aes-sha2"]]) })
            return try (JSONEncoder().encode(["device_keys": [session.userId: keys]]), response(to: request))
        }
    }
    
    /// The logout of a signed-in app whose homeserver knows these devices.
    @MainActor
    private struct Flow {
        let root = NavigationRootCoordinator()
        let coordinator: UserSessionFlowCoordinator
        
        var showsRecoveryKeyWarning: Bool {
            sheet?.rootCoordinator is SecureBackupLogoutConfirmationScreenCoordinator
        }
        
        var showsBackupSettings: Bool {
            sheet?.rootCoordinator is SettingsScreenCoordinator && sheet?.stackCoordinators.last is SecureBackupScreenCoordinator
        }
        
        private var sheet: NavigationStackCoordinator? {
            let tabs = root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
            return tabs?.sheetCoordinator as? NavigationStackCoordinator
        }
        
        init(deviceIDs: [String], backup: SecureBackupControllerMock.Configuration, deviceID: String = ownDevice) {
            let clientProxy = ClientProxyMock(.init(userID: session.userId, deviceID: deviceID))
            clientProxy.secureBackupController = SecureBackupControllerMock(backup)
            clientProxy.isOnlyDeviceLeftClosure = { await .success(devices(deviceIDs).isOnlyDevice(session)) }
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
