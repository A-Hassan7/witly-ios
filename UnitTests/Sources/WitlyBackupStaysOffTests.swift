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

/// A message backup that the user has switched off stays off. The homeserver and the SDK are stand-ins, and every name is invented.
@MainActor
struct WitlyBackupStaysOffTests {
    private typealias Shown = SecureBackupKeyBackupState
    
    private let phone = Phone()
    
    @Test
    func offStaysOffAfterEveryRestart() async throws {
        var app = try await openApp(ending: [.enabling, .enabled])
        try await switchOff(app)
        #expect(phone.state.withLock { $0.isSwitchedOff && !$0.hasBackup })
        
        for isSynced in [false, true] {
            // Before the next sync only the homeserver knows.
            phone.state.withLock { $0.isSwitchedOffAtLastSync = isSynced }
            app = try await openApp(ending: [.enabled, .unknown])
            try await settle()
            #expect(app.keyBackupState.value == .unknown)
        }
        #expect(phone.state.withLock { $0.madeBackups == 1 && !$0.hasBackup })
    }
    
    @Test
    func offStaysOffAfterARestartWithoutAConnection() async throws {
        try await switchOff(openApp(ending: [.enabling, .enabled]))
        phone.state.withLock { ($0.isSwitchedOffAtLastSync, $0.isOffline) = (true, true) }
        
        let app = try await openApp(ending: [.enabled, .unknown])
        try await settle()
        #expect(app.keyBackupState.value == .unknown)
    }
    
    @Test
    func aNewAccountGetsItsBackupByItselfAndKeepsIt() async throws {
        let app = try await openApp(ending: [.enabling, .enabled])
        #expect(phone.looks == 0, "Nobody has to ask about a backup that was just made.")
        #expect(app.keyBackupState.value == .enabled)
        
        // Also offline, and while an account that never had the setting has none.
        for isOffline in [false, true] {
            phone.state.withLock { $0.isOffline = isOffline }
            let app = try await openApp(ending: [.enabled])
            try await settle()
            #expect(app.keyBackupState.value == .enabled)
        }
        #expect(phone.state.withLock { $0.madeBackups == 1 })
    }
    
    @Test
    func switchedOnAgainStaysOnAfterARestart() async throws {
        try await switchOff(openApp(ending: [.enabling, .enabled]))
        phone.state.withLock { $0.isSwitchedOffAtLastSync = true }
        
        let app = try await openApp(ending: [.enabled, .unknown])
        try await settle()
        let isOn = deferFulfillment(app.keyBackupState, until: ending([.enabling, .enabled]))
        #expect(await app.enable().isSuccess)
        try await isOn.fulfill()
        #expect(phone.state.withLock { $0.madeBackups == 2 && $0.hasBackup && !$0.isSwitchedOff })
        
        // The phone may not have heard of it yet. The homeserver has the last word.
        let next = try await openApp(ending: [.enabled, .unknown, .enabled])
        try await settle()
        #expect(next.keyBackupState.value == .enabled)
    }
    
    /// An answer that comes after the tap would switch it off again.
    @Test
    func aLateAnswerDoesNotCountAfterSwitchingOn() async throws {
        try await switchOff(openApp(ending: [.enabling, .enabled]))
        phone.state.withLock { ($0.isSwitchedOffAtLastSync, $0.isServerSlow) = (true, true) }
        
        let app = try await openApp(ending: [.enabled, .unknown])
        let isOn = deferFulfillment(app.keyBackupState, until: ending([.enabling, .enabled]))
        #expect(await app.enable().isSuccess)
        try await isOn.fulfill()
        phone.state.withLock { $0.isServerSlow = false }
        try await settle()
        #expect(app.keyBackupState.value == .enabled)
    }
    
    /// The SDK believes in the deleted backup, so it wouldn't make one, and the code would open nothing.
    @Test(arguments: [true, false])
    func aCodeGetsAWorkingBackup(isSwitchedOff: Bool) async throws {
        let first = try await openApp(ending: [.enabling, .enabled])
        if isSwitchedOff {
            try await switchOff(first)
        }
        let app = try await openApp(ending: isSwitchedOff ? [.enabled, .unknown] : [.enabled])
        try await settle()
        
        #expect(try await app.generateRecoveryKey(withPassphrase: nil).get() == "invented-code")
        #expect(phone.state.withLock { $0.madeBackups == (isSwitchedOff ? 2 : 1) && $0.hasBackup && $0.backupOfCode == $0.backup })
    }
    
    nonisolated enum FirstTry: CaseIterable {
        case code, switchingOn, switchingOnAndClosing, choiceNotRead
    }
    
    /// By then the account may say "on" again, or nobody could ask it, and the SDK still believes in the deleted backup.
    @Test(arguments: FirstTry.allCases)
    func aCodeGetsAWorkingBackupAfterATryThatWasCutOff(firstTry: FirstTry) async throws {
        try await switchOff(openApp(ending: [.enabling, .enabled]))
        phone.state.withLock { $0.isOffline = firstTry == .choiceNotRead }
        var app = try await openApp(ending: firstTry == .choiceNotRead ? [.enabled] : [.enabled, .unknown])
        try await settle()
        
        phone.state.withLock { ($0.isOffline, $0.isMakingCutOff) = (false, true) }
        switch firstTry {
        case .code:
            #expect(await !app.generateRecoveryKey(withPassphrase: nil).isSuccess)
        case .switchingOn:
            #expect(await !app.enable().isSuccess)
        case .switchingOnAndClosing:
            #expect(await !app.enable().isSuccess)
            app = try await openApp(ending: [.enabled])
        case .choiceNotRead:
            break
        }
        try await settle()
        #expect(phone.state.withLock { !$0.hasBackup && $0.backupOfCode == nil })
        
        phone.state.withLock { $0.isMakingCutOff = false }
        #expect(await app.generateRecoveryKey(withPassphrase: nil).isSuccess)
        #expect(phone.state.withLock { $0.hasBackup && $0.backupOfCode == $0.backup })
    }
    
