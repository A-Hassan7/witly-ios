//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing
import UIKit

/// Our server, the homeserver and the SDK are stand-ins, and every name and key is invented.
@MainActor
final class WitlyAIDeviceTests {
    private static let device = WitlyAIDevice(deviceID: "WITLYAIAB12CD34EF", ed25519Key: "invented-key")
    private static let replacement = WitlyAIDevice(deviceID: "WITLYAIZZ99ZZ99ZZ", ed25519Key: "another-key")
    private static let userID = "@user:one.example.com"
    
    private enum Call: Hashable {
        case ask, clear, retry
        case accept(WitlyAIDevice)
    }
    
    private let suiteName = "WitlyAIDeviceTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let notificationCenter = NotificationCenter()
    private let verification = CurrentValueSubject<SessionVerificationState, Never>(.verified)
    private let reachability = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
    
    private var calls = [Call]()
    private var answer: Result<WitlyAIDevice?, AGChatAPIError> = .success(nil)
    private var ownDevices: [String: String]? = [:]
    private var acceptance = OwnDeviceAcceptance.accepted
    private var onAccept: () -> Void = { }
    private var canClear = true
    
    private var store: WitlyAIDeviceStore {
        .init(userID: Self.userID, defaults: defaults)
    }
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }
    
    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }
    
    // MARK: At the start
    
    @Test
    func theFirstStartTakesBackEarlierAcceptancesAndAcceptsTheDevice() async throws {
        answer = .success(Self.device)
        let keeper = makeKeeper()
        try await waitUntil { calls.last == .retry }
        #expect(calls == [.clear, .ask, .clear, .accept(Self.device), .retry], "The device can read what goes out after the wait.")
        #expect(store.record == .init(device: Self.device))
        withExtendedLifetime(keeper) { }
    }
    
    @Test(arguments: [HomeserverReachability.reachable, .unreachable])
    func earlierAcceptancesAreTakenBackWithoutAnAnswer(reachability: HomeserverReachability) async throws {
        self.reachability.send(reachability)
        answer = .failure(AGChatAPIError(status: -1, detail: ""))
        let keeper = makeKeeper()
        try await waitUntil { store.record == .init(device: nil) }
        #expect(calls.first == .clear)
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func nothingIsSentAgainWhileEarlierAcceptancesAreThere() async throws {
        canClear = false
        let keeper = makeKeeper()
        try await waitUntil { calls.count(where: { $0 == .clear }) >= 4 }
        #expect(Set(calls) == [.clear])
        #expect(store.record == nil)
        
        canClear = true
        becomeActive()
        try await waitUntil { calls.last == .retry }
        #expect(store.record == .init(device: nil))
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func aLaterStartOnlyChecksTheSavedDevice() async throws {
        store.save(Self.device)
        answer = .success(Self.device)
        let keeper = makeKeeper()
        try await waitUntil { calls.count == 3 }
        #expect(calls == [.ask, .accept(Self.device), .retry])
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func aReplacedDeviceTakesThePlaceOfTheSavedOne() async throws {
        store.save(Self.device)
        answer = .success(Self.replacement)
        let keeper = makeKeeper()
        try await waitUntil { calls.last == .retry }
        #expect(calls == [.ask, .clear, .accept(Self.replacement), .retry])
        #expect(store.record == .init(device: Self.replacement))
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func withoutADeviceNoneStaysAccepted() async throws {
        store.save(Self.device)
        let keeper = makeKeeper()
        try await waitUntil { calls.last == .retry }
        #expect(calls == [.ask, .clear, .retry])
        #expect(store.record == .init(device: nil))
        withExtendedLifetime(keeper) { }
    }
    
    @Test(arguments: [503, 500, 405, 401, -1])
    func aFailureKeepsTheSavedDeviceAndAsksAgain(status: Int) async throws {
        store.save(Self.device)
        answer = .failure(AGChatAPIError(status: status, detail: ""))
        let keeper = makeKeeper()
        try await waitUntil { calls.count(where: { $0 == .ask }) == 4 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(calls.filter { $0 != .retry } == [.ask, .ask, .ask, .ask], "Once and after each of the three waits.")
        #expect(calls.contains(.retry), "Messages don't wait for our server.")
        #expect(store.record == .init(device: Self.device))
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func nothingHappensBeforeTheHomeserverIsReachable() async throws {
        store.save(nil)
        reachability.send(.unreachable)
        let keeper = makeKeeper()
        try await Task.sleep(for: .milliseconds(100))
        #expect(calls.isEmpty)
        reachability.send(.reachable)
        try await waitUntil { calls.last == .retry }
        withExtendedLifetime(keeper) { }
    }
    
    // MARK: ID and key
    
    @Test(arguments: [OwnDeviceAcceptance.keyMismatch, .unknownDevice])
    func aDeviceThatDoesNotFitDoesNotStayAccepted(acceptance: OwnDeviceAcceptance) async throws {
        store.save(Self.device)
        self.acceptance = acceptance
        answer = .success(Self.device)
        let keeper = makeKeeper()
        try await waitUntil { calls.contains(.retry) }
        #expect(Array(calls.prefix(3)) == [.ask, .accept(Self.device), .clear])
        #expect(store.record == .init(device: nil))
        withExtendedLifetime(keeper) { }
    }
    
    @Test(arguments: ["instother", "WITLYAI", "witlyaiab12cd34ef", "WITLYAIAB12CD34EF1"])
    func anythingElseThanAWitlyAIDeviceIsNotAccepted(deviceID: String) async throws {
        store.save(Self.device)
        answer = .success(.init(deviceID: deviceID, ed25519Key: "its-key"))
        ownDevices = [deviceID: "its-key"]
        let keeper = makeKeeper()
        try await waitUntil { calls.count(where: { $0 == .ask }) == 4 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(Set(calls) == [.ask, .clear, .retry])
        #expect(store.record == .init(device: nil))
        withExtendedLifetime(keeper) { }
    }
    
    /// To accept a device that it doesn't know, the SDK reads the user's devices again, and says so with its state.
    @Test
    func aNamedDeviceThatIsNotThereIsOnlyAskedAboutAfterEachWait() async throws {
        store.save(nil)
        acceptance = .unknownDevice
        onAccept = { [verification] in verification.send(.verified) }
        answer = .success(Self.device)
        ownDevices = [Self.replacement.deviceID: Self.replacement.ed25519Key]
        let keeper = makeKeeper(retryDelays: [.milliseconds(300), .milliseconds(300)])
        try await Task.sleep(for: .milliseconds(200))
        #expect(calls.count(where: { $0 == .ask }) == 1)
        try await waitUntil { calls.count(where: { $0 == .ask }) == 3 }
        try await Task.sleep(for: .milliseconds(500))
        #expect(calls.count(where: { $0 == .ask }) == 3)
        
        // Once the list changes it goes on at once.
        acceptance = .accepted
        ownDevices = [Self.device.deviceID: Self.device.ed25519Key]
        verification.send(.verified)
        try await waitUntil { store.record == .init(device: Self.device) }
        #expect(calls.count(where: { $0 == .ask }) == 4)
        withExtendedLifetime(keeper) { }
    }
    
    /// The same when the user has no such device at all: the wait isn't called off by the SDK's sign.
    @Test
    func aNamedDeviceThatComesLaterIsAccepted() async throws {
        store.save(nil)
        acceptance = .unknownDevice
        onAccept = { [verification] in verification.send(.verified) }
        answer = .success(Self.device)
        let keeper = makeKeeper(retryDelays: [.milliseconds(200)])
        try await waitUntil { calls.last == .retry }
        acceptance = .accepted
        try await waitUntil { store.record == .init(device: Self.device) }
        #expect(calls.count(where: { $0 == .ask }) == 2)
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func aDeviceWithTheSavedIDAndAnotherKeyIsAskedAbout() async throws {
        store.save(Self.device)
        answer = .success(Self.device)
        ownDevices = [Self.device.deviceID: "a-key-of-somebody-else"]
        let keeper = makeKeeper()
        try await waitUntil { calls.count(where: { $0 == .ask }) == 4 }
        #expect(Set(calls) == [.ask, .accept(Self.device), .retry])
        
        // After all tries it isn't asked about again until the next start.
        try await waitUntil { calls.last == .retry }
        let count = calls.count
        becomeActive()
        try await waitUntil { calls.count > count }
        #expect(Array(calls[count...]) == [.retry])
        withExtendedLifetime(keeper) { }
    }
    
    // MARK: Later
    
    @Test
    func aNewDeviceInTheListIsAskedAboutAndAccepted() async throws {
        let keeper = makeKeeper()
        try await waitUntil { calls.last == .retry }
        calls = []
        
        // Other devices of the user are no reason to ask.
        ownDevices = ["instother": "their-key"]
        becomeActive()
        try await waitUntil { !calls.isEmpty }
        #expect(calls == [.retry])
        calls = []
        
        ownDevices = ["instother": "their-key", Self.device.deviceID: Self.device.ed25519Key]
        answer = .success(Self.device)
        // The SDK says so by sending the same state again.
        verification.send(.verified)
        try await waitUntil { calls.last == .retry }
        #expect(calls == [.ask, .clear, .accept(Self.device), .retry])
        calls = []
        
        becomeActive()
        try await waitUntil { !calls.isEmpty }
        #expect(calls == [.retry], "The saved device is no reason to ask either.")
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func aDeviceThatOurServerHasNotConfirmedYetIsAcceptedAtALaterTry() async throws {
        ownDevices = [Self.device.deviceID: Self.device.ed25519Key]
        let keeper = makeKeeper(retryDelays: [.milliseconds(50), .milliseconds(50), .milliseconds(50)])
        try await waitUntil { calls.last == .retry }
        #expect(!calls.contains(.accept(Self.device)))
        answer = .success(Self.device)
        try await waitUntil { calls.contains(.accept(Self.device)) }
        #expect(store.record == .init(device: Self.device))
        withExtendedLifetime(keeper) { }
    }
    
    @Test
    func aChangedConfirmationSendsWaitingMessagesAgain() async throws {
        verification.send(.unverified)
        let keeper = makeKeeper()
        try await waitUntil { calls.last == .retry }
        calls = []
        verification.send(.verified)
        try await waitUntil { !calls.isEmpty }
        #expect(calls == [.retry])
        withExtendedLifetime(keeper) { }
    }
    
    // MARK: The answer
    
    @Test
    func onlyANullMeansThatThereIsNoDevice() throws {
        func decode(_ json: String) throws -> WitlyAIDevice? {
            try AGChatAPIClient.jsonDecoder.decode(WitlyAIDevice.Response.self, from: Data(json.utf8)).device
        }
        #expect(try decode(#"{"device":{"device_id":"WITLYAIAB12CD34EF","ed25519_key":"invented-key"}}"#) == Self.device)
        #expect(try decode(#"{"device":null}"#) == nil)
        for json in ["{}", #"{"device":{}}"#, #"{"device":{"device_id":"WITLYAIAB12CD34EF"}}"#] {
            #expect(throws: DecodingError.self) { try decode(json) }
        }
    }
    
    // MARK: What is kept
    
    @Test
    func theRecordIsKeptPerAccountAndGoesAtTheSignOut() {
        let other = WitlyAIDeviceStore(userID: "@other:two.example.com", defaults: defaults)
        #expect(store.record == nil)
        store.save(nil)
        #expect(store.record == .init(device: nil))
        store.save(Self.device)
        other.save(Self.replacement)
        #expect(store.record == .init(device: Self.device))
        
        store.forget()
        #expect(store.record == nil)
        #expect(other.record == .init(device: Self.replacement))
    }
    
    // MARK: The SDK
    
    @Test
    func theClientPassesTheIDAndTheKeyOnToTheSDK() async throws {
        let session = Session(accessToken: "invented-token", refreshToken: nil, userId: Self.userID, deviceId: "instown",
                              homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
        let client = ClientSDKMock(.init(userID: Self.userID, session: session))
        let encryption = EncryptionSDKMock(.init())
        encryption.acceptOwnDeviceDeviceIdEd25519KeyReturnValue = .keyMismatch
        encryption.clearAcceptedOwnDevicesReturnValue = 2
        encryption.retryMessagesBlockedByOwnDevicesMaxAgeReturnValue = 3
        client.encryptionReturnValue = encryption
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        
        let actions = proxy.witlyAIDeviceActions(apiClient: AGChatAPIClient(session: WitlySession()))
        #expect(try await actions.accept(Self.device) == .keyMismatch)
        #expect(encryption.acceptOwnDeviceDeviceIdEd25519KeyReceivedArguments?.deviceId == Self.device.deviceID)
        #expect(encryption.acceptOwnDeviceDeviceIdEd25519KeyReceivedArguments?.ed25519Key == Self.device.ed25519Key)
        #expect(try await actions.clearAccepted() == 2)
        #expect(try await actions.retryMessages() == 3)
        #expect(encryption.retryMessagesBlockedByOwnDevicesMaxAgeReceivedMaxAge == 3600)
        // The same limit holds for what waits behind a message that the user sends again or removes.
        #expect(client.setSendQueueMaxWaitingAgeMaxAgeReceivedInvocations == [3600])
    }
    
    /// "Only confirmed devices" has a strategy of its own, which isn't ours.
    @Test(arguments: [(false, CollectStrategy.errorOnVerifiedUserProblemExcludeOwnUnsigned), (true, .identityBasedStrategy)])
    func theClientLeavesTheUsersUnconfirmedDevicesOut(onlySignedDevices: Bool, strategy: CollectStrategy) async throws {
        let builder = ClientBuilderSDKMock(.init())
        let builderFactory = ClientBuilderFactoryMock()
        builderFactory.makeBuilderReturnValue = builder
        let settings = AppSettings.volatile()
        settings.enableOnlySignedDeviceIsolationMode = onlySignedDevices
        
        _ = try await ClientFactory(clientBuilderFactory: builderFactory)
            .makeInMemoryClient(serverNameOrBaseURL: "one.example.com", clientSessionDelegate: KeychainControllerMock(),
                                appSettings: settings, appHooks: AppHooks())
        #expect(builder.roomKeyRecipientStrategyStrategyReceivedInvocations == [strategy])
    }
    
    // MARK: - Private
    
    private func becomeActive() {
        notificationCenter.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    private func makeKeeper(retryDelays: [Duration] = [.milliseconds(10), .milliseconds(10), .milliseconds(10)]) -> WitlyAIDeviceKeeper {
        .init(actions: .init(askServer: { [unowned self] in
                                 calls.append(.ask)
                                 return try answer.get()
                             },
                             ownDevices: { [unowned self] in ownDevices },
                             accept: { [unowned self] in
                                 calls.append(.accept($0))
                                 onAccept()
                                 return acceptance
                             },
                             clearAccepted: { [unowned self] in
                                 calls.append(.clear)
                                 guard canClear else { throw ClientBuilderSDKMock.MockError.generic }
                                 return 0
                             },
                             retryMessages: { [unowned self] in
                                 calls.append(.retry)
                                 return 0
                             }),
              store: store,
              verificationState: verification.eraseToAnyPublisher(),
              reachability: reachability.asCurrentValuePublisher(),
              notificationCenter: notificationCenter,
              retryDelays: retryDelays)
    }
}
