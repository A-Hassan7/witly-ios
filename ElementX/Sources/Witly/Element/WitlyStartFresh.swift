//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import LocalAuthentication
import MatrixRustSDK
import SwiftUI

/// What the pages need of `WitlyStartFresh`, so that made-up data and tests can stand in for it.
@MainActor
protocol WitlyStartingFresh: AnyObject {
    var state: WitlyStartFreshMark.State? { get }
    var hasPasscode: Bool { get }
    var onWaiting: ((Bool) -> Void)? { get set }
    /// All other devices are signed out since the pages opened.
    var hasSignedOthersOut: Bool { get }
    func pagesOpened()
    @discardableResult func rememberAccount() async -> Bool
    @discardableResult func stop() -> Bool
    func wasStartedElsewhere() async -> Bool
    func isWithoutBackup() async -> Bool
    @discardableResult func lookAgain() async -> WitlyStartFresh.Reason?
    func run(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, isTakingBack: Bool,
             onConfirmed: @escaping () -> Void) async -> WitlyStartFresh.Outcome
    func goOn() async -> WitlyStartFresh.Outcome
}

/// Gives the account a new identity, message backup and recovery code, for somebody who can't confirm this phone any more. What the
/// old backup held can't be opened by anybody afterwards, so it only runs after a new sign-in and Face ID or the passcode.
/// How it goes, and what is left if it stops: `docs/witly-recovery-code-p1.md`, "Starting fresh".
@MainActor
final class WitlyStartFresh: WitlyStartingFresh {
    nonisolated enum Reason: Error, Equatable {
        /// The phone has no passcode, so nobody can be asked.
        case noPasscode
        /// Face ID or the passcode wasn't right, or was cancelled.
        case notConfirmed
        /// Witly is setting recovery up by itself right now.
        case busy
        case connection
        /// The server didn't confirm that the other devices are signed out.
        case othersStillSignedIn
        /// The server doesn't let the new sign-in do that, as another device was quicker. It takes one more, with the same challenge.
        case signInRefused
        /// The new sign-in is too old by now.
        case signInAgain
        /// It takes a new challenge and a new sign-in.
        case startOver
        /// The server can't do it right now. Nothing has to be done differently next time.
        case later
        /// The homeserver doesn't know this phone's sign-in any more. Nothing goes on here without a new one.
        case signedOut
        /// The server doesn't know this phone, so it can't be finished on it.
        case unavailable
        /// The phone's keychain didn't answer.
        case keychain
        /// Another device gave the account a new identity since. This phone has to be confirmed in the usual way.
        case overtaken
        /// The account has its new identity and a new recovery too, whose code isn't on this phone. Nothing is left to do here.
        case recoveredElsewhere
        /// The phone is confirmed by now, or has a code that works. Nothing has to be replaced.
        case wayBack
        /// Another device gave the account a new identity since the pages opened.
        case startedElsewhere
        /// The account's recovery or identity isn't the one from when the pages opened, so another device most likely still works. Trying again
        /// doesn't help: this phone has to look for the ways to confirm it once more.
        case changed
        /// Nobody can say that there is still no way back, also without a connection.
        case unclear
        /// Witly is deleting the account.
        case beingDeleted
    }
    
    nonisolated enum Outcome: Equatable {
        /// Only if that is certain: the account's identity, backup and recovery are as they were. The other devices can be signed out
        /// by then (`hasSignedOthersOut`).
        case nothingChanged(Reason)
        /// It has begun, or nobody can tell. `state` says how it goes on.
        case unfinished(Reason)
        /// The code was checked with the homeserver.
        case done(WitlyRecoveryCode)
    }
    
