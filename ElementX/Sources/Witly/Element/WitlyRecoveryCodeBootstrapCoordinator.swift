//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Security

/// Outcome of `WitlyRecoveryCodeBootstrapCoordinator.attemptBootstrap`.
nonisolated enum WitlyRecoveryCodeBootstrapOutcome: Equatable, Sendable {
    /// A code was generated, durably saved and read back identical, and this device/backup are
    /// both confirmed healthy — the account's P1 recovery-code bootstrap is genuinely complete.
    case completed
    /// SDK setup returned, but verification or backup health isn't confirmed.
    /// The pending indicator and device-local passphrase are retained for safe reconciliation.
    case completedPendingVerification
    /// This device/session is not currently a verified Matrix device, nor one whose own identity only
    /// lacks its signature (`WitlyFirstDeviceRecovery.finishSignUp()`). The mutating SDK API is
    /// never even attempted in this case — checked before any staging/marker write, immediately
    /// before the mutating call, and (alongside backup health) again after it returns.
    case deviceNotVerified
    /// Local/SDK/backend signals don't currently permit bootstrapping (see
    /// `WitlyRecoveryCodeEligibilityGate` for what each case means).
    case notEligible(WitlyRecoveryCodeEligibility)
    /// A prior or concurrent attempt cannot safely be reconciled in this call.
    case blockedByAmbiguousPriorAttempt
    /// The SDK call failed; a remote mutation is possible, so the attempt marker is retained.
    case generationFailed
    /// The SDK refused before it wrote anything, so the attempt doesn't count and nothing of it is left behind.
    case nothingStarted
    /// A code was generated, and the SDK's own recovery state was genuinely mutated, but this
    /// install's local copy could not be durably saved and confirmed identical (a genuine, repeated
    /// Keychain error, or a read-back mismatch) — or the staging layer itself could not be
    /// read/written. `WitlyRecoveryStoragePendingIndicating` is marked in this case so the
    /// account's "set up recovery" banner is kept visible until storage is actually confirmed — see
    /// that type's own doc comment.
    case persistenceFailed
}

/// Thrown by `enableRecovery` when the SDK refused before it wrote anything on the server.
nonisolated struct WitlyRecoveryNotStartedError: Error { }

/// Initial setup and nonrotating reconciliation on the backend-claimed first device, once it is verified. The one exception is
/// `WitlyFirstDeviceRecovery.finishSignUp()`, which makes sure of the identity itself.
struct WitlyRecoveryCodeBootstrapCoordinator: Sendable {
    // MainActor serialises in-process entry, including across instances. A durable, per-device Keychain
    // claim makes sure that only one passphrase is ever used, also when a restart repeats a cut-off setup.
    @MainActor private static var activeAttempts = Set<String>()
    private let enableRecovery: @Sendable (String) async throws -> Void
    private let recoverExisting: @Sendable (String) async throws -> Void
    private let areKeysCurrent: @Sendable () async -> Bool
    private let remote4SDefaultKeyProbe: WitlyMatrix4SDefaultKeyProbing
    private let passphraseStaging: WitlyRecoveryPassphraseStaging
    private let codeStore: WitlyRecoveryCodeStoring
    private let persister: WitlyRecoveryCodePersister
    private let storagePending: WitlyRecoveryStoragePendingIndicating
    private let generatePassphrase: @Sendable () throws -> String
    
    /// - Parameter areKeysCurrent: Whether the homeserver confirms that the account still uses this device's identity and backup.
    init(enableRecovery: @escaping @Sendable (String) async throws -> Void,
         recoverExisting: @escaping @Sendable (String) async throws -> Void,
         areKeysCurrent: @escaping @Sendable () async -> Bool,
         remote4SDefaultKeyProbe: WitlyMatrix4SDefaultKeyProbing = WitlyMatrix4SDefaultKeyRemoteProbe(),
         passphraseStaging: WitlyRecoveryPassphraseStaging = WitlyRecoveryPassphraseStagingStore(),
         codeStore: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore(),
         storagePending: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore(),
         generatePassphrase: @escaping @Sendable () throws -> String = WitlyRecoveryCodeBootstrapCoordinator.generateCSPRNGPassphrase) {
        self.enableRecovery = enableRecovery
        self.recoverExisting = recoverExisting
        self.areKeysCurrent = areKeysCurrent
        self.remote4SDefaultKeyProbe = remote4SDefaultKeyProbe
        self.passphraseStaging = passphraseStaging
        self.codeStore = codeStore
        persister = WitlyRecoveryCodePersister(store: codeStore)
        self.storagePending = storagePending
        self.generatePassphrase = generatePassphrase
    }
    
