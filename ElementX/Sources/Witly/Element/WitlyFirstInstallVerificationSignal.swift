//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// One-shot handoff for the exact restored session instance, not a device ID or an account-wide preference.
/// The consumer must also recheck live SDK verification before completing identity confirmation.
final class WitlyFirstInstallVerificationSignal: @unchecked Sendable {
    static let shared = WitlyFirstInstallVerificationSignal()
    
    private let lock = NSLock()
    private weak var verifiedSession: AnyObject?
    
    init() { }
    
    func markVerified(session: AnyObject) {
        lock.lock()
        defer { lock.unlock() }
        verifiedSession = session
    }
    
    func take(session: AnyObject) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard verifiedSession === session else { return false }
        verifiedSession = nil
        return true
    }
}