    struct Actions {
        var owner = WitlyOwnerQuestion()
        /// Nil once the server has confirmed it. From then on the new sign-in is the one of the app.
        var signOutOthers: (WitlyFreshCredential) async -> Reason?
        var requestPass: (WitlyFreshCredential, WitlyDeletionChallenge) async -> Result<WitlyResetPass, Reason>
        /// The code on this phone, if the homeserver says that it opens the account's recovery.
        var workingCode: () async -> WitlyRecoveryCode?
        /// Whether there is one, or nobody can tell.
        var codeOnPhone: () async -> WitlySavedRecoveryCode.Copy
        /// The account has started fresh on this phone. Right before the phone forgets that it had begun. With the homeserver's time of it.
        var onDone: (Date?) -> Void = { _ in }
        /// Asks iOS for time if the phone is locked or the app is left meanwhile. What it returns gives that back.
        var background: () -> () -> Void = {
            let time = WitlyBackgroundTime()
            return { time.end() }
        }
        
        var retryDelay = Duration.seconds(3)
    }
    
    private let recovery: WitlyFirstDeviceRecovery
    private let controller: SecureBackupController
    private let actions: Actions
    private let mark: WitlyStartFreshMark
    private var isRunning = false
    /// What the account had when the pages opened.
    private var opened: (identity: WitlyOwnKeys.AccountIdentity, recoveryKeyID: String)?
    private var isStopped = false
    /// Stays for this run, also if the pages open again before it has ended.
    private var isRunStopped = false
    /// From here on the identity can be this phone's own, which confirms the phone.
    private var hasBegun = false
    /// The new sign-in that has signed the others out. Stays, so that a second try with it doesn't do it again.
    private var signedOutWith: String?
    /// True while a server owes an answer, or didn't give one and is asked again. False once it has answered.
    var onWaiting: ((Bool) -> Void)?
    
    init(recovery: WitlyFirstDeviceRecovery, controller: SecureBackupController, actions: Actions, defaults: UserDefaults = .standard) {
        self.recovery = recovery
        self.controller = controller
        self.actions = actions
        mark = WitlyStartFreshMark(session: recovery.session, defaults: defaults)
    }
    
    /// Nil when nothing is unfinished. Also known after a restart. It only says what this phone remembers, so call `lookAgain()` before
    /// anybody is offered to finish it.
    var state: WitlyStartFreshMark.State? {
        mark.state
    }
    
    var hasSignedOthersOut: Bool {
        signedOutWith != nil
    }
    
    /// Asked before the new sign-in, too.
    var hasPasscode: Bool {
        actions.owner.hasPasscode
    }
    
    /// What counted for the pages before is forgotten.
    func pagesOpened() {
        (opened, isStopped, hasBegun, signedOutWith) = (nil, false, state != nil, nil)
    }
    
    /// So that a start notices what another device has changed since the pages opened. The first clear answer counts.
    /// - Returns: Whether it is known.
    @discardableResult
    func rememberAccount() async -> Bool {
        guard opened == nil else { return true }
        guard let identity = await ownKeys.accountIdentity(for: session), let recoveryKeyID = await ownKeys.defaultKeyID(for: session) else { return false }
        if opened == nil {
            opened = (identity, recoveryKeyID)
        }
        return true
    }
    
    /// The phone was confirmed, so nothing may begin any more, also if Face ID is right a moment later.
    /// - Returns: `false` once it has begun, as then it is this start that confirms the phone.
    @discardableResult
    func stop() -> Bool {
        guard state == nil, !hasBegun else { return false }
        (isStopped, isRunStopped) = (true, true)
        return true
    }
    
    /// Whether it is another identity than when the pages opened that confirmed this phone. Then the old messages stay locked all the same.
    func wasStartedElsewhere() async -> Bool {
        guard let opened, recovery.encryption.verificationState() == .verified,
              let masterKey = try? await recovery.encryption.userIdentity(userId: session.userId, fallbackToServer: false)?.masterKey() else { return false }
        return Self.isAnother(.masterKey(masterKey), than: opened.identity)
    }
    
    /// Only if the homeserver says so. Starting fresh switches it on.
    func isWithoutBackup() async -> Bool {
        await ownKeys.backupOrigin(for: session) == .noBackup
    }
    
