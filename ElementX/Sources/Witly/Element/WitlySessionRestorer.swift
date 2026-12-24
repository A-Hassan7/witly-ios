//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

enum WitlySessionRestoreError: Error {
    case failedRestoringSession(Error)
    case failedBuildingUserSession(UserSessionStoreError)
}

/// Restores a per-installation AGChat Matrix session into the Rust SDK and produces an Element
/// `UserSession`, so Witly onboarding can hand back to `AppCoordinator` via the same
/// `didLoginWithSession` delegate Element's own auth flow uses.
///
/// This is the critical iP1 handoff. It deliberately uses **only** public Element APIs (no core edit
/// to the client layer): it builds a `Session` from the provisioned credentials, then reuses
/// `ClientFactory.makeAppClient` (which runs `restoreSessionWith` and invokes
/// `appHooks.clientFactoryHook`) and `UserSessionStore.userSession(for:…)` (which persists the
/// keychain `RestorationToken`). Restoring directly sidesteps `login()`'s "non-OAuth session with a
/// refresh token" rejection — our `Session` carries no refresh token and no OAuth data.
///
/// `credentials` must come from `WitlyInstallationSessionProvisioning` (this installation's own
/// per-device session) — never from the legacy shared-identity `WitlyProvisioning` response.
struct WitlySessionRestorer {
    private let clientFactory: ClientFactoryProtocol
    private let userSessionStore: UserSessionStoreProtocol
    private let encryptionKeyProvider: EncryptionKeyProviderProtocol
    private let cryptoIdentityStore: WitlyCryptoIdentityStore
    private let appSettings: AppSettings
    private let appHooks: AppHooks
    private let recoveryBootstrapVerificationTimeout: Duration
    private let recoveryBootstrapVerificationPollInterval: Duration
    
    init(userSessionStore: UserSessionStoreProtocol,
         appSettings: AppSettings,
         appHooks: AppHooks,
         clientFactory: ClientFactoryProtocol = ClientFactory(),
         encryptionKeyProvider: EncryptionKeyProviderProtocol = EncryptionKeyProvider(),
         cryptoIdentityStore: WitlyCryptoIdentityStore = WitlyCryptoIdentityStore(),
         recoveryBootstrapVerificationTimeout: Duration = .seconds(3),
         recoveryBootstrapVerificationPollInterval: Duration = .milliseconds(150)) {
        self.userSessionStore = userSessionStore
        self.appSettings = appSettings
        self.appHooks = appHooks
        self.clientFactory = clientFactory
        self.encryptionKeyProvider = encryptionKeyProvider
        self.cryptoIdentityStore = cryptoIdentityStore
        self.recoveryBootstrapVerificationTimeout = recoveryBootstrapVerificationTimeout
        self.recoveryBootstrapVerificationPollInterval = recoveryBootstrapVerificationPollInterval
    }
    
