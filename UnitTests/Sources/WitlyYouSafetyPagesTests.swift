//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import os
import SwiftUI
import Testing

/// What the pages of the redesign say that remove, block and sign out. What they do is tested with today's view models.
@MainActor
struct WitlyYouSafetyPagesTests {
    // MARK: - Connected apps
    
    private func summary(_ status: WitlyPlatformStatus, removal: WitlyPlatformRemoval = .idle, canRetry: Bool = false,
                         platform: WitlyPlatform = .whatsapp, isConnectable: Bool = true) -> WitlyAppSummary {
        .init(row: .init(platform: platform, status: status, removal: removal, canRetrySetup: canRetry), isConnectable: isConnectable)
    }
    
    @Test
    func anAppSaysHowItIsDoing() {
        #expect(summary(.connected).value == "Up to date")
        #expect(summary(.disconnected).value == "Stopped")
        #expect(summary(.disconnected).title == "WhatsApp stopped")
        #expect(summary(.disconnected).action == .reconnect)
        #expect(summary(.notConfigured).value == "Connect")
        #expect(summary(.readyToLink).message == "Connect WhatsApp to see chats in your inbox.")
        #expect(summary(.needsAttention, canRetry: true).value == "Try again")
        #expect(summary(.needsAttention, canRetry: true).note == "Setup didn’t finish")
    }
    
