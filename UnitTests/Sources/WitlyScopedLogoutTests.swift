//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
@preconcurrency import KeychainAccess
import struct MatrixRustSDK.FileInfo
import os
import SwiftUI
import Testing

/// Every token here is generated at runtime and every request goes to a stubbed `URLProtocol`:
/// nothing talks to a real Supabase project.
struct WitlyScopedLogoutTests {
    // MARK: - Supabase request shape
    
    @Test
    func revocationUsesLocalScopeAndTheCurrentBearerOnly() async throws {
        let harness = Harness()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        let result = await harness.service.revokeCurrentSession(accessToken: "access-token-under-test")
        
        #expect(result == .revoked)
        let request = try #require(harness.stub.requests(path: Harness.logoutPath).first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.query == "scope=local")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-token-under-test")
        #expect(harness.stub.allRequests.count == 1)
    }
    
    @Test
    func revocationClassifiesServerAndTransportOutcomes() async {
        let harness = Harness()
        
        for status in [400, 401, 403, 404, 503] {
            harness.stub.respond(path: Harness.logoutPath, status: status)
            #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .failed, "bare \(status) must stay unconfirmed")
        }
        
        harness.stub.respond(path: Harness.logoutPath, status: 403, body: Data(#"{"error_code":"bad_jwt"}"#.utf8))
        #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .failed)
        
        harness.stub.respond(path: Harness.logoutPath, status: 403, body: Data(#"{"error_code":"session_not_found"}"#.utf8))
        #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .alreadyInvalid)
        
        harness.stub.respond(path: Harness.logoutPath, error: URLError(.notConnectedToInternet))
        #expect(await harness.service.revokeCurrentSession(accessToken: "a") == .failed)
    }
    
    // MARK: - Explicit sign-out
    
    @Test
    func explicitSignOutClearsLocalSessionAndRevokesOnlyThisSession() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        let session = harness.makeSession()
        let signedIn = harness.freshSession()
        await session.establish(from: signedIn)
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .revoked, localCleared: true))
        #expect(outcome.isFullyConfirmed)
        #expect(harness.persistence.load() == nil)
        #expect(await session.isAuthenticated == false)
        #expect(harness.stub.requests(path: Harness.logoutPath).count == 1)
        #expect(harness.stub.requests(path: Harness.logoutPath).first?.url?.query == "scope=local")
        #expect(harness.stub.requests(path: Harness.logoutPath).first?.value(forHTTPHeaderField: "Authorization") == "Bearer \(signedIn.accessToken)")
        #expect(harness.stub.requests(path: Harness.tokenPath).isEmpty)
    }
    
    @Test
    func offlineSignOutStillClearsLocalAndReportsUnconfirmed() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.logoutPath, error: URLError(.notConnectedToInternet))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .unconfirmed, localCleared: true))
        #expect(outcome.isFullyConfirmed == false)
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func signOutWithoutASessionSendsNothing() async {
        let harness = Harness()
        let session = harness.makeSession()
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome.serverRevocation == .noSession)
        #expect(harness.stub.allRequests.isEmpty)
    }
    
    @Test
    func expiredAccessTokenIsRefreshedBeforeRevocation() async throws {
        let harness = Harness()
        let rotated = harness.freshSession()
        try harness.stub.respond(path: Harness.tokenPath, status: 200, body: JSONEncoder().encode(rotated))
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome.serverRevocation == .revoked)
        #expect(harness.stub.requests(path: Harness.logoutPath).first?.value(forHTTPHeaderField: "Authorization") == "Bearer \(rotated.accessToken)")
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func provenDeadRefreshTokenDuringSignOutCountsAsAlreadyRevoked() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 400, body: Data(#"{"error_code":"refresh_token_not_found"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .alreadyInvalid, localCleared: true))
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
    }
    
    @Test
    func ambiguousRefreshRejectionDuringSignOutIsUnconfirmed() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 401)
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        let outcome = await session.signOutCurrentSession()
        
        #expect(outcome == WitlySignOutOutcome(serverRevocation: .unconfirmed, localCleared: true))
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
    }
    
    // MARK: - No resurrection
    
    @Test
    func refreshFinishingAfterSignOutCannotRestoreCredentials() async throws {
        let harness = Harness()
        try harness.stub.respond(path: Harness.tokenPath, status: 200, body: JSONEncoder().encode(harness.freshSession()), hold: true)
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        let refreshing = harness.makeSession()
        let signingOut = harness.makeSession()
        await refreshing.establish(from: harness.freshSession())
        
        let refresh = Task { try await refreshing.forceRefresh() }
        try await harness.stub.waitUntilRequested(path: Harness.tokenPath)
        _ = await signingOut.signOutCurrentSession()
        harness.stub.release()
        
        await #expect(throws: SupabaseAuthError.self) { try await refresh.value }
        #expect(harness.persistence.load() == nil)
        #expect(await refreshing.isAuthenticated == false)
    }
    
    @Test
    func staleRejectedRefreshDoesNotRemoveANewerSession() async throws {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 400, hold: true)
        let refreshing = harness.makeSession()
        let signingIn = harness.makeSession()
        await refreshing.establish(from: harness.freshSession(expiresIn: 0))
        
        let refresh = Task { try await refreshing.forceRefresh() }
        try await harness.stub.waitUntilRequested(path: Harness.tokenPath)
        let replacement = harness.freshSession()
        await signingIn.establish(from: replacement)
        harness.stub.release()
        
        await #expect(throws: SupabaseAuthError.self) { try await refresh.value }
        #expect(harness.persistence.load()?.supabaseToken == replacement.accessToken)
    }
    
    @Test
    func definitiveRefreshRejectionStillClearsLocallyWithoutContactingLogout() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 401)
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        await #expect(throws: SupabaseAuthError.self) { try await session.forceRefresh() }
        
        #expect(harness.persistence.load() == nil)
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
    }
    
    // MARK: - Intent
    
    @Test
    func onlyExplicitIntentRevokes() async {
        let signer = RecordingSigner()
        let handler = WitlyExplicitLogoutHandler(signer: signer)
        
        #expect(await handler.completeLogout(intent: .system) == nil)
        #expect(await handler.completeLogout(intent: .accountDeleted) == nil)
        #expect(signer.callCount == 0)
        
        #expect(await handler.completeLogout(intent: .explicitCustomerRequest) != nil)
        #expect(signer.callCount == 1)
        
        // The user asked for it on another device.
        #expect(await handler.completeLogout(intent: .signInRefused) != nil)
        #expect(signer.callCount == 2)
    }
    
    @Test
    func intentIsConsumedExactlyOnce() {
        var tracker = WitlyLogoutIntentTracker()
        #expect(tracker.consume() == .system)
        
        tracker.markExplicit()
        #expect(tracker.consume() == .explicitCustomerRequest)
        #expect(tracker.consume() == .system)
    }
}

// MARK: - Deleted account

struct WitlyDeletedAccountPresenceTests {
    private static let userPath = "/auth/v1/user"
    
    @Test
    func noSessionCountsAsGone() async {
        let harness = Harness()
        
        #expect(await harness.makeSession().accountPresence() == .gone)
        #expect(harness.stub.allRequests.isEmpty)
    }
    
