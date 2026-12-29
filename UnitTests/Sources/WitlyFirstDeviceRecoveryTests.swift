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

/// The homeserver and the SDK are stand-ins, the keychain is real, and every name and code is invented.
@MainActor
final class WitlyFirstDeviceRecoveryTests {
    private let server = Server()
    private let id = UUID().uuidString
    private let codes: WitlyRecoveryCodeStore
    private let stores: WitlyFirstDeviceRecovery.Stores
    private let session: Session
    private let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
    private let reachability = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
    
    init() {
        codes = WitlyRecoveryCodeStore(service: "tests.\(id)")
        stores = .init(passphrases: .init(service: "tests.\(id).staged"), pending: .init(service: "tests.\(id).pending"),
                       codes: codes, probe: server)
        session = Session(accessToken: "invented-token", refreshToken: nil, userId: "@\(id.lowercased()):one.example.com", deviceId: "FIRST",
                          homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .native)
    }
    
    deinit {
        let account = WitlyCanonicalAccount(userID: session.userId, homeserverURL: session.homeserverUrl)
        codes.removeCode(for: account)
        try? stores.passphrases.clear(for: account, deviceID: session.deviceId)
        stores.pending.clearStoragePending(for: session.userId, deviceID: session.deviceId)
    }
    
    // MARK: A slow sign-up
    
