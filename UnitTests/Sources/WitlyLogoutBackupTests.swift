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
    @Test("Without a backup that runs the question stays the one that warns",
          arguments: [(SecureBackupRecoveryState.unknown, SecureBackupKeyBackupState.unknown), (.enabled, .unknown), (.enabled, .enabling),
                      (.enabled, .disabling), (.incomplete, .unknown)])
    func noBackupToWaitFor(recoveryState: SecureBackupRecoveryState, backupState: SecureBackupKeyBackupState) async {
        let flow = Flow(.init(recoveryState: recoveryState, keyBackupState: backupState, witlyIsBackedUp: false))
        let logOut = Task { await flow.coordinator.runLogoutFlow() }
        if [.enabling, .disabling].contains(backupState) {
            // It looks again once that is over, or after five seconds.
            #expect(await flow.clock.waitForScheduledSleep() == .seconds(5))
            #expect(flow.root.alertInfo == nil && !flow.showsPage)
            flow.clock.advance(by: .seconds(5))
        }
        await logOut.value
        #expect(!flow.showsPage)
        let title = switch backupState {
        case .unknown: UntranslatedL10n.screenWitlyLogoutNoBackupTitle
        case .enabled, .enabling, .disabling: UntranslatedL10n.screenWitlyLogoutConfirmTitle // Nobody can tell yet.
        }
        #expect(flow.root.alertInfo?.title == title)
        #expect(flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
        #expect(flow.root.alertInfo?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
        #expect(!flow.backup.waitForKeyBackupUploadUploadStateSubjectCalled)
    }
    
    /// Nobody gets back in there, and only the page offers a code. What is left to back up doesn't matter then.
    @Test("Without a code the only device gets the page, with a connection and without one, also where no backup runs",
          arguments: [(SecureBackupKeyBackupState.enabled, false), (.enabled, true), (.unknown, true)])
    func noCodeOnTheOnlyDevice(backupState: SecureBackupKeyBackupState, isOffline: Bool) async {
        let flow = Flow(.init(recoveryState: .disabled, keyBackupState: backupState, witlyIsBackedUp: false, witlyNewCodeStartsBackup: false), isOffline: isOffline)
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage)
        #expect(flow.root.alertInfo == nil)
    }
    
    @Test("When only the phone knows that there is no code the page comes without a connection, where it offers none")
    func onlyThePhoneKnowsThatThereIsNoCode() async {
        let flow = Flow(.init(recoveryState: .unknown, witlyHasCodeOnPhone: false), isOffline: true)
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage)
        #expect(flow.root.alertInfo == nil)
    }
    
    @Test("With another device, or when nobody knows whether there is one, the question about the code stays", arguments: [true, false])
    func noCodeButMaybeAnotherDevice(isGuess: Bool) async {
        let flow = Flow(.init(recoveryState: .disabled), isOnlyDevice: isGuess)
        WitlyOwnDevices.setIsGuess(isGuess, userID: "@user:one.example.com", deviceID: "instbackup")
        defer { WitlyOwnDevices.setIsGuess(false, userID: "@user:one.example.com", deviceID: "instbackup") }
        await flow.coordinator.runLogoutFlow()
        #expect(!flow.showsPage)
        #expect(flow.root.alertInfo?.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogOutNoCode)
        #expect(flow.root.alertInfo?.primaryButton.title == UntranslatedL10n.screenWitlyAccountLogoutTitle)
    }
    
    @Test("Log out waits while the backup is being switched on, and then asks about what there is",
          arguments: [(SecureBackupKeyBackupState.enabling, SecureBackupKeyBackupState.enabled), (.disabling, .enabled), (.enabling, .unknown), (.disabling, .unknown)])
    func backupThatChanges(before: SecureBackupKeyBackupState, after: SecureBackupKeyBackupState) async {
        let flow = Flow(.init(recoveryState: .enabled, witlyIsBackedUp: false))
        let backupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(before)
        flow.backup.keyBackupState = backupState.asCurrentValuePublisher()
        let logOut = Task { await flow.coordinator.runLogoutFlow() }
        await flow.clock.waitForScheduledSleep()
        #expect(flow.root.alertInfo == nil && !flow.showsPage)
        backupState.send(after)
        await logOut.value
        #expect(!flow.clock.hasPendingSleep)
        #expect(flow.showsPage == (after == .enabled))
        #expect(flow.root.alertInfo?.title == (after == .enabled ? nil : UntranslatedL10n.screenWitlyLogoutNoBackupTitle))
    }
    
    // MARK: No backup runs on this phone
    
    @Test("On the only device the page opens that offers a new code, where one starts the backup, with or without a code",
          arguments: [SecureBackupRecoveryState.disabled, .enabled, .incomplete, .unknown])
    func noBackupRuns(recoveryState: SecureBackupRecoveryState) async {
        let flow = Flow(.init(recoveryState: recoveryState, keyBackupState: .unknown, witlyNewCodeStartsBackup: true))
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage)
        #expect(flow.root.alertInfo == nil)
        #expect(flow.backup.witlyNewCodeStartsBackupAsksServerReceivedAsksServer == true)
    }
    
    /// With another device the messages are on that one, and while a backup runs there is nothing to start.
    @Test("With another device, or while the backup runs, nobody asks whether a new code starts one", arguments: [true, false])
    func noPageAboutANewCode(hasOtherDevice: Bool) async {
        let flow = Flow(.init(recoveryState: .disabled, keyBackupState: hasOtherDevice ? .unknown : .enabled, witlyNewCodeStartsBackup: true),
                        isOnlyDevice: !hasOtherDevice)
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage == !hasOtherDevice)
        #expect(flow.root.alertInfo?.title == (hasOtherDevice ? UntranslatedL10n.screenWitlyLogoutNoBackupTitle : nil))
        #expect(!flow.backup.witlyNewCodeStartsBackupAsksServerCalled)
    }
    
    private nonisolated enum NoAnswer: CaseIterable {
        case offline, late, failed
    }
    
    @Test("Without an answer of the server what the phone knows counts", arguments: NoAnswer.allCases)
    private func newCodeWithoutAnAnswer(_ noAnswer: NoAnswer) async {
        let client = Self.clientProxy(.init(recoveryState: .disabled, keyBackupState: .unknown))
        let backup = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown))
        var asked = [Bool]()
        backup.witlyNewCodeStartsBackupAsksServerClosure = { asksServer in
            asked.append(asksServer)
            guard asksServer else { return true }
            guard noAnswer == .late else { return nil }
            try? await Task.sleep(for: .seconds(20))
            return false
        }
        client.secureBackupController = backup
        client.homeserverReachabilityPublisher = .init(noAnswer == .offline ? .unreachable : .reachable)
        #expect(await WitlyLogoutCheck.newCodeStartsBackup(client))
        #expect(asked == (noAnswer == .offline ? [false] : [true, false]))
    }
    
    // MARK: The homeserver has no backup, though the phone goes on with it
    
    @Test("With nothing left to back up the only device gets the page that offers a new code, and with another device the question says it",
          arguments: [true, false])
    func backupGoneFromTheServer(isOnlyDevice: Bool) async throws {
        let flow = Flow(.init(witlyIsBackupOnServer: false, witlyNewCodeStartsBackup: true), isOnlyDevice: isOnlyDevice)
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        await flow.coordinator.runLogoutFlow()
        #expect(flow.showsPage == isOnlyDevice)
        #expect(flow.root.alertInfo?.title == (isOnlyDevice ? nil : UntranslatedL10n.screenWitlyLogoutNoBackupTitle))
        #expect(flow.root.alertInfo?.message == (isOnlyDevice ? nil : UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage))
        try await noLogout.fulfill()
        
        guard !isOnlyDevice else { return }
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        flow.root.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    @Test("Where a new code wouldn't start one the only device gets the question too")
    func backupGoneAndNoNewCode() async {
        let flow = Flow(.init(witlyIsBackupOnServer: false, witlyNewCodeStartsBackup: false))
        await flow.coordinator.runLogoutFlow()
        #expect(!flow.showsPage)
        #expect(flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
        #expect(flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
    }
    
    @Test("When the server can't be asked, or doesn't say, the question warns and doesn't say that all is in order", arguments: NoAnswer.allCases)
    private func serverDoesNotSay(_ noAnswer: NoAnswer) async {
        let client = Self.clientProxy(.init(witlyIsBackupOnServer: nil))
        let backup = SecureBackupControllerMock(.init(witlyIsBackupOnServer: nil))
        if noAnswer == .late {
            backup.witlyIsBackupOnServerClosure = {
                try? await Task.sleep(for: .seconds(20))
                return true
            }
        }
        client.secureBackupController = backup
        client.homeserverReachabilityPublisher = .init(noAnswer == .offline ? .unreachable : .reachable)
        #expect(await WitlyLogoutCheck.isBackupOnServer(client, timeout: .milliseconds(200)) == nil)
        
        let warning = await WitlyLogoutCheck(clientProxy: client, backupTimeout: .milliseconds(200)).warning(id: 0, isAfterAlert: false) { }
        #expect(warning?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(warning?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
        #expect(warning?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
    }
    
    @Test("With another device the Log out buttons say that too")
    func logOutButtonWithoutAnAnswer() async {
        let flow = Flow(.init(witlyIsBackupOnServer: nil), isOnlyDevice: false)
        await flow.coordinator.runLogoutFlow()
        #expect(!flow.showsPage)
        #expect(flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
    }
    
    @Test("What a log-out can lose, from the answer of the server and the recovery",
          arguments: [(true as Bool?, SecureBackupRecoveryState.enabled, WitlyLogoutCheck.Risk.none), (true, .incomplete, .noRecovery), (true, .unknown, .noRecovery),
                      (true, .disabled, .noRecovery), (false, .enabled, .noBackup), (false, .disabled, .noBackup), (nil, .enabled, .unknownBackup),
                      (nil, .unknown, .unknownBackup), (nil, .disabled, .noRecovery)])
    func risk(isOnServer: Bool?, recoveryState: SecureBackupRecoveryState, risk: WitlyLogoutCheck.Risk) {
        #expect(WitlyLogoutCheck.Risk(isBackupOnServer: isOnServer, recoveryState: recoveryState) == risk)
    }
    
    @Test("When the server has lost the backup while \"Log out of Witly?\" stood there, or no longer answers, its Log out warns first",
          arguments: [false, nil] as [Bool?])
    func serverChangedUnderTheQuestion(isOnServer: Bool?) async throws {
        let flow = Flow(.init(), isOnlyDevice: false)
        await flow.coordinator.runLogoutFlow()
        #expect(flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutConfirmMessage)
        let logOut = try #require(flow.root.alertInfo?.primaryButton.action)
        
        flow.backup.witlyIsBackupOnServerClosure = { isOnServer }
        flow.root.alertInfo = nil
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        logOut()
        try await waitUntil { flow.root.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage }
        try await noLogout.fulfill()
        
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        flow.root.alertInfo?.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    @Test("After a question of our own it logs out at once if there is nothing to warn of")
    func alreadyAsked() async throws {
        let flow = Flow(.init(), isOnlyDevice: false)
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        await flow.coordinator.runLogoutFlow(witlyHasAsked: true)
        try await loggedOut.fulfill()
        #expect(flow.root.alertInfo == nil)
        #expect(!flow.showsPage)
    }
    
    private nonisolated enum Warning: CaseIterable {
        case unsent, unfinishedBackup, noBackup, noCode, newCode, onlyDevice
    }
    
    @Test("After a question of our own everything that warns before a log-out still does", arguments: Warning.allCases)
    private func alreadyAskedWithAWarning(warning: Warning) async throws {
        let configuration: SecureBackupControllerMock.Configuration = switch warning {
        case .noBackup: .init(keyBackupState: .unknown)
        case .noCode: .init(recoveryState: .disabled)
        default: .init()
        }
        let flow = Flow(configuration, isOnlyDevice: warning == .onlyDevice, unsentCount: warning == .unsent ? 2 : 0)
        if warning == .unfinishedBackup {
            flow.backup.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        }
        if warning == .newCode {
            flow.backup.witlyUnseenCode = .replacesOld
        }
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        await flow.coordinator.runLogoutFlow(witlyHasAsked: true)
        try await noLogout.fulfill()
        #expect(flow.showsPage == [.unfinishedBackup, .onlyDevice].contains(warning))
        #expect((flow.root.alertInfo != nil) != flow.showsPage)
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
        try await waitUntil { flow.root.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle }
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
    
    // MARK: A new code whose answer got lost
    
    private nonisolated enum Answer: CaseIterable {
        case taken, notTaken, none
    }
    
    /// As `SecureBackupController` does it once the server has answered, or hasn't.
    private static func loseTheAnswer(in backup: SecureBackupControllerMock, _ code: WitlyUnclearCode = .replacesOld, then answer: Answer) {
        backup.witlyUnclearCode = code
        backup.witlyCompareNewCodeClosure = { [weak backup] in
            guard answer != .none else { return }
            backup?.witlyUnclearCode = nil
            backup?.witlyUnseenCode = answer == .taken ? code : nil
        }
    }
    
    private static func sentence(_ answer: Answer) -> String? {
        switch answer {
        case .taken: UntranslatedL10n.screenWitlyLogoutCodeUnseen
        case .notTaken: nil
        case .none: UntranslatedL10n.screenWitlyLogoutCodeUnclear
        }
    }
    
    @Test("With another device the question says that nobody has seen the new code, and offers to show it, or that nobody knows which one counts",
          arguments: Answer.allCases)
    private func newCodeWithAnotherDevice(answer: Answer) async throws {
        let flow = Flow(.init(), isOnlyDevice: false)
        Self.loseTheAnswer(in: flow.backup, then: answer)
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(1)) { $0.isLogout }
        await flow.coordinator.runLogoutFlow()
        try await noLogout.fulfill()
        #expect(flow.backup.witlyCompareNewCodeCallsCount == 1)
        
        let alert = try #require(flow.root.alertInfo)
        #expect(alert.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(alert.message == Self.sentence(answer) ?? UntranslatedL10n.screenWitlyLogoutConfirmMessage)
        #expect(alert.primaryButton.title == (answer == .notTaken ? UntranslatedL10n.screenWitlyAccountLogoutTitle : UntranslatedL10n.screenWitlyLogoutAnyway))
        #expect(alert.verticalButtons?.map(\.title) == (answer == .taken ? [UntranslatedL10n.screenWitlySecurityShowCode] : nil))
        #expect(alert.verticalButtons?.map(\.witlyIsMain) == (answer == .taken ? [true] : nil))
        #expect(alert.secondaryButton?.title == L10n.actionCancel)
        
        let loggedOut = deferFulfillment(flow.coordinator.actionsPublisher) { $0.isLogout }
        alert.primaryButton.action?()
        try await loggedOut.fulfill()
    }
    
    @Test("The words for a new code, as UX has approved them",
          arguments: [(false, WitlyUnclearCode.replacesOld, "We can’t tell yet which recovery code works: your old one, or a new one you haven’t seen. "
                          + "If it’s the new one, you may not be able to open your old messages on another phone."),
          (false, .first, "We can’t tell yet if your new recovery code is ready, and you haven’t seen it. "
              + "Without it, you may not be able to open your old messages on another phone."),
          (true, .replacesOld, "Your old recovery code no longer works, and you haven’t seen the new one yet. "
              + "Without it, you may not be able to open your old messages on another phone."),
          (true, .first, "You haven’t seen your new recovery code yet. Without it, you may not be able to open your old messages on another phone.")])
    func newCodeWords(isUnseen: Bool, code: WitlyUnclearCode, sentence: String) {
        let newCode = isUnseen ? WitlyLogoutCheck.NewCode.unseen(code) : .unclear(code)
        #expect(newCode.sentence == sentence)
        
        let question = AlertInfo.witlyLogOut(id: 0, newCode: newCode, unsent: nil, showCode: { }, logOut: { })
        #expect(question.title == "Log out of Witly?")
        #expect(question.message == sentence)
        #expect(question.verticalButtons?.map(\.title) == (newCode.isUnseen ? ["Show my code"] : nil))
        #expect(question.primaryButton.title == "Log out anyway")
        #expect(question.primaryButton.role == .destructive)
        #expect(question.secondaryButton?.title == "Cancel")
        
        let elsewhere = AlertInfo.witlyLogOut(id: 0, newCode: newCode, signsInHere: true, unsent: nil) { }
        #expect(elsewhere.message == sentence + " If you log out, sign in again on this phone first.")
        #expect(elsewhere.verticalButtons == nil)
    }
    
    @Test("On the only device the page opens at once and says it by itself, and nothing logs out", arguments: Answer.allCases)
    private func newCodeOnTheOnlyDevice(answer: Answer) async throws {
        let flow = Flow(.init())
        Self.loseTheAnswer(in: flow.backup, then: answer)
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(2)) { $0.isLogout }
        await flow.coordinator.runLogoutFlow()
        #expect(flow.backup.witlyCompareNewCodeCallsCount == 1, "The page says what the server has just answered.")
        #expect(flow.showsPage)
        #expect(flow.root.alertInfo == nil)
        try await noLogout.fulfill()
    }
    
    @Test("\"Show my code\" on the page of the only device closes it, shows the code on the page Recovery code, and \"I’ve saved it\" leads back, without a log-out")
    func showCodeFromThePage() async throws {
        let flow = Flow(.init())
        flow.backup.witlyUnseenCode = .replacesOld
        await flow.coordinator.runLogoutFlow()
        let page = try #require(flow.sheet?.rootCoordinator as? SecureBackupLogoutConfirmationScreenCoordinator)
        let noLogout = deferFailure(flow.coordinator.actionsPublisher, timeout: .seconds(2)) { $0.isLogout }
        // What the button does, which unit tests can't press.
        let actions = Mirror(reflecting: page).descendant("actionsSubject") as? PassthroughSubject<SecureBackupLogoutConfirmationScreenCoordinatorAction, Never>
        try #require(actions).send(.witlyShowCode)
        try await waitUntil { flow.sheet?.stackCoordinators.last is SecureBackupScreenCoordinator }
        #expect(!flow.showsPage)
        let recovery = try #require(flow.sheet?.stackCoordinators.last as? SecureBackupScreenCoordinator)
        #expect(Mirror(reflecting: recovery).descendant("witlyShowsCode") as? Bool == true, "The code shows at once.")
        
        // "I've saved it" leads back to where "Log out" is.
        let recoveryActions = Mirror(reflecting: recovery).descendant("actionsSubject") as? PassthroughSubject<SecureBackupScreenCoordinatorAction, Never>
        try #require(recoveryActions).send(.witlyCodeWasKept)
        try await waitUntil { flow.sheet?.stackCoordinators.contains { $0 is SecureBackupScreenCoordinator } == false }
        #expect(flow.sheet != nil)
        try await noLogout.fulfill()
    }
    
    /// The page of the only device, with what it sends.
    private final class OnlyDevicePage {
        let client: ClientProxyMock
        let backup: SecureBackupControllerMock
        let viewModel: SecureBackupLogoutConfirmationScreenViewModel
        private(set) var isLoggedOut = false
        private(set) var showsCode = false
        private var cancellable: AnyCancellable?
        
        var state: SecureBackupLogoutConfirmationScreenViewState {
            viewModel.context.viewState
        }
        
        init(_ configuration: SecureBackupControllerMock.Configuration = .init(), mode: SecureBackupLogoutConfirmationScreenViewMode = .saveRecoveryKey,
             prepare: (SecureBackupControllerMock) -> Void) {
            client = WitlyLogoutBackupTests.clientProxy(configuration)
            backup = SecureBackupControllerMock(configuration)
            client.secureBackupController = backup
            prepare(backup)
            viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: client)), mode: mode,
                                                                      witlyFollowsRecovery: true)
            cancellable = viewModel.actions.sink { [weak self] in
                switch $0 {
                case .logout: self?.isLoggedOut = true
                case .witlyShowCode: self?.showsCode = true
                case .cancel, .checkRecoveryKey, .generateRecoveryKey, .witlyStartBackup: break
                }
            }
        }
        
        func tap(_ action: SecureBackupLogoutConfirmationScreenViewAction) {
            viewModel.context.send(viewAction: action)
        }
    }
    
    @Test("The page of the only device says it in place of its text. When the answer comes with the tap it says that first, and only the next tap logs out",
          arguments: Answer.allCases)
    private func newCodeOnThePage(answer: Answer) async throws {
        let page = OnlyDevicePage { Self.loseTheAnswer(in: $0, then: answer) }
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutCodeUnclear)
        #expect(page.state.witlySaysNewCode?.isUnseen == false, "There is no code to show.")
        
        page.tap(.logout)
        if answer == .taken {
            try await waitUntil { page.state.subtitle == UntranslatedL10n.screenWitlyLogoutCodeUnseen }
            #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
            #expect(page.state.witlySaysNewCode?.isUnseen == true)
            try await Task.sleep(for: .milliseconds(500))
            #expect(!page.isLoggedOut)
            page.tap(.logout)
        }
        try await waitUntil { page.isLoggedOut }
        #expect(page.viewModel.context.alertInfo == nil, "It doesn't ask twice.")
        #expect(!page.showsCode)
    }
    
    @Test("\"Show my code\" on that page logs nobody out")
    func showCodeOnThePage() async throws {
        let page = OnlyDevicePage { $0.witlyUnseenCode = .replacesOld }
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutCodeUnseen)
        page.tap(.witlyShowCode)
        #expect(page.showsCode)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!page.isLoggedOut)
    }
    
    @Test("Without a code from before, the page goes on saying that nobody gets back in and offers a code. The question over it speaks of the new one",
          arguments: [true, false])
    func firstNewCodeOnThePage(isUnseen: Bool) async throws {
        let page = OnlyDevicePage(.init(recoveryState: .disabled), mode: .noRecovery) {
            $0.witlyUnseenCode = isUnseen ? .first : nil
            $0.witlyUnclearCode = isUnseen ? nil : .first
        }
        func saysWhatIsLost() -> Bool {
            page.state.title == UntranslatedL10n.screenWitlyLogoutLostAccountTitle
                && page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage
                && page.state.witlyOffersNewCode && page.state.witlySaysNewCode == nil
        }
        #expect(saysWhatIsLost())
        
        page.tap(.logout)
        try await waitUntil { page.viewModel.context.alertInfo != nil }
        #expect(saysWhatIsLost(), "The stronger warning stays.")
        #expect(!page.isLoggedOut)
        let question = try #require(page.viewModel.context.alertInfo)
        #expect(question.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(question.message == (isUnseen ? UntranslatedL10n.screenWitlyLogoutCodeUnseenFirst : UntranslatedL10n.screenWitlyLogoutCodeUnclearFirst))
        #expect(question.verticalButtons?.map(\.title) == (isUnseen ? [UntranslatedL10n.screenWitlySecurityShowCode] : nil))
        
        page.viewModel.context.alertInfo = nil
        question.primaryButton.action?()
        try await waitUntil { page.isLoggedOut }
        #expect(page.viewModel.context.alertInfo == nil, "It doesn't ask twice.")
    }
    
    @Test("A question over the page names the messages that were never sent, and the new code only where the page hasn't said it")
    func newCodeInAQuestionOverThePage() async throws {
        let said = OnlyDevicePage { $0.witlyUnseenCode = .replacesOld }
        said.client.witlyUnsentMessageCountReturnValue = 1
        said.tap(.logout)
        try await waitUntil { said.viewModel.context.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutUnsent(1) }
        #expect(!said.isLoggedOut)
        
        let unsaid = OnlyDevicePage(.init(keyBackupState: .unknown), mode: .witlyNoBackup) { $0.witlyUnseenCode = .replacesOld }
        #expect(unsaid.state.witlySaysNewCode == nil, "That page says that there is no backup.")
        unsaid.tap(.logout)
        try await waitUntil { unsaid.viewModel.context.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutCodeUnseen }
        #expect(!unsaid.isLoggedOut)
        let question = try #require(unsaid.viewModel.context.alertInfo)
        #expect(question.verticalButtons?.map(\.title) == [UntranslatedL10n.screenWitlySecurityShowCode])
        question.verticalButtons?.first?.action?()
        #expect(unsaid.showsCode)
    }
    
    @Test("\"Forgot PIN?\" and \"Log out\" on both pages say it too, and where to sign in again, as they can't show the code",
          arguments: Answer.allCases, [WitlyUnclearCode.replacesOld, .first])
    private func newCodeElsewhere(answer: Answer, code: WitlyUnclearCode) async throws {
        let words: String? = switch (answer, code) {
        case (.notTaken, _): nil
        case (_, .replacesOld): Self.sentence(answer)
        case (.taken, .first): UntranslatedL10n.screenWitlyLogoutCodeUnseenFirst
        case (.none, .first): UntranslatedL10n.screenWitlyLogoutCodeUnclearFirst
        }
        let sentence = words.map { "\($0) \(UntranslatedL10n.screenWitlyLogoutSignInHere)" }
        let client = Self.clientProxy(.init())
        let backup = SecureBackupControllerMock(.init())
        client.secureBackupController = backup
        Self.loseTheAnswer(in: backup, code, then: answer)
        let warning = await WitlyLogoutCheck(clientProxy: client).warning(id: 0, isAfterAlert: false) { }
        #expect(warning?.message == sentence)
        if sentence != nil {
            #expect(warning?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
            #expect(warning?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
            #expect(warning?.secondaryButton?.title == L10n.actionCancel)
            #expect(warning?.verticalButtons == nil)
        }
        
        for page in Page.allCases {
            let backup = SecureBackupControllerMock(.init())
            Self.loseTheAnswer(in: backup, code, then: answer)
            let signOut = SignOut(page, backup: backup)
            try await waitUntil { signOut.message == sentence ?? UntranslatedL10n.screenWitlyLogoutConfirmMessage }
            #expect(signOut.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
            #expect(signOut.buttons == [sentence == nil ? UntranslatedL10n.screenWitlyAccountLogoutTitle : UntranslatedL10n.screenWitlyLogoutAnyway, L10n.actionCancel])
            #expect(!signOut.isSignedOut)
        }
    }
    
    @Test("When the new code turns out to count while the question stood on one of both pages, its \"Log out anyway\" says so first, and the next one logs out",
          arguments: Page.allCases)
    private func newCodeChangedUnderTheQuestion(page: Page) async throws {
        let backup = SecureBackupControllerMock(.init())
        backup.witlyUnclearCode = .replacesOld
        let signOut = SignOut(page, backup: backup)
        func says(_ sentence: String) -> Bool {
            signOut.message == "\(sentence) \(UntranslatedL10n.screenWitlyLogoutSignInHere)"
        }
        try await waitUntil { says(UntranslatedL10n.screenWitlyLogoutCodeUnclear) }
        (backup.witlyUnclearCode, backup.witlyUnseenCode) = (nil, .replacesOld)
        signOut.tapLogOut()
        try await waitUntil { says(UntranslatedL10n.screenWitlyLogoutCodeUnseen) }
        #expect(!signOut.isSignedOut)
        signOut.tapLogOut()
        try await waitUntil { signOut.isSignedOut }
    }
    
    @Test("It stands between a warning about the backup, whose title is text then, and the messages that were never sent")
    func newCodeWithOtherWarnings() async {
        let client = Self.clientProxy(.init(witlyIsBackupOnServer: false))
        client.witlyUnsentMessageCountReturnValue = 1
        if let backup = client.secureBackupController as? SecureBackupControllerMock {
            Self.loseTheAnswer(in: backup, then: .none)
        }
        let warning = await WitlyLogoutCheck(clientProxy: client).warning(id: 0, isAfterAlert: false) { }
        #expect(warning?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(warning?.message == ["\(UntranslatedL10n.screenWitlyLogoutNoBackupTitle)\n\(UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)",
                                     "\(UntranslatedL10n.screenWitlyLogoutCodeUnclear) \(UntranslatedL10n.screenWitlyLogoutSignInHere)",
                                     UntranslatedL10n.screenWitlyLogoutUnsent(1)].joined(separator: "\n\n"))
    }
    
    // MARK: "Forgot PIN?" and "Log out" on "Confirm your digital identity"
    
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
    
    /// What "Log out" on both pages asks, and whether it signed out.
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
                let userSession = UserSessionMock(.init(clientProxy: client))
                // Once the device is confirmed the page asks nothing any more.
                userSession.sessionSecurityStatePublisher = .init(.init(verificationState: .unverified, recoveryState: backup.recoveryState.value))
                let viewModel = IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(), witlyIndicators: indicators)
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
        
        var buttons: [String?] {
            [confirm?.context.alertInfo?.primaryButton.title ?? reset?.context.alertInfo?.primaryButton.title,
             confirm?.context.alertInfo?.secondaryButton?.title ?? reset?.context.alertInfo?.secondaryButton?.title]
        }
        
        /// As SwiftUI does it: the question goes, and its action runs.
        func tapLogOut() {
            let action = confirm?.context.alertInfo?.primaryButton.action ?? reset?.context.alertInfo?.primaryButton.action
            confirm?.context.alertInfo = nil
            reset?.context.alertInfo = nil
            action?()
        }
    }
    
    @Test("\"Log out\" on both pages says that the backup isn't finished, and its \"Log out anyway\" logs out", arguments: Page.allCases)
    private func signOutWithAnUnfinishedBackup(page: Page) async throws {
        let signOut = SignOut(page, .init(witlyIsBackedUp: false))
        try await waitUntil { signOut.message == UntranslatedL10n.screenWitlyLogoutUnfinishedMessage }
        #expect(signOut.title == UntranslatedL10n.screenWitlyLogoutOfflineTitle)
        #expect(signOut.buttons == [UntranslatedL10n.screenWitlyLogoutAnyway, L10n.actionCancel])
        #expect(!signOut.isSignedOut)
        signOut.tapLogOut()
        try await waitUntil { signOut.isSignedOut }
        #expect(signOut.title == nil, "It doesn't ask twice.")
    }
    
    @Test("While \"Log out\" on both pages looks at the backup, \"Loading…\" shows after a moment, and it goes when the question comes",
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
    
    @Test("Once the device is confirmed during that look \"Loading…\" goes at once, and no question comes over the next page")
    func confirmedWhileItLooks() async throws {
        let (look, lookIsOver) = AsyncStream<Void>.makeStream()
        defer { lookIsOver.finish() }
        let client = Self.clientProxy(.init())
        let backup = SecureBackupControllerMock(.init())
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in look { }
            return .success(())
        }
        client.secureBackupController = backup
        let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .unknown))
        let session = UserSessionMock(.init(clientProxy: client))
        session.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        let indicators = UserIndicatorControllerMock()
        let viewModel = IdentityConfirmationScreenViewModel(userSession: session, userSettings: .mock(), witlyIndicators: indicators)
        viewModel.context.send(viewAction: .logout)
        try await waitUntil { backup.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        #expect(!indicators.retractIndicatorWithIdCalled)
        
        security.send(.init(verificationState: .verified, recoveryState: .unknown))
        try await waitUntil { indicators.retractIndicatorWithIdCalled }
        #expect(indicators.retractIndicatorWithIdReceivedId == indicators.submitIndicatorDelayReceivedArguments?.indicator.id)
        
        lookIsOver.finish()
        for _ in 0..<50 where viewModel.context.alertInfo == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(viewModel.context.alertInfo == nil)
    }
    
    @Test("A state of the device that isn't known for a moment, as just after a start, doesn't end that look", arguments: [SessionVerificationState.unknown, .unverified])
    func unknownWhileItLooks(state: SessionVerificationState) async throws {
        let (look, lookIsOver) = AsyncStream<Void>.makeStream()
        defer { lookIsOver.finish() }
        let client = Self.clientProxy(.init())
        let backup = SecureBackupControllerMock(.init())
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in look { }
            return .success(())
        }
        client.secureBackupController = backup
        let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .unknown))
        let session = UserSessionMock(.init(clientProxy: client))
        session.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        let viewModel = IdentityConfirmationScreenViewModel(userSession: session, userSettings: .mock(), witlyIndicators: UserIndicatorControllerMock())
        viewModel.context.send(viewAction: .logout)
        try await waitUntil { backup.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        
        security.send(.init(verificationState: state, recoveryState: .enabled))
        try await waitUntil { viewModel.context.viewState.isUnverified == (state == .unverified) }
        lookIsOver.finish()
        try await waitUntil { viewModel.context.alertInfo != nil }
    }
    
    @Test("When the page of the reset closes during that look \"Loading…\" goes with it, and no question comes")
    func resetClosesWhileItLooks() async throws {
        let (look, lookIsOver) = AsyncStream<Void>.makeStream()
        defer { lookIsOver.finish() }
        let client = Self.clientProxy(.init())
        let backup = SecureBackupControllerMock(.init())
        backup.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in look { }
            return .success(())
        }
        client.secureBackupController = backup
        let indicators = UserIndicatorControllerMock()
        let viewModel = EncryptionResetScreenViewModel(clientProxy: client, userIndicatorController: indicators)
        viewModel.context.send(viewAction: .signOut)
        try await waitUntil { backup.waitForKeyBackupUploadUploadStateSubjectCallsCount == 1 }
        #expect(!indicators.retractIndicatorWithIdCalled)
        
        viewModel.stop()
        #expect(indicators.retractIndicatorWithIdReceivedId == indicators.submitIndicatorDelayReceivedArguments?.indicator.id)
        #expect(indicators.retractIndicatorWithIdCalled)
        lookIsOver.finish()
        for _ in 0..<50 where viewModel.context.alertInfo == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(viewModel.context.alertInfo == nil)
    }
    
    private nonisolated enum NoBackup: CaseIterable {
        case gone
        /// The phone still takes it for a working one, so only the answer of the server tells.
        case goneUnnoticed
        case noAnswer
    }
    
    @Test("\"Log out\" on both pages warns when the server has no backup, or doesn't say, and its \"Log out anyway\" logs out",
          arguments: Page.allCases, NoBackup.allCases)
    private func signOutWithoutABackupOnTheServer(page: Page, noBackup: NoBackup) async throws {
        let isOnServer: Bool? = noBackup == .noAnswer ? nil : false
        let backup = SecureBackupControllerMock(.init(witlyIsBackupOnServer: noBackup == .goneUnnoticed ? true : isOnServer))
        if noBackup == .goneUnnoticed {
            backup.witlyIsBackupOnServerClosure = { false }
        }
        let signOut = SignOut(page, backup: backup)
        try await waitUntil { signOut.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage }
        #expect(signOut.title == (isOnServer == false ? UntranslatedL10n.screenWitlyLogoutNoBackupTitle : UntranslatedL10n.screenWitlyLogoutConfirmTitle))
        #expect(signOut.buttons == [UntranslatedL10n.screenWitlyLogoutAnyway, L10n.actionCancel])
        #expect(!signOut.isSignedOut)
        signOut.tapLogOut()
        try await waitUntil { signOut.isSignedOut }
        #expect(signOut.title == nil, "It doesn't ask twice.")
    }
    
    @Test("\"Log out\" on both pages warns without a code, and its Log out logs out", arguments: Page.allCases)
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
        try await waitUntil { signOut.message == UntranslatedL10n.screenWitlyLogoutUnfinishedMessage }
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
        /// That of the five seconds for a backup that is being switched on or off.
        let clock = ManualClock()
        let coordinator: UserSessionFlowCoordinator
        let backup: SecureBackupControllerMock
        
        /// "Do you have your recovery code?", which waits for the backup or says that it isn't finished.
        var showsPage: Bool {
            sheet?.rootCoordinator is SecureBackupLogoutConfirmationScreenCoordinator
        }
        
        var sheet: NavigationStackCoordinator? {
            let tabs = root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
            return tabs?.sheetCoordinator as? NavigationStackCoordinator
        }
        
        init(_ configuration: SecureBackupControllerMock.Configuration, isOnlyDevice: Bool = true, isOffline: Bool = false, unsentCount: Int = 0) {
            let clientProxy = WitlyLogoutBackupTests.clientProxy(configuration, isOnlyDevice: isOnlyDevice)
            clientProxy.witlyUnsentMessageCountReturnValue = unsentCount
            if isOffline {
                clientProxy.homeserverReachabilityPublisher = .init(.unreachable)
            }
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
            coordinator.witlyClock = clock
            coordinator.start()
        }
    }
}

private extension UserSessionFlowCoordinatorAction {
    var isLogout: Bool {
        if case .logout = self { true } else { false }
    }
}