    /// All chats of the app are deleted, so nothing may say that some only might be.
    @Test(arguments: [WitlyPlatform.whatsapp, .instagram, .slack])
    func removingAnAppSaysThatItsChatsAreDeleted(platform: WitlyPlatform) {
        let name = platform.name
        #expect(UntranslatedL10n.screenWitlyPlatformsRemoveFoot(name)
            == "Deletes its chats from Witly. Your \(name) account and your chats there stay as they are.")
        #expect(UntranslatedL10n.screenWitlyPlatformsRemoveMessage(name)
            == "All your \(name) chats and their messages are deleted from Witly, on all your devices. "
            + "Your \(name) account, your chats there and your other apps stay as they are. "
            + "If you connect \(name) again, its chats come back as new ones, and older messages may be missing.")
    }
    
    @Test
    func nothingIsOfferedThatCanNotBeDone() {
        // Slack never gets "Try again" after a failed setup.
        let failed = summary(.needsAttention, platform: .slack)
        #expect(failed.value == nil)
        #expect(failed.action == nil)
        #expect(failed.isBeyondRetry)
        #expect(failed.canReport)
        #expect(failed.note == "Setup didn’t finish")
        #expect(failed.title == "Setup didn’t finish")
        #expect(failed.message == "Slack couldn’t be set up.")
        #expect(!summary(.needsAttention, canRetry: true).isBeyondRetry)
        #expect(!summary(.needsAttention, removal: .queued, platform: .slack).isBeyondRetry)
        
        let unavailable = summary(.notConfigured, platform: .slack, isConnectable: false)
        #expect(unavailable.value == nil)
        #expect(unavailable.action == nil)
        #expect(unavailable.message == unavailable.note)
        #expect(unavailable.message != nil)
    }
    
    /// A setup that must not be started again leads to the report.
    @Test
    func aFailedSetupLeadsToTheReport() {
        func failed(opensReport: Bool = false, removal: WitlyPlatformRemoval = .idle) -> WitlyAppSummary {
            .init(row: .init(platform: .slack, status: .needsAttention, removal: removal), isConnectable: true, opensReport: opensReport)
        }
        #expect(failed(opensReport: true).rowTarget == .report)
        #expect(failed(opensReport: true).value == "Report a problem")
        #expect(failed(opensReport: true).message == "Slack couldn’t be set up.")
        #expect(failed().rowTarget == .page)
        // Where Witly can't take reports.
        #expect(failed().message == "Slack couldn’t be set up.")
        #expect(failed(opensReport: true, removal: .queued).rowTarget == .nothing)
        
        // Every other app keeps its page, which has more than the report.
        for status in [WitlyPlatformStatus.connected, .disconnected, .notConfigured, .needsAttention] {
            let row = WitlyPlatformRow(platform: .whatsapp, status: status, canRetrySetup: true)
            #expect(WitlyAppSummary(row: row, isConnectable: true, opensReport: true).rowTarget == .page)
        }
        #expect(summary(.checking).rowTarget == .nothing)
    }
    
    @Test
    func anAppThatIsBeingRemovedIsNotCalledUpToDate() {
        for removal in [WitlyPlatformRemoval.removing, .queued, .failed] {
            #expect(summary(.connected, removal: removal).value == nil)
            #expect(summary(.connected, removal: removal).title != "Up to date")
        }
        #expect(!summary(.connected, removal: .queued).opens)
        // It is still there, so it can be tried again.
        #expect(summary(.connected, removal: .failed).opens)
    }
    
    @Test
    func anAppWithNothingToSayOrDoHasNoPage() {
        for status in [WitlyPlatformStatus.connected, .connectedImportingHistory, .disconnected, .notConfigured, .readyToLink, .needsAttention] {
            #expect(summary(status).opens)
        }
        for status in [WitlyPlatformStatus.checking, .settingUp, .interrupted, .removing, .unknown] {
            #expect(!summary(status).opens)
            #expect(summary(status).value == nil)
            #expect(summary(status).note != nil)
        }
    }
    
    /// The page closes once the app is gone, and must not take a report with it that was opened from there.
    @Test
    func aReportIsNotOfferedWhileAnAppIsRemoved() {
        for removal in [WitlyPlatformRemoval.removing, .queued] {
            for status in [WitlyPlatformStatus.connected, .disconnected, .removing] {
                #expect(!summary(status, removal: removal).canReport)
                #expect(!summary(status, removal: removal).canRemove)
            }
        }
        #expect(!summary(.removing).canReport)
        #expect(summary(.connected).canRemove)
        #expect(!summary(.connected).canReport)
        #expect(summary(.connected, removal: .failed).canRemove)
        #expect(summary(.disconnected).canRemove)
        #expect(summary(.disconnected).canReport)
        // It couldn't be removed, but everything else that a stopped app has is still there.
        let notRemoved = summary(.disconnected, removal: .failed)
        #expect(notRemoved.canRemove)
        #expect(notRemoved.canReport)
        #expect(notRemoved.action == .reconnect)
        #expect(notRemoved.opens)
        #expect(notRemoved.title == "Couldn’t remove WhatsApp")
        #expect(notRemoved.message == "Please try again.")
        // Nothing is known about it then, such as offline.
        let unknown = summary(.unknown, removal: .failed)
        #expect(unknown.title == "Couldn’t remove WhatsApp")
        #expect(unknown.message == "We can’t check this right now.")
        #expect(unknown.action == .refresh)
        #expect(unknown.canReport)
        for status in [WitlyPlatformStatus.notConfigured, .readyToLink, .needsAttention] {
            #expect(summary(status).canReport)
            #expect(!summary(status).canRemove)
        }
    }
    
    // MARK: - Recovery code
    
    private static let states = [SecureBackupRecoveryState.enabled, .disabled, .incomplete]
    private static let copies = [WitlySavedRecoveryCode.Copy.works, .missing, .unknown]
    
    /// Each text names only what the page can do then: get a new code, or enter it.
    @Test(arguments: [(SecureBackupRecoveryState.enabled, "Get a new one", nil), (.disabled, "Get a new one", "Get a new code"),
                      (.incomplete, "Enter it to check", "I already have a code")] as [(SecureBackupRecoveryState, String, String?)])
    func aCodeThatIsNotConfirmed(state: SecureBackupRecoveryState, does: String, action: String?) throws {
        for copy in Self.copies {
            let summary = try #require(WitlyRecoverySummary(state: state, saveState: .notConfirmed, savedCopy: copy))
            #expect(summary.title == "Code not confirmed")
            #expect(summary.message == "We’re not sure your recovery code saved properly. \(does), so losing your phone doesn’t mean losing your chats.")
            #expect(summary.action == action)
            // Where there is no button, the row that replaces the code is there.
            #expect(summary.hasCode == (action == nil))
        }
    }
    
    @Test
    func theCodeIsSavedOnlyWhereThisPhoneHasOneThatWorks() throws {
        let works = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .works))
        #expect(works.title == "Code saved")
        #expect(works.canShowCode)
        
        let missing = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .missing))
        #expect(missing.title == "Code not on this phone")
        #expect(missing.message == "Use the one you saved to open old messages on a new phone. If you can’t find it, get a new one. The old one then stops working.")
        #expect(missing.hasCode)
        #expect(!missing.canShowCode)
        
        let unknown = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .unknown))
        #expect(unknown.title == nil)
        #expect(unknown.message == works.message)
        #expect(unknown.canShowCode)
        
        for state in Self.states {
            for copy in Self.copies where state != .enabled || copy != .works {
                #expect(WitlyRecoverySummary(state: state, saveState: .settled, savedCopy: copy)?.title != "Code saved")
            }
        }
    }
    
    @Test
    func withoutACodeThePageOffersOne() {
        let missing = WitlyRecoverySummary(state: .disabled, saveState: .settled, savedCopy: .missing)
        #expect(missing?.title == "Save your recovery code")
        #expect(missing?.action == "Get my code")
        #expect(missing?.hasCode == false)
        let elsewhere = WitlyRecoverySummary(state: .incomplete, saveState: .settled, savedCopy: .missing)
        #expect(elsewhere?.title == "Enter recovery code")
        #expect(elsewhere?.action == "I already have a code")
        for state in [SecureBackupRecoveryState.unknown, .settingUp] {
            #expect(WitlyRecoverySummary(state: state, saveState: .notConfirmed, savedCopy: .works) == nil)
        }
    }
    
    @Test("When the server has lost the backup the code from before goes first, unless nobody can tell whether there is one",
          arguments: [(WitlyLostBackup.hasCode, "Enter the recovery code you saved to start your backup again. If you can’t find it, get a new one. The old one then stops working.",
                       ["Enter recovery code", "Get a new code"]),
                      (.unsure, "Get a recovery code to start your backup again.", ["Get a new code", "Enter recovery code"]),
                      (.noCode, "Get a recovery code to start your backup again.", ["Get a new code"])])
    func lostBackup(lostBackup: WitlyLostBackup, message: String, buttons: [String]) {
        #expect(lostBackup.title == "Your messages aren’t being backed up")
        #expect(lostBackup.message == message)
        #expect(lostBackup.buttons.map(\.title) == buttons)
    }
    
    nonisolated struct Gone: Sendable {
        var recovery = SecureBackupRecoveryState.incomplete
        var backup = SecureBackupKeyBackupState.unknown
        var isLost: Bool? = true
        var isSwitchedOff: Bool? = false
        var isGoneFromServer = true
        var isCertain = true
        var unclear: WitlyUnclearCode?
        let says: WitlyLostBackup?
    }
    
    @Test("Only the server's own answer makes a backup a lost one, and a code that is in doubt isn't asked for first",
          arguments: [Gone(says: .hasCode), Gone(recovery: .enabled, isGoneFromServer: false, says: .hasCode), Gone(isCertain: false, says: .unsure),
                      Gone(recovery: .enabled, unclear: .replacesOld, says: .unsure),
                      // There is no code.
                      Gone(recovery: .disabled, isLost: false, says: .noCode), Gone(recovery: .disabled, isLost: nil, says: .noCode),
                      Gone(recovery: .disabled, isLost: false, isGoneFromServer: false, says: nil), Gone(recovery: .disabled, backup: .enabled, isLost: false, says: nil),
                      Gone(recovery: .disabled, isLost: false, isSwitchedOff: true, says: nil), Gone(recovery: .disabled, isLost: false, isSwitchedOff: nil, says: nil),
                      // Nobody knows more.
                      Gone(isLost: nil, says: nil), Gone(recovery: .enabled, isLost: false, says: nil)])
    func whatIsLost(gone: Gone) {
        let controller = SecureBackupControllerMock(.init(recoveryState: gone.recovery, keyBackupState: gone.backup, witlyIsBackupLost: gone.isLost))
        controller.witlyIsBackupSwitchedOff = gone.isSwitchedOff
        controller.witlyUnclearCode = gone.unclear
        controller.witlyHasBackupOnServer = gone.isGoneFromServer ? false : nil
        for includesUnused in [true, false] {
            #expect(WitlyLostBackup(controller, isCodeCertain: gone.isCertain, includesUnused: includesUnused) == gone.says)
        }
    }
    
    @Test("A backup on the server that this phone doesn't use is said on the page only, and only if the code alone is missing",
          arguments: [SecureBackupRecoveryState.enabled, .disabled, .incomplete, .unknown], [SecureBackupKeyBackupState.unknown, .enabled])
    func whatIsUnused(recovery: SecureBackupRecoveryState, backup: SecureBackupKeyBackupState) {
        let controller = SecureBackupControllerMock(.init(recoveryState: recovery, keyBackupState: backup, witlyIsBackupSwitchedOff: false, witlyIsBackupLost: false))
        controller.witlyHasBackupOnServer = true
        let isUnused = [.enabled, .incomplete].contains(recovery) && backup == .unknown
        #expect(WitlyLostBackup(controller, isCodeCertain: true, includesUnused: true) == (isUnused ? .unused : nil))
        #expect(WitlyLostBackup(controller, isCodeCertain: false, includesUnused: true) == (isUnused && recovery == .enabled ? .unused : nil))
        #expect(WitlyLostBackup(controller, isCodeCertain: true) == nil)
    }
    
    private func makeRecoveryPage(_ controller: SecureBackupControllerMock, askAgainTime: Duration = .seconds(5), answerTime: Duration = .seconds(8),
                                  network: CurrentValuePublisher<NetworkMonitorReachability, Never> = .init(.reachable),
                                  server: CurrentValuePublisher<HomeserverReachability, Never> = .init(.reachable),
                                  isOnlyDevice: @escaping () async -> Bool = { false }) -> SecureBackupScreenViewModel {
        .init(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
              chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL, witlyAskAgainTime: askAgainTime,
              witlyAnswerTime: answerTime, witlyNetwork: network, witlyServer: server, witlyIsOnlyDevice: isOnlyDevice)
    }
    
    @Test("For a backup that only needs the code the page says what the code does")
    func wordsForAnUnusedBackup() {
        #expect(WitlyLostBackup.unused.title == "Enter your recovery code")
        #expect(WitlyLostBackup.unused.message == "It opens your old messages on this phone and turns on the backup here.")
        #expect(WitlyLostBackup.unused.buttons.map(\.title) == ["Enter recovery code"])
    }
    
    @Test("The page says where to look for the code, and speaks of another phone only if there can be one", arguments: [true, false])
    func whereToLookForTheCode(isOnlyDevice: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .unknown, witlyIsBackupOnServer: true, witlyIsBackupLost: false))
        let page = makeRecoveryPage(controller) { isOnlyDevice }
        #expect(page.context.viewState.witlyFindCodeNote == nil)
        try await waitUntil { page.context.viewState.witlyFindCodeNote != nil }
        #expect(page.context.viewState.witlyFindCodeNote == (isOnlyDevice
                ? "Can’t find it? It may be in your password manager, your photos, your notes or on paper."
                : "Can’t find it? On your other phone, go to You → Privacy and lock → Recovery code. You can see it there or get a new one."))
    }
    
    @Test("Only a clear answer says that there is no other device", arguments: [true, false])
    func onlyAClearAnswerSaysOnlyDevice(isGuess: Bool) async {
        let clientProxy = ClientProxyMock(.init(userID: "@only-\(isGuess):example.com", deviceID: "PHONE"))
        clientProxy.isOnlyDeviceLeftReturnValue = .success(true)
        WitlyOwnDevices.setIsGuess(isGuess, userID: clientProxy.userID, deviceID: "PHONE")
        defer { WitlyOwnDevices.setIsGuess(false, userID: clientProxy.userID, deviceID: "PHONE") }
        #expect(await WitlyOwnDevices.isSurelyOnlyDevice(clientProxy) == !isGuess)
        clientProxy.isOnlyDeviceLeftReturnValue = .success(false)
        #expect(await !WitlyOwnDevices.isSurelyOnlyDevice(clientProxy))
        clientProxy.isOnlyDeviceLeftReturnValue = .failure(.failedResolvingRoomAlias)
        #expect(await !WitlyOwnDevices.isSurelyOnlyDevice(clientProxy))
    }
    
    @Test("With a recovery in order and a backup that is surely not lost and not there the page offers both codes")
    func noBackupAndNotLost() async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .unknown, witlyIsBackupOnServer: false, witlyIsBackupLost: false))
        let page = makeRecoveryPage(controller)
        try await waitUntil { page.context.viewState.recoveryState == .enabled && !page.context.viewState.witlyIsAskingServer }
        #expect(page.context.viewState.witlyLostBackup == nil)
        #expect(page.context.viewState.witlyOffersBothCodes && page.context.viewState.witlyShowsBackupSwitch)
        #expect(!page.context.viewState.witlyIsLookingForBackup && !page.context.viewState.witlyCanNotCheckBackup)
        #expect(WitlyLostBackup.unsure.buttons == [.newCode, .enterCode])
        
        var entersCode = false
        let cancellable = page.actions.sink {
            if case .witlyEnterRecoveryKey = $0 {
                entersCode = true
            }
        }
        defer { cancellable.cancel() }
        page.context.send(viewAction: .recoveryKey)
        #expect(page.context.alertInfo != nil && !entersCode, "A new code still asks first.")
        page.context.alertInfo = nil
        page.context.send(viewAction: WitlyLostBackup.Button.enterCode.viewAction)
        #expect(entersCode && page.context.alertInfo == nil)
        
        let running = makeRecoveryPage(.init(.init(recoveryState: .enabled, keyBackupState: .enabled, witlyIsBackupLost: false)))
        try await waitUntil { running.context.viewState.recoveryState == .enabled && running.context.viewState.keyBackupState == .enabled }
        #expect(!running.context.viewState.witlyOffersBothCodes)
    }
    
    @Test("Without an answer from the server the page says so, offers no code and no switch, and changes by itself or after a tap once there is one",
          arguments: [true, false])
    func noAnswer(isTapped: Bool) async throws {
        #expect(UntranslatedL10n.screenWitlySecurityBackupUncheckedTitle == "We can’t check your backup right now")
        #expect(UntranslatedL10n.screenWitlySecurityBackupUncheckedMessage == "Witly can’t connect at the moment. We’ll check again as soon as it can.")
        let controller = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .unknown, witlyIsBackupOnServer: nil))
        let page = makeRecoveryPage(controller, askAgainTime: isTapped ? .seconds(600) : .milliseconds(20))
        try await waitUntil { page.context.viewState.witlyCanNotCheckBackup }
        let state = page.context.viewState
        #expect(state.witlyLostBackup == nil && !state.witlyOffersBothCodes && !state.witlyShowsBackupSwitch && !state.witlyIsLookingForBackup)
        
        if isTapped {
            page.context.send(viewAction: .witlyCheckBackup)
            #expect(page.context.viewState.witlyIsTryingAgain && page.context.viewState.witlyCanNotCheckBackup, "The page stays while it tries.")
            try await waitUntil { !page.context.viewState.witlyIsTryingAgain }
            #expect(page.context.viewState.witlyCanNotCheckBackup)
        }
        controller.witlyIsBackupOnServerClosure = { [weak controller] in
            controller?.witlyHasBackupOnServer = true
            return true
        }
        if isTapped {
            page.context.send(viewAction: .witlyCheckBackup)
        }
        try await waitUntil { page.context.viewState.witlyLostBackup == .unused }
        #expect(!page.context.viewState.witlyCanNotCheckBackup)
        #expect(!controller.enableCalled && !controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled, "It only asks.")
    }
    
    @Test("After a start without a connection the page says that it can't check and shows no switch, also if the question hangs, until the server has answered",
          arguments: [true, false], [true, false])
    func startWithoutConnection(hangs: Bool, hasBackup: Bool) async throws {
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.unknown)
        let keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled) // The SDK says so until it has asked.
        let controller = SecureBackupControllerMock(.init())
        controller.recoveryState = recoveryState.asCurrentValuePublisher()
        controller.keyBackupState = keyBackupState.asCurrentValuePublisher()
        controller.witlyIsBackupOnServerClosure = {
            if hangs {
                try? await Task.sleep(for: .seconds(20))
            }
            return nil
        }
        let page = makeRecoveryPage(controller, askAgainTime: .milliseconds(20), answerTime: .milliseconds(100))
        #expect(page.context.viewState.witlyIsAskingServer && !page.context.viewState.witlyCanNotCheckBackup)
        #expect(!page.context.viewState.witlyShowsBackupSwitch)
        try await waitUntil { page.context.viewState.witlyCanNotCheckBackup }
        #expect(page.context.viewState.keyBackupState == .enabled && !page.context.viewState.witlyShowsBackupSwitch)
        #expect(!page.context.viewState.witlyOffersBothCodes && page.context.viewState.witlyLostBackup == nil)
        
        page.context.send(viewAction: .witlyCheckBackup)
        #expect(page.context.viewState.witlyIsTryingAgain && page.context.viewState.witlyCanNotCheckBackup, "The page stays while it tries.")
        try await waitUntil { !page.context.viewState.witlyIsTryingAgain }
        #expect(page.context.viewState.witlyCanNotCheckBackup && !page.context.viewState.witlyShowsBackupSwitch)
        
        controller.witlyIsBackupOnServerClosure = { [weak controller] in
            controller?.witlyHasBackupOnServer = hasBackup
            controller?.witlyIsBackupLost = !hasBackup
            if !hasBackup {
                keyBackupState.send(.unknown)
            }
            return hasBackup
        }
        try await waitUntil { !page.context.viewState.witlyCanNotCheckBackup }
        recoveryState.send(hasBackup ? .enabled : .incomplete)
        try await waitUntil { page.context.viewState.recoveryState != .unknown && page.context.viewState.witlyLostBackup == (hasBackup ? nil : .hasCode) }
        #expect(page.context.viewState.witlyShowsBackupSwitch == hasBackup)
        #expect(!controller.enableCalled && !controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled, "It only asks.")
    }
    
    @Test("Until the server has answered once the page shows neither a code nor a switch, also when the phone says that both are in order, and it asks at once",
          arguments: [true, false], [true, false])
    func recoveryKnownBeforeAnswer(isKnownWhenOpened: Bool, hasBackup: Bool) async throws {
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(isKnownWhenOpened ? .enabled : .unknown)
        let keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled)
        let controller = SecureBackupControllerMock(.init())
        controller.recoveryState = recoveryState.asCurrentValuePublisher()
        controller.keyBackupState = keyBackupState.asCurrentValuePublisher()
        controller.witlyIsBackupOnServerClosure = { nil }
        let page = makeRecoveryPage(controller, askAgainTime: .seconds(600))
        try await waitUntil { page.context.viewState.witlyCanNotCheckBackup && page.context.viewState.keyBackupState == .enabled }
        #expect(!page.context.viewState.witlyShowsBackupSwitch)
        
        let hasAnswer = OSAllocatedUnfairLock(initialState: false)
        let asked = controller.witlyIsBackupOnServerCallsCount
        controller.witlyIsBackupOnServerClosure = answer(hasBackup, of: controller, keyBackupState, once: hasAnswer)
        if isKnownWhenOpened {
            page.context.send(viewAction: .witlyCheckBackup)
        } else {
            recoveryState.send(.enabled)
        }
        try await waitUntil { page.context.viewState.recoveryState == .enabled && controller.witlyIsBackupOnServerCallsCount > asked }
        #expect(page.context.viewState.witlyCanNotCheckBackup && !page.context.viewState.witlyShowsBackupSwitch)
        
        hasAnswer.withLock { $0 = true }
        try await waitUntil { !page.context.viewState.witlyCanNotCheckBackup }
        #expect(page.context.viewState.witlyShowsBackupSwitch == hasBackup)
        #expect(page.context.viewState.witlyLostBackup == (hasBackup ? nil : .hasCode))
        #expect(!controller.enableCalled && !controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled, "It only asks.")
    }
    
    @Test("Once the connection is back the open page shows its wheel, then that it can't check, and a code and a switch only after the server has answered again",
          arguments: [true, false], [true, false])
    func connectionComesBack(isNetwork: Bool, hasBackup: Bool) async throws {
        let keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled)
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
        let server = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        controller.keyBackupState = keyBackupState.asCurrentValuePublisher()
        controller.witlyHasBackupOnServer = true
        let page = makeRecoveryPage(controller, askAgainTime: .milliseconds(20), answerTime: .milliseconds(300),
                                    network: network.asCurrentValuePublisher(), server: server.asCurrentValuePublisher())
        try await waitUntil { page.context.viewState.recoveryState == .enabled && !page.context.viewState.witlyIsAskingServer }
        #expect(page.context.viewState.witlyShowsBackupSwitch)
        
        let hasAnswer = OSAllocatedUnfairLock(initialState: false)
        controller.witlyIsBackupOnServerClosure = answer(hasBackup, of: controller, keyBackupState, once: hasAnswer)
        if isNetwork {
            network.send(.unreachable)
            network.send(.reachable)
        } else {
            server.send(.unreachable)
            server.send(.reachable)
        }
        try await waitUntil { page.context.viewState.witlyIsProvingBackup }
        #expect(!page.context.viewState.witlyShowsBackupSwitch && !page.context.viewState.witlyCanNotCheckBackup)
        try await waitUntil { page.context.viewState.witlyCanNotCheckBackup }
        #expect(!page.context.viewState.witlyShowsBackupSwitch && !page.context.viewState.witlyIsProvingBackup)
        
        hasAnswer.withLock { $0 = true }
        try await waitUntil { !page.context.viewState.witlyCanNotCheckBackup }
        #expect(page.context.viewState.witlyShowsBackupSwitch == hasBackup)
        #expect(page.context.viewState.witlyLostBackup == (hasBackup ? nil : .hasCode))
    }
    
    @Test("A second page that opens after a reconnect without an answer doesn't go by the old one either, and goes on asking")
    func secondPageAfterReconnectWithoutAnswer() async throws {
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        controller.witlyHasBackupOnServer = true
        var first: SecureBackupScreenViewModel? = makeRecoveryPage(controller, askAgainTime: .seconds(600), network: network.asCurrentValuePublisher())
        try await waitUntil { first?.context.viewState.witlyShowsBackupSwitch == true && first?.context.viewState.witlyIsAskingServer == false }
        controller.witlyIsBackupOnServerClosure = { nil }
        network.send(.unreachable)
        network.send(.reachable)
        try await waitUntil { first?.context.viewState.witlyCanNotCheckBackup == true }
        first = nil
        
        let hasAnswer = OSAllocatedUnfairLock(initialState: false)
        controller.witlyIsBackupOnServerClosure = { hasAnswer.withLock { $0 } ? true : nil }
        let second = makeRecoveryPage(controller, askAgainTime: .milliseconds(20), network: network.asCurrentValuePublisher())
        #expect(second.context.viewState.witlyNeedsAnswer && second.context.viewState.witlyIsAskingServer)
        try await waitUntil { second.context.viewState.witlyCanNotCheckBackup }
        #expect(second.context.viewState.keyBackupState == .enabled && !second.context.viewState.witlyShowsBackupSwitch)
        
        hasAnswer.withLock { $0 = true }
        try await waitUntil { second.context.viewState.witlyShowsBackupSwitch }
        #expect(!makeRecoveryPage(controller).context.viewState.witlyNeedsAnswer, "From here on the next page shows all at once.")
    }
    
    @Test("A page that opens with an old yes and gets no answer ends in that it can't check, also if the question hangs, and goes on asking", arguments: [true, false])
    func oldAnswerWithoutNewOne(hangs: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        controller.witlyHasBackupOnServer = true
        controller.witlyIsBackupOnServerClosure = {
            if hangs {
                try? await Task.sleep(for: .seconds(20))
            }
            return nil
        }
        let page = makeRecoveryPage(controller, askAgainTime: .milliseconds(20), answerTime: .milliseconds(100))
        #expect(!page.context.viewState.witlyNeedsAnswer, "Nobody noticed that the connection was gone.")
        try await waitUntil { page.context.viewState.witlyCanNotCheckBackup }
        #expect(page.context.viewState.keyBackupState == .enabled && !page.context.viewState.witlyShowsBackupSwitch)
        #expect(controller.witlyIsAnswerOld == true)
        
        controller.witlyIsBackupOnServerClosure = { true }
        try await waitUntil { page.context.viewState.witlyShowsBackupSwitch }
        #expect(!page.context.viewState.witlyCanNotCheckBackup && controller.witlyIsAnswerOld == false)
    }
    
    @Test("A code on screen stays during the wheel and when nothing answers, and goes with the page that says that the backup is gone", arguments: [true, false])
    func connectionComesBackUnderShownCode(hasBackup: Bool) async throws {
        let keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled)
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        controller.keyBackupState = keyBackupState.asCurrentValuePublisher()
        controller.witlyHasBackupOnServer = true
        let page = makeRecoveryPage(controller, askAgainTime: .milliseconds(20), answerTime: .milliseconds(300), network: network.asCurrentValuePublisher())
        try await waitUntil { page.context.viewState.witlyShowsBackupSwitch && !page.context.viewState.witlyIsAskingServer }
        page.context.witlyIsCodeShown = true
        #expect(!page.context.viewState.witlyKeepsShownCode, "Nothing is asked yet.")
        
        let hasAnswer = OSAllocatedUnfairLock(initialState: false)
        controller.witlyIsBackupOnServerClosure = answer(hasBackup, of: controller, keyBackupState, once: hasAnswer)
        network.send(.unreachable)
        network.send(.reachable)
        try await waitUntil { page.context.viewState.witlyIsProvingBackup }
        #expect(page.context.viewState.witlyKeepsShownCode && !page.context.viewState.witlyShowsBackupSwitch)
        try await waitUntil { page.context.viewState.witlyCanNotCheckBackup }
        #expect(page.context.viewState.witlyKeepsShownCode && !page.context.viewState.witlyShowsBackupSwitch)
        page.context.witlyIsCodeShown = false
        #expect(!page.context.viewState.witlyKeepsShownCode, "Once hidden it can't be shown before the answer.")
        page.context.witlyIsCodeShown = true
        
        hasAnswer.withLock { $0 = true }
        try await waitUntil { !page.context.viewState.witlyCanNotCheckBackup }
        #expect(!page.context.viewState.witlyKeepsShownCode && page.context.viewState.witlyShowsBackupSwitch == hasBackup)
        #expect(page.context.viewState.witlyLostBackup == (hasBackup ? nil : .hasCode))
    }
    
    /// What the server says about the backup, as soon as it may.
    private func answer(_ hasBackup: Bool, of controller: SecureBackupControllerMock, _ keyBackupState: CurrentValueSubject<SecureBackupKeyBackupState, Never>,
                        once hasAnswer: OSAllocatedUnfairLock<Bool>) -> () async -> Bool? {
        { [weak controller] in
            while !hasAnswer.withLock({ $0 }) {
                try? await Task.sleep(for: .milliseconds(5))
            }
            controller?.witlyHasBackupOnServer = hasBackup
            controller?.witlyIsBackupLost = !hasBackup
            if !hasBackup {
                keyBackupState.send(.unknown)
            }
            return hasBackup
        }
    }
    
    /// As on the second phone, once the first one has started the backup again.
    @Test("With a backup on the server that this phone doesn't use the page never shows its switch as off, asks for the code, and is as usual after it")
    func backupThatThisPhoneDoesNotUse() async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .unknown, witlyIsBackupLost: false))
        let hasAnswer = OSAllocatedUnfairLock(initialState: false)
        let answer = try #require(controller.witlyIsBackupOnServerClosure)
        controller.witlyIsBackupOnServerClosure = {
            while !hasAnswer.withLock({ $0 }) {
                try? await Task.sleep(for: .milliseconds(5))
            }
            return await answer()
        }
        let page = makeRecoveryPage(controller)
        try await waitUntil { page.context.viewState.recoveryState == .enabled }
        #expect(page.context.viewState.witlyIsLookingForBackup && page.context.viewState.witlyOffersBothCodes)
        #expect(!page.context.viewState.witlyShowsBackupSwitch)
        
        hasAnswer.withLock { $0 = true }
        try await waitUntil { page.context.viewState.witlyLostBackup == .unused }
        #expect(page.context.viewState.witlyLostBackup?.buttons == [.enterCode], "The SDK makes no new code there.")
        #expect(!page.context.viewState.witlyIsLookingForBackup && !page.context.viewState.witlyOffersBothCodes && !page.context.viewState.witlyShowsBackupSwitch)
        page.context.send(viewAction: .recoveryKey)
        #expect(page.context.alertInfo != nil, "A new code still asks first.")
        #expect(!controller.enableCalled && !controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled)
        
        // The typed code opens it here.
        controller.witlyIsBackupLost = true
        _ = await controller.confirmRecoveryKey("typed-code")
        try await waitUntil { page.context.viewState.witlyLostBackup == nil && page.context.viewState.keyBackupState == .enabled }
        #expect(page.context.viewState.witlyShowsBackupSwitch)
    }
    
    @Test("After a start without a connection the page says that it is still checking a new code, and has no button",
          arguments: [WitlyUnclearCode.replacesOld, .first])
    func stillCheckingAfterAStartOffline(code: WitlyUnclearCode) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .unknown, keyBackupState: .unknown))
        controller.witlyUnclearCode = code
        let page = makeRecoveryPage(controller)
        try await waitUntil { page.context.viewState.witlyUnclearCode == code }
        #expect(page.context.viewState.witlyIsStillChecking)
        #expect(!page.context.viewState.witlyOffersBothCodes && !page.context.viewState.witlyShowsBackupSwitch)
        
        let summary = try #require(WitlyRecoverySummary(state: .unknown, saveState: .settled, savedCopy: .unknown, unclearCode: code))
        #expect(summary.title == "We’re still checking your new code")
        #expect(summary.message == code.stillCheckingMessage)
        #expect(summary.action == nil && !summary.hasCode && !summary.canShowCode && !summary.asksToKeep)
        #expect(WitlyRecoverySummary(state: .unknown, saveState: .settled, savedCopy: .unknown) == nil, "Without a new code there is nothing to say yet.")
    }
    
    @Test("With a lost backup and an incomplete recovery the page says that it is still checking too, and keeps both buttons", arguments: [true, false])
    func stillCheckingWithALostBackup(isLost: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .incomplete, keyBackupState: .unknown, witlyIsBackupLost: isLost))
        controller.witlyUnclearCode = .replacesOld
        let page = makeRecoveryPage(controller)
        try await waitUntil { page.context.viewState.witlyUnclearCode == .replacesOld && page.context.viewState.recoveryState == .incomplete }
        // Otherwise the code that somebody has goes first.
        #expect(page.context.viewState.witlyIsStillChecking == isLost)
        #expect(page.context.viewState.witlyLostBackup?.buttons == (isLost ? [.newCode, .enterCode] : nil))
    }
    
    @Test("Without a code the page offers one once the server has said that it has no backup")
    func pageWithoutACodeFindsALostBackup() async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown, witlyIsBackupOnServer: false))
        controller.witlyIsBackupSwitchedOff = false
        let viewModel = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                    chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL)
        try await waitUntil { viewModel.context.viewState.witlyLostBackup == .noCode }
        _ = await controller.activateRecoveryKey()
        try await waitUntil { viewModel.context.viewState.witlyLostBackup == nil }
    }
    
    @Test("While nobody knows which code counts the page calls none of them saved and shows none",
          arguments: [WitlySavedRecoveryCode.Copy.works, .missing, .unknown])
    func stillChecking(copy: WitlySavedRecoveryCode.Copy) throws {
        let replaces = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: copy, unclearCode: .replacesOld))
        #expect(replaces.title == "We’re still checking your new code")
        #expect(replaces.message == "Witly can’t connect right now, so we can’t tell yet whether your new code has replaced the old one. "
            + "Keep the one you have, and try again in a moment.")
        #expect(!replaces.canShowCode && !replaces.asksToKeep && replaces.action == nil)
        
        let first = try #require(WitlyRecoverySummary(state: .disabled, saveState: .settled, savedCopy: copy, unclearCode: .first))
        #expect(first.title == "We’re still checking your new code")
        #expect(first.message.hasSuffix("Try again in a moment.") && !first.message.contains("Keep"))
        #expect(!first.canShowCode && !first.asksToKeep && first.action == "Try again")
    }
    
    /// The SDK goes on with a backup that is gone, so the page asks the server when it opens.
    @Test("The page finds out that the server has lost the backup, asks before a new code, and either code ends it", arguments: [true, false])
    func pageFindsALostBackup(isCodeTyped: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .incomplete, keyBackupState: .enabled, witlyIsBackupOnServer: false))
        let markAsGone = try #require(controller.witlyIsBackupOnServerClosure)
        controller.witlyIsBackupOnServerClosure = { [weak controller] in
            controller?.witlyIsBackupLost = true
            return await markAsGone()
        }
        let viewModel = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                    chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL)
        #expect(viewModel.context.viewState.witlyLostBackup == nil)
        try await waitUntil { viewModel.context.viewState.witlyLostBackup == .hasCode }
        #expect(viewModel.context.viewState.keyBackupState == .unknown)
        
        var opensCode = false
        var entersCode = false
        let cancellable = viewModel.actions.sink { action in
            switch action {
            case .manageRecoveryKey: opensCode = true
            case .witlyEnterRecoveryKey: entersCode = true
            case .disableKeyBackup: break
            }
        }
        defer { cancellable.cancel() }
        viewModel.context.send(viewAction: .witlyEnterCode)
        #expect(entersCode && viewModel.context.alertInfo == nil, "Entering it ends no code.")
        for action in [SecureBackupScreenViewAction.recoveryKey, .keyStorageToggled(true)] {
            viewModel.context.alertInfo = nil
            viewModel.context.send(viewAction: action)
            #expect(viewModel.context.alertInfo?.message == UntranslatedL10n.screenWitlyNewCodeQuestionMessage)
            #expect(!opensCode)
        }
        viewModel.context.alertInfo?.primaryButton.action?()
        #expect(opensCode)
        #expect(!controller.enableCalled)
        
        if isCodeTyped {
            _ = await controller.confirmRecoveryKey("typed-code")
        } else {
            _ = await controller.activateRecoveryKey()
        }
        try await waitUntil { viewModel.context.viewState.witlyLostBackup == nil && viewModel.context.viewState.keyBackupState == .enabled }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    /// The Board and the inbox say nothing then either.
    @Test
    func duringTheFirstTryThePageSaysNothing() {
        for state in Self.states {
            for copy in Self.copies {
                #expect(WitlyRecoverySummary(state: state, saveState: .settingUp, savedCopy: copy) == nil)
            }
        }
    }
    
    // MARK: - Numbers and addresses
    
    @Test(arguments: [("+447700900142", "+44 7700 900142"), ("447700900142", "+44 7700 900142"), ("+12025550142", "+1 202 555 0142"),
                      ("+33612345678", "+33 612 345 678"), ("+4915112345678", "+49 151 1234 5678"), ("+35312345678", "+353 1234 5678"),
                      // Nothing that isn't a number with a country code.
                      ("+44 7700 900142", "+44 7700 900142"), ("07700900142", "07700900142"), ("123", "123"), ("Robin Vale", "Robin Vale"), ("", "")])
    func aPhoneNumberHasSpaces(number: String, shown: String) {
        #expect(WitlyContactText.phone(number) == shown)
    }
    
    /// "|" is where a line can end.
    @Test(arguments: [("sam@example.com", "sam@|example|.com"), ("robin.vale@mail.example", "robin|.vale@|mail|.example"),
                      ("a@madeupbakery.com", "a@|m|a|d|e|u|p|b|a|k|e|r|y|.com"), ("@robin", "@robin"), ("Made Up Bakery", "Made Up Bakery"),
                      ("Up to date", "Up to date"), ("+44 7700 900142", "+44 7700 900142")])
    func anAddressGetsNoHyphen(address: String, shown: String) {
        let breakable = WitlyContactText.breakable(address)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "|") == shown)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "") == address)
    }
    
    @Test("A value stands beside the title if it fits there on one line, or in half of the row beside a title that takes several",
          arguments: [(40 as CGFloat, 183 as CGFloat, true), (40, 231, true), (40, 232, false), (40, 400, false), (250, 135, true), (250, 136, false), (900, 60, true)])
    func whereTheValueOfARowStands(title: CGFloat, value: CGFloat, isBeside: Bool) {
        #expect(WitlyRowTextLayout.fitsBeside(title: title, value: value, in: 279) == isBeside)
    }
    
    /// Laid out as wide as each address needs, so that this doesn't depend on a font or a phone.
    @Test(arguments: ["sam@example.com"] + WitlyMadeUpAccountScreen.emails.values.sorted(), [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func anAddressBreaksOnlyIfItIsLongerThanTheRow(email: String, textSize: DynamicTypeSize) {
        func size(_ view: some View, width: CGFloat = 5000) -> CGSize {
            UIHostingController(rootView: view.environment(\.dynamicTypeSize, textSize)).sizeThatFits(in: .init(width: width, height: 5000))
        }
        let row = WitlyBoardRowText(title: "Email", value: email)
        let title = size(Text("Email").font(WitlyTokens.Fonts.body))
        let address = size(Text(WitlyContactText.breakable(email)).font(WitlyTokens.Fonts.preview))
        let onTwoLines = title.height + WitlyRowTextLayout.below + address.height
        let room = title.width + WitlyRowTextLayout.beside + address.width
        
        if !textSize.isAccessibilitySize {
            #expect(abs(size(row, width: room + 1).height - max(title.height, address.height)) <= 1, "Beside the title")
            #expect(abs(size(row, width: room - 2).height - onTwoLines) <= 1, "Below it, on one line")
        }
        #expect(abs(size(row, width: address.width + 1).height - onTwoLines) <= 1, "Below it, on one line")
        #expect(size(row, width: address.width - 2).height > onTwoLines + address.height / 2, "It has to break here.")
    }
    
    // MARK: - Account and devices
    
    @Test
    func accountCountsTheDevicesAgainAfterASignOut() async {
        let service = DevicesService()
        var parameters = WitlyMadeUp.boardParameters()
        parameters.devicesService = service
        let model = WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                                    notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                    credits: parameters.assistant.credits, devicesService: parameters.devicesService,
                                    recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage)) { .works }
        #expect(model.devicesText == nil)
        await model.refreshDevices()
        #expect(model.devicesText == "2 devices")
        try? await service.signOutOtherDevices()
        await model.refreshDevices()
        #expect(model.devicesText == "1 device")
        // No answer says nothing about how many there are.
        await service.fail()
        await model.refreshDevices()
        #expect(model.devicesText == "1 device")
    }
}

private actor DevicesService: WitlyDevicesService {
    private var list = [WitlyDevice(id: "one", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true),
                        WitlyDevice(id: "two", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)]
    private var fails = false
    
    func fail() {
        fails = true
    }
    
    func devices() async throws -> [WitlyDevice] {
        guard !fails else { throw URLError(.timedOut) }
        return list
    }
    
    func signOut(deviceID: String) async throws {
        list.removeAll { $0.id == deviceID }
    }
    
    func signOutOtherDevices() async throws {
        list.removeAll { !$0.isThisDevice }
    }
}
#endif
