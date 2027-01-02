//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

/// A phone that nothing can confirm any more: the account's identity, backup and recovery code are another phone's. The homeserver and the SDK
/// are stand-ins, the keychain is real, and every name, code and pass is invented.
final class WitlyStartFreshTests {
    private let server = WitlyFirstDeviceServer()
    private let id = UUID().uuidString
    private let codes: WitlyRecoveryCodeStore
    private let stores: WitlyFirstDeviceRecovery.Stores
    private let session: Session
    private let account: WitlyCanonicalAccount
    private let defaults: UserDefaults
    
    private var hasPasscode = true
    private var isOwner = true
    private var passAnswer: WitlyStartFresh.Reason?
    private var passLasts: TimeInterval = 600
    /// What keeps the other devices signed in.
    private var signOutAnswer: WitlyStartFresh.Reason?
    /// What was asked of Witly's server, in this order.
    private var calls = [String]()
    /// How often iOS was asked for time in the background, and whether it still gives it.
    private var background = (begun: 0, isOpen: false)
    private var wasInBackgroundForPass = false
    /// What the phone remembered each time that it heard that all is done.
    private var stateWhenDone = [WitlyStartFreshMark.State?]()
    private var timesWhenDone = [Date?]()
    private var beforeFaceID: () -> Void = { }
    private var beforeSignOut: () -> Void = { }
    private var beforePass: () -> Void = { }
    /// Nil asks the code on this phone.
    private var codeOnPhone: WitlySavedRecoveryCode.Copy?
    private var afterCodeOnPhone: () -> Void = { }
    /// Nil when nobody can tell.
    private var isCodeOfAnotherIdentity: Bool? = false
    