    @Test
    func aDeviceThatIsVerifiedLateGetsItsCodeWithoutARestart() async throws {
        await signUp()
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished)
        
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.enableCalls == 0)
        
        becomeVerified()
        try await waitUntil { try self.savedCode() != nil }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aDeviceThatIsVerifiedAfterTheAppWasClosedGetsItsCode() async throws {
        await signUp()
        // Closed before anything was verified, and once more after the next start.
        _ = openApp()
        
        becomeVerified()
        let setup = openApp()
        try await waitUntil { try self.savedCode() != nil }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
        
        // The next starts have nothing to do.
        let next = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.enableCalls == 1)
        #expect(server.recoverCalls == 0)
        withExtendedLifetime(next) { }
    }
    
    @Test
    func aDeviceThatIsVerifiedInTimeIsSetUpAtTheSignUp() async throws {
        becomeVerified()
        await signUp()
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        #expect(!recovery().isUnfinished)
    }
    
    // MARK: Who may set it up
    
    @Test(arguments: [RecoveryState.disabled, .incomplete, .enabled])
    func existingRecoveryStaysAsItIs(state: RecoveryState) async throws {
        server.state.withLock {
            $0.remote = .present
            $0.recovery = state
        }
        await signUp()
        #expect(recovery().isUnfinished)
        
        becomeVerified()
        let setup = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(server.enableCalls == 0)
        #expect(server.recoverCalls == 0)
        #expect(try savedCode() == nil)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aLaterDeviceNeverSetsRecoveryUp() async throws {
        becomeVerified()
        await signUp(isFirstInstall: false)
        #expect(!recovery().isUnfinished)
        
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await !recovery().attempt())
        #expect(server.enableCalls == 0)
        withExtendedLifetime(setup) { }
    }
    
    // MARK: Going on
    
    @Test
    func aSetUpThatWasCutOffIsFinishedWithTheSameCode() async throws {
        becomeVerified()
        server.state.withLock { $0.isBackupSlow = true }
        await signUp()
        #expect(server.enableCalls == 1)
        #expect(try savedCode() == nil)
        #expect(recovery().isUnfinished)
        
        server.state.withLock { $0.isBackupSlow = false }
        let setup = openApp()
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(try savedCode() == server.passphrase)
        #expect(server.enableCalls == 1)
        #expect(server.recoverCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aHomeserverThatDoesNotAnswerIsAskedAgain() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        await signUp()
        becomeVerified()
        reachability.send(.unreachable)
        let setup = openApp()
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.probeCalls == 0)
        
        reachability.send(.reachable)
        try await waitUntil { self.server.probeCalls >= 1 }
        #expect(server.enableCalls == 0)
        #expect(recovery().isUnfinished)
        
        server.state.withLock { $0.remote = .absent }
        try await waitUntil { !self.recovery().isUnfinished }
        #expect(server.enableCalls == 1)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func itStopsAfterFiveTriesUntilTheNextStart() async throws {
        server.state.withLock { $0.remote = .indeterminate }
        await signUp()
        becomeVerified()
        let setup = openApp(delay: .milliseconds(1))
        try await waitUntil { self.server.probeCalls == 5 }
        security.send(security.value)
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.probeCalls == 5)
        #expect(recovery().isUnfinished)
        withExtendedLifetime(setup) { }
    }
    
    @Test
    func aSignOutForgetsIt() async throws {
        await signUp()
        try stores.passphrases.clear(for: recovery().account, deviceID: session.deviceId)
        #expect(!recovery().isUnfinished)
    }
    
    // MARK: Two at a time
    
    @Test
    func theUserCannotMakeAKeyMeanwhile() async {
        let controller = SecureBackupController(encryption: server.encryption())
        var states = [SecureBackupRecoveryState]()
        let cancellable = controller.recoveryState.sink { states.append($0) }
        
        let isDone = await controller.witlySetUpRecovery {
            guard case .failure = await controller.generateRecoveryKey(withPassphrase: nil) else {
                Issue.record("A second key was made")
                return false
            }
            return await !controller.witlySetUpRecovery { true }
        }
        #expect(isDone)
        #expect(server.enableCalls == 0)
        #expect(states.last == .disabled, "The banner is told to look again.")
        
        guard case .success = await controller.generateRecoveryKey(withPassphrase: nil) else {
            Issue.record("It has to work again afterwards")
            return
        }
        cancellable.cancel()
    }
    
    @Test
    func theSavedCodeIsNotTriedMeanwhile() async throws {
        try codes.saveCode(.init(rawValue: "invented-code"), for: recovery().account)
        var isSettingUp = true
        var tries = 0
        let savedCode = WitlySavedRecoveryCode(account: recovery().account, recoveryCodes: codes, stagedPassphrases: stores.passphrases) { _ in
            tries += 1
            return true
        }
        let unfinished = WitlyUnfinishedRecovery(savedCode: savedCode, isSettingUp: { isSettingUp },
                                                 securityState: security.asCurrentValuePublisher(),
                                                 reachability: reachability.asCurrentValuePublisher(), delay: .milliseconds(1))
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await Task.sleep(for: .milliseconds(50))
        #expect(tries == 0)
        
        isSettingUp = false
        security.send(security.value)
        try await waitUntil { tries == 1 }
        withExtendedLifetime(unfinished) { }
    }
    
    // MARK: - Private
    
    /// The account's homeserver, and what the SDK makes of it.
    private final nonisolated class Server: WitlyMatrix4SDefaultKeyProbing, Sendable {
        struct State {
            var remote = WitlyMatrix4SDefaultKeyRemoteState.absent
            var recovery = RecoveryState.disabled
            var isVerified = false
            var isBackupSlow = false
            var passphrase: String?
            var enableCalls = 0
            var recoverCalls = 0
            var probeCalls = 0
        }
        
        let state = Mutex(State())
        
        var passphrase: String? {
            state.withLock { $0.passphrase }
        }
        
        var enableCalls: Int {
            state.withLock { $0.enableCalls }
        }
        
        var recoverCalls: Int {
            state.withLock { $0.recoverCalls }
        }
        
        var probeCalls: Int {
            state.withLock { $0.probeCalls }
        }
        
        func fetchDefaultKeyRemoteState(homeserverURL: String, userID: String, accessToken: String) async -> WitlyMatrix4SDefaultKeyRemoteState {
            state.withLock {
                $0.probeCalls += 1
                return $0.remote
            }
        }
        
        func encryption() -> EncryptionSDKMock {
            let encryption = EncryptionSDKMock(.init())
            encryption.verificationStateClosure = { self.state.withLock { $0.isVerified ? .verified : .unverified } }
            encryption.recoveryStateClosure = { self.state.withLock { $0.recovery } }
            encryption.backupStateClosure = { self.state.withLock { $0.passphrase == nil || $0.isBackupSlow ? .unknown : .enabled } }
            encryption.enableRecoveryWaitForBackupsToUploadPassphraseProgressListenerClosure = { _, passphrase, _ in
                self.state.withLock {
                    $0.enableCalls += 1
                    $0.passphrase = passphrase
                    $0.remote = .present
                    $0.recovery = .enabled
                }
                return "export-key"
            }
            encryption.recoverRecoveryKeyClosure = { key in
                try self.state.withLock {
                    $0.recoverCalls += 1
                    guard key == $0.passphrase else { throw WitlyRecoveryCodeStoreError.conflict }
                }
            }
            return encryption
        }
    }
    
    /// Stands for the session that was saved in the keychain.
    private final nonisolated class SavedSession: ClientSessionDelegate {
        let session: Session
        
        init(session: Session) {
            self.session = session
        }
        
        func retrieveSessionFromKeychain(userId: String) throws -> Session {
            session
        }
        
        func saveSessionInKeychain(session: Session) { }
    }
    
    /// A sign-up that waits only 20 milliseconds for the device to be verified.
    private func signUp(isFirstInstall: Bool = true) async {
        let client = ClientSDKMock(.init(userID: session.userId, session: session))
        client.encryptionReturnValue = server.encryption()
        let clientFactory = ClientFactoryMock()
        clientFactory.makeAppClientCredentialsClientSessionDelegateAppSettingsAppHooksReturnValue = client
        let userSessionStore = UserSessionStoreMock(.init())
        userSessionStore.clientSessionDelegate = SavedSession(session: session)
        let restorer = WitlySessionRestorer(userSessionStore: userSessionStore, appSettings: .volatile(), appHooks: AppHooks(),
                                            clientFactory: clientFactory,
                                            cryptoIdentityStore: .init(keychainService: "tests.\(id).crypto"),
                                            recoveryStores: stores,
                                            recoveryBootstrapVerificationTimeout: .milliseconds(20),
                                            recoveryBootstrapVerificationPollInterval: .milliseconds(5))
        let result = await restorer.restore(credentials: .init(userID: session.userId, accessToken: session.accessToken,
                                                               homeserverURL: session.homeserverUrl, deviceID: session.deviceId,
                                                               isFirstInstall: isFirstInstall))
        guard case .success = result else {
            Issue.record("The sign-up itself has to work")
            return
        }
    }
    
    /// Everything that a new start of the app reads again.
    private func recovery() -> WitlyFirstDeviceRecovery {
        WitlyFirstDeviceRecovery(encryption: server.encryption(), session: session, stores: stores)
    }
    
    private func openApp(delay: Duration = .milliseconds(20)) -> WitlyRecoverySetup {
        let recovery = recovery()
        return WitlyRecoverySetup(isUnfinished: { recovery.isUnfinished }, attempt: { await recovery.attempt() },
                                  securityState: security.asCurrentValuePublisher(),
                                  reachability: reachability.asCurrentValuePublisher(),
                                  notificationCenter: NotificationCenter(), delay: delay)
    }
    
    private func becomeVerified() {
        server.state.withLock { $0.isVerified = true }
        security.send(.init(verificationState: .verified, recoveryState: .disabled))
    }
    
    private func savedCode() throws -> String? {
        try codes.loadCode(for: recovery().account)?.rawValue
    }
    
    private func waitUntil(_ condition: () throws -> Bool) async throws {
        for _ in 0..<500 {
            if try condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("It never happened")
    }
}