    @Test
    func existingUserIsPresent() async {
        let harness = Harness()
        harness.stub.respond(path: Self.userPath, status: 200, body: Data(#"{"id":"user-1"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        #expect(await session.accountPresence() == .present)
        #expect(await session.isAuthenticated)
    }
    
    @Test
    func userNotFoundIsDeletedAndClearsTheLocalSession() async {
        let harness = Harness()
        harness.stub.respond(path: Self.userPath, status: 403, body: Data(#"{"error_code":"user_not_found"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        #expect(await session.accountPresence() == .deleted)
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func aRefreshRejectionThatRemovedTheSessionIsGone() async {
        let harness = Harness()
        harness.stub.respond(path: Harness.tokenPath, status: 400, body: Data(#"{"error_code":"refresh_token_not_found"}"#.utf8))
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession(expiresIn: 0))
        
        #expect(await session.accountPresence() == .gone)
        #expect(harness.persistence.load() == nil)
    }
    
    @Test
    func ambiguousAndTransientFailuresConcludeNothing() async {
        let harness = Harness()
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        
        for status in [401, 403, 404, 500, 503] {
            harness.stub.respond(path: Self.userPath, status: status)
            #expect(await session.accountPresence() == .unknown, "a bare \(status) must not sign anyone out")
        }
        
        harness.stub.respond(path: Self.userPath, status: 403, body: Data(#"{"error_code":"bad_jwt"}"#.utf8))
        #expect(await session.accountPresence() == .unknown)
        
        harness.stub.respond(path: Self.userPath, error: URLError(.notConnectedToInternet))
        #expect(await session.accountPresence() == .unknown)
        
        #expect(harness.persistence.load() != nil)
    }
}

@MainActor
struct WitlyDeletedAccountWatcherTests {
    private actor ScriptedChecker: WitlyAccountPresenceChecking {
        private var results: [WitlyAccountPresence]
        private(set) var checkCount = 0
        
        init(_ results: [WitlyAccountPresence]) {
            self.results = results
        }
        
        func accountPresence() async -> WitlyAccountPresence {
            checkCount += 1
            return results.isEmpty ? .present : results.removeFirst()
        }
    }
    
    private final class Counter {
        private(set) var intents = [WitlyLogoutIntent]()
        var value: Int {
            intents.count
        }
        
        func add(_ intent: WitlyLogoutIntent) {
            intents.append(intent)
        }
    }
    
    @Test
    func signsOutOnceWhenTheAccountIsGone() async throws {
        let checker = ScriptedChecker([.gone])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker, sleep: { _ in }, onAccountGone: { signOuts.add($0) })
        
        watcher.homeserverBecameUnreachable()
        watcher.homeserverBecameUnreachable()
        try await waitUntil { signOuts.value > 0 }
        try await Task.sleep(for: .milliseconds(50))
        
        #expect(signOuts.intents == [.system], "a rejected sign-in doesn't prove that the account is deleted")
        #expect(await checker.checkCount == 1)
    }
    
    @Test
    func saysWhenTheAccountIsCertainlyDeleted() async throws {
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: ScriptedChecker([.deleted]), sleep: { _ in }, onAccountGone: { signOuts.add($0) })
        
        watcher.homeserverBecameUnreachable()
        try await waitUntil { signOuts.value > 0 }
        #expect(signOuts.intents == [.accountDeleted])
    }
    
    @Test
    func keepsCheckingWhileTheAnswerIsUnclear() async throws {
        let checker = ScriptedChecker([.unknown, .present, .gone])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker, sleep: { _ in }, onAccountGone: { signOuts.add($0) })
        
        watcher.homeserverBecameUnreachable()
        try await waitUntil { signOuts.value > 0 }
        
        #expect(await checker.checkCount == 3)
    }
    
    @Test
    func neverSignsOutWhileAccountIsPresent() async throws {
        let checker = ScriptedChecker([.present, .present])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker, sleep: { _ in }, onAccountGone: { signOuts.add($0) })
        
        watcher.homeserverBecameUnreachable()
        try await waitUntil { await checker.checkCount >= 2 }
        watcher.homeserverRecovered()
        
        #expect(signOuts.value == 0)
    }
    
    @Test
    func recoveryStopsTheChecksBeforeTheyRun() async throws {
        let checker = ScriptedChecker([.gone])
        let signOuts = Counter()
        let watcher = WitlyDeletedAccountWatcher(checker: checker,
                                                 sleep: { _ in try await Task.sleep(for: .seconds(60)) },
                                                 onAccountGone: { signOuts.add($0) })
        
        watcher.homeserverBecameUnreachable()
        watcher.homeserverRecovered()
        try await Task.sleep(for: .milliseconds(100))
        
        #expect(await checker.checkCount == 0)
        #expect(signOuts.value == 0)
    }
    
    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<300 {
            if await condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting")
    }
}

// MARK: - What stays on the phone

/// Every store has a Keychain service of its own here, and every file a folder of its own.
@MainActor
final class WitlySignOutCleanupTests {
    private let harness = Harness()
    private let account = WitlyCanonicalAccount(userID: "@user:one.example.com", homeserverURL: "https://one.example.com")
    private let otherAccount = WitlyCanonicalAccount(userID: "@user:two.example.com", homeserverURL: "https://two.example.com")
    private let deviceID = "instleaving"
    private let otherDeviceID = "instother"
    private let otherUserID = "other-user"
    private let code = "synthetic-recovery-code"
    
    private let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
    private let files: WitlyCreationFiles
    private let secrets = WitlyInstallationCredentialStore(keychainService: "tests.\(UUID().uuidString)")
    private let identities = WitlyCryptoIdentityStore(keychainService: "tests.\(UUID().uuidString)")
    private let staged = WitlyRecoveryPassphraseStagingStore(service: "tests.\(UUID().uuidString)")
    private let pending = WitlyRecoveryStoragePendingIndicatorStore(service: "tests.\(UUID().uuidString)")
    private let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
    private let keptQuestions = Keychain(service: "tests.\(UUID().uuidString)")
    private let defaultsName = "tests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    
    private var userID = ""
    private var secret: WitlyInstallationSecret?
    private var otherSecret: WitlyInstallationSecret?
    private var forgottenSentFiles = 0
    
    init() {
        files = WitlyCreationFiles(directory: directory)
        defaults = UserDefaults(suiteName: defaultsName)!
    }
    
    deinit {
        try? FileManager.default.removeItem(at: directory)
        UserDefaults.standard.removePersistentDomain(forName: defaultsName)
        for account in [account, otherAccount] {
            codes.removeCode(for: account)
        }
    }
    
    // MARK: The three ways out
    
    @Test
    func aLogoutKeepsOnlyTheRecoveryCode() async throws {
        let cleanup = try await signedIn()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        let outcome = await cleanup.finish(departure(.explicitCustomerRequest))
        
        #expect(outcome.signOut?.serverRevocation == .revoked)
        #expect(!outcome.wasSignedOutElsewhere)
        try expectOnlyTheRecoveryCodeIsLeft()
        try expectTheOtherAccountIsUntouched()
    }
    
    @Test
    func aDeletedAccountLeavesNothing() async throws {
        let cleanup = try await signedIn()
        // Left by an earlier sign-in, as it may have been the only key.
        _ = try staged.stagePassphraseIfNeeded("earlier-code", for: account, deviceID: "instearlier")
        // The deletion screen ends the sign-in first, and the homeserver is gone.
        await harness.makeSession().clear()
        
        let outcome = await cleanup.finish(departure(.accountDeleted, isDeviceLoggedOut: false))
        
        #expect(outcome.signOut == nil)
        #expect(harness.stub.requests(path: Harness.logoutPath).isEmpty)
        try expectOnlyTheRecoveryCodeIsLeft(isLeft: false)
        #expect(try staged.deviceIDs(for: account).isEmpty)
        #expect(try staged.deviceIDs(for: otherAccount) == [otherDeviceID])
        try expectTheOtherAccountIsUntouched()
    }
    
    /// "If you log out, sign in again on this phone first." The user hasn't seen the new code, and nobody may know yet whether it counts.
    /// "Forgot PIN?" counts as the system's sign-out, and "Log out" on both pages about the identity as the user's.
    @Test(arguments: [WitlyLogoutIntent.system, .explicitCustomerRequest], [true, false])
    func theNextSignInTriesANewCodeThatNobodyHasSeen(intent: WitlyLogoutIntent, isDeviceLoggedOut: Bool) async throws {
        let cleanup = try await signedIn()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        #expect(WitlyRecoveryCodeKeeper(account: account, deviceID: deviceID, store: codes, staged: staged, pendingIndicator: pending).stage("new-code"))
        
        _ = await cleanup.finish(departure(intent, isDeviceLoggedOut: isDeviceLoggedOut))
        
        #expect(await nextSignIn().confirmDevice() == .confirmed)
    }
    
    @Test
    func aDeletedAccountLeavesNoNewCodeEither() async throws {
        let cleanup = try await signedIn()
        #expect(WitlyRecoveryCodeKeeper(account: account, deviceID: deviceID, store: codes, staged: staged, pendingIndicator: pending).stage("new-code"))
        
        _ = await cleanup.finish(departure(.accountDeleted, isDeviceLoggedOut: false))
        
        #expect(await nextSignIn().confirmDevice() == .notSaved)
    }
    
    /// "Confirm your digital identity" after the next sign-in does this by itself. Only the new code works.
    private func nextSignIn() -> WitlySavedRecoveryCode {
        WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged) { $0.rawValue == "new-code" }
    }
    
    @Test(arguments: [WitlyLogoutIntent.system, .signInRefused])
    func aSignOutFromAnotherDeviceIsLikeALogout(intent: WitlyLogoutIntent) async throws {
        let cleanup = try await signedIn(isSignedOutElsewhere: true)
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        // The homeserver no longer knows the device, so it doesn't confirm a logout.
        let outcome = await cleanup.finish(departure(intent, isDeviceLoggedOut: false))
        
        #expect(outcome.wasSignedOutElsewhere)
        try expectOnlyTheRecoveryCodeIsLeft()
        try expectTheOtherAccountIsUntouched()
    }
    
    // MARK: What has to stay
    
    @Test
    func aPassingFailureKeepsTheSignInAndTheDevice() async throws {
        let cleanup = try await signedIn()
        
        let outcome = await cleanup.finish(departure(.system, isDeviceLoggedOut: false))
        
        #expect(outcome.signOut == nil)
        #expect(!outcome.wasSignedOutElsewhere)
        #expect(harness.persistence.load() != nil)
        #expect(try secrets.secret(forSupabaseUserID: userID) == secret)
        #expect(identities.hasLostIdentity(deviceID: deviceID))
        #expect(!hasFiles)
    }
    
    @Test
    func anOfflineLogoutKeepsWhatLogsTheOldDeviceOutLater() async throws {
        let cleanup = try await signedIn()
        harness.stub.respond(path: Harness.logoutPath, error: URLError(.notConnectedToInternet))
        
        let outcome = await cleanup.finish(departure(.explicitCustomerRequest, isDeviceLoggedOut: false))
        
        #expect(outcome.signOut?.isFullyConfirmed == false)
        #expect(harness.persistence.load() == nil)
        #expect(try secrets.secret(forSupabaseUserID: userID) == secret)
        #expect(identities.hasLostIdentity(deviceID: deviceID))
    }
    
    @Test
    func aPassphraseWithoutAnotherCopyStaysUnlessTheAccountIsDeleted() async throws {
        let cleanup = try await signedIn(savesCode: false)
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        _ = await cleanup.finish(departure(.explicitCustomerRequest))
        #expect(try staged.stagedPassphrase(for: account, deviceID: deviceID) == code)
        #expect(try staged.hasAttemptedMarker(for: account, deviceID: deviceID))
        #expect(pending.isStoragePending(for: account.userID, deviceID: deviceID))
        
        _ = await cleanup.finish(departure(.accountDeleted))
        #expect(try staged.stagedPassphrase(for: account, deviceID: deviceID) == nil)
        #expect(!pending.isStoragePending(for: account.userID, deviceID: deviceID))
    }
    
    @Test
    func aLogoutKeepsThePassphrasesOfEarlierSignIns() async throws {
        let cleanup = try await signedIn()
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        _ = try staged.stagePassphraseIfNeeded("earlier-code", for: account, deviceID: "instearlier")
        _ = try staged.claimAttemptedMarker(for: account, deviceID: "instearlier")
        
        _ = await cleanup.finish(departure(.explicitCustomerRequest))
        
        // This sign-in's own one is saved as the recovery code, so only that goes.
        #expect(try staged.deviceIDs(for: account) == ["instearlier"])
        #expect(try staged.stagedPassphrase(for: account, deviceID: "instearlier") == "earlier-code")
        #expect(try staged.hasAttemptedMarker(for: account, deviceID: "instearlier"))
        _ = await cleanup.finish(departure(.accountDeleted))
        #expect(try staged.deviceIDs(for: account).isEmpty)
    }
    
    @Test
    func aPassphraseThatDiffersFromTheSavedCodeStays() async throws {
        let cleanup = try await signedIn(savesCode: false)
        try codes.saveCode(.init(rawValue: "another-code"), for: account)
        
        _ = await cleanup.finish(departure(.system))
        #expect(try staged.stagedPassphrase(for: account, deviceID: deviceID) == code)
    }
    
    @Test
    func aPassphraseThatWasNeverUsedGoes() async throws {
        let cleanup = try await signedIn(savesCode: false)
        try staged.clear(for: account, deviceID: deviceID)
        _ = try staged.stagePassphraseIfNeeded(code, for: account, deviceID: deviceID)
        
        _ = await cleanup.finish(departure(.system))
        #expect(try staged.stagedPassphrase(for: account, deviceID: deviceID) == nil)
    }
    
    @Test
    func keysThatAreStillThereKeepTheirDevice() async throws {
        let cleanup = try await signedIn()
        let directories = SessionDirectories()
        try FileManager.default.createDirectory(at: directories.dataDirectory, withIntermediateDirectories: true)
        try Data().write(to: directories.dataDirectory.appending(component: "matrix-sdk-crypto.sqlite3"))
        defer { try? directories.delete() }
        identities.save(.init(sessionDirectories: directories, passphrase: Data("test".utf8)), deviceID: deviceID)
        
        _ = await cleanup.finish(departure(.system))
        #expect(identities.load(deviceID: deviceID) != nil)
        #expect(try secrets.secret(forSupabaseUserID: userID) == secret)
    }
    
    // MARK: Asking the server
    
    @Test
    func onlyTheAnswerThatTheDeviceWasSignedOutCounts() async {
        func isRefused(_ error: Error?) async -> Bool {
            await WitlySignOutCleanup.isRefusedAsSignedOut {
                if let error {
                    throw error
                }
            }
        }
        #expect(await isRefused(AGChatAPIError(status: 403, detail: "", code: "device_signed_out")))
        #expect(await !isRefused(nil))
        #expect(await !isRefused(AGChatAPIError(status: 403, detail: "")))
        #expect(await !isRefused(AGChatAPIError(status: 401, detail: "")))
        #expect(await !isRefused(AGChatAPIError(status: 503, detail: "")))
        #expect(await !isRefused(URLError(.notConnectedToInternet)))
    }
    
    @Test
    func aServerThatDoesNotAnswerIsNotWaitedFor() async {
        let isRefused = await WitlySignOutCleanup.isRefusedAsSignedOut(timeout: .milliseconds(20)) {
            try await Task.sleep(for: .seconds(60))
        }
        #expect(!isRefused)
    }
    
    // MARK: Files
    
    @Test
    func aFileThatArrivesAfterTheSignOutIsNotKept() throws {
        let round = files.round
        files.removeAll()
        let late = try addFile(to: files.downloads)
        #expect(throws: CancellationError.self) { try files.keep(late, from: round) }
        #expect(!hasFiles)
        
        let current = try addFile(to: files.downloads)
        #expect(try files.keep(current, from: files.round) == current)
        #expect(hasFiles)
    }
    
    @Test
    func olderFilesAreRemovedOnce() throws {
        let name = "tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        
        try addFile(to: files.downloads)
        WitlySignOutCleanup.removeFilesOnce(files: files, defaults: defaults)
        #expect(!hasFiles)
        
        try addFile(to: files.downloads)
        WitlySignOutCleanup.removeFilesOnce(files: files, defaults: defaults)
        #expect(hasFiles)
    }
    
    // MARK: - Helpers
    
    /// Two accounts have used this phone. The files of the first one's chats are gone already, as after `UserSessionStore.logout`.
    private func signedIn(savesCode: Bool = true, isSignedOutElsewhere: Bool = false) async throws -> WitlySignOutCleanup {
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        userID = try #require(await session.userID)
        secret = try secrets.secret(forSupabaseUserID: userID)
        otherSecret = try secrets.secret(forSupabaseUserID: otherUserID)
        
        for (account, deviceID) in [(account, deviceID), (otherAccount, otherDeviceID)] {
            identities.save(.init(sessionDirectories: SessionDirectories(), passphrase: Data("test".utf8)), deviceID: deviceID)
            _ = try staged.stagePassphraseIfNeeded(code, for: account, deviceID: deviceID)
            _ = try staged.claimAttemptedMarker(for: account, deviceID: deviceID)
            try pending.markStoragePending(for: account.userID, deviceID: deviceID)
            defaults.set("7", forKey: WitlyBackupLetGo.key(account.userID, deviceID))
            defaults.set(true, forKey: WitlyBackupChoice.everyKeyMark(account.userID, deviceID))
            defaults.set(true, forKey: WitlyBackupChoice.withoutCodeMark(account.userID, deviceID))
            defaults.set(WitlyUnclearCode.first.rawValue, forKey: WitlyBackupChoice.unclearCodeMark(account.userID, deviceID))
            defaults.set(["state": "begun"], forKey: WitlyStartFreshMark.key(account.userID, deviceID))
            if savesCode {
                try codes.saveCode(.init(rawValue: code), for: account)
            }
        }
        try addFile(to: files.downloads)
        try addFile(to: files.markedCopies)
        
        let cleanup = WitlySignOutCleanup(session: session, isSignedOutElsewhere: { isSignedOutElsewhere }, files: files,
                                          installationSecrets: secrets, cryptoIdentities: identities, stagedPassphrases: staged,
                                          pendingIndicator: pending, recoveryCodes: codes, keptQuestions: keptQuestions,
                                          askDrafts: directory, defaults: defaults,
                                          forgetSentFiles: { [weak self] in self?.forgottenSentFiles += 1 })
        WitlyAcceptedDeletion(userID: account.userID, defaults: defaults).remember(.now)
        for userID in [account.userID, otherAccount.userID] {
            WitlyAIDeviceStore(userID: userID, defaults: defaults).save(nil)
            WitlyAnsweredMessages(userID: userID, defaults: defaults).answered(.distantFuture, in: "!a:b")
            WitlyKeptQuestions(userID: userID, keychain: keptQuestions)
                .keep(.init(request: .init(streamKey: "key"), question: "Who is in?", conversationID: "1", roomID: nil))
            WitlyAskDrafts(userID: userID, directory: directory).keep("Who is in?", for: .inbox)
            _ = WitlyLowCreditsMemory(userID: userID, defaults: defaults).take(now: .now)
            let swipeHint = WitlySwipeHintMemory(userID: userID, defaults: defaults)
            swipeHint.shown()
            swipeHint.swiped()
            WitlyPopularTabMemory(userID: userID, defaults: defaults).kind = .meme
        }
        WitlyCreationMemory(userID: account.userID, defaults: defaults).asked(for: "creation")
        WitlyLeftLogins(defaults: defaults).started("login", service: .whatsapp)
        WitlyUnfinishedSetup(defaults: defaults).begin(userID: userID)
        WitlyUnfinishedSetup(defaults: defaults).leave(matrixUserID: account.userID)
        await cleanup.sessionStarted()
        return cleanup
    }
    
    private func departure(_ intent: WitlyLogoutIntent, isDeviceLoggedOut: Bool = true) -> WitlySignOutCleanup.Departure {
        .init(account: account, deviceID: deviceID, intent: intent, isDeviceLoggedOut: isDeviceLoggedOut)
    }
    
    private func expectOnlyTheRecoveryCodeIsLeft(isLeft: Bool = true, sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(harness.persistence.load() == nil, sourceLocation: sourceLocation)
        #expect(!hasFiles, sourceLocation: sourceLocation)
        #expect(forgottenSentFiles == 1, sourceLocation: sourceLocation)
        #expect(WitlyAcceptedDeletion(userID: account.userID, defaults: defaults).date == nil, sourceLocation: sourceLocation)
        #expect(WitlyAnsweredMessages(userID: account.userID, defaults: defaults).date(for: "!a:b") != .distantFuture, sourceLocation: sourceLocation)
        #expect(WitlyLowCreditsMemory(userID: account.userID, defaults: defaults).take(now: .now), sourceLocation: sourceLocation)
        let swipeHint = WitlySwipeHintMemory(userID: account.userID, defaults: defaults)
        #expect(swipeHint.count == 0 && !swipeHint.hasSwiped, sourceLocation: sourceLocation)
        #expect(WitlyPopularTabMemory(userID: account.userID, defaults: defaults).kind == .gif, sourceLocation: sourceLocation)
        #expect(WitlyAIDeviceStore(userID: account.userID, defaults: defaults).record == nil, sourceLocation: sourceLocation)
        #expect(defaults.data(forKey: WitlyLeftLogins.key) == nil, sourceLocation: sourceLocation)
        #expect(WitlyUnfinishedSetup(defaults: defaults).userID == nil, sourceLocation: sourceLocation)
        #expect(WitlyUnfinishedSetup(defaults: defaults).leftMatrixUserID == nil, sourceLocation: sourceLocation)
        #expect(!WitlyCreationMemory(userID: account.userID, defaults: defaults).isAwaited("creation"), sourceLocation: sourceLocation)
        #expect(WitlyKeptQuestions(userID: account.userID, keychain: keptQuestions).questions.isEmpty, sourceLocation: sourceLocation)
        #expect(WitlyAskDrafts(userID: account.userID, directory: directory).text(for: .inbox).isEmpty, sourceLocation: sourceLocation)
        #expect(try secrets.secret(forSupabaseUserID: userID) != secret, "a new one is made", sourceLocation: sourceLocation)
        #expect(!identities.hasLostIdentity(deviceID: deviceID), sourceLocation: sourceLocation)
        #expect(try staged.stagedPassphrase(for: account, deviceID: deviceID) == nil, sourceLocation: sourceLocation)
        #expect(try !staged.hasAttemptedMarker(for: account, deviceID: deviceID), sourceLocation: sourceLocation)
        #expect(!pending.isStoragePending(for: account.userID, deviceID: deviceID), sourceLocation: sourceLocation)
        #expect(defaults.string(forKey: WitlyBackupLetGo.key(account.userID, deviceID)) == nil, sourceLocation: sourceLocation)
        #expect(!defaults.bool(forKey: WitlyBackupChoice.everyKeyMark(account.userID, deviceID)), sourceLocation: sourceLocation)
        #expect(!defaults.bool(forKey: WitlyBackupChoice.withoutCodeMark(account.userID, deviceID)), sourceLocation: sourceLocation)
        #expect(defaults.string(forKey: WitlyBackupChoice.unclearCodeMark(account.userID, deviceID)) == nil, sourceLocation: sourceLocation)
        #expect(defaults.dictionary(forKey: WitlyStartFreshMark.key(account.userID, deviceID)) == nil, sourceLocation: sourceLocation)
        #expect(try codes.loadCode(for: account) == (isLeft ? .init(rawValue: code) : nil), sourceLocation: sourceLocation)
    }
    
    private func expectTheOtherAccountIsUntouched(sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(try secrets.secret(forSupabaseUserID: otherUserID) == otherSecret, sourceLocation: sourceLocation)
        #expect(identities.hasLostIdentity(deviceID: otherDeviceID), sourceLocation: sourceLocation)
        #expect(WitlyAnsweredMessages(userID: otherAccount.userID, defaults: defaults).date(for: "!a:b") == .distantFuture, sourceLocation: sourceLocation)
        #expect(WitlyKeptQuestions(userID: otherAccount.userID, keychain: keptQuestions).questions.count == 1, sourceLocation: sourceLocation)
        #expect(WitlyAskDrafts(userID: otherAccount.userID, directory: directory).text(for: .inbox) == "Who is in?", sourceLocation: sourceLocation)
        #expect(!WitlyLowCreditsMemory(userID: otherAccount.userID, defaults: defaults).take(now: .now), sourceLocation: sourceLocation)
        #expect(WitlySwipeHintMemory(userID: otherAccount.userID, defaults: defaults).hasSwiped, sourceLocation: sourceLocation)
        #expect(WitlyPopularTabMemory(userID: otherAccount.userID, defaults: defaults).kind == .meme, sourceLocation: sourceLocation)
        #expect(WitlyAIDeviceStore(userID: otherAccount.userID, defaults: defaults).record != nil, sourceLocation: sourceLocation)
        #expect(try staged.stagedPassphrase(for: otherAccount, deviceID: otherDeviceID) == code, sourceLocation: sourceLocation)
        #expect(pending.isStoragePending(for: otherAccount.userID, deviceID: otherDeviceID), sourceLocation: sourceLocation)
        #expect(defaults.string(forKey: WitlyBackupLetGo.key(otherAccount.userID, otherDeviceID)) == "7", sourceLocation: sourceLocation)
        #expect(defaults.bool(forKey: WitlyBackupChoice.everyKeyMark(otherAccount.userID, otherDeviceID)), sourceLocation: sourceLocation)
        #expect(defaults.bool(forKey: WitlyBackupChoice.withoutCodeMark(otherAccount.userID, otherDeviceID)), sourceLocation: sourceLocation)
        #expect(defaults.string(forKey: WitlyBackupChoice.unclearCodeMark(otherAccount.userID, otherDeviceID)) == "first", sourceLocation: sourceLocation)
        #expect(try codes.loadCode(for: otherAccount) == .init(rawValue: code), sourceLocation: sourceLocation)
    }
    
    private var hasFiles: Bool {
        [files.downloads, files.markedCopies].contains {
            (try? FileManager.default.contentsOfDirectory(atPath: $0.path(percentEncoded: false)).isEmpty) == false
        }
    }
    
    @discardableResult
    private func addFile(to folder: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(component: "\(UUID().uuidString).jpg")
        try Data("synthetic".utf8).write(to: file)
        return file
    }
}

// MARK: - The sign-out in the app

/// Element's own `UserSessionManager` and `RootFlowCoordinator`, with Witly in them as in the app.
struct WitlySignOutFlowTests {
    private let userID = "@leaving:example.com"
    private let harness = Harness()
    private let navigationRootCoordinator = NavigationRootCoordinator()
    private let userIndicatorController = UserIndicatorControllerMock()
    private let userSessionStore = UserSessionStoreMock()
    private let clientProxy: ClientProxyMock
    private let userSession: UserSessionMock
    private let manager: UserSessionManager
    private let witly: WitlyRootFlow
    private let rootFlowCoordinator: RootFlowCoordinator
    /// Another one, as after a new start of the app.
    private let makeRootFlowCoordinator: () -> RootFlowCoordinator
    private let appSettings = AppSettings.volatile()
    private let verificationActions = PassthroughSubject<SessionVerificationManagerAction, Never>()
    private let answer = Answer()
    private let assistant = WitlyAssistant.inert()
    private let share = AppRoute.share(.text(roomID: nil, text: "Hello"))
    private let staged = WitlyRecoveryPassphraseStagingStore(service: "tests.\(UUID().uuidString)")
    private let pending = WitlyRecoveryStoragePendingIndicatorStore(service: "tests.\(UUID().uuidString)")
    private let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
    
    private final class Answer {
        var isSignedOutElsewhere = false
        var clearedCaches = 0
        var endOfLogin = WitlyChatLogin.End.signedOut
        /// What was on screen when the account started to leave its homeserver.
        var isPlaceholderShown = false
    }
    
    init() async {
        let session = harness.makeSession()
        await session.establish(from: harness.freshSession())
        let files = WitlyCreationFiles(directory: .temporaryDirectory.appending(component: UUID().uuidString))
        let cleanup = WitlySignOutCleanup(session: session, isSignedOutElsewhere: { [answer] in answer.isSignedOutElsewhere }, files: files,
                                          installationSecrets: .init(keychainService: "tests.\(UUID().uuidString)"),
                                          cryptoIdentities: .init(keychainService: "tests.\(UUID().uuidString)"),
                                          stagedPassphrases: staged,
                                          pendingIndicator: pending,
                                          recoveryCodes: codes,
                                          keptQuestions: .init(service: "tests.\(UUID().uuidString)"),
                                          askDrafts: .temporaryDirectory.appending(component: UUID().uuidString),
                                          // The app has one list for all. A sign-out here can go on into other tests, which would lose theirs.
                                          forgetSentFiles: { })
        witly = WitlyRootFlow(signOut: WitlySignOut(cleanup: cleanup) { [answer] in answer.clearedCaches += 1 }) { [assistant] _, _ in assistant }
        
        clientProxy = ClientProxyMock(.init(userID: userID, roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))))
        userSession = UserSessionMock(.init(clientProxy: clientProxy))
        Self.markFirstPagesAsSeen(in: userSession)
        let elementCallManager = ElementCallManagerMock(.init())
        let sessionVerificationManager = SessionVerificationManagerMock(.init(actionsPublisher: verificationActions.eraseToAnyPublisher()))
        userSessionStore.userIDs = []
        manager = UserSessionManager(userSessionStore: userSessionStore,
                                     userIDsSubject: .init([]),
                                     appSettings: appSettings,
                                     notificationManager: NotificationManagerMock(),
                                     liveLocationManager: LiveLocationManagerMock(),
                                     elementCallManager: elementCallManager,
                                     sessionVerificationManager: sessionVerificationManager,
                                     userSessionMigrator: UserSessionMigratorMock(.init()),
                                     signposter: Signposter(),
                                     witlySignOut: witly.signOut, witlyEndOfLogin: { [answer] _ in answer.endOfLogin })
        manager.addNewSession(userSession)
        
        let appMediator = AppMediatorMock(.init())
        (appMediator.windowManager as? WindowManagerMock)?.mainWindow = UIWindow()
        makeRootFlowCoordinator = { [navigationRootCoordinator, manager, appSettings, userIndicatorController, witly] in
            RootFlowCoordinator(navigationRootCoordinator: navigationRootCoordinator,
                                userSessionManager: manager,
                                elementCallManager: elementCallManager,
                                sessionVerificationManager: sessionVerificationManager,
                                appLockService: AppLockServiceMock.mock(),
                                bugReportService: BugReportServiceMock(.init()),
                                appMediator: appMediator,
                                appSettings: appSettings,
                                appHooks: AppHooks(),
                                analyticsService: AnalyticsServiceMock(.init()),
                                userIndicatorController: userIndicatorController,
                                targetContext: .mock,
                                witly: witly)
        }
        rootFlowCoordinator = makeRootFlowCoordinator()
        clientProxy.logoutClosure = { [answer, navigationRootCoordinator] in
            answer.isPlaceholderShown = navigationRootCoordinator.rootCoordinator is SplashScreenCoordinator
            return true
        }
        rootFlowCoordinator.handleAppRoute(.roomList, animated: false)
    }
    
    private var isOnboardingShown: Bool {
        let stack = navigationRootCoordinator.rootCoordinator as? NavigationStackCoordinator
        return stack?.rootCoordinator is WitlyOnboardingIntroCoordinator
    }
    
    /// "Send to another chat", and "Send" where no chat is known, from the button's action to Element's picker.
    /// Only the root flow has it since 26.12, and the chats tab stops the app on a share without a chat.
    @Test
    func sendingWithoutAChatOpensTheChatPicker() async throws {
        assistant.actions.send(.send(file: URL(filePath: "/moon.jpg"), roomID: nil))
        try await waitUntil { isChatPickerShown }
    }
    
    /// Such as from "Your creations" on the page about credits. A sheet of the root flow can't open over that of Settings.
    @Test(arguments: [true, false])
    func theChatPickerOpensInPlaceOfSettings(isSharedFromAnotherApp: Bool) async throws {
        rootFlowCoordinator.handleAppRoute(.settings, animated: false)
        #expect(tabCoordinator?.sheetCoordinator != nil)
        
        if isSharedFromAnotherApp {
            rootFlowCoordinator.handleAppRoute(share, animated: false)
        } else {
            assistant.actions.send(.send(file: URL(filePath: "/moon.jpg"), roomID: nil))
        }
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
        #expect(tabCoordinator?.sheetCoordinator == nil)
    }
    
    /// It closes that as well and waits once more.
    @Test
    func theChatPickerWaitsForASheetThatOpensMeanwhile() async throws {
        rootFlowCoordinator.handleAppRoute(.settings, animated: false)
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        #expect(tabCoordinator?.sheetCoordinator == nil)
        
        tabCoordinator?.setSheetCoordinator(BlankSheetCoordinator())
        try await waitUntil { tabCoordinator?.sheetCoordinator == nil }
        #expect(!isChatPickerShown) // It waits again.
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
    }
    
    @Test
    func theNewerOfTwoSharesStays() async throws {
        rootFlowCoordinator.handleAppRoute(.settings, animated: false)
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        rootFlowCoordinator.handleAppRoute(.share(.text(roomID: nil, text: "Newer")), animated: false)
        #expect(isChatPickerShown)
        let picker = navigationRootCoordinator.sheetCoordinator
        
        try await Task.sleep(for: .seconds(1)) // Longer than the first would wait.
        #expect(navigationRootCoordinator.sheetCoordinator === picker)
    }
    
    // MARK: Routes that wait
    
    /// Such as a photo shared to Witly from another app. Element's own sign-in drops it.
    @Test(arguments: [true, false])
    func aShareWhileSignedOutOpensTheChatPickerOnceAfterTheFirstPages(isStillLeaving: Bool) async throws {
        if isStillLeaving {
            clientProxy.logoutClosure = { [rootFlowCoordinator, share] in
                rootFlowCoordinator.handleAppRoute(share, animated: false)
                return true
            }
        }
        try await loseSession(userSession)
        if !isStillLeaving {
            rootFlowCoordinator.handleAppRoute(share, animated: false)
        }
        #expect(isOnboardingShown)
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
        
        let returning = signIn()
        #expect(!isOnboardingShown)
        try finishFirstPages { #expect(navigationRootCoordinator.sheetCoordinator == nil) }
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
        
        // It isn't asked for again.
        try await loseSession(returning)
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
        signIn(hasSeenFirstPages: true)
        #expect(tabCoordinator != nil)
        #expect(tabCoordinator?.fullScreenCoverCoordinator == nil)
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
    }
    
    @Test
    func aShareDuringTheFirstPagesWaitsForThem() async throws {
        try await loseSession(userSession)
        signIn()
        
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        try finishFirstPages { #expect(navigationRootCoordinator.sheetCoordinator == nil) }
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
    }
    
    /// A verification from another device is a sheet over the first pages, which stay as long as it is open. Element drops what comes then.
    @Test
    func aHeldShareWaitsForAVerificationToo() async throws {
        try await loseSession(userSession)
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        let returning = signIn()
        
        requestVerification(in: returning)
        let pages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        #expect(isVerificationShown(over: pages))
        
        try finishFirstPages(endsThem: false) {
            #expect(isVerificationShown(over: pages))
            #expect(navigationRootCoordinator.sheetCoordinator == nil)
        }
        try await Task.sleep(for: .seconds(1)) // Longer than it takes to open a route after the first pages.
        #expect(isVerificationShown(over: pages))
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
        
        pages.setSheetCoordinator(nil)
        #expect(tabCoordinator?.fullScreenCoverCoordinator == nil)
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
    }
    
    /// While Settings closes for it.
    @Test
    func aShareThatWaitsForRoomSurvivesASignOut() async throws {
        rootFlowCoordinator.handleAppRoute(.settings, animated: false)
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        try await loseSession(userSession)
        #expect(isOnboardingShown)
        try await Task.sleep(for: .seconds(1)) // Longer than it would have waited.
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
        
        signIn(hasSeenFirstPages: true)
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
    }
    
    @Test
    func aShareThatWaitsForRoomSurvivesAVerification() async throws {
        rootFlowCoordinator.handleAppRoute(.settings, animated: false)
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        requestVerification(in: userSession)
        #expect(isVerificationShown)
        try await Task.sleep(for: .seconds(1)) // Longer than it would have waited.
        #expect(isVerificationShown)
        
        navigationRootCoordinator.setSheetCoordinator(nil)
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
    }
    
    @Test
    func aShareWhileTheCacheIsClearedOpensTheChatPickerAfterwards() async throws {
        let restored = makeUserSession(userID: userID)
        Self.markFirstPagesAsSeen(in: restored)
        userSessionStore.restoreUserSessionUserIDReturnValue = .success(restored)
        clientProxy.clearCachesClosure = { [rootFlowCoordinator, navigationRootCoordinator, share] in
            rootFlowCoordinator.handleAppRoute(share, animated: false)
            #expect(navigationRootCoordinator.rootCoordinator is SplashScreenCoordinator)
            #expect(navigationRootCoordinator.sheetCoordinator == nil)
            return .success(())
        }
        
        let userSessionFlowCoordinator = Mirror(reflecting: rootFlowCoordinator).descendant("userSessionFlowCoordinator", "some")
        try send(UserSessionFlowCoordinatorAction.clearCache, from: userSessionFlowCoordinator)
        try await waitUntil { isChatPickerShown }
        #expect(isChatPickerShown)
        #expect(clientProxy.clearCachesCallsCount == 1)
    }
    
    /// Such as a notification for the account that has left.
    @Test(arguments: [true, false])
    func aRouteOfAnAccountOnlyOpensForThatAccount(isSameAccount: Bool) async throws {
        try await loseSession(userSession)
        rootFlowCoordinator.handleAppRoute(.room(roomID: "1", via: []), userID: userID, awaitsRoom: false, animated: false)
        
        signIn(userID: isSameAccount ? userID : "@returning:example.com")
        let chats = try #require(tabCoordinator?.tabCoordinators.first as? NavigationSplitCoordinator)
        try finishFirstPages { #expect(chats.detailCoordinator == nil) }
        
        if isSameAccount {
            // The room's stack is there first, still empty.
            try await waitUntil { (chats.detailCoordinator as? NavigationStackCoordinator)?.rootCoordinator is RoomScreenCoordinator }
        } else {
            try await Task.sleep(for: .seconds(1)) // Longer than it takes to open a route after the first pages.
            #expect(chats.detailCoordinator == nil)
        }
    }
    
    /// The app can learn a moment after its start that this device is unconfirmed, when a share has opened the picker already.
    @Test
    func anOpenChatPickerClosesForTheFirstPagesAndComesBackAfterThem() async throws {
        let (_, state) = try await signInWithOpenChatPicker(for: share)
        
        state.send(.init(verificationState: .unverified, recoveryState: .unknown))
        try await waitUntil {
            let isCovered = tabCoordinator?.fullScreenCoverCoordinator != nil
            #expect(!isCovered || navigationRootCoordinator.sheetCoordinator == nil, "iOS shows one of the two at a time.")
            return isCovered
        }
        let pages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        #expect(pages.rootCoordinator is IdentityConfirmationScreenCoordinator)
        
        state.send(.init(verificationState: .verified, recoveryState: .unknown))
        try await waitUntil { tabCoordinator?.fullScreenCoverCoordinator == nil }
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
        try await waitUntil { isChatPickerShown }
    }
    
    @Test
    func aChatPickerThatClosedForNothingComesBack() async throws {
        let (_, state) = try await signInWithOpenChatPicker(for: share)
        
        state.send(.init(verificationState: .unverified, recoveryState: .unknown))
        try await waitUntil { navigationRootCoordinator.sheetCoordinator == nil }
        state.send(.init(verificationState: .verified, recoveryState: .unknown))
        try await waitUntil { isChatPickerShown }
        #expect(tabCoordinator?.fullScreenCoverCoordinator == nil)
    }
    
    /// Sending goes on without the picker, so the same share would arrive twice.
    @Test(arguments: [true, false])
    func aShareThatIsOnItsWayIsNotOfferedAgain(isText: Bool) async throws {
        let share: AppRoute = isText ? share : .share(.mediaFiles(roomID: nil, mediaFiles: [.init(url: URL(filePath: "/moon.jpg"), suggestedName: nil)]))
        let (userSession, state) = try await signInWithOpenChatPicker(for: share)
        
        // Sending takes until the end of the test.
        let (end, endContinuation) = AsyncStream<Void>.makeStream()
        defer { endContinuation.finish() }
        let rooms = ["1": JoinedRoomProxyMock(.init(id: "1")), "2": JoinedRoomProxyMock(.init(id: "2"))]
        let clientProxy = try #require(userSession.clientProxy as? ClientProxyMock)
        clientProxy.roomForIdentifierClosure = { id in rooms[id].map { .joined($0) } }
        let timeline = try #require(rooms["1"]?.timeline as? TimelineProxyMock)
        timeline.sendMessageHtmlInReplyToEventIDIntentionalMentionsClosure = { _, _, _, _ in
            for await _ in end { }
            return .success(())
        }
        timeline.sendFileUrlFileInfoCaptionRequestHandleClosure = { _, _, _, _ in
            for await _ in end { }
            return .success(())
        }
        
        let picker = try #require(navigationRootCoordinator.sheetCoordinator as? NavigationStackCoordinator)
        let pickerScreen = try #require(picker.rootCoordinator)
        let viewModel = try #require(Mirror(reflecting: pickerScreen).descendant("viewModel") as? RoomSelectionScreenViewModelProtocol)
        viewModel.context.send(viewAction: .toggleRoom(roomID: "1"))
        viewModel.context.send(viewAction: .toggleRoom(roomID: "2"))
        viewModel.context.send(viewAction: .confirm)
        if isText {
            try await waitUntil { timeline.sendMessageHtmlInReplyToEventIDIntentionalMentionsCalled }
        } else {
            try await waitUntil { picker.sheetCoordinator != nil }
            let preview = try #require(picker.sheetCoordinator)
            let senders = try #require(Mirror(reflecting: preview).descendant("viewModel", "mediaSenders") as? [MediaSenderProtocol])
            #expect(senders.count == 2)
            Task { await senders.first?.sendMedia([file], caption: nil, galleryEnabled: false) }
            try await waitUntil { timeline.sendFileUrlFileInfoCaptionRequestHandleCalled }
        }
        
        state.send(.init(verificationState: .unverified, recoveryState: .unknown))
        try await waitUntil { tabCoordinator?.fullScreenCoverCoordinator != nil }
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
        
        state.send(.init(verificationState: .verified, recoveryState: .unknown))
        try await waitUntil { tabCoordinator?.fullScreenCoverCoordinator == nil }
        try await Task.sleep(for: .seconds(1)) // Longer than it takes to open a route after the first pages.
        #expect(navigationRootCoordinator.sheetCoordinator == nil)
    }
    
    @Test
    func mediaThatNoChatGotDoesNotCountAsSent() async {
        let timeline = TimelineProxyMock(.init())
        var count = 0
        let sender = WitlyShareMediaSender(sender: timeline) { count += 1 } onFailure: { count -= 1 }
        
        timeline.sendFileUrlFileInfoCaptionRequestHandleReturnValue = .failure(.sdkError(URLError(.notConnectedToInternet)))
        _ = await sender.sendMedia([file], caption: nil, galleryEnabled: false)
        #expect(timeline.sendFileUrlFileInfoCaptionRequestHandleCallsCount == 1)
        #expect(count == 0)
        
        timeline.sendFileUrlFileInfoCaptionRequestHandleReturnValue = .success(())
        _ = await sender.sendMedia([file], caption: nil, galleryEnabled: false)
        #expect(timeline.sendFileUrlFileInfoCaptionRequestHandleCallsCount == 2)
        #expect(count == 1)
    }
    
    /// Element would open its own sign-in with it. Adding accounts is on here, as the link does nothing without it.
    @Test
    func aLoginLinkIsNotKept() async throws {
        try await loseSession(userSession)
        appSettings.multiAccountEnabled = true
        let rootFlowCoordinator = makeRootFlowCoordinator()
        rootFlowCoordinator.handleAppRoute(.accountProvisioningLink(.init(accountProvider: "example.com", loginHint: nil)), animated: false)
        rootFlowCoordinator.handleAppRoute(.authentication, animated: false)
        #expect(isOnboardingShown)
        
        signIn(hasSeenFirstPages: true)
        #expect(tabCoordinator != nil)
    }
    
    private var tabCoordinator: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>? {
        navigationRootCoordinator.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
    }
    
    private var file: MediaInfo {
        .file(fileURL: URL(filePath: "/moon.pdf"), fileInfo: FileInfo(mimetype: "application/pdf", size: 1, thumbnailInfo: nil, thumbnailSource: nil))
    }
    
    private var isChatPickerShown: Bool {
        (navigationRootCoordinator.sheetCoordinator as? NavigationStackCoordinator)?.rootCoordinator is RoomSelectionScreenCoordinator
    }
    
    private var isVerificationShown: Bool {
        (navigationRootCoordinator.sheetCoordinator as? NavigationStackCoordinator)?.rootCoordinator is SessionVerificationScreenCoordinator
    }
    
    private func isVerificationShown(over pages: NavigationStackCoordinator) -> Bool {
        (pages.sheetCoordinator as? NavigationStackCoordinator)?.rootCoordinator is SessionVerificationScreenCoordinator
    }
    
    /// From another device of the account.
    private func requestVerification(in userSession: UserSessionMock) {
        let clientProxy = userSession.clientProxy as? ClientProxyMock
        clientProxy?.sessionVerificationController = SessionVerificationControllerProxyMock.configureMock()
        verificationActions.send(.receivedRequest(.init(userSession: userSession,
                                                        kind: .fromOwnDevice(.init(senderProfile: UserProfile(userID: userSession.clientProxy.userID),
                                                                                   flowID: "flow",
                                                                                   deviceID: "device",
                                                                                   deviceDisplayName: nil,
                                                                                   firstSeenDate: .now)))))
    }
    
    private func loseSession(_ userSession: UserSessionMock) async throws {
        let isGone = deferFulfillment(manager.callbacksPublisher) { $0.isRemoval }
        userSession.callbacks.send(.didReceiveAuthError)
        try await isGone.fulfill()
    }
    
    private func makeUserSession(userID: String) -> UserSessionMock {
        let clientProxy = ClientProxyMock(.init(userID: userID, roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))))
        clientProxy.alternateRoomSummaryProvider = RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))
        return UserSessionMock(.init(clientProxy: clientProxy))
    }
    