    init() throws {
        codes = WitlyRecoveryCodeStore(service: "tests.\(id)")
        defaults = try #require(UserDefaults(suiteName: "tests.\(id)"))
        stores = .init(passphrases: .init(service: "tests.\(id).staged"), pending: .init(service: "tests.\(id).pending"),
                       codes: codes, probe: server, ownKeys: .init(send: server.answer), makeKey: { PassphraseKey($0) }, letGo: .init(defaults: defaults))
        session = Session(accessToken: "invented-token", refreshToken: nil, userId: "@\(id.lowercased()):one.example.com", deviceId: "FIRST",
                          homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
        account = WitlyCanonicalAccount(userID: session.userId, homeserverURL: session.homeserverUrl)
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        server.state.withLock { [userID = session.userId] in
            $0.userID = userID
            ($0.masterKey, $0.holdsIdentity, $0.isDeviceSigned) = ("old", false, false)
            $0.identityMaker = "SECOND"
            ($0.remote, $0.backupDevice, $0.isBackupKept, $0.backupCount) = (.present, "SECOND", true, 5)
            $0.isResetWantingPassword = true
        }
    }
    
    isolated deinit {
        defaults.removePersistentDomain(forName: "tests.\(id)")
        codes.removeCode(for: account)
        try? stores.passphrases.clear(for: account, deviceID: session.deviceId)
        stores.pending.clearStoragePending(for: session.userId, deviceID: session.deviceId)
    }
    
    // MARK: All goes well
    
    @Test("The account gets a new identity, backup and code, and the code is checked before anybody sees it")
    func startFresh() async throws {
        #expect(server.state.withLock { !$0.isDeviceSigned })
        let outcome = await run(makeStartFresh())
        
        #expect(try outcome == .done(#require(newCode)))
        #expect(try codes.loadCode(for: account) == newCode)
        #expect(newCode?.rawValue != "old-code")
        #expect(server.state.withLock { $0.passes } == ["witly-reset-invented"])
        server.state.withLock {
            #expect($0.isDeviceSigned)
            #expect($0.backupDevice == "FIRST")
        }
        #expect(makeStartFresh().state == nil)
    }
    
    @Test("Backups that the user switched off once are on again, as the new code needs one")
    func backupsSwitchedOff() async throws {
        server.state.withLock { $0.isSwitchedOff = true }
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
        #expect(server.state.withLock { !$0.isSwitchedOff && $0.backup == .enabled })
    }
    
    @Test("A phone that the new identity hasn't signed is signed with the new code")
    func signatureLost() async throws {
        server.state.withLock { $0.cutOffAfterNewIdentity = .signature }
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
        #expect(server.state.withLock { $0.isDeviceSigned })
    }
    
    @Test("The pages hear when Face ID was right, before anything is asked of a server")
    func confirmed() async {
        var confirmations = 0
        isOwner = false
        _ = await run(makeStartFresh()) { confirmations += 1 }
        #expect(confirmations == 0)
        
        isOwner = true
        _ = await run(makeStartFresh()) { [unowned self] in
            confirmations += 1
            #expect(calls.isEmpty)
        }
        #expect(confirmations == 1)
        #expect(calls == ["pass"])
    }
    
    @Test("The pages hear when an answer is missing, and when it is there", arguments: [false, true])
    func waiting(isAnswerLost: Bool) async {
        server.state.withLock { $0.passAnswers = isAnswerLost ? [.unreachable] : [] }
        var waits = [Bool]()
        let startFresh = makeStartFresh()
        startFresh.onWaiting = { waits.append($0) }
        _ = await run(startFresh)
        #expect(Array(waits.prefix(3)) == (isAnswerLost ? [true, false, true] : [true, false, false]))
        #expect(waits.last == false)
    }
    
    // MARK: The time of the new start
    
    private var newStart: WitlyNewStart {
        .init(userID: session.userId, defaults: defaults)
    }
    
    @Test("The account remembers when it was, by the homeserver's clock")
    func timeOfTheStart() async throws {
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
        #expect(newStart.date == Date(timeIntervalSince1970: 1_798_884_000))
        try await waitUntil { !self.newStart.isToBeSent }
        #expect(server.state.withLock { $0.newStart } == #"{"at":1798884000000}"#)
    }
    
    @Test("When that can't be written the account has started fresh all the same, and it is written later")
    func timeIsSentLater() async throws {
        server.state.withLock { $0.isNewStartRefused = true }
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
        #expect(newStart.isToBeSent)
        
        server.state.withLock { $0.isNewStartRefused = false }
        await newStart.send(to: session, with: stores.ownKeys)
        #expect(!newStart.isToBeSent)
        #expect(server.state.withLock { $0.newStart } == #"{"at":1798884000000}"#)
    }
    
    @Test("Without the homeserver's time there is none, as the phone's clock can be wrong", arguments: [nil, "yesterday"])
    func noTime(time: String?) async throws {
        server.state.withLock { $0.time = time }
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
        #expect(newStart.date == nil)
    }
    
    @Test("If the app was closed right after the new identity, the time from before that counts")
    func timeAfterARestart() async throws {
        mark.begin(before: .masterKey("old"), recoveryKeyID: "old-key", time: 1_798_880_000_000)
        try server.state.withLock { try $0.resetIdentity(with: "witly-reset-invented") }
        #expect(await makeStartFresh().lookAgain() == nil)
        #expect(newStart.date == Date(timeIntervalSince1970: 1_798_880_000))
    }
    
    @Test("As long as the account has its old identity there is no new start")
    func noStart() async {
        server.state.withLock { $0.passAnswers = [.refused] }
        #expect(await run(makeStartFresh()) == .nothingChanged(.startOver))
        #expect(newStart.date == nil)
        #expect(server.state.withLock { $0.newStartWrites } == 0)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    // MARK: Nothing has changed
    
    nonisolated enum Stop: CaseIterable {
        case noPasscode, notConfirmed, othersStillSignedIn, signInRefused, beingDeleted, noPass, offline, busy
        
        var reason: WitlyStartFresh.Reason {
            switch self {
            case .noPasscode: .noPasscode
            case .notConfirmed: .notConfirmed
            case .othersStillSignedIn: .othersStillSignedIn
            case .signInRefused: .signInRefused
            case .beingDeleted: .beingDeleted
            case .noPass: .signInAgain
            case .offline: .unclear
            case .busy: .busy
            }
        }
        
        /// Only with others to sign out.
        var isOfSignOut: Bool {
            [.othersStillSignedIn, .signInRefused, .beingDeleted].contains(self)
        }
    }
    
    @Test("Whatever stops it before the pass leaves everything as it was, and says so", arguments: Stop.allCases)
    func stopsBefore(stop: Stop) async throws {
        hasPasscode = stop != .noPasscode
        isOwner = stop != .notConfirmed
        signOutAnswer = stop.isOfSignOut ? stop.reason : nil
        passAnswer = stop == .noPass ? .signInAgain : nil
        server.state.withLock { $0.isOffline = stop == .offline }
        let controller = SecureBackupController(encryption: server.encryption())
        let startFresh = makeStartFresh(controller: controller)
        
        var outcome: WitlyStartFresh.Outcome?
        if stop == .busy {
            _ = await controller.witlySetUpRecovery(isFirstTry: false) {
                outcome = await run(startFresh)
                return true
            }
        } else {
            outcome = await run(startFresh, isTakingBack: stop.isOfSignOut)
        }
        
        #expect(outcome == .nothingChanged(stop.reason))
        #expect(calls == (stop.isOfSignOut ? ["sign out others"] : stop == .noPass ? ["pass"] : []))
        try expectOldAccount()
        #expect(server.resetCalls == 0)
        #expect(startFresh.state == nil)
        #expect(!startFresh.hasSignedOthersOut)
    }
    
    // MARK: A way back turns up
    
    nonisolated enum WayBack: CaseIterable {
        case confirmed, confirmedOnTheServer, codeWorks, startedElsewhere, newRecovery, recoveryGone, noAnswer, identityUnclear, codeUnclear, signaturesUnclear, notRemembered
        
        var reason: WitlyStartFresh.Reason {
            switch self {
            case .confirmed, .confirmedOnTheServer, .codeWorks: .wayBack
            case .startedElsewhere: .startedElsewhere
            case .newRecovery, .recoveryGone: .changed
            case .noAnswer, .identityUnclear, .codeUnclear, .signaturesUnclear, .notRemembered: .unclear
            }
        }
    }
    
    @Test("What turns up while the pages are open stops the start before anything is asked for, and so does anything unclear", arguments: WayBack.allCases)
    func wayBackTurnsUp(wayBack: WayBack) async throws {
        let startFresh = makeStartFresh()
        startFresh.pagesOpened()
        if wayBack != .notRemembered {
            #expect(await startFresh.rememberAccount())
        }
        turnUp(wayBack)
        
        let before = server.state.withLock { [$0.masterKey, $0.recoveryKeyID, $0.backupDevice] }
        #expect(await run(startFresh, remembers: false) == .nothingChanged(wayBack.reason))
        #expect(calls.isEmpty, "No pass is asked for")
        #expect(server.resetCalls == 0)
        #expect(startFresh.state == nil)
        #expect(try codes.loadCode(for: account)?.rawValue == "old-code")
        #expect(server.state.withLock { [$0.masterKey, $0.recoveryKeyID, $0.backupDevice] } == before)
    }
    
    @Test("Also when it turns up while Face ID is asked", arguments: [WayBack.confirmed, .codeWorks, .startedElsewhere, .newRecovery, .noAnswer])
    func wayBackDuringFaceID(wayBack: WayBack) async {
        beforeFaceID = { [unowned self] in turnUp(wayBack) }
        #expect(await run(makeStartFresh()) == .nothingChanged(wayBack.reason))
        #expect(calls.isEmpty)
        #expect(server.resetCalls == 0)
    }
    
    @Test("A phone that is confirmed while the pass is on its way isn't started fresh either")
    func confirmedDuringThePass() async throws {
        beforePass = { [unowned self] in turnUp(.confirmed) }
        let startFresh = makeStartFresh()
        #expect(await run(startFresh) == .nothingChanged(.wayBack))
        #expect(calls == ["pass"])
        #expect(server.resetCalls == 0)
        #expect(startFresh.state == nil)
        try expectOldAccount()
    }
    
    @Test("What another device has changed is still changed at the next try, so that one doesn't go on either", arguments: [WayBack.newRecovery, .recoveryGone])
    func changedStaysChanged(wayBack: WayBack) async {
        let startFresh = makeStartFresh()
        await startFresh.rememberAccount()
        turnUp(wayBack)
        codeOnPhone = .unknown
        #expect(await run(startFresh) == .nothingChanged(.changed), "Also if nobody can tell whether the code here works")
        codeOnPhone = nil
        #expect(await run(startFresh) == .nothingChanged(.changed))
        #expect(calls.isEmpty)
        #expect(server.resetCalls == 0)
    }
    
    @Test("A code of an identity that the account doesn't have any more is no way back, one that may still confirm the phone is, and without a clear answer neither is said",
          arguments: [true, false, nil] as [Bool?])
    func codeOfAnotherIdentity(isOfAnother: Bool?) async throws {
        turnUp(.codeWorks)
        isCodeOfAnotherIdentity = isOfAnother
        let startFresh = makeStartFresh()
        let outcome = await run(startFresh)
        switch isOfAnother {
        case true?: #expect(try outcome == .done(#require(newCode)))
        case false?: #expect(outcome == .nothingChanged(.wayBack))
        case nil:
            #expect(outcome == .nothingChanged(.unclear))
            #expect(calls.isEmpty)
            try expectOldAccount()
        }
        #expect(server.resetCalls == (isOfAnother == true ? 1 : 0))
    }
    
    @Test("If there was only no answer, the next try goes on with the account as it was when the pages opened")
    func noAnswerThenOne() async throws {
        let startFresh = makeStartFresh()
        await startFresh.rememberAccount()
        turnUp(.noAnswer)
        #expect(await run(startFresh) == .nothingChanged(.unclear))
        server.state.withLock { $0.isOffline = false }
        #expect(try await run(startFresh) == .done(#require(newCode)))
    }
    
    @Test("If another device changes the account after the look for a way back, nothing goes on", arguments: [WayBack.startedElsewhere, .newRecovery])
    func changedBeforeThePass(wayBack: WayBack) async {
        let startFresh = makeStartFresh()
        await startFresh.rememberAccount()
        afterCodeOnPhone = { [unowned self] in turnUp(wayBack) }
        #expect(await run(startFresh) == .nothingChanged(wayBack.reason))
        #expect(calls.isEmpty)
        #expect(server.resetCalls == 0)
    }
    
    @Test("If the pages close while Face ID is asked, nothing begins, even if it is right, and even if they open again")
    func stoppedDuringFaceID() async throws {
        let startFresh = makeStartFresh()
        var confirmations = 0
        for opensAgain in [false, true] {
            startFresh.pagesOpened()
            beforeFaceID = {
                #expect(startFresh.stop())
                if opensAgain {
                    startFresh.pagesOpened()
                }
            }
            let outcome = await run(startFresh) { confirmations += 1 }
            #expect(outcome == .nothingChanged(.wayBack))
        }
        #expect(confirmations == 0)
        #expect(calls.isEmpty)
        try expectOldAccount()
        
        // Opened again later, it counts anew.
        beforeFaceID = { }
        startFresh.pagesOpened()
        #expect(try await run(startFresh) == .done(#require(newCode)))
    }
    
    @Test("If they close while the pass is on its way, nothing begins either")
    func stoppedDuringThePass() async throws {
        let startFresh = makeStartFresh()
        beforePass = { #expect(startFresh.stop()) }
        #expect(await run(startFresh) == .nothingChanged(.wayBack))
        #expect(server.resetCalls == 0)
        try expectOldAccount()
    }
    
    @Test("Once it has begun it confirms the phone itself, and nothing stops it")
    func nothingStopsAStart() async throws {
        server.state.withLock { $0.isBackupSlow = true }
        let startFresh = makeStartFresh()
        #expect(await run(startFresh) == .unfinished(.connection))
        #expect(server.state.withLock { $0.isVerified })
        #expect(!startFresh.stop())
        
        server.state.withLock { $0.isBackupSlow = false }
        #expect(try await startFresh.goOn() == .done(#require(newCode)))
        #expect(!startFresh.stop(), "The pages still show the new code")
    }
    
    @Test("An account without a recovery can start fresh, whatever code is on this phone")
    func noRecovery() async throws {
        server.state.withLock { $0.remote = .absent }
        codeOnPhone = .unknown
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
    }
    
    @Test("A phone that the new identity of another device confirmed doesn't open the old messages, and the pages hear that, also offline")
    func wasStartedElsewhere() async {
        let startFresh = makeStartFresh()
        #expect(await startFresh.rememberAccount())
        server.state.withLock { ($0.isVerified, $0.phoneKey) = (true, "old") }
        #expect(await !startFresh.wasStartedElsewhere())
        server.state.withLock { ($0.phoneKey, $0.isOffline) = ("made-elsewhere", true) }
        #expect(await startFresh.wasStartedElsewhere())
        server.state.withLock { $0.isVerified = false }
        #expect(await !startFresh.wasStartedElsewhere(), "Nothing has confirmed it")
    }
    
    @Test("The pages hear that no backup is there only if the homeserver says so")
    func isWithoutBackup() async {
        let startFresh = makeStartFresh()
        #expect(await !startFresh.isWithoutBackup())
        server.state.withLock { ($0.backup, $0.isBackupKept) = (.unknown, false) }
        #expect(await startFresh.isWithoutBackup())
        server.state.withLock { $0.isBackupUnclear = true }
        #expect(await !startFresh.isWithoutBackup())
    }
    
    // MARK: It is refused
    
    @Test("A refused pass changes nothing either")
    func passRefused() async throws {
        server.state.withLock { $0.passAnswers = [.refused] }
        let startFresh = makeStartFresh()
        #expect(await run(startFresh) == .nothingChanged(.startOver))
        try expectOldAccount()
        #expect(server.resetCancelCalls == 1)
        #expect(startFresh.state == nil)
    }
    
    @Test("A phone that was signed out is told so at once, and not after ten minutes of trying", arguments: [false, true])
    func signedOut(isAnswerLostBefore: Bool) async {
        server.state.withLock { $0.passAnswers = isAnswerLostBefore ? [.unreachable, .signedOut] : [.signedOut] }
        let startFresh = makeStartFresh()
        #expect(await run(startFresh) == .unfinished(.signedOut), "The homeserver can have taken the identity before")
        #expect(startFresh.state == .begun)
        #expect(server.state.withLock { $0.passes.count } == (isAnswerLostBefore ? 2 : 1))
        #expect(server.resetCancelCalls == 1)
    }
    
    // MARK: It stops in the middle
    
    @Test("iOS is asked for time in the background from Face ID to the end, also when it goes on later")
    func backgroundTime() async throws {
        isOwner = false
        _ = await run(makeStartFresh())
        #expect(background.begun == 0)
        
        isOwner = true
        server.state.withLock { $0.isBackupSlow = true }
        _ = await run(makeStartFresh())
        #expect(wasInBackgroundForPass)
        #expect(background.begun == 1)
        #expect(!background.isOpen)
        
        server.state.withLock { $0.isBackupSlow = false }
        #expect(try await makeStartFresh().goOn() == .done(#require(newCode)))
        #expect(background.begun == 2)
        #expect(!background.isOpen)
    }
    
    @Test("A confirmed phone that still has to finish has a way back to it, and only that one")
    func wayBack() async {
        server.state.withLock { $0.cutOffAfterNewIdentity = .oldBackup }
        #expect(await run(makeStartFresh()) == .unfinished(.startOver))
        #expect(server.state.withLock { $0.isVerified }, "So \"Confirm your digital identity\" is gone")
        
        for isLeft in [true, false] {
            if !isLeft {
                mark.clear()
            }
            let tabs = NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>()
            let flow = WitlyStartFreshFlow(startFresh: makeStartFresh(), userID: session.userId, tabs: tabs, firstPages: .init(),
                                           phoneConfirmed: Just(false).eraseToAnyPublisher(), defaults: defaults,
                                           makeModel: { .init(startFresh: $0, accountService: WitlyFreshAccountStandIn(),
                                                              signInService: WitlyFreshSignInStandIn(),
                                                              actions: .init(loadApps: { nil }, isOwner: { false }, askLogOut: { _, _ in }), onEnd: $1) },
                                           makeRoom: { true }, onEnd: { _ in })
            flow.resume()
            await flow.looking?.value
            #expect(flow.isOpen == isLeft)
            #expect((tabs.fullScreenCoverCoordinator != nil) == isLeft)
        }
    }
    
    @Test("If nothing had changed after all, as the homeserver says later, nothing is left to finish")
    func nothingHadChanged() async throws {
        mark.begin(before: .masterKey("old"), recoveryKeyID: "old-key")
        let startFresh = makeStartFresh()
        server.state.withLock { $0.isOffline = true }
        #expect(await startFresh.lookAgain() == .connection)
        #expect(startFresh.state == .begun)
        
        server.state.withLock { ($0.isOffline, $0.passAnswers) = (false, [.refused]) }
        #expect(await run(startFresh) == .nothingChanged(.startOver))
        #expect(startFresh.state == nil)
        
        mark.begin(before: .masterKey("old"), recoveryKeyID: "old-key")
        #expect(await startFresh.lookAgain() == nil)
        #expect(startFresh.state == nil)
        try expectOldAccount()
    }
    
    @Test("If the app was closed when only the code was missing, nothing is replaced a second time", arguments: [false, true])
    func onlyTheCodeWasMissing(signsInAgain: Bool) async throws {
        mark.begin(before: .masterKey("old"), recoveryKeyID: "old-key")
        try server.state.withLock { try $0.resetIdentity(with: "witly-reset-invented") }
        let startFresh = makeStartFresh()
        let outcome: WitlyStartFresh.Outcome
        if signsInAgain {
            outcome = await run(startFresh)
        } else {
            #expect(await startFresh.lookAgain() == nil)
            #expect(startFresh.state == .accepted)
            outcome = await startFresh.goOn()
        }
        #expect(try outcome == .done(#require(newCode)))
        #expect(try codes.loadCode(for: account) == newCode)
        #expect(server.resetCalls == 0)
        #expect(calls.isEmpty)
    }
    
    nonisolated enum SetUpSince: CaseIterable {
        case onAnotherPhone, onThisPhone
    }
    
    @Test("If a recovery was set up since, nothing of it is replaced, and nothing is left to finish", arguments: SetUpSince.allCases)
    func recoverySetUpSince(since: SetUpSince) async throws {
        mark.begin(before: .masterKey("old"), recoveryKeyID: "old-key")
        try server.state.withLock {
            try $0.resetIdentity(with: "witly-reset-invented")
            ($0.remote, $0.recoveryKeyID, $0.recovery) = (.present, "newer-key", .enabled)
            $0.passphrase = since == .onThisPhone ? "newer-code" : nil
        }
        if since == .onThisPhone {
            codes.removeCode(for: account)
            try codes.saveCode(.init(rawValue: "newer-code"), for: account)
        }
        
        let startFresh = makeStartFresh()
        #expect(await run(startFresh) == (since == .onThisPhone ? .done(.init(rawValue: "newer-code")) : .unfinished(.recoveredElsewhere)))
        #expect(startFresh.state == nil)
        #expect(calls.isEmpty)
        #expect(server.resetCalls == 0)
        #expect(server.state.withLock { $0.recoveryKeyID } == "newer-key")
    }
    
    @Test("A backup that another device made since for the new identity isn't the old one")
    func backupMadeSince() async throws {
        mark.begin(before: .masterKey("old"), recoveryKeyID: "old-key")
        try server.state.withLock {
            try $0.resetIdentity(with: "witly-reset-invented")
            $0.backupDevice = "SECOND"
        }
        let startFresh = makeStartFresh()
        #expect(await startFresh.lookAgain() == nil)
        #expect(startFresh.state == .accepted)
    }
    
    @Test("A new recovery of another phone also ends one that only waited for its code")
    func codeMadeElsewhere() async throws {
        mark.accept()
        try server.state.withLock {
            try $0.resetIdentity(with: "witly-reset-invented")
            ($0.remote, $0.recoveryKeyID, $0.recovery) = (.present, "newer-key", .enabled)
        }
        let startFresh = makeStartFresh()
        #expect(await startFresh.goOn() == .unfinished(.recoveredElsewhere))
        #expect(startFresh.state == nil)
    }
    
    @Test("A lost answer is asked for again with the same pass")
    func answerLost() async throws {
        server.state.withLock { $0.passAnswers = [.unreachable, .takenButLost] }
        #expect(try await run(makeStartFresh()) == .done(#require(newCode)))
        #expect(server.resetCalls == 1)
        #expect(server.state.withLock { $0.passes } == Array(repeating: "witly-reset-invented", count: 3))
    }
    
    nonisolated enum Interruption: CaseIterable {
        case noAnswer, answerLostForGood, closedBeforeTheKeysWereStored, oldBackupStays, oldRecoveryStays
    }
    
    @Test("What may have begun never counts as unchanged. The phone remembers it, and a new sign-in finishes it", arguments: Interruption.allCases)
    func stopsInTheMiddle(interruption: Interruption) async throws {
        server.state.withLock {
            switch interruption {
            case .noAnswer: $0.passAnswers = [.unreachable]
            case .answerLostForGood: $0.passAnswers = [.takenButLost]
            case .closedBeforeTheKeysWereStored: $0.cutOffAfterNewIdentity = .privateKeys
            case .oldBackupStays: $0.cutOffAfterNewIdentity = .oldBackup
            case .oldRecoveryStays: $0.cutOffAfterNewIdentity = .oldRecovery
            }
        }
        passLasts = -1
        guard case .unfinished = await run(makeStartFresh()) else {
            Issue.record("It isn't certain that nothing changed, and it isn't done")
            return
        }
        #expect(try codes.loadCode(for: account)?.rawValue == "old-code", "It only goes once it opens nothing any more")
        
        // After a restart.
        let startFresh = makeStartFresh()
        #expect(startFresh.state == .begun)
        isOwner = false
        #expect(await run(startFresh) == .unfinished(.notConfirmed))
        
        isOwner = true
        server.state.withLock { $0.cutOffAfterNewIdentity = nil }
        #expect(try await run(startFresh) == .done(#require(newCode)))
        #expect(startFresh.state == nil)
    }
    
    @Test("When only the new code is missing it goes on with the same code, whether somebody signs in again or not", arguments: [false, true])
    func codeMissing(signsInAgain: Bool) async throws {
        server.state.withLock { $0.isBackupSlow = true }
        #expect(await run(makeStartFresh()) == .unfinished(.connection))
        let code = try #require(newCode)
        
        let startFresh = makeStartFresh()
        #expect(startFresh.state == .accepted)
        server.state.withLock { $0.isBackupSlow = false }
        #expect(await (signsInAgain ? run(startFresh) : startFresh.goOn()) == .done(code))
        #expect(startFresh.state == nil)
        #expect(calls == ["pass"])
        #expect(server.resetCalls == 1)
    }
    
    @Test("If another device started fresh meanwhile, this one leaves that alone")
    func overtaken() async {
        server.state.withLock { $0.isBackupSlow = true }
        #expect(await run(makeStartFresh()) == .unfinished(.connection))
        server.state.withLock { $0.masterKey = "made-elsewhere" }
        
        let startFresh = makeStartFresh()
        #expect(await startFresh.goOn() == .unfinished(.overtaken))
        #expect(startFresh.state == nil)
        #expect(server.resetCalls == 1)
    }
    
    @Test("Also if this one had only begun, whether the homeserver ever took its identity or not", arguments: [WitlyFirstDeviceServer.PassAnswer.unreachable, .takenButLost])
    func overtakenAtTheBeginning(answer: WitlyFirstDeviceServer.PassAnswer) async {
        passLasts = -1
        server.state.withLock { $0.passAnswers = [answer] }
        _ = await run(makeStartFresh())
        server.state.withLock { ($0.masterKey, $0.identityMaker) = ("made-elsewhere", "SECOND") }
        
        let startFresh = makeStartFresh()
        #expect(startFresh.state == .begun)
        #expect(await run(startFresh, isTakingBack: true) == .unfinished(.overtaken))
        #expect(startFresh.state == nil)
        #expect(calls == ["pass"], "Nobody is signed out for it either")
        #expect(server.resetCalls == 1)
        #expect(server.state.withLock { $0.masterKey } == "made-elsewhere")
    }
    
    // MARK: Taking the account back
    
    /// On the phone of the owner: somebody else gave the account its identity and its code, and no code here works.
    @Test("The others are signed out before the pass is asked for, and only once with the same sign-in")
    func signOutFirst() async throws {
        passAnswer = .connection
        server.state.withLock { $0.time = "Sat, 02 Jan 2027 09:41:07 GMT" }
        let startFresh = makeStartFresh()
        #expect(await run(startFresh, isTakingBack: true) == .nothingChanged(.connection))
        #expect(calls == ["sign out others", "pass"])
        #expect(startFresh.hasSignedOthersOut)
        try expectOldAccount()
        
        passAnswer = nil
        #expect(try await run(startFresh, isTakingBack: true) == .done(#require(newCode)))
        #expect(calls == ["sign out others", "pass", "pass"])
        #expect(stateWhenDone == [.accepted], "Remembered until the phone knows that the account is taken back")
        #expect(timesWhenDone == [Date(timeIntervalSince1970: 1_798_882_867)], "By the homeserver's clock")
    }
    
    @Test("A newer sign-in signs them out again, as somebody can have signed in since, and so does a phone that was closed in between", arguments: [false, true])
    func signOutAgain(wasClosed: Bool) async {
        passAnswer = .signInAgain
        let startFresh = makeStartFresh()
        _ = await run(startFresh, isTakingBack: true)
        let next = wasClosed ? makeStartFresh() : startFresh
        _ = await run(next, isTakingBack: true, token: wasClosed ? "invented-fresh-token" : "invented-newer-token")
        #expect(calls == ["sign out others", "pass", "sign out others", "pass"])
    }
    
    @Test("Nothing is replaced and no pass is asked for before the server has confirmed that the others are signed out")
    func nothingBeforeTheSignOut() async throws {
        signOutAnswer = .othersStillSignedIn
        beforeSignOut = { [unowned self] in
            #expect(calls == ["sign out others"])
            #expect(server.resetCalls == 0)
            #expect(mark.state == nil)
        }
        let startFresh = makeStartFresh()
        #expect(await run(startFresh, isTakingBack: true) == .nothingChanged(.othersStillSignedIn))
        #expect(calls == ["sign out others"])
        #expect(server.resetCalls == 0)
        try expectOldAccount()
        
        beforeSignOut = { }
        signOutAnswer = nil
        #expect(try await run(startFresh, isTakingBack: true) == .done(#require(newCode)))
        #expect(calls == ["sign out others", "sign out others", "pass"])
    }
    
    @Test("What would make a start needless, or yet another one, doesn't keep anybody from taking the account back", arguments: [WayBack.confirmed, .codeWorks, .startedElsewhere, .newRecovery, .codeUnclear])
    func takesBackAnyway(wayBack: WayBack) async {
        let startFresh = makeStartFresh()
        await startFresh.rememberAccount()
        turnUp(wayBack)
        guard case .done = await run(startFresh, isTakingBack: true) else {
            Issue.record("Expected a new code")
            return
        }
        #expect(calls == ["sign out others", "pass"])
        #expect(server.state.withLock { $0.masterKey } != "old")
    }
    
    @Test("The others are signed out also if the homeserver says nothing, as this phone's login there can have ended. Nothing is replaced before it answers")
    func signOutWithoutTheHomeserver() async throws {
        turnUp(.noAnswer)
        let startFresh = makeStartFresh()
        #expect(await run(startFresh, isTakingBack: true) == .nothingChanged(.connection))
        #expect(calls == ["sign out others"])
        #expect(startFresh.hasSignedOthersOut)
        #expect(server.resetCalls == 0)
        
        server.state.withLock { $0.isOffline = false }
        try expectOldAccount()
        #expect(try await run(startFresh, isTakingBack: true, remembers: false) == .done(#require(newCode)))
        #expect(calls == ["sign out others", "pass"])
    }
    
    @Test("What the other device changes until it is signed out is replaced too", arguments: [WayBack.startedElsewhere, .newRecovery])
    func changedDuringTheSignOut(wayBack: WayBack) async {
        beforeSignOut = { [unowned self] in turnUp(wayBack) }
        guard case .done = await run(makeStartFresh(), isTakingBack: true) else {
            Issue.record("Expected a new code")
            return
        }
        #expect(calls == ["sign out others", "pass"])
        #expect(server.state.withLock { !["old", "made-elsewhere"].contains($0.masterKey) })
    }
    
    @Test("One that was cut off goes on after a restart without signing anybody out again")
    func takingBackCutOff() async throws {
        passLasts = -1
        server.state.withLock { $0.passAnswers = [.takenButLost] }
        guard case .unfinished = await run(makeStartFresh(), isTakingBack: true) else {
            Issue.record("It isn't done, and the identity is a new one")
            return
        }
        #expect(stateWhenDone.isEmpty)
        
        passLasts = 600
        let startFresh = makeStartFresh()
        #expect(startFresh.state == .begun)
        #expect(try await run(startFresh, isTakingBack: true) == .done(#require(newCode)))
        #expect(calls == ["sign out others", "pass", "pass"])
        #expect(stateWhenDone.count == 1)
    }
    
    // MARK: The server's answers
    
    @Test("Each refusal says how it goes on",
          arguments: [(403, "fresh_auth_required", WitlyStartFresh.Reason.signInAgain), (403, "challenge_invalid", .startOver), (403, "challenge_required", .startOver),
                      (403, "deletion_pending", .beingDeleted), (409, "reset_unsupported", .later), (503, "reset_unavailable", .later), (409, "device_unknown", .unavailable),
                      (502, "homeserver_unavailable", .connection), (503, "reauth_unavailable", .connection), (500, "", .connection), (404, "", .later),
                      (400, "invented_later", .later), (403, "", .later), (401, "", .startOver), (429, "", .connection),
                      (404, "homeserver_not_ready", .later)])
    func refusal(status: Int, code: String, reason: WitlyStartFresh.Reason) {
        let body = Data(#"{"detail":{"code":"\#(code)","message":"invented"}}"#.utf8)
        guard case .failure(reason) = WitlyStartFreshService.pass(status: status, data: body) else {
            Issue.record("Expected \(reason)")
            return
        }
    }
    
    @Test("A server that doesn't know the request, and says so without a code, leads nobody to \"Log out\"", arguments: ["", "Not Found", #"{"detail":"Not Found"}"#])
    func refusalWithoutACode(body: String) {
        guard case .failure(.later) = WitlyStartFreshService.pass(status: 404, data: Data(body.utf8)) else {
            Issue.record("Expected .later")
            return
        }
    }
    
    @Test("The pass never shows in a log, and lasts as long as the server says, whatever the phone's clock")
    func pass() throws {
        let body = Data(#"{"one_time_password":"witly-reset-invented","expires_at":1,"ttl_seconds":600}"#.utf8)
        let now = Date(timeIntervalSince1970: 1000)
        let pass = try WitlyStartFreshService.pass(status: 200, data: body, now: now).get()
        #expect(pass.password == "witly-reset-invented")
        #expect(pass.expiresAt == now.addingTimeInterval(600))
        #expect(!"\(pass) \(String(reflecting: pass))".contains("invented"))
    }
    
    // MARK: - Private
    
    private var newCode: WitlyRecoveryCode? {
        server.passphrase.map(WitlyRecoveryCode.init)
    }
    
    private var mark: WitlyStartFreshMark {
        .init(session: session, defaults: defaults)
    }
    
    private func expectOldAccount() throws {
        #expect(try codes.loadCode(for: account)?.rawValue == "old-code")
        server.state.withLock {
            #expect($0.masterKey == "old")
            #expect($0.backupDevice == "SECOND")
            #expect($0.remote == .present)
            #expect($0.deleteCalls == 0)
        }
    }
    
    private func turnUp(_ wayBack: WayBack) {
        server.state.withLock {
            switch wayBack {
            case .confirmed: $0.isVerified = true
            case .confirmedOnTheServer: $0.isDeviceSigned = true
            case .codeWorks: $0.passphrase = "old-code"
            case .startedElsewhere: $0.masterKey = "made-elsewhere"
            case .newRecovery: $0.recoveryKeyID = "newer-key"
            case .recoveryGone: $0.remote = .absent
            case .noAnswer: $0.isOffline = true
            case .identityUnclear: $0.isIdentityUnclear = true
            case .signaturesUnclear: $0.isDeviceListed = false
            case .codeUnclear, .notRemembered: break
            }
        }
        if wayBack == .codeUnclear {
            codeOnPhone = .unknown
        }
    }
    
    /// - Parameter remembers: Whether the pages have seen the account before, as they do when they open.
    private func run(_ startFresh: WitlyStartFresh, isTakingBack: Bool = false, token: String = "invented-fresh-token", remembers: Bool = true,
                     onConfirmed: @escaping () -> Void = { }) async -> WitlyStartFresh.Outcome {
        if remembers {
            await startFresh.rememberAccount()
        }
        return await startFresh.run(credential: .init(accessToken: token, userID: "user", obtainedAt: .now),
                                    challenge: .init(challengeID: "challenge", expiresAt: .now.addingTimeInterval(600), ttlSeconds: 600, maxAuthAgeSeconds: 300),
                                    isTakingBack: isTakingBack, onConfirmed: onConfirmed)
    }
    
    /// Each one is like after a restart of the app.
    private func makeStartFresh(controller: SecureBackupController? = nil) -> WitlyStartFresh {
        let recovery = WitlyFirstDeviceRecovery(encryption: server.encryption(), session: session, stores: stores)
        let savedCode = WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: stores.passphrases, confirm: { _ in false },
                                               check: { [server] in $0.rawValue == server.passphrase ? .works : .outdated },
                                               isOfAnotherIdentity: { [unowned self] _ in isCodeOfAnotherIdentity })
        let owner = WitlyOwnerQuestion { [unowned self] in
            let context = LAContextMock()
            context.canEvaluatePolicyReturnValue = hasPasscode
            context.evaluatePolicyReturnValue = isOwner
            beforeFaceID()
            return context
        }
        var actions = WitlyStartFresh.Actions(savedCode: savedCode, signOutOthers: { [unowned self] _ in
            calls.append("sign out others")
            beforeSignOut()
            return signOutAnswer
        }, requestPass: { [unowned self] _, _ in
            calls.append("pass")
            beforePass()
            wasInBackgroundForPass = background.isOpen
            if let passAnswer { return .failure(passAnswer) }
            return .success(.init(password: "witly-reset-invented", expiresAt: .now.addingTimeInterval(passLasts)))
        })
        actions.owner = owner
        actions.codeOnPhone = { [unowned self, askPhone = actions.codeOnPhone] in
            if let codeOnPhone { return codeOnPhone }
            let copy = await askPhone()
            afterCodeOnPhone()
            return copy
        }
        actions.onDone = { [unowned self] in
            timesWhenDone.append($0)
            stateWhenDone.append(mark.state)
        }
        actions.background = { [unowned self] in
            background = (background.begun + 1, true)
            return { [unowned self] in background.isOpen = false }
        }
        actions.retryDelay = .milliseconds(1)
        return WitlyStartFresh(recovery: recovery, controller: controller ?? SecureBackupController(encryption: server.encryption()),
                               actions: actions, defaults: defaults)
    }
}