    /// Compares `state` with the homeserver. The app can have been closed anywhere, and another phone can have confirmed this one or started
    /// fresh itself since.
    /// - Returns: `.overtaken` if another device did, `.recoveredElsewhere` if recovery was set up since (here or on another phone), and
    ///   `.connection`, `.busy` or `.keychain` if it has to be asked again. Otherwise nil, and `state` is right.
    @discardableResult
    func lookAgain() async -> Reason? {
        guard state != nil else { return nil }
        guard !isRunning else { return .busy }
        isRunning = true
        defer { isRunning = false }
        var reason: Reason? = .busy
        _ = await controller.witlySetUpRecovery(isFirstTry: true) {
            reason = await compare()
            return true
        }
        return reason
    }
    
    /// From the beginning, or again after one that stopped. Going over it twice loses nothing: the phone puts all its keys into the new backup.
    /// - Parameters:
    ///   - credential: From a sign-in of the last few minutes. Used for the pass and then dropped.
    ///   - challenge: From before that sign-in.
    ///   - isTakingBack: Another device started fresh, and it wasn't the user. All others are signed out first, and nothing else happens until
    ///     the server has confirmed it. This phone needs no way back then, and may be confirmed.
    ///   - onConfirmed: Face ID or the passcode was right, and it begins.
    func run(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, isTakingBack: Bool = false,
             onConfirmed: @escaping () -> Void = { }) async -> Outcome {
        guard !isRunning else { return stopped(.busy) }
        isRunning = true
        defer { isRunning = false }
        
        isRunStopped = isStopped
        guard hasPasscode else { return stopped(.noPasscode) }
        let isConfirmed = await actions.owner.isConfirmed()
        guard !isRunStopped else { return stopped(.wayBack) }
        guard isConfirmed else { return stopped(.notConfirmed) }
        onConfirmed()
        
        let endBackground = actions.background()
        defer { endBackground() }
        return await alone { await self.begin(credential: credential, challenge: challenge, isTakingBack: isTakingBack) }
    }
    
    /// Goes on without a new sign-in, once the account has the new identity (`state` is `.accepted`).
    func goOn() async -> Outcome {
        guard !isRunning, state == .accepted else { return stopped(.busy) }
        (isRunning, hasBegun) = (true, true)
        defer { isRunning = false }
        let endBackground = actions.background()
        defer { endBackground() }
        return await alone { await self.finish() }
    }
    
    // MARK: - Private
    
    /// Nothing else sets recovery up meanwhile, neither Witly nor the user.
    private func alone(_ work: () async -> Outcome) async -> Outcome {
        var outcome = stopped(.busy)
        _ = await controller.witlySetUpRecovery(isFirstTry: true) {
            outcome = await work()
            return true
        }
        WitlyLog.info("Starting fresh: \(outcome)")
        return outcome
    }
    
    /// Only for what stops before anything was sent that could change the account.
    private func stopped(_ reason: Reason) -> Outcome {
        state == nil ? .nothingChanged(reason) : .unfinished(reason)
    }
    
    private func begin(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, isTakingBack: Bool) async -> Outcome {
        hasBegun = state != nil
        if let reason = await compare() {
            // It may have been set up on this phone.
            if reason == .recoveredElsewhere, let code = await actions.workingCode() {
                actions.onDone(nil)
                return .done(code)
            }
            return .unfinished(reason)
        }
        hasBegun = state != nil
        if state == nil, let reason = await isTakingBack ? signOutOthers(with: credential) : lookForWayBack() {
            WitlyLog.info("Starting fresh: stopped before anything changed: \(reason)")
            return .nothingChanged(reason)
        }
        if state == .accepted { // Only the code is missing, so nothing is replaced again.
            return await finish()
        }
        return await replace(credential: credential, challenge: challenge, isTakingBack: isTakingBack)
    }
    
    /// Not if nobody can say what the account has. Whatever another device has changed since the pages opened is replaced later.
    /// - Returns: Nil once the server has confirmed it, now or before with the same sign-in.
    private func signOutOthers(with credential: WitlyFreshCredential) async -> Reason? {
        guard credential.accessToken != signedOutWith else { return nil }
        await recovery.encryption.waitForE2eeInitializationTasks()
        guard opened != nil, await ownKeys.accountIdentity(for: session) != nil else { return .unclear }
        
        onWaiting?(true)
        let reason = await actions.signOutOthers(credential)
        onWaiting?(false)
        if reason == nil {
            signedOutWith = credential.accessToken
        }
        return reason
    }
    
