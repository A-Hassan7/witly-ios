//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Synchronization
import Testing

/// A new recovery code, and the check of one, with a connection that is gone or breaks off. The homeserver and the SDK are stand-ins, and every
/// name is invented.
@MainActor
final class WitlyNewCodeTests {
    private let account = WitlyCanonicalAccount(userID: "@user:one.example.com", homeserverURL: "https://one.example.com")
    private let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
    private let staged = WitlyRecoveryPassphraseStagingStore(service: "tests.\(UUID().uuidString)")
    private let pending = WitlyRecoveryStoragePendingIndicatorStore(service: "tests.\(UUID().uuidString)")
    
    private let server = Server()
    /// What the phone remembers, also over a restart.
    private let notes = Notes()
    
    deinit {
        codes.removeCode(for: account)
        for deviceID in (try? staged.deviceIDs(for: account)) ?? [] {
            try? staged.clear(for: account, deviceID: deviceID)
        }
    }
    
    // MARK: - The connection while a code is made
    
    @Test("Without a connection nothing is sent for a new code, and the code from before stays")
    func notConnected() async throws {
        server.connection = .gone
        let controller = makeController()
        let code = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .witlyNotConnected)
        #expect(controller.witlyUnclearCode == nil)
        #expect(server.sent.isEmpty)
        #expect(try staged.deviceIDs(for: account).isEmpty)
        #expect(server.code == "first-code")
        
