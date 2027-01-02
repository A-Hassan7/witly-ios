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
/// `UserSession`, so Witly onboarding can hand back to `RootFlowCoordinator` the way
/// Element's own auth flow does.
///
/// This is the critical iP1 handoff. It deliberately uses **only** public Element APIs (no core edit
/// to the client layer): it builds a `Session` from the provisioned credentials, then reuses
/// `ClientFactory.makeAppClient` (which runs `restoreSessionWith` and invokes
/// `appHooks.clientFactoryHook`) and `UserSessionManager.userSession(for:…)` (which persists the
/// keychain `RestorationToken`). Restoring directly sidesteps `login()`'s "non-OAuth session with a
/// refresh token" rejection — our `Session` carries no refresh token and no OAuth data.
///
/// `credentials` must come from `WitlyInstallationSessionProvisioning` (this installation's own
/// per-device session) — never from the legacy shared-identity `WitlyProvisioning` response.
struct WitlySessionRestorer {
    private let clientFactory: ClientFactoryProtocol
    private let userSessionManager: UserSessionManagerProtocol
    private let encryptionKeyProvider: EncryptionKeyProviderProtocol
    private let cryptoIdentityStore: WitlyCryptoIdentityStore
    private let appSettings: AppSettings
    private let appHooks: AppHooks
    private let recoveryStores: WitlyFirstDeviceRecovery.Stores
    private let recoveryBootstrapVerificationTimeout: Duration
    private let recoveryBootstrapVerificationPollInterval: Duration
    
    init(userSessionManager: UserSessionManagerProtocol,
         appSettings: AppSettings,
         appHooks: AppHooks,
         clientFactory: ClientFactoryProtocol = ClientFactory(),
         encryptionKeyProvider: EncryptionKeyProviderProtocol = EncryptionKeyProvider(),
         cryptoIdentityStore: WitlyCryptoIdentityStore = WitlyCryptoIdentityStore(),
         recoveryStores: WitlyFirstDeviceRecovery.Stores = .init(),
         recoveryBootstrapVerificationTimeout: Duration = .seconds(3),
         recoveryBootstrapVerificationPollInterval: Duration = .milliseconds(150)) {
        self.userSessionManager = userSessionManager
        self.appSettings = appSettings
        self.appHooks = appHooks
        self.clientFactory = clientFactory
        self.encryptionKeyProvider = encryptionKeyProvider
        self.cryptoIdentityStore = cryptoIdentityStore
        self.recoveryStores = recoveryStores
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
                              slidingSyncVersion: .unstable)
        
        // Reuse the same local crypto identity for a given device ID across repeated onboarding
        // runs (see WitlyCryptoIdentityStore) instead of generating a fresh one every time.
        let identity: WitlyCryptoIdentity
        if let existing = cryptoIdentityStore.load(deviceID: credentials.deviceID) {
            WitlyLog.info("Reusing local crypto identity for device \(credentials.deviceID)")
            identity = existing
        } else {
            identity = WitlyCryptoIdentity(sessionDirectories: SessionDirectories(),
                                           passphrase: encryptionKeyProvider.generateKey())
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
                                                               clientSessionDelegate: userSessionManager.clientSessionDelegate,
                                                               appSettings: appSettings,
                                                               appHooks: appHooks)
            
            let recovery = WitlyFirstDeviceRecovery(encryption: client.encryption(), session: session, stores: recoveryStores)
            if credentials.isFirstInstall {
                recovery.remember()
            }
            
            switch await userSessionManager.userSession(for: client, sessionDirectories: sessionDirectories, passphrase: passphrase) {
            case .success(let userSession):
                // Persist the Matrix session before any remote recovery mutation. Otherwise a
                // force-quit after the recovery write could leave no session to resume on launch.
                if credentials.isFirstInstall,
                   let saved = try? userSessionManager.clientSessionDelegate.retrieveSessionFromKeychain(userId: credentials.userID),
                   saved.userId == credentials.userID, saved.deviceId == credentials.deviceID,
                   saved.accessToken == credentials.accessToken {
                    await setUpRecovery(recovery)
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
    
    // MARK: - Recovery set-up
    
    /// Never fails the restore itself. When the wait runs out, `WitlyRecoverySetup` goes on as soon as the
    /// device is verified and has its backup, behind whatever page shows then.
    private func setUpRecovery(_ recovery: WitlyFirstDeviceRecovery) async {
        guard await Self.waitUntilReady(encryption: recovery.encryption,
                                        timeout: recoveryBootstrapVerificationTimeout,
                                        pollInterval: recoveryBootstrapVerificationPollInterval) else {
            WitlyLog.warning("The first device isn't verified yet or has no message backup, so the recovery set-up goes on later")
            return
        }
        _ = await recovery.attempt(isFirstDevice: true)
    }
    
    /// Bounded, clock-based poll for this freshly-restored session's own cross-signing bootstrap
    /// (`ClientFactory`'s `autoEnableCrossSigning(true)`) to settle on `.verified` — mirrors
    /// `WitlyOnboardingFlowCoordinator.markIfGenuinelyVerifiedFirstInstall`'s bounded wait, but reads
    /// the raw `Encryption.verificationState()` directly rather than waiting for a UI publisher.
    /// The message backup that the SDK then makes by itself has to be there too (see `WitlyFirstDeviceRecovery.attempt`).
    private static func waitUntilReady(encryption: Encryption, timeout: Duration, pollInterval: Duration) async -> Bool {
        let isReady = { encryption.verificationState() == .verified && encryption.backupState() == .enabled }
        let deadline = ContinuousClock.now.advanced(by: timeout)
        
        while ContinuousClock.now < deadline {
            if Task.isCancelled {
                return false
            }
            if isReady() {
                return true
            }
            try? await Task.sleep(for: pollInterval)
        }
        
        return isReady()
    }
}