    /// Nobody can open that one here, so there is no code rather than one that opens nothing.
    @Test
    func noCodeIsMadeWhileAnotherDevicesBackupIsThere() async throws {
        let first = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { $0.olderBackup = 3 }
        try await switchOff(first)
        
        let app = try await openApp(ending: [.enabled, .unknown])
        try await settle()
        #expect(await !app.generateRecoveryKey(withPassphrase: nil).isSuccess)
        #expect(phone.state.withLock { $0.backup == 3 && $0.backupOfCode == nil })
    }
    
    @Test
    func onlySwitchingOffThatWorkedIsPassedOn() async throws {
        var ended = 0
        let app = try await openApp(ending: [.enabling, .enabled]) { ended += 1 }
        phone.state.withLock { $0.isOffline = true }
        #expect(await !app.disable().isSuccess)
        #expect(ended == 0)
        
        phone.state.withLock { $0.isOffline = false }
        try await switchOff(app)
        #expect(ended == 1)
    }
    
    /// A repair of the identity that was cut off makes a new backup at the next start, but not against the user's choice.
    @Test(arguments: [true, false])
    func switchingOffEndsAnUnfinishedRepair(isDeleted: Bool) throws {
        let suite = "tests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let letGo = try WitlyBackupLetGo(defaults: #require(UserDefaults(suiteName: suite)))
        let client = ClientSDKMock(.init())
        let session = try client.session()
        letGo.set(isDeleted ? .done : .begun("7"), for: session)
        let choice = WitlyBackupChoice(client: client, letGo: letGo)
        #expect(choice.isRepairUnfinished())
        
        choice.switchedOff()
        #expect(letGo.state(for: session) == nil)
        #expect(!choice.isRepairUnfinished())
    }
    
    // MARK: Whether to offer a code
    
    /// It would switch the backup on again.
    @Test
    func afterSwitchingOffNoCodeIsOffered() async throws {
        var app = try await openApp(ending: [.enabling, .enabled])
        #expect(app.witlyIsBackupSwitchedOff == false)
        try await switchOff(app)
        try await reportNoRecovery(look: 1)
        #expect(app.witlyIsBackupSwitchedOff == true)
        
        // What the phone knows, and whether the homeserver can be asked.
        for (atLastSync, isOffline) in [(nil, false), (false, false), (true, false), (true, true)] as [(Bool?, Bool)] {
            phone.state.withLock { ($0.isSwitchedOffAtLastSync, $0.isOffline) = (atLastSync, isOffline) }
            app = try await openApp(ending: [.enabled, .unknown])
            try await reportNoRecovery(look: 2)
            #expect(app.witlyIsBackupSwitchedOff == true, "\(String(describing: atLastSync)), offline: \(isOffline)")
        }
    }
    
    @Test("After switching off the homeserver is asked once, also if it says late that the backup is gone, and again once another device's backup is lost")
    func backupAnswerAfterSwitchingOff() async throws {
        let app = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { $0.isBackupAnswerHeld = true }
        try await switchOff(app)
        try await reportNoRecovery(look: 1)
        #expect(app.witlyHasBackupOnServer == nil)
        
        phone.state.withLock { $0.isBackupAnswerHeld = false }
        try await waitUntil { app.witlyHasBackupOnServer == false }
        try await settle()
        #expect(phone.looks == 1)
        #expect(app.witlyIsBackupSwitchedOff == true)
        
        phone.state.withLock { ($0.backup, $0.isSwitchedOff) = (30, false) }
        #expect(await app.witlyIsBackupOnServer() == true)
        phone.state.withLock { $0.backup = nil }
        #expect(await app.witlyIsBackupOnServer() == false)
        try await waitUntil { app.witlyIsBackupSwitchedOff == false }
        #expect(phone.looks == 2)
    }
    
    /// The repair of a missing identity writes "off" itself, and was cut off before it took that back. The user has chosen nothing.
    @Test(arguments: [(nil, false), (true, false), (true, true)] as [(Bool?, Bool)])
    func anUnfinishedRepairIsNotTheUsersChoice(atLastSync: Bool?, isOffline: Bool) async throws {
        try await switchOff(openApp(ending: [.enabling, .enabled]))
        phone.state.withLock { ($0.isSwitchedOffAtLastSync, $0.isOffline, $0.isRepairUnfinished) = (atLastSync, isOffline, true) }
        
        let app = try await openApp(ending: [.enabled, .unknown])
        try await reportNoRecovery(look: 2)
        #expect(app.witlyIsBackupSwitchedOff == false)
        #expect(app.keyBackupState.value == .unknown, "There is no backup all the same.")
    }
    
