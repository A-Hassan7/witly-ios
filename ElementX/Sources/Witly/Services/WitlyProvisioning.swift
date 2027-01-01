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
    typealias Request = @Sendable () async throws -> ProvisionStatusResponse
    
    private let start: Request
    private let check: Request
    private let pollInterval: Duration
    private let maxAttempts = 60 // ~3 minutes
    /// So many checks in a row have to fail before the setup counts as failed. iOS cuts one off whenever the user leaves the app.
    private let maxFailedChecks = 3
    
    init(api: AGChatAPIClient) {
        self.init(start: { try await api.startProvision() }, check: { try await api.provisionStatus() })
    }
    
    init(start: @escaping Request, check: @escaping Request, pollInterval: Duration = .seconds(3)) {
        self.start = start
        self.check = check
        self.pollInterval = pollInterval
    }
    
    /// Kick off provisioning (idempotent) and poll until the homeserver itself is READY.
    func waitForHomeserverReady() async throws {
        WitlyLog.info("Starting provisioning")
        var status = try await start()
        WitlyLog.info("provision POST returned status=\(status.status.rawValue)")
        
        if status.status == .ready {
            WitlyLog.info("Homeserver already READY")
            return
        }
        
        var failedChecks = 0
        for attempt in 0..<maxAttempts {
            try await Task.sleep(for: pollInterval)
            do {
                status = try await check()
                failedChecks = 0
            } catch {
                failedChecks += 1
                guard failedChecks < maxFailedChecks else { throw error }
                continue
            }
            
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
        try await check()
    }
}
