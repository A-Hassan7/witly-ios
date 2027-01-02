//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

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
    private var canSignOut = true
    /// What was asked of Witly's server, in this order.
    private var calls = [String]()
    /// How often iOS was asked for time in the background, and whether it still gives it.
    private var background = (begun: 0, isOpen: false)
    private var wasInBackgroundForPass = false
    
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
        case noPasscode, notConfirmed, deviceStillSignedIn, noPass, offline, busy
        
        var reason: WitlyStartFresh.Reason {
            switch self {
            case .noPasscode: .noPasscode
            case .notConfirmed: .notConfirmed
            case .deviceStillSignedIn: .deviceStillSignedIn
            case .noPass: .signInAgain
            case .offline: .connection
            case .busy: .busy
            }
        }
    }
    
    @Test("Whatever stops it before the pass leaves everything as it was, and says so", arguments: Stop.allCases)
    func stopsBefore(stop: Stop) async throws {
        hasPasscode = stop != .noPasscode
        isOwner = stop != .notConfirmed
        canSignOut = stop != .deviceStillSignedIn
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
            outcome = await run(startFresh, signingOut: stop == .deviceStillSignedIn ? "SECOND" : nil)
        }
        
        #expect(outcome == .nothingChanged(stop.reason))
        #expect(calls == (stop == .deviceStillSignedIn ? ["sign out SECOND"] : stop == .noPass ? ["pass"] : []))
        try expectOldAccount()
        #expect(server.resetCalls == 0)
        #expect(startFresh.state == nil)
    }
    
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
        #expect(WitlyStartFreshTest.isOffered(isOnlyToFinish: true, state: makeStartFresh().state))
        #expect(!WitlyStartFreshTest.isOffered(isOnlyToFinish: true, state: nil))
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
        #expect(await run(startFresh, signingOut: "SECOND") == .unfinished(.overtaken))
        #expect(startFresh.state == nil)
        #expect(calls == ["pass"], "Nobody is signed out for it either")
        #expect(server.resetCalls == 1)
        #expect(server.state.withLock { $0.masterKey } == "made-elsewhere")
    }
    
    // MARK: Another device
    
    @Test("The other device is signed out before the pass is asked for, and not again at the next try")
    func signOutFirst() async throws {
        passAnswer = .connection
        let startFresh = makeStartFresh()
        #expect(await run(startFresh, signingOut: "SECOND") == .nothingChanged(.connection))
        #expect(calls == ["sign out SECOND", "pass"])
        #expect(startFresh.signedOutDeviceID == "SECOND")
        try expectOldAccount()
        
        passAnswer = nil
        #expect(try await run(startFresh, signingOut: "SECOND") == .done(#require(newCode)))
        #expect(calls == ["sign out SECOND", "pass", "pass"])
    }
    
    // MARK: The server's answers
    
    @Test("Each refusal says how it goes on",
          arguments: [(403, "fresh_auth_required", WitlyStartFresh.Reason.signInAgain), (403, "challenge_invalid", .startOver), (403, "challenge_required", .startOver),
                      (403, "deletion_pending", .unavailable), (409, "reset_unsupported", .unavailable), (503, "reset_unavailable", .unavailable),
                      (502, "homeserver_unavailable", .connection), (503, "reauth_unavailable", .connection), (500, "", .connection), (404, "", .unavailable),
                      (404, "homeserver_not_ready", .later)])
    func refusal(status: Int, code: String, reason: WitlyStartFresh.Reason) {
        let body = Data(#"{"detail":{"code":"\#(code)","message":"invented"}}"#.utf8)
        guard case .failure(reason) = WitlyStartFreshService.pass(status: status, data: body) else {
            Issue.record("Expected \(reason)")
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
    
    private func run(_ startFresh: WitlyStartFresh, signingOut deviceID: String? = nil) async -> WitlyStartFresh.Outcome {
        await startFresh.run(credential: .init(accessToken: "invented-fresh-token", userID: "user", obtainedAt: .now),
                             challenge: .init(challengeID: "challenge", expiresAt: .now.addingTimeInterval(600), ttlSeconds: 600, maxAuthAgeSeconds: 300),
                             signingOut: deviceID)
    }
    
    /// Each one is like after a restart of the app.
    private func makeStartFresh(controller: SecureBackupController? = nil) -> WitlyStartFresh {
        let recovery = WitlyFirstDeviceRecovery(encryption: server.encryption(), session: session, stores: stores)
        let savedCode = WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: stores.passphrases, confirm: { _ in false },
                                               check: { [server] in $0.rawValue == server.passphrase ? .works : .outdated })
        let owner = WitlyOwnerQuestion { [unowned self] in
            let context = LAContextMock()
            context.canEvaluatePolicyReturnValue = hasPasscode
            context.evaluatePolicyReturnValue = isOwner
            return context
        }
        return WitlyStartFresh(recovery: recovery, controller: controller ?? SecureBackupController(encryption: server.encryption()),
                               actions: .init(owner: owner, signOut: { [unowned self] in
                                   calls.append("sign out \($0)")
                                   guard canSignOut else { throw URLError(.timedOut) }
                               }, requestPass: { [unowned self] _, _ in
                                   calls.append("pass")
                                   wasInBackgroundForPass = background.isOpen
                                   if let passAnswer { return .failure(passAnswer) }
                                   return .success(.init(password: "witly-reset-invented", expiresAt: .now.addingTimeInterval(passLasts)))
                               }, workingCode: {
                                   guard case .works(let code) = await savedCode.current() else { return nil }
                                   return code
                               }, background: { [unowned self] in
                                   background = (background.begun + 1, true)
                                   return { [unowned self] in background.isOpen = false }
                               }, retryDelay: .milliseconds(1)),
                               defaults: defaults)
    }
}