    private static func markFirstPagesAsSeen(in userSession: UserSessionMock) {
        userSession.userSettings.account.hasRunIdentityConfirmationOnboarding = true
        userSession.userSettings.app.hasRunNotificationPermissionsOnboarding = true
    }
    
    @discardableResult
    private func signIn(userID: String = "@returning:example.com",
                        hasSeenFirstPages: Bool = false,
                        state: CurrentValueSubject<SessionSecurityState, Never>? = nil) -> UserSessionMock {
        let userSession = makeUserSession(userID: userID)
        if hasSeenFirstPages {
            Self.markFirstPagesAsSeen(in: userSession)
        } else {
            // A verified session would leave the first page by itself.
            userSession.sessionSecurityStatePublisher = .init(.init(verificationState: .unknown, recoveryState: .unknown))
        }
        if let state {
            userSession.sessionSecurityStatePublisher = state.asCurrentValuePublisher()
        }
        witly.witlyOnboardingFlowCoordinator(didLoginWithSession: userSession)
        return userSession
    }
    
    /// - Returns: The session, which doesn't know yet whether this device is confirmed, and what tells it.
    private func signInWithOpenChatPicker(for share: AppRoute) async throws -> (UserSessionMock, CurrentValueSubject<SessionSecurityState, Never>) {
        try await loseSession(userSession)
        let state = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unknown, recoveryState: .unknown))
        let returning = signIn(hasSeenFirstPages: true, state: state)
        rootFlowCoordinator.handleAppRoute(share, animated: false)
        #expect(isChatPickerShown)
        return (returning, state)
    }
    
    /// Goes through "Confirm your digital identity" and the page about notifications, with a check on each.
    /// - Parameter endsThem: They stay if something is open over them.
    private func finishFirstPages(endsThem: Bool = true, check: () -> Void) throws {
        let pages = try #require(tabCoordinator?.fullScreenCoverCoordinator as? NavigationStackCoordinator)
        #expect(pages.rootCoordinator is IdentityConfirmationScreenCoordinator)
        check()
        
        try send(IdentityConfirmationScreenCoordinatorAction.skip, from: pages.rootCoordinator)
        #expect(pages.stackCoordinators.last is NotificationPermissionsScreenCoordinator)
        #expect(tabCoordinator?.fullScreenCoverCoordinator != nil)
        check()
        
        try send(NotificationPermissionsScreenCoordinatorAction.done, from: pages.stackCoordinators.last)
        #expect((tabCoordinator?.fullScreenCoverCoordinator == nil) == endsThem)
    }
    
    /// Does what a button on the screen would, which unit tests can't press.
    private func send<Action>(_ action: Action, from coordinator: Any?) throws {
        let coordinator = try #require(coordinator)
        let subject = try #require(Mirror(reflecting: coordinator).descendant("actionsSubject") as? PassthroughSubject<Action, Never>)
        subject.send(action)
    }
    
    // MARK: Signing out
    
    private nonisolated enum LogOut: CaseIterable {
        case forgotPIN, pageAboutTheIdentity
    }
    
    /// What the question says about a new recovery code.
    private nonisolated enum NewCode: CaseIterable {
        case unclear, unclearFirst, unseen, unseenFirst
        
        var endsOldCode: Bool {
            [.unclear, .unseen].contains(self)
        }
        
        var isUnseen: Bool {
            [.unseen, .unseenFirst].contains(self)
        }
    }
    
    /// Both questions promise it: "If you log out, sign in again on this phone first."
    @Test(arguments: LogOut.allCases, NewCode.allCases)
    private func theNewCodeStaysForTheNextSignIn(logOut: LogOut, newCode: NewCode) async throws {
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        clientProxy.homeserver = "https://one.example.com"
        clientProxy.deviceID = "instleaving"
        let account = WitlyCanonicalAccount(userID: userID, homeserverURL: clientProxy.homeserver)
        defer { codes.removeCode(for: account) }
        if newCode.endsOldCode {
            try codes.saveCode(.init(rawValue: "old-code"), for: account)
        }
        let keeper = WitlyRecoveryCodeKeeper(account: account, deviceID: "instleaving", store: codes, staged: staged, pendingIndicator: pending)
        #expect(keeper.stage("new-code"))
        if newCode.isUnseen {
            await keeper.keep("new-code")
        }
        
        switch logOut {
        case .forgotPIN: // As `AppCoordinator` does.
            await manager.logoutAll()
        case .pageAboutTheIdentity: // As `RootFlowCoordinator` does.
            witly.signOut.mark(.explicitCustomerRequest)
            await manager.logout(userID: userID)
        }
        #expect(clientProxy.logoutCallsCount == 1)
        
        var tried = [String]()
        let saved = WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged) {
            tried.append($0.rawValue)
            return $0.rawValue == "new-code"
        }
        // "Confirm your digital identity" after the next sign-in. Nobody taps anything.
        let returning = makeUserSession(userID: userID)
        returning.sessionSecurityStatePublisher = .init(.init(verificationState: .unverified, recoveryState: .enabled))
        let page = IdentityConfirmationScreenViewModel(userSession: returning, userSettings: .mock(), witlySavedCode: saved)
        try await waitUntil { tried.last == "new-code" }
        #expect(page.context.viewState.witlySavedCode == .trying, "It goes on by itself once the device is confirmed.")
        #expect(tried == (newCode == .unclear ? ["old-code", "new-code"] : ["new-code"]))
    }
    
    @Test
    func aLogoutThatTheUserAskedForEndsTheWitlySignInToo() async {
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        witly.signOut.mark(.explicitCustomerRequest)
        await manager.logout(userID: userID)
        
        #expect(answer.isPlaceholderShown, "The chats leave the screen before the homeserver answers.")
        #expect(answer.clearedCaches == 1)
        #expect(clientProxy.logoutCallsCount == 1)
        #expect(harness.stub.requests(path: Harness.logoutPath).count == 1)
        #expect(harness.persistence.load() == nil)
        #expect(isOnboardingShown)
        #expect(navigationRootCoordinator.alertInfo == nil)
        #expect(navigationRootCoordinator.fullScreenCoverCoordinator == nil)
    }
    
    @Test
    func aLostSessionKeepsTheWitlySignInAndShowsNothingOfElements() async throws {
        let isGone = deferFulfillment(manager.callbacksPublisher) { $0.isRemoval }
        userSession.callbacks.send(.didReceiveAuthError)
        try await isGone.fulfill()
        
        #expect(answer.isPlaceholderShown)
        #expect(harness.stub.allRequests.isEmpty)
        #expect(harness.persistence.load() != nil)
        #expect(isOnboardingShown)
        #expect(navigationRootCoordinator.fullScreenCoverCoordinator == nil)
        #expect(navigationRootCoordinator.alertInfo == nil)
    }
    
    @Test
    func aLoginThatThisPhoneReplacedOpensTheChatsAgain() async throws {
        answer.endOfLogin = .renewed
        let restored = makeUserSession(userID: userID)
        Self.markFirstPagesAsSeen(in: restored)
        userSessionStore.restoreUserSessionUserIDReturnValue = .success(restored)
        let chats = tabCoordinator
        
        userSession.callbacks.send(.didReceiveAuthError)
        try await waitUntil { tabCoordinator != nil && tabCoordinator !== chats }
        #expect(tabCoordinator !== chats)
        #expect((manager.activeSession as? UserSessionMock) === restored)
        #expect(!isOnboardingShown)
        #expect(!clientProxy.logoutCalled)
        #expect(answer.clearedCaches == 0)
        #expect(harness.stub.allRequests.isEmpty)
        #expect(harness.persistence.load() != nil)
        #expect(navigationRootCoordinator.alertInfo == nil)
    }
    
    @Test
    func aSignOutFromAnotherDeviceIsSaidOnce() async throws {
        answer.isSignedOutElsewhere = true
        harness.stub.respond(path: Harness.logoutPath, status: 204)
        
        let isGone = deferFulfillment(manager.callbacksPublisher) { $0.isRemoval }
        userSession.callbacks.send(.didReceiveAuthError)
        try await isGone.fulfill()
        
        #expect(navigationRootCoordinator.alertInfo?.title == UntranslatedL10n.screenWitlySignedOutElsewhere)
        #expect(navigationRootCoordinator.fullScreenCoverCoordinator == nil)
        #expect(harness.persistence.load() == nil)
        #expect(isOnboardingShown)
    }
    
    @Test
    func aReasonIsNeverInheritedByALaterSignOut() async {
        let signOut = witly.signOut
        signOut.mark(.explicitCustomerRequest)
        #expect(signOut.start(clientProxy).intent == .explicitCustomerRequest)
        #expect(signOut.start(clientProxy).intent == .system)
        
        // Asked for while the account was already leaving.
        let departing = signOut.start(clientProxy)
        signOut.mark(.explicitCustomerRequest)
        await signOut.finish(departing, isDeviceLoggedOut: true)
        #expect(signOut.start(clientProxy).intent == .system)
    }
}