    /// Whether the old messages can be opened after all, or another device has changed the account since the pages opened. Nil only when it is
    /// clear that neither is so.
    private func lookForWayBack() async -> Reason? {
        await recovery.encryption.waitForE2eeInitializationTasks()
        guard let opened, let identity = await ownKeys.accountIdentity(for: session),
              let recoveryKeyID = await ownKeys.defaultKeyID(for: session) else { return .unclear }
        if let change = Self.change(from: opened.identity, to: identity) { return change }
        guard !isPhoneConfirmed else { return .wayBack }
        let hasOtherRecovery = recoveryKeyID != opened.recoveryKeyID
        if identity != .missing {
            // The SDK can hear of it later than the homeserver.
            switch await ownKeys.otherDevices(for: session) {
            case .notNeeded: return .wayBack
            case .oneConfirmed, .noneConfirmed, .onlyThisOne: break
            case .unclear, nil: return hasOtherRecovery ? .changed : .unclear
            }
        }
        if !recoveryKeyID.isEmpty { // Otherwise no code opens anything.
            switch await actions.codeOnPhone() {
            case .works: return .wayBack
            case .missing: break
            case .unknown: return hasOtherRecovery ? .changed : .unclear
            }
        }
        guard !isPhoneConfirmed else { return .wayBack }
        return hasOtherRecovery ? .changed : nil
    }
    
    private var isPhoneConfirmed: Bool {
        isRunStopped || recovery.encryption.verificationState() == .verified
    }
    
    private static func change(from before: WitlyOwnKeys.AccountIdentity, to identity: WitlyOwnKeys.AccountIdentity) -> Reason? {
        guard identity != before else { return nil }
        return isAnother(identity, than: before) ? .startedElsewhere : .changed
    }
    
    private static func isAnother(_ identity: WitlyOwnKeys.AccountIdentity, than before: WitlyOwnKeys.AccountIdentity) -> Bool {
        identity != before && identity != .missing && before != .missing
    }
    
    private func changeSinceOpened(to identity: WitlyOwnKeys.AccountIdentity, recoveryKeyID: String) -> Reason? {
        guard let opened else { return .unclear }
        return Self.change(from: opened.identity, to: identity) ?? (recoveryKeyID == opened.recoveryKeyID ? nil : .changed)
    }
    
    /// What `lookAgain()` says.
    private func compare() async -> Reason? {
        guard let state else { return nil }
        await recovery.encryption.waitForE2eeInitializationTasks()
        guard let (identity, isMadeHere) = await ownKeys.accountIdentityAndMaker(for: session) else { return .connection }
        if state == .begun, identity == mark.before {
            WitlyLog.info("Starting fresh: nothing had changed")
            mark.clear()
            return nil
        }
        guard isMadeHere || identity == .missing else {
            WitlyLog.warning("Starting fresh: another device gave the account a new identity")
            mark.clear()
            return .overtaken
        }
        guard state == .begun, await isOwn(identity) == true else { return nil }
        noteNewStart()
        switch await accountRecovery() {
        case nil: return .connection
        case .old: return nil
        case .new:
            WitlyLog.info("Starting fresh: recovery was set up meanwhile")
            mark.clear()
            return .recoveredElsewhere
        case .missing: break
        }
        guard forgetOldCodes() else { return .keychain }
        mark.accept()
        return nil
    }
    
