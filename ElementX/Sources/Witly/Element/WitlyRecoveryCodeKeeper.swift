//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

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
    var pendingIndicator = WitlyRecoveryStoragePendingIndicatorStore()
    var retryDelay = Duration.milliseconds(250)
    
    func keep(_ key: String) async {
        for attempt in 1...3 {
            do {
                try store.replaceCode(with: WitlyRecoveryCode(rawValue: key), for: account)
                // The first set-up may have left this warning: its code wasn't saved, but now one is.
                pendingIndicator.clearStoragePending(for: account.userID, deviceID: deviceID)
                WitlyLog.info("Saved the recovery key that was just used as this account's code")
                return
            } catch {
                WitlyLog.error("Failed saving the recovery key that was just used, attempt \(attempt)")
                try? await Task.sleep(for: retryDelay)
            }
        }
    }
}

nonisolated extension WitlyRecoveryCodeKeeper {
    init?(client: ClientProtocol) {
        guard let userID = try? client.userId(), let deviceID = try? client.deviceId() else { return nil }
        self.init(account: WitlyCanonicalAccount(userID: userID, homeserverURL: client.homeserver()), deviceID: deviceID)
    }
}