private extension UserSessionManagerCallback {
    var isRemoval: Bool {
        if case .didRemoveAccount = self {
            true
        } else {
            false
        }
    }
}

// MARK: - Helpers

private struct Harness {
    static let logoutPath = "/auth/v1/logout"
    static let tokenPath = "/auth/v1/token"
    
    let host = "supabase-\(UUID().uuidString.lowercased()).test"
    let persistence = InMemoryPersistence()
    let stub: StubTransport
    let service: SupabaseAuthService
    
    init() {
        stub = StubTransport(host: host)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        service = SupabaseAuthService(urlSession: URLSession(configuration: configuration),
                                      baseURL: "https://\(host)",
                                      apiKey: "synthetic-api-key")
    }
    
    /// Sessions made here share `persistence`, like several `WitlySession()` instances share the Keychain.
    func makeSession() -> WitlySession {
        WitlySession(authService: service, persistence: persistence)
    }
    
    func freshSession(expiresIn: Int = 3600) -> SupabaseSession {
        SupabaseSession(accessToken: "access-\(UUID().uuidString)",
                        refreshToken: "refresh-\(UUID().uuidString)",
                        expiresIn: expiresIn,
                        user: SupabaseUser(id: "user-\(UUID().uuidString)", email: nil, phone: nil))
    }
}