    private func replace(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, isTakingBack: Bool) async -> Outcome {
        await recovery.encryption.waitForE2eeInitializationTasks()
        let time = await mark.time == nil ? ownKeys.homeserverTime(for: session) : nil
        guard let before = await ownKeys.accountIdentity(for: session),
              let recoveryKeyID = await ownKeys.defaultKeyID(for: session) else { return stopped(.connection) }
        // Once the others are signed out, whatever they have changed until then is replaced too.
        if state == nil, !isTakingBack, let change = changeSinceOpened(to: before, recoveryKeyID: recoveryKeyID) {
            return .nothingChanged(change)
        }
        let pass: WitlyResetPass
        onWaiting?(true)
        let answer = await actions.requestPass(credential, challenge)
        onWaiting?(false)
        switch answer {
        case .success(let given): pass = given
        case .failure(let reason): return stopped(reason)
        }
        
        let hadBegun = state != nil
        guard hadBegun || isTakingBack || !isPhoneConfirmed else { return .nothingChanged(.wayBack) }
        hasBegun = true
        mark.begin(before: before, recoveryKeyID: recoveryKeyID, time: time)
        let result = await upload(with: pass, mayBeTakenWithoutIt: before == .missing)
        // The homeserver can have taken the identity before, and nothing more can be asked.
        guard result != .signedOut else { return .unfinished(.signedOut) }
        guard let after = await accountIdentity() else { return .unfinished(.connection) }
        guard after != before else {
            guard result == .refused, !hadBegun else { return .unfinished(result == .refused ? .startOver : .connection) }
            mark.clear()
            hasBegun = false
            return .nothingChanged(.startOver)
        }
        // The app can have been closed between the homeserver's answer and the SDK's storing of the private keys. Nobody has them then.
        guard await ask({ await self.isOwn(after) }) == true else { return .unfinished(.startOver) }
        noteNewStart()
        
        // The SDK deletes the old backup and the old recovery only after that. It may have been cut off, and then only a new reset does it.
        switch await ask({ await self.accountRecovery().map { $0 != .old } }) {
        case nil: return .unfinished(.connection)
        case false?: return .unfinished(.startOver)
        case true?: break
        }
        guard forgetOldCodes() else { return .unfinished(.keychain) }
        mark.accept()
        return await finish()
    }
    
    /// From when on the account has the identity of this phone, for the messages from before (`WitlyNewStart`). Nothing here waits for it or
    /// needs it: what the homeserver doesn't get now is sent later. Without the homeserver's time there is none.
    private func noteNewStart() {
        guard let time = mark.time else { return }
        let newStart = WitlyNewStart(userID: session.userId, defaults: mark.defaults)
        newStart.begin(at: time)
        Task { [session, ownKeys] in await newStart.send(to: session, with: ownKeys) }
    }
    
    private enum Upload {
        /// The SDK is done with it. What the homeserver has then still has to be looked at.
        case sent
        /// Certain that the homeserver didn't take it.
        case refused
        /// Also the SDK's requests after the identity can get that answer.
        case signedOut
        case unclear
    }
    
    /// The same handle and the same pass are repeated while the pass lasts: an identity that the homeserver already took is taken again.
    private func upload(with pass: WitlyResetPass, mayBeTakenWithoutIt: Bool) async -> Upload {
        let handle: IdentityResetHandle
        do {
            guard let needed = try await recovery.encryption.resetIdentity() else { return .sent }
            handle = needed
        } catch {
            WitlyLog.error("Starting fresh: the reset didn't begin: \(WitlyFirstDeviceRecovery.kind(of: error))")
            return mayBeTakenWithoutIt ? .unclear : .refused
        }
        guard case .uiaa(let info) = handle.authType() else {
            await handle.cancel()
            return .refused
        }
        
        defer { onWaiting?(false) }
        let auth = AuthData.password(passwordDetails: .init(identifier: session.userId, password: pass.password, session: info.session))
        while true {
            do {
                try await handle.reset(auth: auth)
                return .sent
            } catch {
                // The SDK gives the code only in the text of some errors. Nothing of it is logged.
                if "\(error)".contains(WitlyResetPass.refusedCode) {
                    WitlyLog.warning("Starting fresh: the pass was refused")
                    await handle.cancel()
                    return .refused
                }
                if "\(error)".contains("M_UNKNOWN_TOKEN") {
                    WitlyLog.warning("Starting fresh: this phone was signed out")
                    await handle.cancel()
                    return .signedOut
                }
                WitlyLog.warning("Starting fresh: the new identity isn't confirmed yet: \(WitlyFirstDeviceRecovery.kind(of: error))")
                onWaiting?(true)
            }
            guard pass.expiresAt > .now, await (try? Task.sleep(for: actions.retryDelay)) != nil else {
                await handle.cancel()
                return .unclear
            }
        }
    }
    
