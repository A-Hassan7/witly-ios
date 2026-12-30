//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import MatrixRustSDK
import UIKit

/// The recovery set-up of an account on its first device. That it is still to be done is remembered in the keychain
/// before the wait for the device to be verified, so that it goes on after a slow sign-up or a restart.
/// `WitlyRecoveryCodeBootstrapCoordinator` holds the rules, such as that existing recovery is never replaced.
@MainActor
struct WitlyFirstDeviceRecovery {
    nonisolated struct Stores {
        var passphrases = WitlyRecoveryPassphraseStagingStore()
        var pending = WitlyRecoveryStoragePendingIndicatorStore()
        var codes: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore()
        var probe: WitlyMatrix4SDefaultKeyProbing = WitlyMatrix4SDefaultKeyRemoteProbe()
        var ownKeys = WitlyOwnKeys()
    }
    
    let encryption: Encryption
    let account: WitlyCanonicalAccount
    let deviceID: String
    private let session: Session
    private let stores: Stores
    
    init(encryption: Encryption, session: Session, stores: Stores = .init()) {
        self.encryption = encryption
        account = WitlyCanonicalAccount(userID: session.userId, homeserverURL: session.homeserverUrl)
        deviceID = session.deviceId
        self.session = session
        self.stores = stores
    }
    
    /// Still to be started, or started and cut off.
    var isUnfinished: Bool {
        isToBeStarted || (isAttempted && isPending)
    }
    
    /// Only for the device that the backend named as the account's first.
    func remember() {
        do {
            try stores.passphrases.markSetupNeeded(for: account, deviceID: deviceID)
        } catch {
            WitlyLog.error("Failed remembering that recovery has to be set up on \(deviceID)")
        }
    }
    
    /// - Parameter isFirstDevice: What the backend said just now. Later it is known from `remember()`.
    /// - Returns: Whether nothing is left to do.
    func attempt(isFirstDevice: Bool = false) async -> Bool {
        let mayStart = isFirstDevice || isToBeStarted
        let mayEnable = mayStart || isAttempted
        let (encryption, session, ownKeys) = (encryption, session, stores.ownKeys)
        // Once the device is verified, the SDK makes a message backup by itself. Until it has the key of that backup,
        // `enableRecovery` takes it for somebody else's and refuses.
        await encryption.waitForE2eeInitializationTasks()
        if isUnfinished {
            _ = await replaceMissingIdentity()
        }
        await deleteLockedEmptyBackup()
        await makeMissingBackup()
        
        let coordinator = WitlyRecoveryCodeBootstrapCoordinator(enableRecovery: { passphrase in
            guard mayEnable else { throw WitlyRecoveryCodeStoreError.conflict }
            do {
                _ = try await encryption.enableRecovery(waitForBackupsToUpload: false,
                                                        passphrase: passphrase,
                                                        progressListener: SDKListener.onMainActor { _ in })
            } catch {
                WitlyLog.error("Enabling recovery failed: \(Self.kind(of: error))")
                // The SDK looks for a backup before it writes anything.
                if case RecoveryError.BackupExistsOnServer = error {
                    throw WitlyRecoveryNotStartedError()
                }
                throw error
            }
        }, recoverExisting: { passphrase in
            try await encryption.recover(recoveryKey: passphrase)
        }, areKeysCurrent: {
            await ownKeys.areCurrent(for: session, masterKey: Self.masterKey(encryption, session))
        }, remote4SDefaultKeyProbe: stores.probe, passphraseStaging: stores.passphrases, codeStore: stores.codes, storagePending: stores.pending)
        
        let outcome = await coordinator.attemptBootstrap(for: account,
                                                         deviceID: deviceID,
                                                         accessToken: session.accessToken,
                                                         isFirstInstallClaimed: mayStart,
                                                         resumeExistingOnly: !mayStart,
                                                         recoveryState: { Self.map(encryption.recoveryState()) },
                                                         isVerifiedDevice: { encryption.verificationState() == .verified },
                                                         isBackupHealthy: { encryption.backupState() == .enabled })
        WitlyLog.info("Recovery set-up on the first device: \(outcome)")
        
        let isSettled = [.completed, .notEligible(.alreadyStored), .notEligible(.recoveryAlreadyConfigured)].contains(outcome)
        if isSettled || (isAttempted && isPending) { // From the attempt on, its own marks say what is left.
            do {
                try stores.passphrases.clearSetupNeeded(for: account, deviceID: deviceID)
            } catch {
                WitlyLog.error("Failed forgetting the finished recovery set-up of \(deviceID)")
            }
        }
        return isSettled
    }
    