    func restore(credentials: WitlyInstallationMatrixCredentials) async -> Result<UserSessionProtocol, WitlySessionRestoreError> {
        let session = Session(accessToken: credentials.accessToken,
                              refreshToken: nil,
                              userId: credentials.userID,
                              deviceId: credentials.deviceID,
                              homeserverUrl: credentials.homeserverURL,
                              oauthData: nil,
                              slidingSyncVersion: .native)
        
        // Reuse the same local crypto identity for a given device ID across repeated onboarding
        // runs (see WitlyCryptoIdentityStore) instead of generating a fresh one every time.
        let identity: WitlyCryptoIdentity
        if let existing = cryptoIdentityStore.load(deviceID: credentials.deviceID) {
            WitlyLog.info("Reusing local crypto identity for device \(credentials.deviceID)")
            identity = existing
        } else {
            identity = WitlyCryptoIdentity(sessionDirectories: SessionDirectories(),
                                           passphrase: encryptionKeyProvider.generateKey().base64EncodedString())
            cryptoIdentityStore.save(identity, deviceID: credentials.deviceID)
        }
        let sessionDirectories = identity.sessionDirectories
        let passphrase = identity.passphrase
        
        let restorationToken = RestorationToken(session: session,
                                                sessionDirectories: sessionDirectories,
                                                passphrase: passphrase,
                                                pusherNotificationClientIdentifier: nil)
        let keychainCredentials = KeychainCredentials(userID: credentials.userID, restorationToken: restorationToken)
        
        do {
            WitlyLog.info("Restoring provisioned Matrix session for \(credentials.userID)")
            let client = try await clientFactory.makeAppClient(credentials: keychainCredentials,
                                                               clientSessionDelegate: userSessionStore.clientSessionDelegate,
                                                               appSettings: appSettings,
                                                               appHooks: appHooks)
            
            switch await userSessionStore.userSession(for: client, sessionDirectories: sessionDirectories, passphrase: passphrase) {
            case .success(let userSession):
                // Persist the Matrix session before any remote recovery mutation. Otherwise a
                // force-quit after the recovery write could leave no session to resume on launch.
                if credentials.isFirstInstall,
                   let saved = try? userSessionStore.clientSessionDelegate.retrieveSessionFromKeychain(userId: credentials.userID),
                   saved.userId == credentials.userID, saved.deviceId == credentials.deviceID,
                   saved.accessToken == credentials.accessToken {
                    await attemptRecoveryBootstrap(client: client, credentials: credentials)
                }
                WitlyLog.info("Provisioned session restored; user session ready")
                return .success(userSession)
            case .failure(let error):
                WitlyLog.error("Failed building user session from restored client: \(error)")
                return .failure(.failedBuildingUserSession(error))
            }
        } catch {
            WitlyLog.error("Failed restoring provisioned session: \(error)")
            if !sessionDirectories.isNonTransientUserDataValid() {
                // No keys were ever created, so a retry can still use this device ID.
                cryptoIdentityStore.remove(deviceID: credentials.deviceID)
            }
            return .failure(.failedRestoringSession(error))
        }
    }
    
    // MARK: - Recovery bootstrap
    
    /// Attempts the account's P1 recovery-code bootstrap using the pinned raw SDK surface directly
    /// off `client` (`MatrixRustSDK.ClientProtocol`/`Encryption`) — never through
    /// `ClientProxy`/`SecureBackupControllerProtocol`, and never the `generateRecoveryKey` wrapper
    /// (see `WitlyRecoveryCodeBootstrapCoordinator`'s doc comment for why). Best-effort: any
    /// non-`.completed` outcome is logged (never the passphrase/recovery key themselves — the
    /// outcome enum carries no secret material) and never fails session restore itself — recovery
    /// bootstrap is strictly additive to a successful login.
    private func attemptRecoveryBootstrap(client: ClientProtocol, credentials: WitlyInstallationMatrixCredentials) async {
        let encryption = client.encryption()
        let account = WitlyCanonicalAccount(userID: credentials.userID, homeserverURL: credentials.homeserverURL)
        
        guard await Self.waitForVerifiedDevice(encryption: encryption,
                                               timeout: recoveryBootstrapVerificationTimeout,
                                               pollInterval: recoveryBootstrapVerificationPollInterval) else { return }
        
        let coordinator = Self.recoveryCoordinator(encryption: encryption, allowsInitialSetup: true)
        
        let outcome = await coordinator.attemptBootstrap(for: account,
                                                         deviceID: credentials.deviceID,
                                                         accessToken: credentials.accessToken,
                                                         isFirstInstallClaimed: credentials.isFirstInstall,
                                                         recoveryState: { Self.mapRecoveryState(encryption.recoveryState()) },
                                                         isVerifiedDevice: { encryption.verificationState() == .verified },
                                                         isBackupHealthy: { encryption.backupState() == .enabled })
        WitlyLog.info("Witly recovery-code bootstrap attempt finished with outcome: \(outcome)")
    }
    