    @Test
    func anAccountWithoutACodeIsOfferedOne() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        let app = try await openApp(ending: [.enabled])
        #expect(app.witlyIsBackupSwitchedOff == true, "It hasn't asked yet, so nothing shows that may go again.")
        
        // Whoever offers a code hears of the answer.
        var states = [SecureBackupRecoveryState]()
        let news = app.recoveryState.sink { states.append($0) }
        defer { news.cancel() }
        try await reportNoRecovery(look: 2)
        #expect(app.witlyIsBackupSwitchedOff == false)
        #expect(states == [.unknown, .disabled, .disabled])
    }
    
    @Test("Without a code whoever offers one hears that the server has lost the backup, and again once there is one")
    func goneWithoutACode() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        let app = try await openApp(ending: [.enabled])
        try await reportNoRecovery(look: 2)
        #expect(await app.witlyIsBackupOnServer() == true)
        var says: WitlyLostBackup?
        let news = app.recoveryState.sink { [weak app] _ in says = app.flatMap { WitlyLostBackup($0, isCodeCertain: true) } }
        defer { news.cancel() }
        #expect(says == nil)
        
        phone.state.withLock { $0.backup = nil }
        #expect(await app.witlyIsBackupOnServer() == false)
        try await waitUntil { says == .noCode }
        phone.state.withLock { $0.isOffline = true }
        #expect(await app.witlyIsBackupOnServer() == nil)
        #expect(says == .noCode, "No answer changes nothing.")
        #expect(phone.state.withLock { $0.madeBackups == 1 }, "It only says so.")
        
        phone.state.withLock { ($0.isOffline, $0.backup) = (false, 30) }
        #expect(await app.witlyIsBackupOnServer() == true)
        #expect(says == nil)
        #expect(phone.state.withLock { $0.backup == 30 && $0.madeBackups == 1 })
    }
    
    /// The phone said at its start that it is on.
    @Test("Without a code a backup that the user has switched off on another device is never called lost, also not for a moment")
    func switchedOffElsewhereWithoutACode() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { $0.isSwitchedOffAtLastSync = false }
        let app = try await openApp(ending: [.enabled])
        try await reportNoRecovery(look: 2)
        #expect(app.witlyIsBackupSwitchedOff == false)
        var said = [WitlyLostBackup?]()
        let news = app.recoveryState.sink { [weak app] _ in said.append(app.flatMap { WitlyLostBackup($0, isCodeCertain: true) }) }
        defer { news.cancel() }
        
        phone.state.withLock { ($0.backup, $0.isSwitchedOff) = (nil, true) }
        #expect(await app.witlyIsBackupOnServer() == false)
        try await waitUntil { app.witlyIsBackupSwitchedOff == true }
        #expect(said.count > 1 && said.allSatisfy { $0 == nil })
    }
    
    @Test("Without a code and without an answer no backup is called lost, and once the connection is back it is")
    func goneWithoutACodeAndWithoutAnAnswer() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { ($0.isSwitchedOffAtLastSync, $0.isOffline, $0.backup) = (false, true, nil) }
        let app = try await openApp(ending: [.enabled])
        try await reportNoRecovery(look: 2)
        #expect(await app.witlyIsBackupOnServer() == nil)
        #expect(WitlyLostBackup(app, isCodeCertain: true) == nil)
        
        phone.state.withLock { $0.isOffline = false }
        app.witlyConnectionIsBack()
        try await waitUntil { WitlyLostBackup(app, isCodeCertain: true) == .noCode }
    }
    
    /// Then a code is offered, as before.
    @Test
    func withoutAnAnswerTheAppCanNotTell() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { $0.isOffline = true }
        let app = try await openApp(ending: [.enabled])
        try await reportNoRecovery(look: 2)
        #expect(app.witlyIsBackupSwitchedOff == nil)
        #expect(SecureBackupController(encryption: EncryptionSDKMock(.init())).witlyIsBackupSwitchedOff == nil)
    }
    
    /// Also if the answer to an earlier question comes later.
    @Test
    func switchedOnAgainACodeIsOffered() async throws {
        try await switchOff(openApp(ending: [.enabling, .enabled]))
        phone.state.withLock { ($0.isSwitchedOffAtLastSync, $0.isServerSlow) = (true, true) }
        let app = try await openApp(ending: [.enabled, .unknown])
        try await reportNoRecovery(look: 2, hasAnswer: false)
        #expect(app.witlyIsBackupSwitchedOff == true)
        
        let isOn = deferFulfillment(app.keyBackupState, until: ending([.enabling, .enabled]))
        #expect(await app.enable().isSuccess)
        try await isOn.fulfill()
        #expect(app.witlyIsBackupSwitchedOff == false)
        phone.state.withLock { $0.isServerSlow = false }
        try await settle()
        #expect(app.witlyIsBackupSwitchedOff == false)
        
        // The phone's own answer is from before the tap, so only the homeserver's counts.
        try await reportNoRecovery(look: 3)
        #expect(app.witlyIsBackupSwitchedOff == false)
    }
    
    // MARK: Whether a new code starts a backup
    
    /// The page before a log-out promises it. Nobody can where a backup is there that this phone can't open, or where a repair isn't finished.
    @Test("A new code starts a backup only when the server has none, and it is switched off for the account or the phone has every key")
    func newCodeStartsABackup() async throws {
        var app = try await openApp(ending: [.enabling, .enabled])
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == false, "One runs.")
        try await switchOff(app)
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == true)
        
        phone.state.withLock { $0.isSwitchedOffAtLastSync = true }
        app = try await openApp(ending: [.enabled, .unknown])
        try await settle()
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == true)
        #expect(await app.witlyNewCodeStartsBackup(asksServer: false) == true)
        
        phone.state.withLock { $0.isRepairUnfinished = true }
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == false)
        #expect(await app.witlyNewCodeStartsBackup(asksServer: false) == false)
        
        phone.state.withLock { ($0.isRepairUnfinished, $0.backup) = (false, 3) }
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == false, "That is another device's.")
        
        phone.state.withLock { ($0.backup, $0.isOffline) = (nil, true) }
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == nil, "Without an answer the phone is asked next.")
        phone.state.withLock { ($0.isOffline, $0.isSwitchedOff, $0.isSwitchedOffAtLastSync) = (false, false, false) }
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == false, "It is missing, and the phone may not have every key.")
        #expect(await app.witlyNewCodeStartsBackup(asksServer: false) == false)
        
        try await reportRecovery(in: app)
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == true)
        phone.state.withLock { $0.backup = 3 }
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == false, "It never takes the place of one that is there.")
    }
    
    // MARK: A backup that the server has lost
    
    @Test("At a start the server is asked, a missing backup no longer counts as one, and a new code makes a new one")
    func goneAtAStart() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { $0.backup = nil }
        
        let app = try await openApp(ending: [.enabled, .unknown])
        try await reportRecovery(in: app)
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == true)
        #expect(await app.generateRecoveryKey(withPassphrase: nil).isSuccess)
        #expect(phone.state.withLock { $0.madeBackups == 2 && $0.hasBackup && $0.backupOfCode == $0.backup })
        // While the SDK's reports about the new backup still come in, the app can't tell. It never says that there is none.
        var isOnServer = await app.witlyIsBackupOnServer()
        for _ in 0..<300 where isOnServer == nil {
            try await Task.sleep(for: .milliseconds(10))
            isOnServer = await app.witlyIsBackupOnServer()
        }
        #expect(isOnServer == true)
        #expect(app.keyBackupState.value == .enabled)
    }
    
    @Test("It counts as lost after a refused upload, where the SDK calls the recovery incomplete, and after a restart, until a new code starts one",
          arguments: [true, false])
    func lostOnTheServer(isNoticedBySDK: Bool) async throws {
        var app = try await openAppWithACode()
        #expect(app.witlyIsBackupLost == false)
        phone.state.withLock { $0.backup = nil }
        if isNoticedBySDK {
            phone.refuseUpload()
            try await waitUntil { app.witlyIsBackupLost == true }
        }
        
        app = try await openApp(ending: isNoticedBySDK ? [.unknown] : [.enabled, .unknown])
        var hears = false
        let news = app.recoveryState.sink { [weak app] _ in hears = app?.witlyIsBackupLost == true }
        defer { news.cancel() }
        phone.reportRecovery(isNoticedBySDK ? .incomplete : .enabled)
        try await waitUntil { hears }
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == true)
        
        #expect(await app.generateRecoveryKey(withPassphrase: nil).isSuccess)
        try await waitUntil { app.keyBackupState.value == .enabled }
        #expect(app.witlyIsBackupLost == false)
        #expect(phone.state.withLock { $0.hasBackup && $0.backupOfCode == $0.backup })
    }
    
    /// The phone goes on with it at a start, and the server says that it is there.
    @Test("A backup that was there at the start counts as lost without another start, after a refused upload and once the server is asked",
          arguments: [true, false])
    func lostWhileTheAppRuns(isNoticedBySDK: Bool) async throws {
        _ = try await openAppWithACode()
        let app = try await openApp(ending: [.enabled])
        try await reportRecovery(in: app)
        try await settle()
        #expect(await app.witlyIsBackupOnServer() == true)
        #expect(app.witlyIsBackupLost == false)
        
        phone.state.withLock { $0.backup = nil }
        if isNoticedBySDK {
            phone.refuseUpload()
        } else {
            #expect(await app.witlyIsBackupOnServer() == false)
        }
        try await waitUntil { app.witlyIsBackupLost == true }
    }
    
    @Test("After a start without a connection the server is asked once it is back, and a lost backup counts as lost then", arguments: [true, false])
    func asksOnceTheConnectionIsBack(isNoticedBySDK: Bool) async throws {
        _ = try await openAppWithACode()
        phone.state.withLock { ($0.backup, $0.isOffline) = (nil, true) }
        if isNoticedBySDK {
            phone.refuseUpload()
        }
        let app = try await openApp(ending: [isNoticedBySDK ? .unknown : .enabled])
        phone.reportRecovery(isNoticedBySDK ? .incomplete : .enabled)
        try await waitUntil { app.recoveryState.value == (isNoticedBySDK ? .incomplete : .enabled) }
        #expect(await app.witlyIsBackupOnServer() == nil)
        #expect(app.witlyIsBackupLost != true)
        
        phone.state.withLock { $0.isOffline = false }
        app.witlyConnectionIsBack()
        try await waitUntil { app.witlyIsBackupLost == true }
        #expect(app.keyBackupState.value == .unknown)
    }
    
    @Test("A new backup that no code opens yet counts as lost, also after a restart, until the code is there, and no second backup is made for it",
          arguments: [true, false])
    func newBackupWithoutItsCode(isRestarted: Bool) async throws {
        var app = try await openAppWithACode()
        phone.state.withLock { $0.backup = nil }
        phone.refuseUpload()
        try await waitUntil { app.witlyIsBackupLost == true }
        
        phone.state.withLock { $0.isCodeCutOff = true }
        #expect(await app.generateRecoveryKey(withPassphrase: nil).error == .witlyAnswerLost)
        #expect(phone.state.withLock { $0.madeBackups == 2 && $0.hasBackup && $0.backupOfCode != $0.backup })
        if isRestarted {
            app = try await openApp(ending: [.enabled, .unknown])
        }
        try await reportRecovery(in: app)
        try await waitUntil { app.witlyIsBackupLost == true }
        #expect(app.keyBackupState.value == .unknown)
        #expect(await app.witlyIsBackupOnServer() == false, "So a code that is right isn't called ready, and a log-out warns.")
        #expect(await app.witlyNewCodeStartsBackup(asksServer: true) == true)
        #expect(app.witlyIsBackupLost == true)
        
        phone.state.withLock { $0.isCodeCutOff = false }
        #expect(await app.generateRecoveryKey(withPassphrase: nil).isSuccess)
        #expect(app.witlyIsBackupLost == false)
        #expect(app.keyBackupState.value == .enabled)
        #expect(await app.witlyIsBackupOnServer() == true)
        #expect(phone.state.withLock { $0.madeBackups == 2 && $0.backupOfCode == $0.backup && !$0.isWithoutCode })
    }
    
    @Test("A backup that another phone has made ends the notice, once the app looks again and when a new code is asked for here", arguments: [true, false])
    func anotherPhoneHasMadeOne(isCodeAskedFor: Bool) async throws {
        let app = try await openAppWithACode()
        phone.state.withLock { $0.backup = nil }
        phone.refuseUpload()
        try await waitUntil { app.witlyIsBackupLost == true }
        
        phone.state.withLock { $0.backup = 30 }
        if isCodeAskedFor {
            #expect(await app.generateRecoveryKey(withPassphrase: nil).error == .failedGeneratingRecoveryKey)
        } else {
            app.witlyConnectionIsBack()
        }
        try await waitUntil { app.witlyIsBackupLost == false }
        #expect(phone.state.withLock { $0.backup == 30 && !$0.isWithoutCode }, "It is never replaced.")
    }
    
    nonisolated enum NotLost: CaseIterable {
        case switchedOff, offline, anotherBackup, otherIdentity, unfinishedRepair, missesAnotherKey
    }
    
    /// Each one is called lost as soon as the reason is gone, so the look itself works.
    @Test("It isn't called lost when the user has switched it off, the server doesn't answer or has another one, or a new code would open less",
          arguments: NotLost.allCases)
    func notLost(reason: NotLost) async throws {
        if reason == .missesAnotherKey {
            let app = try await openAppWithACode()
            phone.reportRecovery(.incomplete)
            try await waitUntil { app.recoveryState.value == .incomplete }
        } else {
            _ = try await openAppWithACode()
        }
        phone.state.withLock {
            $0.backup = reason == .anotherBackup ? 3 : nil
            $0.isSwitchedOff = reason == .switchedOff
            $0.isOffline = reason == .offline
            $0.isOtherIdentity = reason == .otherIdentity
            $0.isRepairUnfinished = reason == .unfinishedRepair
        }
        phone.refuseUpload()
        
        let app = try await openApp(ending: [.unknown])
        phone.reportRecovery(.incomplete)
        try await waitUntil { app.recoveryState.value == .incomplete }
        let isOnServer = await app.witlyIsBackupOnServer()
        #expect(isOnServer == (reason == .offline ? nil : reason == .anotherBackup))
        if isOnServer == false {
            try await settle()
        }
        #expect(app.witlyIsBackupLost != true)
        #expect(app.keyBackupState.value == .unknown)
        
        phone.state.withLock {
            ($0.backup, $0.isSwitchedOff, $0.isOffline, $0.isOtherIdentity, $0.isRepairUnfinished) = (nil, false, false, false, false)
            $0.hadEveryKey = true
        }
        let next = try await openApp(ending: [.unknown])
        phone.reportRecovery(.incomplete)
        try await waitUntil { next.witlyIsBackupLost == true }
    }
    
    @Test("After the right code this phone has all that it opens, so a missing backup counts as lost", arguments: [true, false])
    func lostAfterTheRightCode(isOnlyChecked: Bool) async throws {
        _ = try await openAppWithACode()
        phone.state.withLock { $0.backup = nil }
        phone.refuseUpload()
        phone.state.withLock { ($0.hadEveryKey, $0.isRestoreRefused) = (false, true) }
        let app = try await openApp(ending: [.unknown])
        phone.reportRecovery(.incomplete)
        try await settle()
        #expect(app.witlyIsBackupLost == false)
        
        var hears = false
        let news = app.recoveryState.sink { [weak app] _ in hears = app?.witlyIsBackupLost == true }
        defer { news.cancel() }
        let isRight = isOnlyChecked ? await app.checkRecoveryKey("invented-code") : await app.confirmRecoveryKey("invented-code")
        #expect(isRight.isSuccess)
        #expect(app.witlyIsBackupLost == true)
        #expect(hears, "The card in Chats and You look again then.")
    }
    
    @Test("The right code starts a lost backup again, so nothing counts as lost any more", arguments: [true, false])
    func startedAgainByTheRightCode(isOnlyChecked: Bool) async throws {
        _ = try await openAppWithACode()
        phone.state.withLock { $0.backup = nil }
        phone.refuseUpload()
        let app = try await openApp(ending: [.unknown])
        phone.reportRecovery(.incomplete)
        try await waitUntil { app.witlyIsBackupLost == true }
        var saysThatItIsLost = true
        let news = app.recoveryState.sink { [weak app] _ in saysThatItIsLost = app?.witlyIsBackupLost == true }
        defer { news.cancel() }
        
        let isRight = isOnlyChecked ? await app.checkRecoveryKey("invented-code") : await app.confirmRecoveryKey("invented-code")
        #expect(isRight.isSuccess)
        try await waitUntil { app.keyBackupState.value == .enabled }
        #expect(app.witlyIsBackupLost == false)
        try await waitUntil { !saysThatItIsLost } // The card in Chats and You look again then.
        // As above: it can't tell while the reports still come in, and never says that there is none.
        var isOnServer = await app.witlyIsBackupOnServer()
        for _ in 0..<300 where isOnServer == nil {
            try await Task.sleep(for: .milliseconds(10))
            isOnServer = await app.witlyIsBackupOnServer()
        }
        #expect(isOnServer == true)
    }
    
    @Test("The right code doesn't start a backup that somebody has switched off")
    func staysOffWithTheRightCode() async throws {
        _ = try await openAppWithACode()
        phone.state.withLock { ($0.backup, $0.isSwitchedOff) = (nil, true) }
        phone.refuseUpload()
        let app = try await openApp(ending: [.unknown])
        let made = phone.state.withLock { $0.madeBackups }
        #expect(await app.confirmRecoveryKey("invented-code").isSuccess)
        #expect(phone.state.withLock { $0.madeBackups } == made)
        #expect(app.keyBackupState.value == .unknown)
    }
    
    @Test("What the phone knows of its keys is kept for the account and the device")
    func marksThatItHadEveryKey() throws {
        let suite = "tests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let client = ClientSDKMock(.init())
        let session = try client.session()
        #expect(!WitlyBackupChoice(client: client, defaults: defaults).hadEveryKey())
        
        WitlyBackupChoice(client: client, defaults: defaults).setHadEveryKey(true)
        #expect(WitlyBackupChoice(client: client, defaults: defaults).hadEveryKey())
        #expect(defaults.bool(forKey: WitlyBackupChoice.everyKeyMark(session.userId, session.deviceId)))
        
        WitlyBackupChoice(client: client, defaults: defaults).setHadEveryKey(false)
        #expect(!WitlyBackupChoice(client: client, defaults: defaults).hadEveryKey())
    }
    
    @Test("A backup without a code and a new code in doubt are remembered for the account and the device")
    func marksWhatIsUnfinished() throws {
        let suite = "tests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        let client = ClientSDKMock(.init())
        let choice = WitlyBackupChoice(client: client, defaults: defaults)
        #expect(!choice.isWithoutCode() && choice.unclearCode() == nil)
        
        choice.setIsWithoutCode(true)
        choice.setUnclearCode(.replacesOld)
        let next = WitlyBackupChoice(client: client, defaults: defaults)
        #expect(next.isWithoutCode() && next.unclearCode() == .replacesOld && !next.hadEveryKey())
        
        next.setIsWithoutCode(false)
        next.setUnclearCode(nil)
        #expect(!choice.isWithoutCode() && choice.unclearCode() == nil)
    }
    
    @Test("Without an answer nobody says that it is there, and the next look asks again")
    func goneAndOffline() async throws {
        _ = try await openApp(ending: [.enabling, .enabled])
        phone.state.withLock { ($0.backup, $0.isOffline) = (nil, true) }
        let app = try await openApp(ending: [.enabled])
        try await settle()
        #expect(app.keyBackupState.value == .enabled)
        #expect(await app.witlyIsBackupOnServer() == nil)
        
        phone.state.withLock { $0.isOffline = false }
        #expect(await app.witlyIsBackupOnServer() == false)
        #expect(app.keyBackupState.value == .unknown)
    }
    
    @Test("An answer about the backup before doesn't count for the new one")
    func answerAboutTheOneBefore() async throws {
        let encryption = EncryptionSDKMock(.init())
        let (answer, hasAnswered) = AsyncStream<Void>.makeStream()
        encryption.backupExistsOnServerClosure = {
            for await _ in answer { }
            return false
        }
        let app = SecureBackupController(encryption: encryption)
        let listener = try #require(encryption.backupStateListenerListenerReceivedListener)
        listener.onUpdate(status: .enabled)
        try await waitUntil { app.keyBackupState.value == .enabled }
        let look = Task { await app.witlyIsBackupOnServer() }
        try await waitUntil { encryption.backupExistsOnServerCallsCount == 1 }
        
        listener.onUpdate(status: .creating)
        try await waitUntil { app.keyBackupState.value == .enabling }
        listener.onUpdate(status: .enabled)
        try await waitUntil { app.keyBackupState.value == .enabled }
        hasAnswered.finish()
        #expect(await look.value == nil)
        #expect(app.keyBackupState.value == .enabled)
    }
    
    // MARK: What the account says
    
    @Test(arguments: [(#"{"enabled":false}"#, true), (#"{"enabled":true}"#, false), ("{}", nil), ("", nil)] as [(String, Bool?)])
    func theSettingIsReadFromTheAccount(content: String, isOff: Bool?) async {
        let client = ClientSDKMock(.init())
        client.accountDataEventTypeReturnValue = content
        let choice = WitlyBackupChoice(client: client, ownKeys: .init { request in
            #expect(request.url?.lastPathComponent == "m.key_backup" && request.httpMethod == "GET")
            let url = try #require(request.url)
            return try (Data(content.utf8), #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
        })
        #expect(await choice.isOffOnPhone() == isOff)
        #expect(client.accountDataEventTypeReceivedEventType == "m.key_backup")
        #expect(await choice.isOffOnServer() == isOff)
    }
    
    // MARK: Helpers
    
    /// Everything the last one held is gone, except for what the account and the SDK's store on the phone keep.
    private func openApp(ending states: [Shown], onSwitchedOff: @escaping @MainActor () -> Void = { }) async throws -> SecureBackupController {
        let phone = phone
        let encryption = phone.encryption()
        let app = SecureBackupController(encryption: encryption,
                                         witlyBackupChoice: .init(isOffOnPhone: { phone.state.withLock { $0.isSwitchedOffAtLastSync } },
                                                                  isOffOnServer: { await phone.answer() },
                                                                  isRepairUnfinished: { phone.state.withLock { $0.isRepairUnfinished } },
                                                                  switchedOff: onSwitchedOff,
                                                                  hadEveryKey: { phone.state.withLock { $0.hadEveryKey } },
                                                                  setHadEveryKey: { hadEveryKey in phone.state.withLock { $0.hadEveryKey = hadEveryKey } },
                                                                  isWithoutCode: { phone.state.withLock { $0.isWithoutCode } },
                                                                  setIsWithoutCode: { isWithoutCode in
                                                                      phone.state.withLock { $0.isWithoutCode = isWithoutCode }
                                                                  }))
        let isThere = deferFulfillment(app.keyBackupState, until: ending(states))
        phone.start(encryption)
        try await isThere.fulfill()
        return app
    }
    
    private func openAppWithACode() async throws -> SecureBackupController {
        let app = try await openApp(ending: [.enabling, .enabled])
        try await reportRecovery(in: app)
        return app
    }
    
    private func switchOff(_ app: SecureBackupController) async throws {
        let isOff = deferFulfillment(app.keyBackupState, until: ending([.disabling, .unknown]))
        #expect(await app.disable().isSuccess)
        try await isOff.fulfill()
    }
    
    /// Until the homeserver has answered, and what follows from it is done.
    private func settle() async throws {
        for _ in 0..<500 where phone.looks == 0 || phone.state.withLock({ $0.openLooks > 0 }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        try await Task.sleep(for: .milliseconds(50))
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    private func reportRecovery(in app: SecureBackupController) async throws {
        phone.reportRecovery(.enabled)
        try await waitUntil { app.recoveryState.value == .enabled }
    }
    
    /// `look` counts how often the homeserver is asked since the start. The first time is about a backup that goes on.
    private func reportNoRecovery(look: Int, hasAnswer: Bool = true) async throws {
        phone.reportNoRecovery()
        for _ in 0..<500 where phone.looks < look {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(phone.looks == look)
        if hasAnswer {
            try await settle()
        }
    }
    
    private func ending(_ states: [Shown]) -> (Shown) -> Bool {
        var seen = [Shown]()
        return {
            seen.append($0)
            return seen.suffix(states.count) == states
        }
    }
}

private extension Result where Failure == SecureBackupControllerError {
    var isSuccess: Bool {
        if case .success = self {
            true
        } else {
            false
        }
    }
    
    var error: Failure? {
        if case .failure(let error) = self {
            error
        } else {
            nil
        }
    }
}

/// The account on the homeserver, and what the SDK does with its backup.
private final nonisolated class Phone: Sendable {
    struct State {
        /// `m.key_backup` of the account, and what the phone knows of it.
        var isSwitchedOff = false
        var isSwitchedOffAtLastSync: Bool?
        var isRepairUnfinished = false
        /// What `WitlyBackupChoice` keeps on the phone.
        var hadEveryKey = false
        var isWithoutCode = false
        /// Another device has given the account a new identity.
        var isOtherIdentity = false
        /// The newest one, by its number. Another device's older one shows once it is deleted.
        var backup: Int?
        var olderBackup: Int?
        /// The SDK never removes it.
        var storedBackup: Int?
        /// What the SDK believes until the next start.
        var isEnabled = false
        /// An upload was refused. The SDK then has no backup any more, and makes none by itself.
        var isRefused = false
        /// The server refuses what the SDK sends to start a lost one again.
        var isRestoreRefused = false
        var madeBackups = 0
        /// The connection is lost between the account's setting and the backup itself.
        var isMakingCutOff = false
        /// The connection is lost after the backup was made, and before the code opens it.
        var isCodeCutOff = false
        /// Whose key a recovery code opens.
        var backupOfCode: Int?
        var isOffline = false
        var isServerSlow = false
        /// The server doesn't say yet whether it has a backup.
        var isBackupAnswerHeld = false
        var looks = 0
        var openLooks = 0
        /// That of the last start.
        weak var encryption: EncryptionSDKMock?
        
        var hasBackup: Bool {
            backup != nil
        }
    }
    
    private enum Failure: Error {
        case offline, backupExists, notEnabled
    }
    
    let state = Mutex(State())
    
    /// Since the last start.
    var looks: Int {
        state.withLock { $0.looks }
    }
    
    func answer() async -> Bool? {
        state.withLock {
            $0.looks += 1
            $0.openLooks += 1
        }
        let answer = state.withLock { $0.isOffline ? nil : $0.isSwitchedOff }
        while state.withLock({ $0.isServerSlow }) {
            await Task.detached { try? await Task.sleep(for: .milliseconds(5)) }.value // It comes, although nobody waits for it any more.
        }
        state.withLock { $0.openLooks -= 1 }
        return answer
    }
    
    /// What the SDK does at a start: it goes on with the backup whose key it has. Only without one it asks whether to make one.
    func start(_ encryption: EncryptionSDKMock) {
        let isResumed = state.withLock {
            ($0.looks, $0.isEnabled) = (0, $0.storedBackup != nil)
            return $0.isEnabled
        }
        if isResumed {
            report(.enabled, encryption)
        } else if state.withLock({ $0.isRefused }) {
            report(.unknown, encryption)
        } else if state.withLock({ !$0.isSwitchedOff && !$0.hasBackup }) {
            try? makeBackup(encryption)
        }
    }
    
    func encryption() -> EncryptionSDKMock {
        let encryption = EncryptionSDKMock(.init())
        encryption.verificationStateClosure = { self.state.withLock { $0.isOtherIdentity } ? .unverified : .verified }
        encryption.backupStateClosure = { self.state.withLock { $0.isEnabled } ? .enabled : .unknown }
        encryption.backupExistsOnServerClosure = {
            while self.state.withLock({ $0.isBackupAnswerHeld }) {
                await Task.detached { try? await Task.sleep(for: .milliseconds(5)) }.value
            }
            return try self.state.withLock {
                guard !$0.isOffline else { throw Failure.offline }
                return $0.hasBackup
            }
        }
        encryption.restoreMissingBackupRecoveryKeyClosure = { [unowned encryption] _ in
            let (isRefused, hasBackup, isOff) = self.state.withLock { ($0.isOffline || $0.isRestoreRefused, $0.hasBackup, $0.isSwitchedOff) }
            guard !isRefused else { throw Failure.offline }
            guard !hasBackup else { return .backupExists }
            guard !isOff else { return .backupsDisabled }
            try self.makeBackup(encryption)
            return .restored
        }
        encryption.enableBackupsClosure = { [unowned encryption] in try self.makeBackup(encryption) }
        encryption.disableRecoveryClosure = { [unowned encryption] in
            self.report(.disabling, encryption)
            defer { self.report(.unknown, encryption) } // Also when it failed.
            try self.state.withLock {
                guard !$0.isOffline else { throw Failure.offline }
                guard let stored = $0.storedBackup else { throw Failure.notEnabled }
                if $0.backup == stored {
                    ($0.backup, $0.olderBackup) = ($0.olderBackup, nil)
                }
                ($0.isEnabled, $0.isSwitchedOff) = (false, true)
            }
        }
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { [unowned encryption] _, _, _ in
            if self.state.withLock({ !$0.isEnabled }) {
                try self.makeBackup(encryption)
            }
            guard self.state.withLock({ !$0.isCodeCutOff }) else { throw RecoveryError.SecretStorage(errorMessage: "invented") }
            self.state.withLock { $0.backupOfCode = $0.storedBackup }
            return "invented-code"
        }
        state.withLock { $0.encryption = encryption }
        return encryption
    }
    
    func refuseUpload() {
        let encryption = state.withLock {
            ($0.storedBackup, $0.isEnabled, $0.isRefused) = (nil, false, true)
            return $0.encryption
        }
        guard let encryption else { return }
        report(.unknown, encryption)
        reportRecovery(.incomplete)
    }
    
    func reportNoRecovery() {
        reportRecovery(.disabled)
    }
    
    func reportRecovery(_ recovery: RecoveryState) {
        state.withLock { $0.encryption }?.recoveryStateListenerListenerReceivedListener?.onUpdate(status: recovery)
    }
    
    /// The SDK forgets the one before only at the end.
    private func makeBackup(_ encryption: EncryptionSDKMock) throws {
        try state.withLock {
            guard !$0.isOffline else { throw Failure.offline }
            guard !$0.hasBackup else { throw Failure.backupExists }
            $0.isSwitchedOff = false
        }
        report(.creating, encryption)
        guard state.withLock({ !$0.isMakingCutOff }) else {
            report(.unknown, encryption)
            throw Failure.offline
        }
        state.withLock {
            $0.madeBackups += 1
            ($0.backup, $0.storedBackup, $0.isEnabled) = ($0.madeBackups + 10, $0.madeBackups + 10, true)
            $0.isRefused = false
        }
        report(.enabled, encryption)
    }
    
    private func report(_ state: BackupState, _ encryption: EncryptionSDKMock) {
        encryption.backupStateListenerListenerReceivedListener?.onUpdate(status: state)
    }
}
