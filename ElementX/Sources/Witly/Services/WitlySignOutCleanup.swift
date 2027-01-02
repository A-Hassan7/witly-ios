//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import KeychainAccess

/// Removes what an account keeps on this phone once it has left. Every way of signing out comes through here
/// (`UserSessionManager.logout`, through `WitlySignOut`), after the chats of the account were removed from the phone.
///
/// Only entries of the account that leaves are touched, and nothing that is still needed to read its messages again.
@MainActor
final class WitlySignOutCleanup {
    struct Departure {
        let account: WitlyCanonicalAccount
        let deviceID: String?
        let intent: WitlyLogoutIntent
        /// The homeserver confirmed that this device is logged out.
        let isDeviceLoggedOut: Bool
    }
    
    struct Outcome {
        /// Nil when the Witly sign-in wasn't ended with the server.
        var signOut: WitlySignOutOutcome?
        var wasSignedOutElsewhere = false
    }
    
    static let filesRemovedKey = "witlyCreationFilesRemoved"
    
    private let session: WitlySession
    private let isSignedOutElsewhere: () async -> Bool
    private let files: WitlyCreationFiles
    private let installationSecrets: WitlyInstallationCredentialStore
    private let cryptoIdentities: WitlyCryptoIdentityStore
    private let stagedPassphrases: WitlyRecoveryPassphraseStagingStore
    private let pendingIndicator: WitlyRecoveryStoragePendingIndicatorStore
    private let recoveryCodes: WitlyRecoveryCodeStore
    private let keptQuestions: Keychain
    private let askDrafts: URL
    private let defaults: UserDefaults
    private let forgetSentFiles: () -> Void
    
    /// Read while the account is signed in: some ways out have already removed the sign-in.
    private var witlyUserID: String?
    
    init(session: WitlySession = WitlySession(),
         isSignedOutElsewhere: (() async -> Bool)? = nil,
         files: WitlyCreationFiles = .shared,
         installationSecrets: WitlyInstallationCredentialStore = WitlyInstallationCredentialStore(),
         cryptoIdentities: WitlyCryptoIdentityStore = WitlyCryptoIdentityStore(),
         stagedPassphrases: WitlyRecoveryPassphraseStagingStore = WitlyRecoveryPassphraseStagingStore(),
         pendingIndicator: WitlyRecoveryStoragePendingIndicatorStore = WitlyRecoveryStoragePendingIndicatorStore(),
         recoveryCodes: WitlyRecoveryCodeStore = WitlyRecoveryCodeStore(),
         keptQuestions: Keychain = WitlyKeptQuestions.keychain,
         askDrafts: URL = WitlyAskDrafts.directory,
         defaults: UserDefaults = .standard,
         forgetSentFiles: @escaping () -> Void = { WitlySentFiles.forgetAll() }) {
        self.session = session
        self.isSignedOutElsewhere = isSignedOutElsewhere ?? {
            let client = AGChatAPIClient(session: session)
            return await Self.isRefusedAsSignedOut { _ = try await client.getCredits() }
        }
        self.files = files
        self.installationSecrets = installationSecrets
        self.cryptoIdentities = cryptoIdentities
        self.stagedPassphrases = stagedPassphrases
        self.pendingIndicator = pendingIndicator
        self.recoveryCodes = recoveryCodes
        self.keptQuestions = keptQuestions
        self.askDrafts = askDrafts
        self.defaults = defaults
        self.forgetSentFiles = forgetSentFiles
    }
    