    @MainActor
    func attemptBootstrap(for account: WitlyCanonicalAccount,
                          deviceID: String,
                          accessToken: String,
                          isFirstInstallClaimed: Bool,
                          resumeExistingOnly: Bool = false,
                          recoveryState: @escaping @Sendable () -> SecureBackupRecoveryState,
                          isVerifiedDevice: @escaping @Sendable () -> Bool,
                          isBackupHealthy: @escaping @Sendable () -> Bool) async -> WitlyRecoveryCodeBootstrapOutcome {
        guard isFirstInstallClaimed || resumeExistingOnly, !deviceID.isEmpty else {
            return .notEligible(.requiresFirstInstallProof)
        }
        guard isVerifiedDevice(), !Task.isCancelled else { return .deviceNotVerified }
        
        let attemptID = account.canonicalKey + ":" + Data(deviceID.utf8).base64EncodedString()
        guard Self.activeAttempts.insert(attemptID).inserted else {
            return .blockedByAmbiguousPriorAttempt
        }
        defer { Self.activeAttempts.remove(attemptID) }
        
        let didAttempt: Bool
        let storedCode: WitlyRecoveryCode?
        do {
            didAttempt = try passphraseStaging.hasAttemptedMarker(for: account, deviceID: deviceID)
            storedCode = try codeStore.loadCode(for: account)
        } catch {
            return .persistenceFailed
        }
        let isPending = storagePending.isStoragePending(for: account.userID, deviceID: deviceID)
        if !isPending, storedCode != nil {
            return .notEligible(.alreadyStored)
        }
        guard !resumeExistingOnly || (didAttempt && isPending) else {
            return .notEligible(.requiresFirstInstallProof)
        }
        
        let remoteState = await remote4SDefaultKeyProbe.fetchDefaultKeyRemoteState(homeserverURL: account.homeserverURL,
                                                                                   userID: account.userID,
                                                                                   accessToken: accessToken)
        let interrupted: String?
        if didAttempt {
            guard let staged = interruptedPassphrase(for: account, deviceID: deviceID, storedCode: storedCode) else {
                return .blockedByAmbiguousPriorAttempt
            }
            // Without a default key this device's own attempt was cut off before anything could be used, as the SDK writes that
            // one last. So it goes on below with the same passphrase.
            if remoteState != .absent {
                // Resume only this device's own pending attempt after the server reports a default key.
                // recoverExisting opens the existing store with the staged credential; it never calls
                // enableRecovery, replaces a key, or tries to repair a backup.
                guard isPending, remoteState == .present, isVerifiedDevice(), !Task.isCancelled,
                      await (try? recoverExisting(staged)) != nil else {
                    return .blockedByAmbiguousPriorAttempt
                }
                return await finish(passphrase: staged, for: account, deviceID: deviceID,
                                    recoveryState: recoveryState, isVerifiedDevice: isVerifiedDevice,
                                    isBackupHealthy: isBackupHealthy)
            }
            interrupted = staged
        } else {
            guard !resumeExistingOnly, !isPending, storedCode == nil else { return .blockedByAmbiguousPriorAttempt }
            interrupted = nil
        }
        let eligibility = WitlyRecoveryCodeEligibilityGate.evaluate(hasStoredCodeLocally: false,
                                                                    recoveryState: recoveryState(),
                                                                    isFirstInstallClaimed: true,
                                                                    remote4SDefaultKeyState: remoteState)
        guard eligibility == .eligible else {
            return didAttempt ? .blockedByAmbiguousPriorAttempt : .notEligible(eligibility)
        }
        // Without a default key the identity may also have been reset, or recovery switched off, by another device. What this one
        // would store is then outdated.
        guard await areKeysCurrent() else {
            return didAttempt ? .blockedByAmbiguousPriorAttempt : .notEligible(.indeterminate)
        }
        guard isVerifiedDevice(), !Task.isCancelled else { return .deviceNotVerified }
        
        let passphrase: String
        do {
            if let interrupted {
                passphrase = interrupted
            } else {
                let candidate = try passphraseStaging.stagedPassphrase(for: account, deviceID: deviceID) ?? generatePassphrase()
                switch try passphraseStaging.stagePassphraseIfNeeded(candidate, for: account, deviceID: deviceID) {
                case .staged(let staged), .alreadyStaged(let staged): passphrase = staged
                }
                guard try passphraseStaging.claimAttemptedMarker(for: account, deviceID: deviceID) == .acquired else {
                    return .blockedByAmbiguousPriorAttempt
                }
            }
            try storagePending.markStoragePending(for: account.userID, deviceID: deviceID)
        } catch {
            return .persistenceFailed
        }
        
        guard isVerifiedDevice(), recoveryState() == .disabled, !Task.isCancelled else {
            return .blockedByAmbiguousPriorAttempt
        }
        
        do {
            try await enableRecovery(passphrase)
        } catch is WitlyRecoveryNotStartedError where !didAttempt {
            return takeBackAttempt(for: account, deviceID: deviceID)
        } catch {
            // A thrown SDK call can have completed a remote mutation. Keep the marker.
            return .generationFailed
        }
        return await finish(passphrase: passphrase, for: account, deviceID: deviceID,
                            recoveryState: recoveryState, isVerifiedDevice: isVerifiedDevice,
                            isBackupHealthy: isBackupHealthy)
    }
    