        server.connection = .works
        let next = controller.generateRecoveryKey()
        #expect(next != code, "Nobody can have that one.")
        #expect(await controller.activateRecoveryKey().error == nil)
        #expect(server.code == next)
    }
    
    @Test("When the answer got lost the next try first asks the server, and sends the same code again only if it wasn't taken", arguments: [true, false])
    func answerLost(isTaken: Bool) async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        server.connection = isTaken ? .losesAnswer : .losesRequest
        let controller = makeController()
        let code = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .witlyAnswerLost)
        #expect(server.sent == [code])
        #expect(server.code == (isTaken ? code : "first-code"))
        
        server.connection = .gone
        #expect(controller.generateRecoveryKey() == code, "Another one in its place could leave nobody who knows the one that counts.")
        #expect(await controller.activateRecoveryKey().error == .witlyStillChecking)
        #expect(server.sent == [code])
        
        server.connection = .works
        #expect(await controller.activateRecoveryKey().error == nil)
        #expect(server.sent == (isTaken ? [code] : [code, code]))
        #expect(server.code == code)
        #expect(try codes.loadCode(for: account)?.rawValue == code)
    }
    
    @Test("An answer that refuses isn't a lost connection")
    func refused() async {
        server.connection = .refuses
        let controller = makeController()
        _ = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .failedActivatingRecoveryKey)
        #expect(controller.witlyUnclearCode == nil)
        #expect(notes.told.isEmpty)
    }
    
    @Test("A refusal after the server has taken the code doesn't lose it")
    func refusedAfterwards() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        server.connection = .refusesAfterwards
        let controller = makeController()
        let code = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == nil)
        #expect(controller.witlyTakenCode == code)
        #expect(controller.witlyUnclearCode == nil)
        #expect(try codes.loadCode(for: account)?.rawValue == code)
    }
    
    @Test("While the phone can't read the code that was sent nobody decides that the server hasn't taken it")
    func unreadable() async throws {
        let (_, code) = try await loseTheAnswer(.losesAnswer)
        server.connection = .works
        let controller = makeController(canRead: false)
        _ = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .witlyStillChecking)
        #expect(controller.witlyUnclearCode == .replacesOld)
        #expect(server.sent == [code])
    }
    
    @Test("A new code that the phone can't store is never sent")
    func notStored() async {
        let controller = makeController(canStage: false)
        _ = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .failedActivatingRecoveryKey)
        #expect(server.sent.isEmpty)
        #expect(controller.witlyUnclearCode == nil)
        #expect(server.code == "first-code")
    }
    
    // MARK: - A lost answer that comes later
    
    nonisolated enum Later: CaseIterable {
        case atTheNextStart, onceConnected
    }
    
    @Test("A new code that turns out to work is saved and told without a tap, at the next start and once the connection is back",
          arguments: Later.allCases, [true, false])
    func turnsOutToWork(later: Later, hadCode: Bool) async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let (sender, code) = try await loseTheAnswer(.losesAnswer, hadCode: hadCode)
        #expect(sender.witlyUnclearCode == (hadCode ? .replacesOld : .first))
        #expect(notes.told.isEmpty)
        
        server.connection = .works
        let controller = later == .atTheNextStart ? makeController() : sender
        if later == .atTheNextStart {
            controller.witlyLookForNewCode()
        } else {
            controller.witlyConnectionIsBack()
        }
        try await waitUntil { controller.witlyTakenCode != nil && controller.witlyUnclearCode == nil }
        #expect(controller.witlyTakenCode == code)
        #expect(try codes.loadCode(for: account)?.rawValue == code)
        #expect(try staged.deviceIDs(for: account).isEmpty)
        #expect(notes.told == [hadCode ? .replacesOld : .first], "Somebody without a code from before isn't told that one has ended.")
        #expect(server.sent == [code])
    }
    
    @Test("If the server hasn't taken it everything is as before, and nobody is told", arguments: Later.allCases)
    func turnsOutNotToBeTaken(later: Later) async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let (sender, _) = try await loseTheAnswer(.losesRequest)
        server.connection = .works
        let controller = later == .atTheNextStart ? makeController() : sender
        if later == .atTheNextStart {
            controller.witlyLookForNewCode()
        } else {
            controller.witlyConnectionIsBack()
        }
        try await waitUntil { controller.witlyUnclearCode == nil }
        #expect(controller.witlyTakenCode == nil)
        #expect(try codes.loadCode(for: account)?.rawValue == "first-code")
        #expect(notes.told.isEmpty)
    }
    
    @Test("After a restart without a connection the new code is still in doubt, and nothing is sent in its place")
    func stillUnclearAfterARestart() async throws {
        let (_, code) = try await loseTheAnswer(.losesAnswer)
        server.connection = .gone
        let controller = makeController()
        controller.witlyLookForNewCode()
        _ = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .witlyStillChecking)
        #expect(controller.witlyUnclearCode == .replacesOld)
        #expect(server.sent == [code])
        
        server.report(.enabled)
        try await waitUntil { controller.recoveryState.value == .enabled }
        
        // The page opens again with a connection, and shows the one that counts.
        server.connection = .works
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true, witlyEndsOnceSaved: true)
        try await waitUntil { page.context.viewState.recoveryKey != nil }
        #expect(page.context.viewState.recoveryKey == code)
        #expect(server.sent == [code])
        try await waitUntil { notes.told == [.replacesOld, nil] }
    }
    
    @Test("While nobody knows which code counts the app asks again by itself, also if nothing says that the connection is back",
          arguments: [true, false], [true, false])
    func asksAgainByItself(isTaken: Bool, isRestarted: Bool) async throws {
        server.connection = isTaken ? .losesAnswer : .losesRequest
        var controller = makeController()
        controller.witlyAskAgainTime = .milliseconds(20)
        server.report(.enabled)
        try await waitUntil { controller.recoveryState.value == .enabled }
        let code = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .witlyAnswerLost)
        server.connection = .gone
        if isRestarted {
            controller = makeController()
            controller.witlyAskAgainTime = .milliseconds(20)
            controller.witlyLookForNewCode()
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(controller.witlyUnclearCode == .replacesOld)
        
        server.connection = .works
        try await waitUntil { controller.witlyUnclearCode == nil }
        #expect(controller.witlyUnseenCode == (isTaken ? .replacesOld : nil))
        #expect(server.sent == [code], "It only asks.")
    }
    
    @Test("The page Recovery code says that it is still checking, and changes by itself once the app knows which code counts", arguments: [true, false])
    func recoveryPageFindsOut(hadCode: Bool) async throws {
        let (controller, _) = try await loseTheAnswer(.losesAnswer, hadCode: hadCode)
        let page = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                               chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL)
        try await waitUntil { page.context.viewState.witlyUnclearCode == (hadCode ? .replacesOld : .first) }
        server.connection = .works
        controller.witlyConnectionIsBack()
        try await waitUntil { page.context.viewState.witlyUnclearCode == nil }
    }
    
    @Test("The open page changes by itself once the new code turns out to work, and \"I’ve saved it\" ends the reminder")
    func openPageFindsOut() async throws {
        server.connection = .losesAnswer
        let controller = makeController()
        server.report(.enabled)
        try await waitUntil { controller.recoveryState.value == .enabled }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true)
        try await waitUntil { page.context.viewState.witlyNoNewCode == .stillChecking }
        #expect(page.context.viewState.title == "We’re still checking your new code")
        
        server.connection = .works
        controller.witlyConnectionIsBack()
        try await waitUntil { page.context.viewState.witlyNoNewCode == .unseen }
        #expect(page.context.viewState.title == "Save your new code")
        #expect(page.context.viewState.subtitle == "Your new recovery code is ready, and the old one no longer works. "
            + "Write the new one down or put it in a password manager, so it isn’t only on this phone.")
        #expect(page.context.viewState.recoveryKey == nil, "Only a tap shows it.")
        #expect(!page.context.viewState.witlyCanLeave)
        
        page.context.send(viewAction: .witlyShowCode)
        #expect(page.context.viewState.recoveryKey == server.code)
        #expect(notes.told == [.replacesOld])
        page.context.send(viewAction: .witlyCodeWasSaved)
        #expect(page.context.viewState.isCompleted)
        try await waitUntil { notes.told == [.replacesOld, nil] }
    }
    
    @Test("The open page stops saying that it is still checking once the server hasn't taken the new code")
    func openPageFindsOutThatItWasNotTaken() async throws {
        _ = try await loseTheAnswer(.losesRequest)
        server.connection = .gone
        let controller = makeController()
        server.report(.enabled)
        try await waitUntil { controller.recoveryState.value == .enabled }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true)
        try await waitUntil { page.context.viewState.witlyNoNewCode == .stillChecking }
        server.connection = .works
        controller.witlyConnectionIsBack()
        try await waitUntil { page.context.viewState.witlyNoNewCode == .notTaken }
        #expect(page.context.viewState.title == "No new code yet")
        #expect(page.context.viewState.subtitle == "Witly lost the connection before your new code was ready. Keep the code you have, and try again in a moment.")
    }
    
    // MARK: - The code on the phone
    
    @Test("A new code is on the phone before it is sent, so \"Show my code\" finds the one that counts when the app is closed meanwhile",
          arguments: [true, false])
    func closedBeforeTheAnswer(isTaken: Bool) async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        server.connection = isTaken ? .losesAnswer : .losesRequest
        let controller = makeController()
        let code = controller.generateRecoveryKey()
        _ = await controller.activateRecoveryKey()
        
        // The app starts again, and the page looks for the code.
        #expect(await savedCode().current() == .works(.init(rawValue: isTaken ? code : "first-code")))
        #expect(await savedCode().copy() == .works)
        #expect(await savedCode().confirmDevice() == .confirmed, "The next sign-in finds it too.")
    }
    
    @Test("Once the page shows a new code it is saved, so \"Show my code\" finds it when the app is closed then")
    func closedWhileItShows() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let controller = makeController()
        server.report(.enabled)
        try await waitUntil { controller.recoveryState.value == .enabled }
        let opened = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                            isModallyPresented: true)
        try await waitUntil { opened.context.viewState.recoveryKey != nil }
        let shown = try #require(opened.context.viewState.recoveryKey)
        #expect(server.code == shown)
        #expect(try codes.loadCode(for: account)?.rawValue == shown)
        #expect(await savedCode().current() == .works(.init(rawValue: shown)))
        #expect(try staged.deviceIDs(for: account).isEmpty, "The saved one is enough.")
    }
    
    // MARK: - The check
    
    @Test("A code is only called wrong when it was compared with the server's",
          arguments: [(WitlyRecoveryCodeCheck.Result.outdated, SecureBackupControllerError.failedConfirmingRecoveryKey),
                      (.notConnected, .witlyNotConnected), (.unknown, .witlyCodeUnclear), (.works, .witlyCodeUnclear)])
    func check(result: WitlyRecoveryCodeCheck.Result, expected: SecureBackupControllerError) async {
        let encryption = server.encryption()
        // The SDK says `Import` too when it loses the connection on the way.
        let errors: [RecoveryError] = [.SecretStorage(errorMessage: "invented"), .Import(errorMessage: "invented")]
        let compare: (String) async -> WitlyRecoveryCodeCheck.Result = { _ in result }
        let controller = SecureBackupController(encryption: encryption, witlyCheckCode: compare)
        for error in errors {
            encryption.recoverRecoveryKeyClosure = { _ in throw error }
            #expect(await controller.checkRecoveryKey("typed-code").error == expected)
            #expect(await controller.confirmRecoveryKey("typed-code").error == expected)
        }
    }
    
    @Test("No connection and a server that only doesn't say are told apart")
    func compareWithoutAConnection() async throws {
        var session = try ClientSDKMock(.init()).session()
        session.homeserverUrl = "https://one.example.com"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoConnection.self]
        let urlSession = URLSession(configuration: configuration)
        defer { urlSession.invalidateAndCancel() }
        #expect(await WitlyRecoveryCodeCheck.compare("typed-code", for: session, urlSession: urlSession) == .notConnected)
        
        session.homeserverUrl = "https://busy.example.com"
        let lost = Mutex(false)
        let check = WitlyRecoveryCodeCheck(session: session, urlSession: urlSession) { lost.withLock { $0 = true } }
        #expect(await check.check(.init(rawValue: "typed-code")) == .unknown)
        #expect(!lost.withLock { $0 })
    }
    
    @Test("A code for an account without one is wrong, and only the server's own answer says that there is none",
          arguments: [(WitlyMatrix4SDefaultKeyRemoteState.absent, WitlyRecoveryCodeCheck.Result.outdated), (.present, .unknown), (.indeterminate, .unknown)])
    func accountWithoutACode(defaultKey: WitlyMatrix4SDefaultKeyRemoteState, expected: WitlyRecoveryCodeCheck.Result) async {
        let result = await WitlyRecoveryCodeCheck { _ in nil }.check(.init(rawValue: "typed-code")) { defaultKey }
        #expect(result == expected)
    }
    
    @Test("An entry that was emptied, as after the recovery was switched off, names no code, and one that can't be read says nothing",
          arguments: [("{}", WitlyRecoveryCodeCheck.Result.outdated), (#"{"key":""}"#, .outdated), (#"{"key":"invented"}"#, .unknown), ("<html>", .unknown)])
    func emptiedEntry(content: String, expected: WitlyRecoveryCodeCheck.Result) async {
        let check = WitlyRecoveryCodeCheck { $0 == WitlyRecoveryCodeCheck.defaultKeyType ? Data(content.utf8) : nil }
        #expect(await check.check(.init(rawValue: "typed-code")) { .present } == expected)
    }
    
    @Test("Both pages where a code is typed say the same under the field, call it wrong only when it is, and keep it there",
          arguments: [(SecureBackupControllerError.failedConfirmingRecoveryKey, "Incorrect recovery code"),
                      (.witlyNotConnected, "Witly can’t connect right now, so we couldn’t check your code. Try again in a moment."),
                      (.witlyCodeUnclear, "That didn’t work, but your code may be right. Try again in a moment."),
                      (.witlyBackupStaysClosed, "Your code is right, but it doesn’t open your message backup. If you’re signed in to Witly on another phone, try entering it there.")],
          [true, false])
    func typedCode(answer: (error: SecureBackupControllerError, sentence: String), isCheckingKey: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .incomplete))
        controller.checkRecoveryKeyReturnValue = .failure(answer.error)
        controller.confirmRecoveryKeyClosure = { _ in .failure(answer.error) }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true, isCheckingKey: isCheckingKey)
        page.context.confirmationRecoveryKey = "typed-code"
        page.context.send(viewAction: isCheckingKey ? .submitCheckedKey : .confirmKey)
        try await waitUntil { page.context.viewState.witlyKeyProblem == answer.sentence }
        #expect((page.context.viewState.keyValidity == .invalid) == (answer.error == .failedConfirmingRecoveryKey))
        #expect(page.context.viewState.witlyIsKeyProblemRed == [.failedConfirmingRecoveryKey, .witlyBackupStaysClosed].contains(answer.error))
        #expect(page.context.confirmationRecoveryKey == "typed-code")
        #expect(page.context.alertInfo == nil)
        
        page.context.send(viewAction: .checkedKeyChanged)
        #expect(page.context.viewState.witlyKeyProblem == nil)
        #expect(!page.context.viewState.witlyIsKeyProblemRed)
    }
    
    @Test("For a code that was replaced both pages say so, ask for the new one and have a free field", arguments: [true, false])
    func replacedCode(isCheckingKey: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .incomplete))
        controller.checkRecoveryKeyReturnValue = .failure(.witlyCodeReplaced)
        controller.confirmRecoveryKeyClosure = { _ in .failure(.witlyCodeReplaced) }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true, isCheckingKey: isCheckingKey)
        page.context.confirmationRecoveryKey = "typed-code"
        page.context.send(viewAction: isCheckingKey ? .submitCheckedKey : .confirmKey)
        try await waitUntil { page.context.viewState.witlyIsCodeReplaced }
        #expect(page.context.viewState.title == "Your recovery code has changed")
        #expect(page.context.viewState.subtitle == "A new one was made on another device, so your old one no longer works. Enter the new one.")
        #expect(page.context.viewState.witlyKeyProblem == nil)
        #expect(page.context.confirmationRecoveryKey.isEmpty)
        #expect(page.context.alertInfo == nil)
        
        // A mistake in the new one is a mistake.
        controller.checkRecoveryKeyReturnValue = .failure(.failedConfirmingRecoveryKey)
        controller.confirmRecoveryKeyClosure = { _ in .failure(.failedConfirmingRecoveryKey) }
        page.context.confirmationRecoveryKey = "new-cod"
        page.context.send(viewAction: isCheckingKey ? .submitCheckedKey : .confirmKey)
        try await waitUntil { page.context.viewState.witlyKeyProblem == "Incorrect recovery code" }
        #expect(page.context.viewState.title == "Your recovery code has changed")
        #expect(page.context.confirmationRecoveryKey == "new-cod")
    }
    
    // MARK: - Before a log-out
    
    nonisolated enum Answer: CaseIterable {
        case taken, notTaken, none
    }
    
    @Test("Before a log-out the app asks once which code counts, and one that turns out to count stays unseen until somebody has seen or typed it",
          arguments: Answer.allCases, [true, false])
    func asksBeforeALogOut(answer: Answer, hadCode: Bool) async throws {
        let (controller, code) = try await loseTheAnswer(answer == .notTaken ? .losesRequest : .losesAnswer, hadCode: hadCode)
        #expect(controller.witlyUnseenCode == nil)
        server.connection = answer == .none ? .gone : .works
        await controller.witlyCompareNewCode()
        
        let doubt: WitlyUnclearCode = hadCode ? .replacesOld : .first
        #expect(controller.witlyUnclearCode == (answer == .none ? doubt : nil))
        #expect(controller.witlyUnseenCode == (answer == .taken ? doubt : nil))
        #expect(server.sent == [code], "It only asks.")
        
        guard answer == .taken else { return }
        if hadCode {
            await controller.witlyCodeWasSeen()
        } else {
            _ = await controller.checkRecoveryKey(code)
        }
        #expect(controller.witlyUnseenCode == nil)
    }
    
    @Test("Closing the page without a new code never goes on with the log-out",
          arguments: [SecureBackupControllerError.witlyNotConnected, .witlyAnswerLost, .witlyStillChecking, .failedActivatingRecoveryKey],
          [SecureBackupRecoveryKeyScreenPresentationContext.standard, .deviceRemoval])
    func closedWithoutACode(error: SecureBackupControllerError, context: SecureBackupRecoveryKeyScreenPresentationContext) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled))
        controller.activateRecoveryKeyClosure = { .failure(error) }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: false, presentationContext: context)
        var actions = [SecureBackupRecoveryKeyScreenViewModelAction]()
        let cancellable = page.actions.sink { actions.append($0) }
        defer { cancellable.cancel() }
        if error == .failedActivatingRecoveryKey {
            try await waitUntil { page.context.alertInfo != nil }
            page.context.alertInfo?.primaryButton.action?()
        } else {
            try await waitUntil { page.context.viewState.witlyNoNewCode != nil }
            page.context.send(viewAction: .cancel)
        }
        #expect(actions == [context == .deviceRemoval ? .witlyClosedWithoutCode : .complete])
    }
    
    // MARK: - Pages that only enter a code
    
    nonisolated struct Entrance: Sendable {
        let entrance: WitlyNewCodeEntrance
        let recovery: SecureBackupRecoveryState
        let makesCode: Bool
    }
    
    @Test("Whoever comes to enter a code never gets a new one in its place, and the card for a first one makes no second",
          arguments: [Entrance(entrance: .never, recovery: .enabled, makesCode: false), Entrance(entrance: .never, recovery: .incomplete, makesCode: false),
                      Entrance(entrance: .never, recovery: .disabled, makesCode: false), Entrance(entrance: .onlyFirst, recovery: .enabled, makesCode: false),
                      Entrance(entrance: .onlyFirst, recovery: .incomplete, makesCode: false),
                      Entrance(entrance: .onlyFirst, recovery: .disabled, makesCode: true), Entrance(entrance: .askedFor, recovery: .enabled, makesCode: true)],
          [true, false])
    func entrance(_ entrance: Entrance, isBackupLost: Bool) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: entrance.recovery, witlyIsBackupLost: isBackupLost))
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true, witlyEntrance: entrance.entrance)
        if entrance.makesCode {
            try await waitUntil { controller.activateRecoveryKeyCalled }
        } else {
            #expect(page.context.viewState.mode == .fixRecovery)
            #expect(!controller.generateRecoveryKeyCalled)
        }
    }
    
    // MARK: - The page without a new code
    
    @Test("Without a new code the page says that nothing has changed only if nothing was sent, and only names a code from before that works",
          arguments: [(SecureBackupControllerError.witlyNotConnected, true,
                       "Witly can’t connect right now. Nothing has changed, and a code you saved before still works."),
                      (.witlyNotConnected, false, "Witly can’t connect right now. Nothing has changed."),
                      (.witlyAnswerLost, true,
                       "Witly can’t connect right now, so we can’t tell yet whether your new code has replaced the old one. "
                           + "Keep the one you have, and try again in a moment."),
                      (.witlyAnswerLost, false, "Witly can’t connect right now, so we can’t tell yet whether your new code is ready. Try again in a moment."),
                      (.witlyStillChecking, true, "Witly can’t connect right now, so we can’t tell yet whether your new code has replaced the old one. "
                          + "Keep the one you have, and try again in a moment."),
                      (.witlyStillChecking, false, "Witly can’t connect right now, so we can’t tell yet whether your new code is ready. Try again in a moment.")])
    func pageWithoutANewCode(error: SecureBackupControllerError, hasCode: Bool, message: String) async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: hasCode ? .enabled : .disabled))
        controller.activateRecoveryKeyClosure = { .failure(error) }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true)
        try await waitUntil { page.context.viewState.witlyNoNewCode != nil }
        #expect(page.context.viewState.recoveryKey == nil)
        #expect(page.context.viewState.title == (error == .witlyNotConnected ? "No new code yet" : "We’re still checking your new code"))
        #expect(page.context.viewState.subtitle == message)
        #expect(!page.context.viewState.witlyCanLeave, "The page has its own \"Cancel\".")
        
        controller.activateRecoveryKeyClosure = { .success(()) }
        page.context.send(viewAction: .witlyTryAgain)
        try await waitUntil { page.context.viewState.recoveryKey != nil }
        #expect(page.context.viewState.witlyNoNewCode == nil)
        #expect(page.context.viewState.hidesBackButton && !page.context.viewState.witlyCanLeave, "It counts already, so nobody leaves without it by mistake.")
    }
    
    @Test("After the server has lost the backup the code from before still counts, so the page names it")
    func lostBackupWithoutAConnection() async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .unknown, witlyIsBackupLost: true))
        controller.activateRecoveryKeyClosure = { .failure(.witlyNotConnected) }
        let page = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                          isModallyPresented: true)
        try await waitUntil { page.context.viewState.witlyNoNewCode != nil }
        #expect(page.context.viewState.subtitle == UntranslatedL10n.screenWitlyNoNewCodeMessage)
    }
    
    // MARK: - The question before it
    
    nonisolated struct Asked: Sendable {
        let recovery: SecureBackupRecoveryState
        var isLost: Bool? = false
        var isCertain = true
        var isMadeWhenIncomplete = false
        let question: WitlyNewCodeQuestion?
    }
    
    @Test("Only where a code from before may stop working is there a question, and it says so for certain only when that is known",
          arguments: [Asked(recovery: .enabled, question: .replacesCode),
                      Asked(recovery: .enabled, isLost: nil, question: .mayReplaceCode),
                      Asked(recovery: .enabled, isCertain: false, question: .mayReplaceCode),
                      // The code from before starts a lost backup again, until there is a new one.
                      Asked(recovery: .enabled, isLost: true, question: .replacesCode),
                      Asked(recovery: .enabled, isLost: true, isCertain: false, question: .mayReplaceCode),
                      Asked(recovery: .incomplete, isLost: true, question: .replacesCode),
                      Asked(recovery: .incomplete, isLost: true, isCertain: false, question: .mayReplaceCode),
                      Asked(recovery: .disabled, question: nil),
                      Asked(recovery: .disabled, isLost: nil, isCertain: false, question: nil),
                      Asked(recovery: .incomplete, question: nil),
                      Asked(recovery: .incomplete, isLost: nil, isMadeWhenIncomplete: true, question: .mayReplaceCode),
                      Asked(recovery: .incomplete, isLost: true, isMadeWhenIncomplete: true, question: .replacesCode),
                      Asked(recovery: .unknown, isLost: nil, question: .mayReplaceCode)])
    func question(asked: Asked) {
        let controller = SecureBackupControllerMock(.init(recoveryState: asked.recovery, witlyIsBackupLost: asked.isLost))
        #expect(WitlyNewCodeQuestion(controller, isCodeCertain: asked.isCertain, isMadeWhenIncomplete: asked.isMadeWhenIncomplete) == asked.question)
    }
    
    @Test("The page asks before the code is made, in the words of its button, and Cancel changes nothing", arguments: [true, false])
    func pageAsks(isRedesigned: Bool) throws {
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        let page = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                               chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL, witlyIsRedesigned: isRedesigned)
        var opens = 0
        let cancellable = page.actions.sink { _ in opens += 1 }
        defer { cancellable.cancel() }
        page.context.send(viewAction: .recoveryKey)
        let alert = try #require(page.context.alertInfo)
        #expect(alert.title == (isRedesigned ? "Get a new code?" : "Change your recovery code?"))
        #expect(alert.message == "The recovery code you have now stops working straight away. Save the new one before you carry on.")
        #expect(alert.primaryButton.title == (isRedesigned ? "Get a new code" : "Change recovery code"))
        #expect(alert.primaryButton.role == nil)
        #expect(alert.secondaryButton?.title == "Cancel" && alert.secondaryButton?.role == .cancel)
        #expect(opens == 0)
        #expect(!controller.generateRecoveryKeyCalled && !controller.activateRecoveryKeyCalled)
        
        alert.primaryButton.action?()
        #expect(opens == 1)
    }
    
    @Test("When nobody can tell whether there is a code the question doesn't claim one")
    func pageAsksWithoutKnowing() {
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        let page = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                               chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL) { false }
        page.context.send(viewAction: .recoveryKey)
        #expect(page.context.alertInfo?.message == "If you have a recovery code, it stops working straight away. Save the new one before you carry on.")
    }
    
    // MARK: - Helpers
    
    private func makeController(canStage: Bool = true, canRead: Bool = true) -> SecureBackupController {
        let keeper = WitlyRecoveryCodeKeeper(account: account, deviceID: "DEVICE", store: codes, staged: staged, pendingIndicator: pending)
        let notes = notes
        let choice = WitlyBackupChoice(isOffOnPhone: { false }, isOffOnServer: { false }, isRepairUnfinished: { false }, switchedOff: { },
                                       unclearCode: { notes.unclear }, setUnclearCode: { notes.unclear = $0 })
        return SecureBackupController(encryption: server.encryption(), witlyKeepCode: { await keeper.keep($0) }, witlyBackupChoice: choice,
                                      witlyStageCode: { canStage && keeper.stage($0) }, witlyStagedCodes: { canRead ? keeper.stagedCodes() : nil },
                                      witlyCheckCode: { [server] in server.check($0) }, witlyReportCode: { notes.told.append($0) })
    }
    
    /// - Returns: what sent the new code, and the code.
    private func loseTheAnswer(_ connection: Server.Connection, hadCode: Bool = true) async throws -> (SecureBackupController, String) {
        server.connection = connection
        let controller = makeController()
        server.report(hadCode ? .enabled : .disabled)
        try await waitUntil { controller.recoveryState.value == (hadCode ? .enabled : .disabled) }
        let code = controller.generateRecoveryKey()
        #expect(await controller.activateRecoveryKey().error == .witlyAnswerLost)
        return (controller, code)
    }
    
    /// As after a start: it only has what is on the phone.
    private func savedCode() -> WitlySavedRecoveryCode {
        WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged) { [server] in
            $0.rawValue == server.code
        } check: { [server] in
            $0.rawValue == server.code ? .works : .outdated
        }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