    func isIdentityMissing() async -> Bool {
        await stores.ownKeys.isIdentityMissing(for: session)
    }
    
    /// Makes a new identity if the account has none.
    ///
    /// The SDK uploads the identity only when it makes it, at the sign-up. If the connection is lost then, the phone keeps one
    /// that nobody else knows. The device may count as confirmed or not, and recovery can't be set up. While the homeserver has
    /// no identity it takes a new one without a password. The SDK's reset is the only call that uploads one.
    ///
    /// The reset also empties the default key and deletes every version of the message backup. So it only runs without a default
    /// key, and when no backup is left: this phone's own goes first, if it is empty or open to it, as the phone then puts its
    /// keys into the new one. The homeserver only shows the newest version, so only then one shows that another phone made.
    /// An unclear answer ends the repair.
    func replaceMissingIdentity() async -> WitlyMissingIdentity {
        await encryption.waitForE2eeInitializationTasks()
        // Until then the SDK's own first upload may still be on its way.
        guard encryption.recoveryState() != .unknown, await isIdentityMissing() else { return .notMissing }
        
        var deletedVersions = [String]()
        while true {
            async let defaultKey = stores.probe.fetchDefaultKeyRemoteState(homeserverURL: session.homeserverUrl, userID: session.userId, accessToken: session.accessToken)
            async let backup = stores.ownKeys.backupOrigin(for: session)
            guard await defaultKey != .indeterminate, let backup = await backup else { return .notMissing }
            guard await defaultKey == .absent, canReplace(backup, isNewest: deletedVersions.isEmpty) else {
                WitlyLog.warning("The account has no identity, but there is a message backup or recovery that this phone can't open")
                return .needsReset
            }
            // Another phone can have made one meanwhile.
            guard await isIdentityMissing() else { return .notMissing }
            
            guard case .thisDevice(let version, _) = backup else { break }
            guard !deletedVersions.contains(version), await stores.ownKeys.deleteBackup(version, for: session) else {
                WitlyLog.error("The homeserver didn't confirm that the message backup of \(deviceID) is deleted")
                return .notMissing
            }
            deletedVersions.append(version)
        }
        return await makeNewIdentity()
    }
    
    /// Whether nothing is lost with it.
    private func canReplace(_ backup: WitlyOwnKeys.BackupOrigin, isNewest: Bool) -> Bool {
        switch backup {
        case .noBackup, .thisDevice(_, isEmpty: true): true
        // The SDK has the key of one version only. After a reset that was cut off, it forgets until the next start that it has it.
        case .thisDevice(_, isEmpty: false): isNewest && encryption.backupState() == .enabled
        case .elsewhere: false
        }
    }
    
    private func makeNewIdentity() async -> WitlyMissingIdentity {
        do {
            if let handle = try await encryption.resetIdentity() {
                await handle.cancel()
                WitlyLog.error("The homeserver wants a password for a new identity")
                return .notMissing
            }
            WitlyLog.info("Made a new identity, as the account had none")
            return .replaced
        } catch {
            WitlyLog.error("Making a new identity failed: \(Self.kind(of: error))")
            return .notMissing
        }
    }
    
    /// The app was closed before the SDK had stored the key of the backup it made. `enableRecovery` would refuse forever.
    private func deleteLockedEmptyBackup() async {
        guard isUnfinished else { return }
        let (encryption, session, probe) = (encryption, session, stores.probe)
        let deletion = await stores.ownKeys.deleteLockedEmptyBackup(for: session, masterKey: Self.masterKey(encryption, session), isBackupMissing: {
            encryption.verificationState() == .verified && encryption.backupState() == .unknown
        }, hasNoDefaultKey: {
            await probe.fetchDefaultKeyRemoteState(homeserverURL: session.homeserverUrl, userID: session.userId, accessToken: session.accessToken) == .absent
        })
        switch deletion {
        case .notTried: break
        case .deleted: WitlyLog.info("Deleted the empty message backup that \(deviceID) made and has no key for")
        case .unconfirmed: WitlyLog.warning("Asked to delete the empty message backup that \(deviceID) made and has no key for, but the homeserver didn't confirm it")
        }
    }
    
    /// The SDK tries it only once per start, so a lost connection leaves the account without one.
    private func makeMissingBackup() async {
        guard isUnfinished, encryption.verificationState() == .verified, encryption.backupState() == .unknown,
              await stores.ownKeys.isBackupToBeMade(for: session, masterKey: Self.masterKey(encryption, session)) else { return }
        do {
            try await encryption.enableBackups()
        } catch {
            WitlyLog.error("Making the message backup failed: \(Self.kind(of: error))")
        }
    }
    