    /// Everything after the identity, which can be repeated.
    private func finish() async -> Outcome {
        await recovery.encryption.waitForE2eeInitializationTasks()
        for _ in 0..<Self.tries {
            guard let identity = await accountIdentity() else { return .unfinished(.connection) }
            guard await ask({ await self.isOwn(identity) }) != false else {
                mark.clear()
                return .unfinished(.overtaken)
            }
            if recovery.isUnfinished, await ownKeys.switchBackupsOn(for: session) { // The user may have switched them off once.
                if recovery.encryption.verificationState() == .verified {
                    _ = await recovery.attempt(isFirstDevice: true)
                } else {
                    _ = await recovery.finishSignUp()
                }
            }
            if !recovery.isUnfinished, let code = await actions.workingCode() {
                actions.onDone(mark.time.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) })
                mark.clear()
                return .done(code)
            }
            guard await (try? Task.sleep(for: actions.retryDelay)) != nil else { break }
        }
        // The set-up leaves a recovery alone that is there.
        if !recovery.isUnfinished, await ownKeys.defaultKeyID(for: session)?.isEmpty == false {
            mark.clear()
            return .unfinished(.recoveredElsewhere)
        }
        return .unfinished(.connection)
    }
    
    /// A few times, as the SDK hears of its own changes a moment later. The last answer counts.
    private func ask(_ question: () async -> Bool?) async -> Bool? {
        var answer = await question()
        for _ in 1..<Self.tries where answer != true {
            guard await (try? Task.sleep(for: actions.retryDelay)) != nil else { break }
            answer = await question()
        }
        return answer
    }
    
    private func accountIdentity() async -> WitlyOwnKeys.AccountIdentity? {
        defer { onWaiting?(false) }
        for _ in 0..<Self.tries {
            if let identity = await ownKeys.accountIdentity(for: session) {
                return identity
            }
            onWaiting?(true)
            guard await (try? Task.sleep(for: actions.retryDelay)) != nil else { break }
        }
        return nil
    }
    
    /// Whether this phone has the private keys of it. Nil when the SDK knows no identity.
    private func isOwn(_ identity: WitlyOwnKeys.AccountIdentity) async -> Bool? {
        guard let own = try? await recovery.encryption.userIdentity(userId: session.userId, fallbackToServer: false),
              let masterKey = own.masterKey() else { return nil }
        return identity == .masterKey(masterKey) && own.isVerified()
    }
    
    private enum AccountRecovery {
        /// The recovery or the backup is from before.
        case old
        /// Somebody set it up for the new identity. Where a backup is that the SDK can't open, it refuses that, so the old one is gone too.
        case new
        /// None, and no backup but one of the new identity.
        case missing
    }
    
    /// Once the account has the new identity. Nil when the homeserver doesn't say.
    private func accountRecovery() async -> AccountRecovery? {
        guard let keyID = await ownKeys.defaultKeyID(for: session) else { return nil }
        guard keyID.isEmpty else { return mark.recoveryKeyID == nil || keyID == mark.recoveryKeyID ? .old : .new }
        guard let masterKey = try? await recovery.encryption.userIdentity(userId: session.userId, fallbackToServer: false)?.masterKey() else { return nil }
        return switch await ownKeys.backupOwner(for: session, masterKey: masterKey) {
        case .noBackup, .thisIdentity: .missing
        case .another: .old
        case nil: nil
        }
    }
    
    /// They open nothing any more, and the set-up never replaces a code. From here on it is the set-up of a first device.
    private func forgetOldCodes() -> Bool {
        let (stores, account) = (recovery.stores, recovery.account)
        do {
            (stores.codes as? WitlyRecoveryCodeStore)?.removeCode(for: account)
            guard try stores.codes.loadCode(for: account) == nil else { return false }
            for deviceID in try stores.passphrases.deviceIDs(for: account) + [recovery.deviceID] {
                try stores.passphrases.clear(for: account, deviceID: deviceID)
            }
            stores.pending.clearStoragePending(for: account.userID, deviceID: recovery.deviceID)
            stores.letGo.set(nil, for: session)
            try stores.passphrases.markSetupNeeded(for: account, deviceID: recovery.deviceID)
            return true
        } catch {
            WitlyLog.error("Starting fresh: the keychain didn't forget the old recovery code")
            return false
        }
    }
    
    private static let tries = 5
    
    private var session: Session {
        recovery.session
    }
    
    private var ownKeys: WitlyOwnKeys {
        recovery.stores.ownKeys
    }
}