    /// What an earlier attempt of this device used, unless another code is saved.
    private func interruptedPassphrase(for account: WitlyCanonicalAccount, deviceID: String, storedCode: WitlyRecoveryCode?) -> String? {
        guard let staged = try? passphraseStaging.stagedPassphrase(for: account, deviceID: deviceID), !staged.isEmpty,
              storedCode == nil || storedCode == WitlyRecoveryCode(rawValue: staged) else { return nil }
        return staged
    }
    
    /// The warning goes first: a marker that stays alone doesn't stop the next try, a warning would.
    private func takeBackAttempt(for account: WitlyCanonicalAccount, deviceID: String) -> WitlyRecoveryCodeBootstrapOutcome {
        storagePending.clearStoragePending(for: account.userID, deviceID: deviceID)
        do {
            try passphraseStaging.releaseAttemptedMarker(for: account, deviceID: deviceID)
            return .nothingStarted
        } catch {
            try? storagePending.markStoragePending(for: account.userID, deviceID: deviceID)
            return .generationFailed
        }
    }
    
    /// The homeserver has the code by now. If the user leaves meanwhile, it is still checked and saved, as it would otherwise only be in this
    /// phone's own keychain, and another phone would ask for a code that nobody has. So this doesn't run in the task that can be cancelled.
    @MainActor
    private func finish(passphrase: String,
                        for account: WitlyCanonicalAccount,
                        deviceID: String,
                        recoveryState: @escaping @Sendable () -> SecureBackupRecoveryState,
                        isVerifiedDevice: @escaping @Sendable () -> Bool,
                        isBackupHealthy: @escaping @Sendable () -> Bool) async -> WitlyRecoveryCodeBootstrapOutcome {
        await Task {
            await save(passphrase: passphrase, for: account, deviceID: deviceID,
                       recoveryState: recoveryState, isVerifiedDevice: isVerifiedDevice, isBackupHealthy: isBackupHealthy)
        }.value
    }
    
    @MainActor
    private func save(passphrase: String,
                      for account: WitlyCanonicalAccount,
                      deviceID: String,
                      recoveryState: @Sendable () -> SecureBackupRecoveryState,
                      isVerifiedDevice: @Sendable () -> Bool,
                      isBackupHealthy: @Sendable () -> Bool) async -> WitlyRecoveryCodeBootstrapOutcome {
        // Store the same validated high-entropy passphrase on normal completion and after
        // interruption; the transient SDK-returned export key is never a competing value.
        guard !passphrase.isEmpty, isVerifiedDevice(),
              recoveryState() == .enabled, isBackupHealthy(),
              await areKeysCurrent() // Another device may have reset the identity since the check before the setup.
        else { return .completedPendingVerification }
        let code = WitlyRecoveryCode(rawValue: passphrase)
        guard await persister.persist(code, for: account) == .persisted else { return .persistenceFailed }
        do {
            guard try codeStore.loadCode(for: account) == code else { return .persistenceFailed }
        } catch {
            return .persistenceFailed
        }
        guard isVerifiedDevice(), recoveryState() == .enabled, isBackupHealthy() else {
            return .completedPendingVerification
        }
        storagePending.clearStoragePending(for: account.userID, deviceID: deviceID)
        guard !storagePending.isStoragePending(for: account.userID, deviceID: deviceID) else {
            return .persistenceFailed
        }
        // Retain the marker even on success. A temporarily missing sync item is not a new account.
        return .completed
    }
    
    /// A fresh, high-entropy (256-bit), CSPRNG passphrase — `SecRandomCopyBytes`-backed, matching
    /// this repo's existing convention for secret generation (see
    /// `EncryptionKeyProvider`/`WitlyInstallationCredentialStore`). Hex-encoded so it's safe to pass
    /// as a plain string to `SecretStorageKey.newFromPassphrase(passphrase:)` without further escaping.
    nonisolated static func generateCSPRNGPassphrase() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw WitlyRecoveryCodeStoreError.writeFailed }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
