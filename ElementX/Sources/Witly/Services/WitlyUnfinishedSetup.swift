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
}