    /// Once after an update, for files from before they were removed at every sign-out.
    static func removeFilesOnce(files: WitlyCreationFiles = .shared, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: filesRemovedKey) else { return }
        files.removeAll()
        defaults.set(true, forKey: filesRemovedKey)
    }
    
    func sessionStarted() async {
        witlyUserID = await session.userID
    }
    
    func finish(_ departure: Departure) async -> Outcome {
        files.removeAll()
        WitlyAcceptedDeletion(userID: departure.account.userID, defaults: defaults).forget()
        WitlyAnsweredMessages.forget(userID: departure.account.userID, defaults: defaults)
        WitlyLowCreditsMemory.forget(userID: departure.account.userID, defaults: defaults)
        WitlySwipeHintMemory.forget(userID: departure.account.userID, defaults: defaults)
        WitlyPopularTabMemory.forget(userID: departure.account.userID, defaults: defaults)
        WitlyCodeReminder.forget(userID: departure.account.userID, defaults: defaults)
        WitlyNewStart.forget(userID: departure.account.userID, defaults: defaults)
        WitlyWasThisYou.forget(userID: departure.account.userID, defaults: defaults)
        WitlyChatLogin.forget(userID: departure.account.userID, defaults: defaults)
        WitlyLeftLogins.forget(defaults: defaults)
        WitlyUnfinishedSetup(defaults: defaults).end()
        WitlyUnfinishedSetup(defaults: defaults).forgetLeft(matrixUserID: departure.account.userID)
        WitlySentAgain.forget(userID: departure.account.userID, defaults: defaults)
        WitlyAIDeviceStore(userID: departure.account.userID, defaults: defaults).forget()
        WitlyCreationMemory.remove(userID: departure.account.userID, from: defaults)
        WitlyKeptQuestions.remove(userID: departure.account.userID, from: keptQuestions)
        WitlyAskDrafts.remove(userID: departure.account.userID, from: askDrafts)
        forgetSentFiles()
        
        let currentUserID = await session.userID
        let userID = witlyUserID ?? currentUserID
        witlyUserID = nil
        
        var intent = departure.intent
        var outcome = Outcome()
        if [.system, .signInRefused].contains(intent), currentUserID != nil, await isSignedOutElsewhere() {
            intent = .signInRefused
            outcome.wasSignedOutElsewhere = true
        }
        
        let isDeleted = intent == .accountDeleted
        removeRecoverySetup(of: departure, isDeleted: isDeleted)
        removeDevice(of: departure, userID: userID, isDeleted: isDeleted,
                     isGone: departure.isDeviceLoggedOut || outcome.wasSignedOutElsewhere)
        
        if isDeleted {
            recoveryCodes.removeCode(for: departure.account)
            await session.clear()
        } else {
            outcome.signOut = await WitlyExplicitLogoutHandler(signer: session).completeLogout(intent: intent)
        }
        return outcome
    }
    
    /// Whether AGChat turns this sign-in down because its device was signed out from another one. Any other answer, or
    /// none in time, says nothing.
    static func isRefusedAsSignedOut(timeout: Duration = .seconds(5), request: @escaping @MainActor () async throws -> Void) async -> Bool {
        let answer = Task {
            do {
                try await request()
                return false
            } catch {
                let error = error as? AGChatAPIError
                return error?.status == 403 && error?.code == "device_signed_out"
            }
        }
        let timer = Task {
            try? await Task.sleep(for: timeout)
            answer.cancel()
        }
        defer { timer.cancel() }
        return await answer.value
    }
    
    // MARK: - Private
    
    /// What the first device keeps while it sets up the recovery code.
    private func removeRecoverySetup(of departure: Departure, isDeleted: Bool) {
        guard let deviceID = departure.deviceID else { return }
        guard isDeleted || !isOnlyCopy(of: departure.account, deviceID: deviceID) else {
            WitlyLog.warning("Kept the staged recovery passphrase of \(deviceID): there is no other copy on this phone")
            return
        }
        // Earlier sign-ins may have left one too. It is only useless once the account is deleted.
        let earlier = isDeleted ? (try? stagedPassphrases.deviceIDs(for: departure.account)) ?? [] : []
        for deviceID in Set(earlier + [deviceID]) {
            do {
                try stagedPassphrases.clear(for: departure.account, deviceID: deviceID)
            } catch {
                WitlyLog.error("Failed removing the staged recovery passphrase of \(deviceID)")
            }
            pendingIndicator.clearStoragePending(for: departure.account.userID, deviceID: deviceID)
        }
    }
    
    /// A staged passphrase that was used opens the account's message backup. It may only go once it is saved as the
    /// recovery code. A read that fails counts as not saved.
    private func isOnlyCopy(of account: WitlyCanonicalAccount, deviceID: String) -> Bool {
        do {
            guard let staged = try stagedPassphrases.stagedPassphrase(for: account, deviceID: deviceID),
                  try stagedPassphrases.hasAttemptedMarker(for: account, deviceID: deviceID) else { return false }
            return try recoveryCodes.loadCode(for: account) != WitlyRecoveryCode(rawValue: staged)
        } catch {
            return true
        }
    }
    
    /// The installation secret decides the device ID, and the crypto identity tells that the keys of that device are gone
    /// (`WitlyInstallationSessionProvisioning`). So they only go together, and only when the device is gone from the
    /// server too: otherwise the next sign-in needs them to log the old device out.
    private func removeDevice(of departure: Departure, userID: String?, isDeleted: Bool, isGone: Bool) {
        guard let deviceID = departure.deviceID else { return }
        defaults.removeObject(forKey: WitlyBackupLetGo.key(departure.account.userID, deviceID))
        defaults.removeObject(forKey: WitlyBackupChoice.everyKeyMark(departure.account.userID, deviceID))
        defaults.removeObject(forKey: WitlyBackupChoice.withoutCodeMark(departure.account.userID, deviceID))
        defaults.removeObject(forKey: WitlyBackupChoice.unclearCodeMark(departure.account.userID, deviceID))
        defaults.removeObject(forKey: WitlyStartFreshMark.key(departure.account.userID, deviceID))
        if isDeleted {
            cryptoIdentities.remove(deviceID: deviceID)
            if let userID {
                installationSecrets.clear(forSupabaseUserID: userID)
            }
        } else if isGone, let userID, cryptoIdentities.hasLostIdentity(deviceID: deviceID) {
            installationSecrets.clear(forSupabaseUserID: userID)
            cryptoIdentities.remove(deviceID: deviceID)
        }
    }
}
