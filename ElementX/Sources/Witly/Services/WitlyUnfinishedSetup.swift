//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Which account was signed in to on the start page and hasn't reached its chats yet, so that the app can go on with the
/// set-up after it was closed.
///
/// The sign-in alone doesn't say that: a log-out by the system leaves one behind too.
struct WitlyUnfinishedSetup {
    static let key = "witlyUnfinishedSetup"
    static let leftKey = "witlyLeftSetup"
    
    var defaults: UserDefaults = .standard
    
    /// The ID of the Witly account.
    var userID: String? {
        defaults.string(forKey: Self.key)
    }
    
    func begin(userID: String) {
        defaults.set(userID, forKey: Self.key)
    }
    
    func end() {
        defaults.removeObject(forKey: Self.key)
    }
    
    // MARK: - Left
    
    /// The Matrix user of a set-up that was left, for as long as its saved sign-in may still be on the phone.
    var leftMatrixUserID: String? {
        defaults.string(forKey: Self.leftKey)
    }
    
    func leave(matrixUserID: String) {
        defaults.set(matrixUserID, forKey: Self.leftKey)
    }
    
    /// The saved sign-in is gone, or belongs to a new set-up of the same account.
    func forgetLeft(matrixUserID: String) {
        guard leftMatrixUserID == matrixUserID else { return }
        defaults.removeObject(forKey: Self.leftKey)
    }
    
    /// For the start of the app, before anything reads the saved sign-ins: it may have been closed before the one of a set-up that was left
    /// was gone, and would open that account. Nothing else goes, as the same account goes on with the device's keys.
    func removeLeftSignIn(from keychain: KeychainControllerProtocol) {
        guard let leftMatrixUserID else { return }
        WitlyLog.info("Removing the sign-in of a set-up that was left before the app was closed")
        keychain.removeRestorationTokenForUsername(leftMatrixUserID)
        forgetLeft(matrixUserID: leftMatrixUserID)
    }
}