private final nonisolated class InMemoryPersistence: WitlySessionPersisting {
    let identifier = UUID().uuidString
    private let storage = OSAllocatedUnfairLock<WitlySessionData?>(initialState: nil)
    
    func load() -> WitlySessionData? {
        storage.withLock { $0 }
    }
    
    func save(_ data: WitlySessionData) throws {
        storage.withLock { $0 = data }
    }
    
    func remove() throws {
        storage.withLock { $0 = nil }
    }
}

private final nonisolated class RecordingSigner: WitlyCurrentSessionSigningOut {
    private let calls = OSAllocatedUnfairLock(initialState: 0)
    var callCount: Int {
        calls.withLock { $0 }
    }
    
    func signOutCurrentSession() async -> WitlySignOutOutcome {
        calls.withLock { $0 += 1 }
        return WitlySignOutOutcome(serverRevocation: .revoked, localCleared: true)
    }
}

/// Per-test view onto the shared `StubURLProtocol`, keyed by a unique host so tests never interfere.
private nonisolated struct StubTransport {
    let host: String
    
    var allRequests: [URLRequest] {
        StubURLProtocol.state.withLock { $0.requests[host] ?? [] }
    }
    
    func respond(path: String, status: Int, body: Data = Data("{}".utf8), hold: Bool = false) {
        StubURLProtocol.state.withLock {
            $0.routes["\(host)\(path)"] = .init(status: status, body: body, error: nil, hold: hold)
            $0.released[host] = false
        }
    }
    
    func respond(path: String, error: URLError) {
        StubURLProtocol.state.withLock {
            $0.routes["\(host)\(path)"] = .init(status: 0, body: Data(), error: error.code.rawValue, hold: false)
        }
    }
    
    func requests(path: String) -> [URLRequest] {
        allRequests.filter { $0.url?.path == path }
    }
    
    func release() {
        StubURLProtocol.state.withLock { $0.released[host] = true }
    }
    
    func waitUntilRequested(path: String) async throws {
        for _ in 0..<500 {
            if !requests(path: path).isEmpty {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw URLError(.timedOut)
    }
}

private final nonisolated class StubURLProtocol: URLProtocol {
    struct Route {
        var status: Int
        var body: Data
        var error: Int?
        var hold: Bool
    }
    
    struct State {
        var routes: [String: Route] = [:]
        var requests: [String: [URLRequest]] = [:]
        var released: [String: Bool] = [:]
    }
    
    static let state = OSAllocatedUnfairLock(initialState: State())
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let request = request
        let host = request.url?.host ?? ""
        let key = host + (request.url?.path ?? "")
        let route = Self.state.withLock { state -> Route? in
            state.requests[host, default: []].append(request)
            return state.routes[key]
        }
        
        // Held responses simulate a slow in-flight request; this thread is owned by the stub.
        while let route, route.hold, Self.state.withLock({ $0.released[host] != true }) {
            Thread.sleep(forTimeInterval: 0.005)
        }
        
        guard let route else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if let error = route.error {
            client?.urlProtocol(self, didFailWithError: URLError(URLError.Code(rawValue: error)))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: route.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: route.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

private final class BlankSheetCoordinator: CoordinatorProtocol { }
