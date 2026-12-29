//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import MatrixRustSDK
import UIKit

/// The recovery set-up of an account on its first device. That it is still to be done is remembered in the keychain
/// before the wait for the device to be verified, so neither a slow sign-up nor a closed app can drop it.
/// `WitlyRecoveryCodeBootstrapCoordinator` holds the rules, such as that existing recovery is never replaced.
@MainActor
struct WitlyFirstDeviceRecovery {
    nonisolated struct Stores {
        var passphrases = WitlyRecoveryPassphraseStagingStore()
        var pending = WitlyRecoveryStoragePendingIndicatorStore()
        var codes: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore()
        var probe: WitlyMatrix4SDefaultKeyProbing = WitlyMatrix4SDefaultKeyRemoteProbe()
    }
    
    let encryption: Encryption
    let account: WitlyCanonicalAccount
    let deviceID: String
    private let accessToken: String
    private let stores: Stores
    
    init(encryption: Encryption, session: Session, stores: Stores = .init()) {
        self.encryption = encryption
        account = WitlyCanonicalAccount(userID: session.userId, homeserverURL: session.homeserverUrl)
        deviceID = session.deviceId
        accessToken = session.accessToken
        self.stores = stores
    }
    
    /// Still to be started, or started and cut off.
    var isUnfinished: Bool {
        isToBeStarted || (isAttempted && stores.pending.isStoragePending(for: account.userID, deviceID: deviceID))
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
        let encryption = encryption
        let coordinator = WitlyRecoveryCodeBootstrapCoordinator(enableRecovery: { passphrase in
            guard mayStart else { throw WitlyRecoveryCodeStoreError.conflict }
            _ = try await encryption.enableRecovery(waitForBackupsToUpload: false,
                                                    passphrase: passphrase,
                                                    progressListener: SDKListener.onMainActor { _ in })
        }, recoverExisting: { passphrase in
            try await encryption.recover(recoveryKey: passphrase)
        }, remote4SDefaultKeyProbe: stores.probe, passphraseStaging: stores.passphrases, codeStore: stores.codes, storagePending: stores.pending)
        
        let outcome = await coordinator.attemptBootstrap(for: account,
                                                         deviceID: deviceID,
                                                         accessToken: accessToken,
                                                         isFirstInstallClaimed: mayStart,
                                                         resumeExistingOnly: !mayStart,
                                                         recoveryState: { Self.map(encryption.recoveryState()) },
                                                         isVerifiedDevice: { encryption.verificationState() == .verified },
                                                         isBackupHealthy: { encryption.backupState() == .enabled })
        WitlyLog.info("Recovery set-up on the first device: \(outcome)")
        
        let isSettled = [.completed, .notEligible(.alreadyStored), .notEligible(.recoveryAlreadyConfigured)].contains(outcome)
        if isSettled || isAttempted { // From the attempt on, its own marks say what is left.
            do {
                try stores.passphrases.clearSetupNeeded(for: account, deviceID: deviceID)
            } catch {
                WitlyLog.error("Failed forgetting the finished recovery set-up of \(deviceID)")
            }
        }
        return isSettled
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
