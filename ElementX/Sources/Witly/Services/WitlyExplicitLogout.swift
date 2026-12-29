//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Why a sign-out is happening. Only the user's own request, here or on another device, may revoke the Witly (Supabase)
/// session; token invalidation, `didReceiveAuthError`, app-lock force logout and soft logout are
/// `system` and must never contact Supabase.
nonisolated enum WitlyLogoutIntent: Sendable, Equatable {
    case explicitCustomerRequest
    /// The account certainly no longer exists.
    case accountDeleted
    /// The backend doesn't take this sign-in any more: a device was signed out since.
    case signInRefused
    case system
}

/// Carries the intent from the point the customer confirmed Log out to the point the logout runs.
/// Armed only by the explicit path and consumed exactly once, so a later system-initiated sign-out
/// can never inherit an old explicit intent.
nonisolated struct WitlyLogoutIntentTracker: Sendable {
    private var pending = WitlyLogoutIntent.system
    
    mutating func markExplicit() {
        mark(.explicitCustomerRequest)
    }
    
    mutating func mark(_ intent: WitlyLogoutIntent) {
        pending = intent
    }
    
    mutating func consume() -> WitlyLogoutIntent {
        defer { pending = .system }
        return pending
    }
}

nonisolated protocol WitlyCurrentSessionSigningOut: Sendable {
    func signOutCurrentSession() async -> WitlySignOutOutcome
}

extension WitlySession: WitlyCurrentSessionSigningOut { }

/// The reuse seam for explicit customer logout. `WitlySignOutCleanup` calls this after Element's own
/// confirmation, recovery/backup gates, Matrix device logout, notification cleanup and local
/// teardown. Any UI (including Settings/Account Management) that sends
/// `UserSessionFlowCoordinatorAction.logout` after those gates gets this behaviour automatically.
nonisolated struct WitlyExplicitLogoutHandler: Sendable {
    let signer: any WitlyCurrentSessionSigningOut
    
    /// Returns `nil` when the user didn't ask for this sign-out, here or elsewhere, and nothing was touched.
    func completeLogout(intent: WitlyLogoutIntent) async -> WitlySignOutOutcome? {
        guard [.explicitCustomerRequest, .signInRefused].contains(intent) else {
            return nil
        }
        let outcome = await signer.signOutCurrentSession()
        WitlyLog.info("Ended the Witly sign-in: server revocation \(outcome.serverRevocation), local cleared: \(outcome.localCleared)")
        return outcome
    }
}