    private nonisolated static func masterKey(_ encryption: Encryption, _ session: Session) async -> String? {
        try? await encryption.userIdentity(userId: session.userId, fallbackToServer: false)?.masterKey()
    }
    
    /// Like the listener in `SecureBackupController`. The SDK itself never reports `.settingUp`.
    nonisolated static func map(_ state: RecoveryState) -> SecureBackupRecoveryState {
        switch state {
        case .unknown: .unknown
        case .enabled: .enabled
        case .disabled: .disabled
        case .incomplete: .incomplete
        }
    }
    
    /// Never the message: only the kind and Matrix's own error code are safe to log.
    nonisolated static func kind(of error: Error) -> String {
        switch error {
        case RecoveryError.BackupExistsOnServer: "a message backup exists already"
        case RecoveryError.SecretStorage: "secret storage"
        case RecoveryError.Import: "importing a secret"
        case RecoveryError.Client(.MatrixApi(_, let code, _, _)): "the homeserver answered \(code)"
        case RecoveryError.Client: "no usable answer from the homeserver"
        default: "\(type(of: error))"
        }
    }
    
    private var isPending: Bool {
        stores.pending.isStoragePending(for: account.userID, deviceID: deviceID)
    }
    
    private var isToBeStarted: Bool {
        (try? stores.passphrases.isSetupNeeded(for: account, deviceID: deviceID)) == true
    }
    
    private var isAttempted: Bool {
        (try? stores.passphrases.hasAttemptedMarker(for: account, deviceID: deviceID)) == true
    }
}

/// Goes on with an unfinished set-up as soon as the device is verified, for as long as the session lives.
@MainActor
final class WitlyRecoverySetup {
    private let isUnfinished: () -> Bool
    private let attempt: () async -> Bool
    private let delay: Duration
    private var triesLeft = 5
    private var cancellable: AnyCancellable?
    @CancellableTask private var task: Task<Void, Never>?
    
    /// `WitlyUnfinishedRecovery` waits meanwhile.
    private(set) var isRunning = false
    
    /// - Parameters:
    ///   - attempt: Returns whether nothing is left to do.
    ///   - delay: Before the second try. It gets longer each time.
    init(isUnfinished: @escaping () -> Bool,
         attempt: @escaping () async -> Bool,
         securityState: CurrentValuePublisher<SessionSecurityState, Never>,
         reachability: CurrentValuePublisher<HomeserverReachability, Never>,
         notificationCenter: NotificationCenter = .default,
         delay: Duration = .seconds(10)) {
        self.isUnfinished = isUnfinished
        self.attempt = attempt
        self.delay = delay
        
        let becameActive = notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification).map { _ in () }.prepend(())
        cancellable = securityState.combineLatest(reachability, becameActive)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.goOn { securityState.value.verificationState == .verified && reachability.value == .reachable }
            }
    }
    
    convenience init?(userSession: UserSessionProtocol) {
        guard let clientProxy = userSession.clientProxy as? ClientProxy,
              let controller = clientProxy.secureBackupController as? SecureBackupController else { return nil }
        self.init(isUnfinished: { [weak clientProxy] in clientProxy?.witlyFirstDeviceRecovery?.isUnfinished ?? false },
                  attempt: { [weak clientProxy, weak controller] in
                      guard let recovery = clientProxy?.witlyFirstDeviceRecovery, let controller else { return false }
                      return await controller.witlySetUpRecovery { await recovery.attempt() }
                  },
                  securityState: userSession.sessionSecurityStatePublisher,
                  reachability: clientProxy.homeserverReachabilityPublisher)
    }
    
    private func goOn(isPossible: @escaping () -> Bool) {
        guard task == nil, triesLeft > 0, isPossible(), isUnfinished() else { return }
        task = Task { [weak self, delay] in
            var delay = delay
            while await self?.tryOnce(isPossible: isPossible) == false {
                try? await Task.sleep(for: delay)
                delay *= 3
                guard !Task.isCancelled else { return }
            }
            self?.task = nil
        }
    }
    
    /// - Returns: `nil` if there is nothing to do now, or no more tries.
    private func tryOnce(isPossible: () -> Bool) async -> Bool? {
        guard triesLeft > 0, isPossible(), isUnfinished() else { return nil }
        triesLeft -= 1
        isRunning = true
        defer { isRunning = false }
        return await attempt()
    }
}
