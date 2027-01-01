//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated enum WitlyProvisioningError: Error, Sendable {
    case failed
    case timedOut
}

/// The pauses before asking the server again whether something is ready. They are short at first, as what is ready or nearly so
/// should show at once, and then as long as usual, so that a long set-up costs the server only three requests more.
nonisolated struct WitlyPollPauses: Sendable {
    typealias Sleep = @Sendable (Duration) async throws -> Void
    
    private static let first: [Duration] = [.milliseconds(500), .seconds(1), .seconds(1), .seconds(2)]
    
    let usual: Duration
    let sleep: Sleep
    
    /// - Parameter index: How many pauses there were before this one.
    func wait(_ index: Int) async throws {
        try await sleep(Self.first.indices.contains(index) ? min(Self.first[index], usual) : usual)
    }
    
    func waitAsUsual() async throws {
        try await sleep(usual)
    }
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
    private let pauses: WitlyPollPauses
    private let maxAttempts = 63 // ~3 minutes
    /// So many checks in a row have to fail before the setup counts as failed. iOS cuts one off whenever the user leaves the app.
    private let maxFailedChecks = 3
    
    init(api: AGChatAPIClient) {
        self.init(start: { try await api.startProvision() }, check: { try await api.provisionStatus() })
    }
    
    init(start: @escaping Request, check: @escaping Request, pollInterval: Duration = .seconds(3),
         sleep: @escaping WitlyPollPauses.Sleep = { try await Task.sleep(for: $0) }) {
        self.start = start
        self.check = check
        pauses = WitlyPollPauses(usual: pollInterval, sleep: sleep)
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
            if failedChecks == 0 {
                try await pauses.wait(attempt)
            } else {
                // A connection that is gone for a few seconds must not use up the failed checks.
                try await pauses.waitAsUsual()
            }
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
