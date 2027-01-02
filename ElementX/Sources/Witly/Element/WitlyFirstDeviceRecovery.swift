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
        /// A key that `recover` opens with the passphrase itself, not only with its Base58 form.
        var makeKey: @Sendable (String) -> SecretStorageKey = { .newFromPassphrase(passphrase: $0) }
        var letGo = WitlyBackupLetGo.shared
    }
    
    let encryption: Encryption
    let account: WitlyCanonicalAccount
    let deviceID: String
    let session: Session
    let stores: Stores
    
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
    
    /// - Parameters:
    ///   - isFirstDevice: What the backend said just now. Later it is known from `remember()`.
    ///   - isCutOffSignUp: The device isn't confirmed, but `finishSignUp()` made sure that the account's identity is this phone's.
    /// - Returns: Whether nothing is left to do.
    func attempt(isFirstDevice: Bool = false, isCutOffSignUp: Bool = false) async -> Bool {
        let mayStart = isFirstDevice || isToBeStarted
        let mayEnable = mayStart || isAttempted
        let (encryption, session, ownKeys, makeKey) = (encryption, session, stores.ownKeys, stores.makeKey)
        // Once the device is verified, the SDK makes a message backup by itself. Until it has the key of that backup,
        // `enableRecovery` takes it for somebody else's and refuses.
        await encryption.waitForE2eeInitializationTasks()
        // That can take long, and the user may have logged out meanwhile.
        guard !Task.isCancelled else { return false }
        // A cut-off sign-up has its identity. Only a repair that was begun before still has a backup to make.
        if isCutOffSignUp ? missingIdentity.isUnfinished : isUnfinished {
            _ = await missingIdentity.run()
        }
        await deleteLockedEmptyBackup()
        await makeMissingBackup(isCutOffSignUp: isCutOffSignUp)
        
        let coordinator = WitlyRecoveryCodeBootstrapCoordinator(enableRecovery: { passphrase in
            guard mayEnable else { throw WitlyRecoveryCodeStoreError.conflict }
            do {
                _ = try await encryption.enableRecovery(waitForBackupsToUpload: false,
                                                        key: makeKey(passphrase),
                                                        progressListener: SDKListener.onMainActor { _ in })
            } catch {
                WitlyLog.error("Enabling recovery failed: \(Self.kind(of: error))")
                // The SDK looks for a backup before it writes anything.
                if case RecoveryError.BackupExistsOnServer = error {
                    throw WitlyRecoveryNotStartedError()
                }
                throw error
            }
            guard isCutOffSignUp else { return }
            do {
                try await encryption.recover(recoveryKey: passphrase)
            } catch {
                WitlyLog.error("Recovery is set up, but signing the device with it failed: \(Self.kind(of: error))")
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
                                                         isVerifiedDevice: { isCutOffSignUp || encryption.verificationState() == .verified },
                                                         isBackupHealthy: { encryption.backupState() == .enabled })
        WitlyLog.info("Recovery set-up on the first device: \(outcome)")
        
        // Where recovery or a code is there already, a confirmed device needs nothing more. One that isn't signed still does.
        let isSettled = outcome == .completed
            || (!isCutOffSignUp && [.notEligible(.alreadyStored), .notEligible(.recoveryAlreadyConfigured)].contains(outcome))
        if isSettled || (isAttempted && isPending) { // From the attempt on, its own marks say what is left.
            do {
                try stores.passphrases.clearSetupNeeded(for: account, deviceID: deviceID)
            } catch {
                WitlyLog.error("Failed forgetting the finished recovery set-up of \(deviceID)")
            }
        }
        return isSettled
    }
    
    /// At a start of the app, or as soon as the device is verified.
    func goOn() async -> Bool {
        if missingIdentity.isUnfinished {
            _ = await missingIdentity.run()
        }
        guard isUnfinished, encryption.verificationState() == .verified else { return !missingIdentity.isUnfinished }
        return await attempt()
    }
    
    /// The homeserver took the identity at the sign-up, and its answer was lost. The SDK then never sends the signature that
    /// confirms the device. But this phone has the identity's private keys, and opening recovery signs the device. So recovery
    /// is set up as always and opened once with the same code. Nothing is reset or deleted.
    /// - Returns: Whether the device is signed and the code is saved. The SDK reports the device as confirmed soon after.
    func finishSignUp() async -> Bool {
        guard isUnfinished else { return false }
        await encryption.waitForE2eeInitializationTasks()
        guard await isSignatureMissing() else { return false }
        WitlyLog.info("The account has this phone's identity, but \(deviceID) isn't signed. Finishing the sign-up")
        return await attempt(isCutOffSignUp: true)
    }
    
    /// Whether `finishSignUp()` fails at every try: a code of something else is saved here, or the account's message backup isn't this
    /// phone's or has a key that nobody has. Anything unclear counts as no, as the next try may work.
    func canNeverFinish() async -> Bool {
        do {
            if let code = try stores.codes.loadCode(for: account),
               try stores.passphrases.stagedPassphrase(for: account, deviceID: deviceID) != code.rawValue {
                return true
            }
        } catch {
            return false
        }
        return switch await stores.ownKeys.backupOrigin(for: session) {
        case .elsewhere: true
        // During a repair the SDK may only not report it until the next start.
        case .thisDevice: encryption.backupState() == .unknown && !missingIdentity.isUnfinished
        case .noBackup, nil: false
        }
    }
    
    /// Anything unclear counts as no.
    private func isSignatureMissing() async -> Bool {
        guard encryption.verificationState() == .unverified, encryption.recoveryState() == .disabled,
              let identity = try? await encryption.userIdentity(userId: session.userId, fallbackToServer: false),
              identity.isVerified(), // For the own one that means that the phone has the private master key that belongs to it.
              let masterKey = identity.masterKey(),
              await stores.ownKeys.isSignatureMissing(for: session, masterKey: masterKey) else { return false }
        return await stores.probe.fetchDefaultKeyRemoteState(homeserverURL: session.homeserverUrl, userID: session.userId, accessToken: session.accessToken) == .absent
    }
    
    /// Whether anything is left that could confirm this device, by asking the homeserver. Not only for the first device.
    func wayIn() async -> WitlyIdentityWayIn {
        async let devices = stores.ownKeys.otherDevices(for: session)
        async let defaultKey = stores.probe.fetchDefaultKeyRemoteState(homeserverURL: session.homeserverUrl, userID: session.userId, accessToken: session.accessToken)
        return switch await (devices, defaultKey) {
        case (nil, _), (_, .indeterminate): .noAnswer
        case (.onlyThisOne, .absent): .onlyThisPhone
        // An unfinished sign-up or repair may still work at the next try: this phone may have the only keys of the identity.
        case (.noneConfirmed, .absent): isUnfinished || missingIdentity.isUnfinished ? .onlyThisPhone : .nothing
        default: .possible
        }
    }
    
    /// Not only for the first device.
    var missingIdentity: WitlyMissingIdentityRepair {
        .init(encryption: encryption, session: session, stores: stores)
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
    private func makeMissingBackup(isCutOffSignUp: Bool) async {
        guard isUnfinished, isCutOffSignUp || encryption.verificationState() == .verified, encryption.backupState() == .unknown,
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
    
    /// A try was made, and it is not certain that its code is saved.
    var isPending: Bool {
        stores.pending.isStoragePending(for: account.userID, deviceID: deviceID)
    }
    
    private var isToBeStarted: Bool {
        (try? stores.passphrases.isSetupNeeded(for: account, deviceID: deviceID)) == true
    }
    
    private var isAttempted: Bool {
        (try? stores.passphrases.hasAttemptedMarker(for: account, deviceID: deviceID)) == true
    }
}

/// Goes on with an unfinished set-up as soon as the device is verified, for as long as the session lives. An unfinished repair
/// of a missing identity doesn't wait for that. It begins with the sign-up, behind "Connect your first app", and the chats take it over.
@MainActor
final class WitlyRecoverySetup {
    private let isUnfinished: () -> Bool
    private let isRepairUnfinished: () -> Bool
    private let attempt: () async -> Bool
    private let isPossible: () -> Bool
    private let delay: Duration
    private static let maxTries = 5
    private var triesLeft = WitlyRecoverySetup.maxTries
    private var cancellable: AnyCancellable?
    private var isStopped = false
    @CancellableTask private var task: Task<Void, Never>?
    
    /// By the session.
    private static let handedOver = NSMapTable<AnyObject, WitlyRecoverySetup>(keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory)
    private static let inChats = NSMapTable<AnyObject, WitlyRecoverySetup>(keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .weakMemory)
    
    /// `WitlyUnfinishedRecovery` waits meanwhile.
    private(set) var isRunning = false
    
    /// - Parameters:
    ///   - attempt: Returns whether nothing is left to do.
    ///   - delay: Before the second try. It gets longer each time.
    init(isUnfinished: @escaping () -> Bool,
         isRepairUnfinished: @escaping () -> Bool = { false },
         attempt: @escaping () async -> Bool,
         securityState: CurrentValuePublisher<SessionSecurityState, Never>,
         reachability: CurrentValuePublisher<HomeserverReachability, Never>,
         notificationCenter: NotificationCenter = .default,
         delay: Duration = .seconds(10)) {
        self.isUnfinished = isUnfinished
        self.isRepairUnfinished = isRepairUnfinished
        self.attempt = attempt
        self.delay = delay
        isPossible = { (securityState.value.verificationState == .verified || isRepairUnfinished()) && reachability.value == .reachable }
        
        let becameActive = notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification).map { _ in () }.prepend(())
        cancellable = securityState.combineLatest(reachability, becameActive)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.goOn()
            }
    }
    
    convenience init?(userSession: UserSessionProtocol) {
        guard let clientProxy = userSession.clientProxy as? ClientProxy,
              let controller = clientProxy.secureBackupController as? SecureBackupController else { return nil }
        self.init(isUnfinished: { [weak clientProxy] in clientProxy?.witlyFirstDeviceRecovery?.isUnfinished ?? false },
                  isRepairUnfinished: { [weak clientProxy] in clientProxy?.witlyFirstDeviceRecovery?.missingIdentity.isUnfinished ?? false },
                  attempt: { [weak clientProxy, weak controller] in
                      guard let recovery = clientProxy?.witlyFirstDeviceRecovery, let controller else { return false }
                      // An earlier try, also before a restart, leaves its mark.
                      return await controller.witlySetUpRecovery(isFirstTry: !recovery.isPending) { await recovery.goOn() }
                  },
                  securityState: userSession.sessionSecurityStatePublisher,
                  reachability: clientProxy.homeserverReachabilityPublisher)
    }
    
    // MARK: From the sign-up to the chats
    
    /// For the chats of this session, which are about to open. A second one beside this would try at the same time.
    func handOver(with userSession: UserSessionProtocol) {
        Self.handedOver.setObject(self, forKey: userSession as AnyObject)
    }
    
    /// The one that runs since the sign-up, with all its tries again, or a new one.
    static func forChats(of userSession: UserSessionProtocol) -> WitlyRecoverySetup? {
        let handedOver = Self.handedOver.object(forKey: userSession as AnyObject)
        let setup = handedOver ?? WitlyRecoverySetup(userSession: userSession)
        Self.handedOver.removeObject(forKey: userSession as AnyObject)
        inChats.setObject(setup, forKey: userSession as AnyObject)
        handedOver?.startAgain()
        return setup
    }
    
    private func startAgain() {
        triesLeft = Self.maxTries
        goOnNow()
    }
    
    private func goOnNow() {
        guard !isRunning else { return }
        task = nil // It may be in a long pause.
        goOn()
    }
    
    // MARK: Before the sign-in to a chat app
    
    // Its messages could only be opened on this phone until the code is saved.
    
    /// For "Connect your first app", where nobody signs in to an app without the code. After the last try they all begin again.
    /// - Returns: Whether nothing is left to do.
    func finish(within limit: Duration = .seconds(30)) async -> Bool {
        if !isStopped {
            triesLeft = Self.maxTries
        }
        return await wait(within: limit)
    }
    
    /// For Connected apps in the chats of this session, or `nil` if no set-up runs there. After the limit, and once no try is left, the sign-in
    /// goes on without the code. Otherwise an account whose code can never be made couldn't connect an app at all. A tap costs no try, and
    /// gets one if none is left, as the server may answer again by now.
    static func waitInConnectedApps(of userSession: UserSessionProtocol, within limit: Duration = .seconds(30)) -> (() async -> Bool)? {
        guard let setup = inChats.object(forKey: userSession as AnyObject) else { return nil }
        return { [weak setup] in
            guard let setup else { return true }
            if !setup.isStopped {
                setup.triesLeft = min(setup.triesLeft + 1, maxTries)
            }
            _ = await setup.wait(within: limit)
            return true
        }
    }
    
    /// A pause between two tries ends at once.
    /// - Returns: Whether nothing is left to do. `false` after the limit, without another try, or once it is stopped.
    func wait(within limit: Duration) async -> Bool {
        guard isUnfinished() else { return true }
        let start = ContinuousClock.now
        goOnNow()
        while isUnfinished(), isRunning || triesLeft > 0, !isStopped, !Task.isCancelled, ContinuousClock.now - start < limit {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let isDone = !isUnfinished()
        let seconds = String(format: "%.1f", (ContinuousClock.now - start) / .seconds(1))
        WitlyLog.info("An app's sign-in waited \(seconds) s for the recovery set-up, which is \(isDone ? "done" : "not done")")
        return isDone
    }
    
    /// For a log-out.
    /// - Returns: What has begun and can't be broken off. Nobody else should go on with the account before it has ended.
    func stop() -> Task<Void, Never>? {
        let running = task
        cancellable = nil
        isStopped = true
        triesLeft = 0
        task = nil
        return running
    }
    
    // MARK: - Private
    
    private func goOn() {
        guard task == nil, triesLeft > 0, isPossible(), isUnfinished() || isRepairUnfinished() else { return }
        task = Task { [weak self, delay] in
            var delay = delay
            // Another one may have taken its place before it began.
            while !Task.isCancelled, await self?.tryOnce() == false {
                try? await Task.sleep(for: delay)
                delay *= 3
            }
            guard !Task.isCancelled else { return }
            self?.task = nil
        }
    }
    
    /// - Returns: `nil` if there is nothing to do now, or no more tries.
    private func tryOnce() async -> Bool? {
        guard triesLeft > 0, isPossible(), isUnfinished() || isRepairUnfinished() else { return nil }
        triesLeft -= 1
        isRunning = true
        defer { isRunning = false }
        return await attempt()
    }
}