@MainActor
private final class Notes {
    var unclear: WitlyUnclearCode?
    /// Nil for a code that somebody has seen.
    var told = [WitlyUnclearCode?]()
}

/// Nothing gets through to a homeserver, except to a busy one.
private final nonisolated class NoConnection: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, url.host() == "busy.example.com",
              let response = HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

/// The account's code on the homeserver, and what gets through to it.
@MainActor
private final class Server {
    enum Connection {
        case works, gone, refuses
        /// It refuses only what comes after the code counts.
        case refusesAfterwards
        /// The homeserver does what was asked, and the phone never hears of it.
        case losesAnswer
        /// It breaks off before that.
        case losesRequest
    }
    
    var connection = Connection.works
    var code = "first-code"
    private(set) var sent = [String]()
    private var mock: EncryptionSDKMock?
    
    func encryption() -> EncryptionSDKMock {
        let encryption = EncryptionSDKMock(.init())
        encryption.backupStateReturnValue = .enabled
        encryption.recoveryStateReturnValue = .enabled
        encryption.verificationStateReturnValue = .verified
        encryption.backupExistsOnServerClosure = { [unowned self] in
            guard connection != .gone else { throw ClientError.Generic(msg: "invented", details: nil) }
            return true
        }
        encryption.recoverRecoveryKeyClosure = { [unowned self] in
            guard connection == .works, $0 == code else { throw RecoveryError.SecretStorage(errorMessage: "invented") }
        }
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { [unowned self] _, key, _ in
            guard connection != .refuses else { throw RecoveryError.BackupExistsOnServer }
            let new = key?.toBase58() ?? ""
            sent.append(new)
            if connection != .losesRequest {
                code = new
            }
            guard connection != .refusesAfterwards else { throw RecoveryError.Import(errorMessage: "invented") }
            guard connection == .works else { throw RecoveryError.SecretStorage(errorMessage: "invented") }
            return new
        }
        mock = encryption
        return encryption
    }
    
    func check(_ typed: String) -> WitlyRecoveryCodeCheck.Result {
        guard connection != .gone else { return .notConnected }
        return typed == code ? .works : .outdated
    }
    
    func report(_ state: RecoveryState) {
        mock?.recoveryStateListenerListenerReceivedListener?.onUpdate(status: state)
    }
}

private extension Result {
    var error: Failure? {
        if case .failure(let error) = self {
            error
        } else {
            nil
        }
    }
}
