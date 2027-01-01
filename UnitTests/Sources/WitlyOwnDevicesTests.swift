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
    private static let noBackup = "If you log out now, you may not be able to open some of your messages again, even if you have a recovery code."
    private static let noCode = "You don’t have a recovery code yet. If you log out now, you’ll lose access to your encrypted messages, even if you sign back in."
    
    @Test
    func anAIDeviceAndAnUnfinishedRecoveryWarnsAboutTheMessages() async {
        // Without a code the alert is for somebody with another device.
        for recovery in [SecureBackupRecoveryState.disabled, .incomplete] {
            let devices = [Self.ownDevice, Self.aiDevice] + (recovery == .disabled ? ["instother"] : [])
            let flow = Flow(deviceIDs: devices, backup: .init(recoveryState: recovery))
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
            #expect(flow.root.alertInfo?.message == (recovery == .disabled ? Self.noCode : L10n.screenSignoutKeyBackupDisabledSubtitle))
            #expect(!flow.showsRecoveryKeyWarning)
            #expect(!flow.showsBackupSettings)
            #expect(flow.root.alertInfo?.primaryButton.title == "Log out")
            #expect(flow.root.alertInfo?.verticalButtons?.map(\.title) == [recovery == .disabled ? "Get a recovery code" : "Settings"])
            flow.root.alertInfo?.verticalButtons?.first?.action?()
            #expect(flow.showsBackupSettings)
        }
        // While the backup is off the page behind the alert offers no code.
        for backup in [SecureBackupKeyBackupState.unknown, .enabling, .disabling] {
            let devices = [Self.ownDevice, Self.aiDevice] + (backup == .unknown ? [] : ["instother"])
            let flow = Flow(deviceIDs: devices, backup: .init(recoveryState: .disabled, keyBackupState: backup))
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.message == (backup == .unknown ? Self.noBackup : Self.noCode))
            #expect(flow.root.alertInfo?.verticalButtons?.map(\.title) == ["Settings"], "\(backup)")
        }
        // The AI device is no other device, so nobody gets back in, and the page says so in place of the alert.
        for backup in [SecureBackupKeyBackupState.enabled, .enabling, .disabling] {
            let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init(recoveryState: .disabled, keyBackupState: backup))
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo == nil, "\(backup)")
            #expect(flow.showsRecoveryKeyWarning, "\(backup)")
        }
        let flow = Flow(deviceIDs: [Self.ownDevice, Self.aiDevice], backup: .init(keyBackupState: .unknown))
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
        #expect(flow.root.alertInfo?.message == Self.noBackup)
        #expect(flow.root.alertInfo?.verticalButtons?.map(\.title) == ["Settings"])
        flow.root.alertInfo?.verticalButtons?.first?.action?()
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
            (.init(keyBackupState: .unknown), UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
        ]
        for (backup, title) in cases {
            let flow = Flow(deviceIDs: [Self.ownDevice, "instother"], backup: backup)
            await flow.coordinator.runLogoutFlow()
            #expect(flow.root.alertInfo?.title == title, "\(backup)")
            let message = backup.keyBackupState == .unknown ? Self.noBackup : backup.recoveryState == .disabled ? Self.noCode : L10n.screenSignoutOtherVerifiedDeviceDialogContent
            #expect(flow.root.alertInfo?.message == message, "It isn't the only device. \(backup)")
            #expect(flow.root.alertInfo?.verticalButtons?.map(\.title) == [backup.recoveryState == .disabled ? "Get a recovery code" : "Settings"], "\(backup)")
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
            #expect(flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
            #expect(flow.root.alertInfo?.message == Self.noBackup)
            #expect(!flow.showsRecoveryKeyWarning)
        }
        
        let client = ClientProxyMock(.init(userID: Self.session.userId, deviceID: device))
        client.secureBackupController = SecureBackupControllerMock(.init())
        client.isOnlyDeviceLeftReturnValue = .success(true)
        let check = WitlyLogoutCheck()
        check.clientProxy = client
        #expect(await check.warning(id: 0) { }?.message == Self.noBackup)
        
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
                let hasBackup = backup.keyBackupState == .enabled
                let title = hasBackup ? L10n.screenSignoutRecoveryDisabledTitle : UntranslatedL10n.screenWitlyLogoutNoBackupTitle
                #expect(warning?.title == (isLost ? title : nil), "\(isOnlyDevice) \(backup)")
                #expect(warning?.message.map { $0.hasPrefix("This is your only device.") } == (isLost ? isOnlyDevice && hasBackup && backup.recoveryState != .disabled : nil),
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
        #expect(await check.warning(id: 0) { }?.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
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
        #expect(context.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(context.alertInfo?.message == Self.noBackup)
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
    
    // MARK: Messages that were never sent
    
    @Test
    func everythingInTheSendQueuesIsCounted() async throws {
        let client = ClientSDKMock(.init(userID: Self.session.userId, session: Self.session))
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        client.getRoomRoomIdClosure = { RoomSDKMock(.init(membership: $0 == "!left:one.example.com" ? .left : .joined)) }
        #expect(await proxy.witlyUnsentMessageCount() == 0)
        
        let subscription = TaskHandleSDKMock()
        client.subscribeToSendQueueUpdatesListenerClosure = { listener in
            for (room, transaction) in [("!one", "a"), ("!one", "b"), ("!one", "b"), ("!two", "a"), ("!left", "c")] {
                listener.onUpdate(roomId: "\(room):one.example.com", update: .newLocalEvent(transactionId: transaction))
            }
            listener.onUpdate(roomId: "!two:one.example.com", update: .cancelledLocalEvent(transactionId: "other"))
            return subscription
        }
        #expect(await proxy.witlyUnsentMessageCount() == 3)
        #expect(subscription.cancelCalled)
        
        client.subscribeToSendQueueUpdatesListenerClosure = { _ in throw ClientProxyMockError.generic }
        #expect(await proxy.witlyUnsentMessageCount() == nil)
    }
    
    /// The SDK waits for a queue that is busy, and reports nothing until it has looked at all of them.
    @Test
    func aBusySendQueueDoesNotHoldUpTheLogOut() async throws {
        let client = ClientSDKMock(.init(userID: Self.session.userId, session: Self.session))
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        proxy.witlyUnsentMessagesTimeout = .milliseconds(100)
        client.subscribeToSendQueueUpdatesListenerClosure = { _ in
            try await Task.sleep(for: .seconds(10))
            return TaskHandleSDKMock()
        }
        let start = ContinuousClock.now
        #expect(await proxy.witlyUnsentMessageCount() == nil)
        #expect(ContinuousClock.now - start < .seconds(5))
    }
    
    /// The SDK deletes a message that was removed during its sending, and the connection hangs. What is sent then is in no queue.
    @Test(.timeLimit(.minutes(1)))
    func whatWaitsOutsideOfTheQueueIsCounted() async throws {
        let client = ClientSDKMock(.init(userID: Self.session.userId, session: Self.session))
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        client.getRoomRoomIdClosure = { _ in RoomSDKMock(.init(membership: .joined)) }
        #expect(await proxy.witlyUnsentMessageCount() == 0)
        
        let (started, start) = AsyncStream<Void>.makeStream()
        let (messageReleased, releaseMessage) = AsyncStream<Void>.makeStream()
        let (fileReleased, releaseFile) = AsyncStream<Void>.makeStream()
        let timeline = TimelineSDKMock()
        timeline.sendMsgClosure = { _ in
            start.yield()
            for await _ in messageReleased { }
            return SendHandleSDKMock()
        }
        let file = SendAttachmentJoinHandleSDKMock()
        file.joinClosure = {
            start.yield()
            for await _ in fileReleased { }
        }
        timeline.sendFileParamsFileInfoReturnValue = file
        
        // Two chats, or two pages of one.
        var starts = started.makeAsyncIterator()
        let message = Task {
            await TimelineProxy(timeline: timeline, kind: .live, witlySends: proxy.witlySends)
                .sendMessage("Hello", html: nil, intentionalMentions: .empty)
        }
        _ = await starts.next()
        #expect(await proxy.witlyUnsentMessageCount() == 1)
        
        let attachment = Task {
            await TimelineProxy(timeline: timeline, kind: .detached, witlySends: proxy.witlySends)
                .sendFile(url: URL(filePath: "/file"), fileInfo: .init(mimetype: nil, size: nil, thumbnailInfo: nil, thumbnailSource: nil),
                          caption: nil) { _ in }
        }
        _ = await starts.next()
        client.subscribeToSendQueueUpdatesListenerClosure = { listener in
            listener.onUpdate(roomId: "!one:one.example.com", update: .newLocalEvent(transactionId: "a"))
            return TaskHandleSDKMock()
        }
        #expect(await proxy.witlyUnsentMessageCount() == 3, "With the one in a queue.")
        
        releaseMessage.finish()
        _ = await message.value
        #expect(await proxy.witlyUnsentMessageCount() == 2)
        releaseFile.finish()
        _ = await attachment.value
        #expect(await proxy.witlyUnsentMessageCount() == 1)
    }
    
    /// It goes through the same queue. Otherwise the message would stay for the others without a warning.
    @Test(.timeLimit(.minutes(1)))
    func aDeletionThatWaitsOutsideOfTheQueueIsCounted() async throws {
        let client = ClientSDKMock(.init(userID: Self.session.userId, session: Self.session))
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        let (started, start) = AsyncStream<Void>.makeStream()
        let (released, release) = AsyncStream<Void>.makeStream()
        let timeline = TimelineSDKMock()
        timeline.redactEventEventOrTransactionIdReasonClosure = { _, _ in
            start.yield()
            for await _ in released { }
        }
        
        var starts = started.makeAsyncIterator()
        let deletion = Task {
            await TimelineProxy(timeline: timeline, kind: .live, witlySends: proxy.witlySends)
                .redact(.eventID("$one"), reason: nil)
        }
        _ = await starts.next()
        #expect(await proxy.witlyUnsentMessageCount() == 1)
        
        release.finish()
        _ = await deletion.value
        #expect(await proxy.witlyUnsentMessageCount() == 0)
    }
    
    /// It could be counted twice, or not at all.
    @Test
    func aMessageThatGetsToItsQueueDuringTheCountIsCountedOnce() async throws {
        let client = ClientSDKMock(.init(userID: Self.session.userId, session: Self.session))
        let proxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                          userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        client.getRoomRoomIdClosure = { _ in RoomSDKMock(.init(membership: .joined)) }
        let sends = proxy.witlySends
        sends.start()
        
        let looks = OSAllocatedUnfairLock(initialState: 0)
        client.subscribeToSendQueueUpdatesListenerClosure = { listener in
            if looks.withLock({ $0 += 1; return $0 }) == 1 {
                await MainActor.run { sends.finish() }
            } else {
                listener.onUpdate(roomId: "!one:one.example.com", update: .newLocalEvent(transactionId: "a"))
            }
            return TaskHandleSDKMock()
        }
        #expect(await proxy.witlyUnsentMessageCount() == 1)
        #expect(looks.withLock { $0 } == 2)
        
        // Nobody knows the number while it keeps changing.
        client.subscribeToSendQueueUpdatesListenerClosure = { _ in
            await MainActor.run {
                sends.start()
                sends.finish()
            }
            return TaskHandleSDKMock()
        }
        #expect(await proxy.witlyUnsentMessageCount() == nil)
    }
    
    @Test
    func theSentenceSaysHowMany() async {
        let client = ClientProxyMock(.init(userID: Self.session.userId))
        #expect(await WitlyLogoutCheck.unsentMessages(client) == nil)
        client.witlyUnsentMessageCountReturnValue = 1
        #expect(await WitlyLogoutCheck.unsentMessages(client) == "1 unsent message. If you log out now, it’ll be lost.")
        client.witlyUnsentMessageCountReturnValue = 2
        #expect(await WitlyLogoutCheck.unsentMessages(client) == "2 unsent messages. If you log out now, they’ll be lost.")
        client.witlyUnsentMessageCountReturnValue = nil
        #expect(await WitlyLogoutCheck.unsentMessages(client) == "You may have unsent messages. If you log out now, they’ll be lost.")
        // Before the session is there, nothing is asked.
        #expect(await WitlyLogoutCheck.unsentMessages(nil) == nil)
    }
    
    @Test
    func everyQuestionOfTheLogOutButtonsNamesUnsentMessages() async throws {
        // With the warning that stands above the sentence, and the button above "Log out".
        let cases: [(SecureBackupControllerMock.Configuration, String?, String?)] = [
            (.init(), nil, nil),
            (.init(recoveryState: .disabled), Self.noCode, "Get a recovery code"),
            (.init(recoveryState: .incomplete), L10n.screenSignoutOtherVerifiedDeviceDialogContent, L10n.commonSettings),
            (.init(keyBackupState: .unknown), Self.noBackup, L10n.commonSettings)
        ]
        for (backup, warning, other) in cases {
            for unsent in [0, 2, nil] as [Int?] {
                let flow = Flow(deviceIDs: [Self.ownDevice, "instother"], backup: backup, unsent: unsent)
                await flow.coordinator.runLogoutFlow()
                let alert = try #require(flow.root.alertInfo)
                // Whatever else helps, Cancel is always there.
                #expect(alert.secondaryButton?.title == L10n.actionCancel)
                #expect(alert.secondaryButton?.role == .cancel)
                #expect(alert.verticalButtons?.map(\.title) == other.map { [$0] })
                // Only "Log out" is red.
                #expect(alert.primaryButton.role == .destructive)
                #expect(alert.verticalButtons?.allSatisfy { $0.role == nil } ?? true)
                if unsent == 0 {
                    #expect(alert.message == warning ?? UntranslatedL10n.screenWitlyLogoutConfirmMessage)
                    #expect(alert.primaryButton.title == (warning == Self.noBackup ? UntranslatedL10n.screenWitlyLogoutAnyway : UntranslatedL10n.screenWitlyAccountLogoutTitle))
                } else {
                    let sentence = Self.sentence(unsent)
                    #expect(alert.message == (warning.map { "\($0)\n\n\(sentence)" } ?? sentence))
                    #expect(alert.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
                }
            }
        }
    }
    
    @Test
    func logOutAnywayLogsOut() async throws {
        let flow = Flow(deviceIDs: [Self.ownDevice, "instother"], backup: .init(), unsent: 1)
        await flow.coordinator.runLogoutFlow()
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { action in
            if case .logout = action { true } else { false }
        }
        flow.root.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    /// That page asks by itself, see `SecureBackupLogoutConfirmationScreenViewModelTests`.
    @Test
    func thePageOfTheOnlyDeviceOpensWithoutAQuestion() async {
        let flow = Flow(deviceIDs: [Self.ownDevice], backup: .init(), unsent: 2)
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo == nil)
        #expect(flow.showsRecoveryKeyWarning)
    }
    
    /// Without an answer of the SDK, too.
    @Test(arguments: [2, nil] as [Int?])
    func forgotPINNamesUnsentMessages(unsent: Int?) async {
        let sentence = Self.sentence(unsent)
        let client = ClientProxyMock(.init(userID: Self.session.userId))
        client.witlyUnsentMessageCountReturnValue = unsent
        let check = WitlyLogoutCheck(clientProxy: client)
        
        // Nothing else would be lost.
        client.secureBackupController = SecureBackupControllerMock(.init())
        var warning = await check.warning(id: 0) { }
        #expect(warning?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(warning?.message == sentence)
        #expect(warning?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
        #expect(warning?.secondaryButton?.title == L10n.actionCancel)
        
        client.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
        warning = await check.warning(id: 0) { }
        #expect(warning?.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(warning?.message == "\(Self.noCode)\n\n\(sentence)")
        #expect(warning?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
    }
    
    @Test(arguments: [2, nil] as [Int?])
    func forgotPINOnBothPagesOnlyLogsOutAfterTheQuestion(unsent: Int?) async throws {
        let client = ClientProxyMock(.init(userID: Self.session.userId))
        client.secureBackupController = SecureBackupControllerMock(.init())
        client.witlyUnsentMessageCountReturnValue = unsent
        let appLockService = AppLockServiceMock.mock()
        appLockService.witlyLogoutCheck.clientProxy = client
        
        let lockScreen = AppLockScreenViewModel(appLockService: appLockService)
        lockScreen.context.send(viewAction: .forgotPIN)
        let asked = deferFulfillment(lockScreen.context.$viewState) { $0.bindings.alertInfo?.id == .witlyLosesMessages }
        let tooEarly = deferFailure(lockScreen.actions, timeout: .seconds(1)) { $0 == .forceLogout }
        lockScreen.context.alertInfo?.primaryButton.action?()
        try await asked.fulfill()
        try await tooEarly.fulfill()
        #expect(lockScreen.context.alertInfo?.message == Self.sentence(unsent))
        let loggedOut = deferFulfillment(lockScreen.actions) { $0 == .forceLogout }
        lockScreen.context.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
        
        let settings = AppLockSetupPINScreenViewModel(initialMode: .unlock, isMandatory: false, appLockService: appLockService)
        settings.context.send(viewAction: .forgotPIN)
        let askedToo = deferFulfillment(settings.context.$viewState) { $0.bindings.alertInfo?.id == .witlyLosesMessages }
        let tooEarlyToo = deferFailure(settings.actions, timeout: .seconds(1)) { $0 == .forceLogout }
        settings.context.alertInfo?.primaryButton.action?()
        try await askedToo.fulfill()
        try await tooEarlyToo.fulfill()
        #expect(settings.context.alertInfo?.message == Self.sentence(unsent))
        let loggedOutToo = deferFulfillment(settings.actions) { $0 == .forceLogout }
        settings.context.alertInfo?.primaryButton.action?()
        try await loggedOutToo.fulfill()
    }
    
    // MARK: - Private
    
    private static func sentence(_ unsent: Int?) -> String {
        unsent.map { UntranslatedL10n.screenWitlyLogoutUnsent($0) } ?? UntranslatedL10n.screenWitlyLogoutMaybeUnsent
    }
    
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
        
        init(deviceIDs: [String], backup: SecureBackupControllerMock.Configuration, deviceID: String = ownDevice, unsent: Int? = 0) {
            let clientProxy = ClientProxyMock(.init(userID: session.userId, deviceID: deviceID))
            clientProxy.secureBackupController = SecureBackupControllerMock(backup)
            clientProxy.witlyUnsentMessageCountReturnValue = unsent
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
