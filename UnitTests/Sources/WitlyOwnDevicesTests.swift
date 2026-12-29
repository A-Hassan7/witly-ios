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
                                                     oauthData: nil, slidingSyncVersion: .native)
    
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
        let answers: [(Int, String)] = [(500, #"{"device_keys":{}}"#), (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#),
                                        (200, "not json"), (200, #"{"device_keys":{}}"#)]
        for (status, body) in answers {
            let devices = WitlyOwnDevices { try (Data(body.utf8), Self.response(to: $0, status: status)) }
            #expect(await devices.isOnlyDevice(Self.session), "\(status) \(body)")
        }
        let offline = WitlyOwnDevices { _ in throw URLError(.notConnectedToInternet) }
        #expect(await offline.isOnlyDevice(Self.session))
    }
    
    @Test
    func theTokenOnlyGoesToTheHomeserverOverHTTPS() async throws {
        let requests = OSAllocatedUnfairLock(initialState: [URLRequest]())
        let devices = WitlyOwnDevices { request in
            requests.withLock { $0.append(request) }
            throw URLError(.badServerResponse)
        }
        _ = await devices.isOnlyDevice(Self.session)
        var insecure = Self.session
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
                                          appSettings: .volatile(), analyticsService: AnalyticsServiceMock(.init()))
        
        encryption.isLastDeviceReturnValue = false
        proxy.witlyOwnDevices = Self.devices([Self.ownDevice, Self.aiDevice])
        #expect(await (try? proxy.isOnlyDeviceLeft().get()) == true)
        proxy.witlyOwnDevices = Self.devices([Self.ownDevice, "instother"])
        #expect(await (try? proxy.isOnlyDeviceLeft().get()) == false)
        
        encryption.isLastDeviceReturnValue = true
        #expect(await (try? proxy.isOnlyDeviceLeft().get()) == true)
    }
    
    // MARK: What a logout says
    
    @Test
    func anAIDeviceAndAnUnfinishedRecoveryWarnsAboutTheMessages() async {
        for recovery in [SecureBackupRecoveryState.disabled, .incomplete] {
            let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init(recoveryState: recovery))
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
            #expect(!flow.showsRecoveryKeyWarning)
        }
        let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init(keyBackupState: .unknown))
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo?.title == L10n.screenSignoutKeyBackupDisabledTitle)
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
        for recovery in [SecureBackupRecoveryState.disabled, .enabled] {
            let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice, "instother"], backup: .init(recoveryState: recovery))
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
            #expect(!flow.showsRecoveryKeyWarning)
        }
    }
    
    // MARK: - Private
    
    private nonisolated static func response(to request: URLRequest, status: Int = 200) throws -> URLResponse {
        try #require(HTTPURLResponse(url: #require(request.url), statusCode: status, httpVersion: nil, headerFields: nil))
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
            let tabs = root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
            return tabs?.sheetCoordinator is SecureBackupLogoutConfirmationScreenCoordinator
        }
        
        init(deviceIDs: [String], backup: SecureBackupControllerMock.Configuration) {
            let clientProxy = ClientProxyMock(.init(userID: session.userId))
            clientProxy.secureBackupController = SecureBackupControllerMock(backup)
            clientProxy.isOnlyDeviceLeftClosure = { await .success(devices(deviceIDs).isOnlyDevice(session)) }
            let appSettings = AppSettings.volatile()
            coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                     navigationRootCoordinator: root,
                                                     appLockService: AppLockServiceMock(),
                                                     flowParameters: .init(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                                           bugReportService: BugReportServiceMock(.init()),
                                                                           elementCallService: ElementCallServiceMock(.init()),
                                                                           timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                                           emojiProvider: EmojiProvider(appSettings: appSettings),
                                                                           linkMetadataProvider: LinkMetadataProvider(),
                                                                           appMediator: AppMediatorMock(.init()),
                                                                           appSettings: appSettings,
                                                                           appHooks: AppHooks(),
                                                                           analytics: AnalyticsServiceMock(.init()),
                                                                           userIndicatorController: UserIndicatorControllerMock(),
                                                                           notificationManager: NotificationManagerMock(),
                                                                           stateMachineFactory: StateMachineFactory()))
            coordinator.start()
        }
    }
}