    /// A normal relaunch may only reconcile a pending, durable first-device attempt. It may
    /// never generate recovery material, provision a new device, or rotate any existing key.
    static func resumePendingRecovery(client: ClientProtocol, expectedSession: Session) async {
        let indicator = WitlyRecoveryStoragePendingIndicatorStore()
        guard indicator.isStoragePending(for: expectedSession.userId, deviceID: expectedSession.deviceId),
              let session = try? client.session(),
              session.userId == expectedSession.userId,
              session.deviceId == expectedSession.deviceId,
              !session.deviceId.isEmpty, !session.accessToken.isEmpty
        else { return }
        let account = WitlyCanonicalAccount(userID: session.userId, homeserverURL: session.homeserverUrl)
        guard (try? WitlyRecoveryPassphraseStagingStore().hasAttemptedMarker(for: account, deviceID: session.deviceId)) == true
        else { return }
        
        let encryption = client.encryption()
        guard await waitForVerifiedDevice(encryption: encryption, timeout: .seconds(3), pollInterval: .milliseconds(150))
        else { return }
        let coordinator = recoveryCoordinator(encryption: encryption, allowsInitialSetup: false)
        let outcome = await coordinator.attemptBootstrap(for: account,
                                                         deviceID: session.deviceId,
                                                         accessToken: session.accessToken,
                                                         isFirstInstallClaimed: false,
                                                         resumeExistingOnly: true,
                                                         recoveryState: { Self.mapRecoveryState(encryption.recoveryState()) },
                                                         isVerifiedDevice: { encryption.verificationState() == .verified },
                                                         isBackupHealthy: { encryption.backupState() == .enabled })
        WitlyLog.info("Witly pending recovery retry finished: \(outcome)")
    }
    
    private static func recoveryCoordinator(encryption: Encryption, allowsInitialSetup: Bool) -> WitlyRecoveryCodeBootstrapCoordinator {
        WitlyRecoveryCodeBootstrapCoordinator(enableRecovery: { passphrase in
            guard allowsInitialSetup else { throw WitlyRecoveryCodeStoreError.conflict }
            _ = try await encryption.enableRecovery(waitForBackupsToUpload: false,
                                                    passphrase: passphrase,
                                                    progressListener: SDKListener.onMainActor { _ in })
        }, recoverExisting: { passphrase in
            try await encryption.recover(recoveryKey: passphrase)
        })
    }
    
    /// Bounded, clock-based poll for this freshly-restored session's own cross-signing bootstrap
    /// (`ClientFactory`'s `autoEnableCrossSigning(true)`) to settle on `.verified` — mirrors
    /// `WitlyOnboardingFlowCoordinator.markIfGenuinelyVerifiedFirstInstall`'s bounded wait, but reads
    /// the raw `Encryption.verificationState()` directly rather than waiting for a UI publisher.
    private static func waitForVerifiedDevice(encryption: Encryption, timeout: Duration, pollInterval: Duration) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        
        while ContinuousClock.now < deadline {
            if Task.isCancelled {
                return false
            }
            if encryption.verificationState() == .verified {
                return true
            }
            try? await Task.sleep(for: pollInterval)
        }
        
        return encryption.verificationState() == .verified
    }
    
    /// Maps the raw SDK's `RecoveryState` to `SecureBackupRecoveryState` identically to
    /// `SecureBackupController`'s own listener mapping (`.settingUp` is never produced here — it's
    /// only ever set locally by a progress listener mid-`enableRecovery` call, not a state the raw
    /// SDK itself reports from `recoveryState()`).
    private nonisolated static func mapRecoveryState(_ state: RecoveryState) -> SecureBackupRecoveryState {
        switch state {
        case .unknown: .unknown
        case .enabled: .enabled
        case .disabled: .disabled
        case .incomplete: .incomplete
        }
    }
}
