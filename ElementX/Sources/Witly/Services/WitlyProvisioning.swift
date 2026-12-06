//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated enum WitlyProvisioningError: Error, Sendable {
    case failed
    case timedOut
}

/// Drives homeserver provisioning readiness for onboarding, ported from the web fork's
/// `provisioning.ts`.
///
/// `POST /provision` is idempotent (returns the existing homeserver or starts one), then we poll
/// `GET /provision/status` until `READY`. This type only ever confirms the *homeserver* is ready —
/// it never resolves or returns Matrix credentials itself. The actual per-device Matrix session used
/// to restore a Rust SDK session comes from `WitlyInstallationSessionProvisioning`, issued once the
/// homeserver is known to be READY and scoped to the signed-in Supabase user.
nonisolated struct WitlyProvisioning: Sendable {
    private let api: AGChatAPIClient
    
    private let pollInterval: Duration = .seconds(3)
    private let maxAttempts = 60 // ~3 minutes
    
    init(api: AGChatAPIClient) {
        self.api = api
    }
    
    /// Kick off provisioning (idempotent) and poll until the homeserver itself is READY.
    func waitForHomeserverReady() async throws {
        WitlyLog.info("Starting provisioning")
        var status = try await api.startProvision()
        WitlyLog.info("provision POST returned status=\(status.status.rawValue)")
        
        if status.status == .ready {
            WitlyLog.info("Homeserver already READY")
            return
        }
        
        for attempt in 0..<maxAttempts {
            try await Task.sleep(for: pollInterval)
            status = try await api.provisionStatus()
            
            switch status.status {
            case .ready:
                WitlyLog.info("Provisioning READY after \(attempt + 1) poll(s)")
                return
            case .error:
                throw WitlyProvisioningError.failed
            case .provisioning:
                continue
            }
        }
        
        throw WitlyProvisioningError.timedOut
    }
    
    /// Poll the current provisioning status without kicking off a new provision.
    func currentStatus() async throws -> ProvisionStatusResponse {
        try await api.provisionStatus()
    }
}