/// Remembers on the phone that `WitlyStartFresh` has begun and isn't finished.
struct WitlyStartFreshMark {
    nonisolated enum State: String {
        /// The homeserver may have the new identity or not, and the old backup may be there or not. It takes a new sign-in to go on.
        case begun
        /// It has the new one, and the old backup and recovery are gone. Only the new code is missing.
        case accepted
    }
    
    let session: Session
    let defaults: UserDefaults
    
    static func key(_ userID: String, _ deviceID: String) -> String {
        "witly.startFresh.\(userID).\(deviceID)"
    }
    
    var state: State? {
        saved?["state"].flatMap(State.init)
    }
    
    /// The identity that the account had. While the homeserver still has it nothing has changed.
    var before: WitlyOwnKeys.AccountIdentity? {
        saved?["before"].map { $0.isEmpty ? .missing : .masterKey($0) }
    }
    
    /// The key of the recovery that the account had, empty if it had none.
    var recoveryKeyID: String? {
        saved?["recoveryKeyID"]
    }
    
    /// What the homeserver's clock said just before, in milliseconds since 1970. Nil if it didn't say.
    var time: Int64? {
        saved?["time"].flatMap { Int64($0) }
    }
    
    /// What the account had counts only the first time. Later it can be of an earlier try.
    func begin(before: WitlyOwnKeys.AccountIdentity, recoveryKeyID: String, time: Int64? = nil) {
        let masterKey = switch self.before ?? before {
        case .masterKey(let key): key // The public part.
        case .missing: ""
        }
        var saved = ["state": State.begun.rawValue, "before": masterKey, "recoveryKeyID": self.recoveryKeyID ?? recoveryKeyID]
        saved["time"] = (self.time ?? time).map { "\($0)" }
        defaults.set(saved, forKey: key)
    }
    
    func accept() {
        var accepted = ["state": State.accepted.rawValue]
        accepted["time"] = saved?["time"]
        defaults.set(accepted, forKey: key)
    }
    
    func clear() {
        defaults.removeObject(forKey: key)
    }
    
    private var saved: [String: String]? {
        defaults.dictionary(forKey: key) as? [String: String]
    }
    
    private var key: String {
        Self.key(session.userId, session.deviceId)
    }
}

/// Time from iOS to go on while the phone is locked or the app is left, about half a minute.
private final class WitlyBackgroundTime {
    private var task = UIBackgroundTaskIdentifier.invalid
    
    init() {
        task = UIApplication.shared.beginBackgroundTask { [weak self] in self?.end() }
    }
    
    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

/// Asks whoever holds the phone for Face ID, Touch ID or the passcode. This is the one place that decides about a phone without a passcode:
/// it can't ask, so it refuses.
struct WitlyOwnerQuestion {
    var makeContext: () -> LAContext = { LAContext() }
    
    var hasPasscode: Bool {
        makeContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }
    
    func isConfirmed(reason: String = UntranslatedL10n.screenWitlyStartFreshReason) async -> Bool {
        guard hasPasscode else { return false }
        return await (try? makeContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }
}
