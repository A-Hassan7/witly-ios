//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CryptoKit
import Foundation
import MatrixRustSDK

/// Saves a recovery key that the user changed or typed as the account's code, in place of the one saved before, so that
/// the next sign-in finds the key that works.
///
/// `SecureBackupController` calls this only after the SDK accepted the key, so a typing mistake never replaces a good code.
nonisolated struct WitlyRecoveryCodeKeeper: Sendable {
    let account: WitlyCanonicalAccount
    let deviceID: String
    var store = WitlyRecoveryCodeStore()
    var staged = WitlyRecoveryPassphraseStagingStore()
    var pendingIndicator = WitlyRecoveryStoragePendingIndicatorStore()
    var retryDelay = Duration.milliseconds(250)
    
    /// Before a new key goes to the homeserver. Until `keep` nobody knows whether it counts, and then it is the only copy, so `WitlySavedRecoveryCode`
    /// tries it too. It doesn't replace the saved code, which goes on working if the homeserver hasn't taken this one.
    /// - Returns: whether it is there. Without that it must not be sent.
    func stage(_ key: String) -> Bool {
        // One entry for each key: with two lost answers either of them can be the one that counts.
        let name = SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        do {
            _ = try staged.stagePassphraseIfNeeded(key, for: account, deviceID: deviceID + Self.newCodeMark + name)
            _ = try staged.claimAttemptedMarker(for: account, deviceID: deviceID + Self.newCodeMark + name)
            return true
        } catch {
            WitlyLog.error("Failed staging a new recovery key")
            return false
        }
    }
    
    /// Those that `stage` left and no `keep` has followed. Nil when they can't be read.
    func stagedCodes() -> [String]? {
        do {
            return try newCodeDeviceIDs().compactMap { try staged.stagedPassphrase(for: account, deviceID: $0) }
        } catch {
            WitlyLog.error("Failed reading the new recovery keys on this phone")
            return nil
        }
    }
    
    private func newCodeDeviceIDs() throws -> [String] {
        try staged.deviceIDs(for: account).filter { $0.contains(Self.newCodeMark) }
    }
    
    private static let newCodeMark = ".newCode."
    
    func keep(_ key: String) async {
        for attempt in 1...3 {
            do {
                try store.replaceCode(with: WitlyRecoveryCode(rawValue: key), for: account)
                // The first set-up may have left this warning: its code wasn't saved, but now one is.
                pendingIndicator.clearStoragePending(for: account.userID, deviceID: deviceID)
                forgetStaged()
                WitlyLog.info("Saved the recovery key that was just used as this account's code")
                return
            } catch {
                WitlyLog.error("Failed saving the recovery key that was just used, attempt \(attempt)")
                try? await Task.sleep(for: retryDelay)
            }
        }
    }
    
    /// The homeserver has just accepted the saved one, so none of these counts any more.
    private func forgetStaged() {
        for deviceID in (try? newCodeDeviceIDs()) ?? [] {
            try? staged.clear(for: account, deviceID: deviceID)
        }
    }
}

nonisolated extension WitlyRecoveryCodeKeeper {
    init?(client: ClientProtocol) {
        guard let userID = try? client.userId(), let deviceID = try? client.deviceId() else { return nil }
        self.init(account: WitlyCanonicalAccount(userID: userID, homeserverURL: client.homeserver()), deviceID: deviceID)
    }
}
