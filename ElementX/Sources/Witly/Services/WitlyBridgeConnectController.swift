//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated enum WitlyBridgeConnectError: Error, Sendable {
    case failed(String)
    case timedOut
}

nonisolated protocol WitlyBridgeProvisioningAPI: Sendable {
    func postBridge(service: BridgeService) async throws -> BridgeStatusResponse
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse
    func deleteBridge(service: BridgeService) async throws
}

extension AGChatAPIClient: WitlyBridgeProvisioningAPI { }

/// Ensures a bridge is deployed + registered and ready to accept a login, polling
/// `GET /bridges/{service}/status` after an idempotent `POST /bridges/{service}`.
/// Ported from the web fork's `connectController.ts`.
nonisolated struct WitlyBridgeConnectController: Sendable {
    private let api: any WitlyBridgeProvisioningAPI
    private let pauses: WitlyPollPauses
    private let maxAttempts: Int
    
    init(api: any WitlyBridgeProvisioningAPI, pollInterval: Duration = .seconds(3), maxAttempts: Int = 43 /* ~2 minutes */,
         sleep: @escaping WitlyPollPauses.Sleep = { try await Task.sleep(for: $0) }) {
        self.api = api
        pauses = WitlyPollPauses(usual: pollInterval, sleep: sleep)
        self.maxAttempts = maxAttempts
    }
    
    /// First Slack connection: one idempotent `POST`, then status reads only. An `ERROR` row is reported as
    /// needing attention and is never deleted or recreated from here.
    func ensureNewBridgeReadyWithoutRecreate(service: BridgeService) async throws {
        var status = try await api.postBridge(service: service)
        for attempt in 0..<maxAttempts {
            if status.deployStatus == "ERROR" {
                throw WitlyBridgeConnectError.failed("We couldn't connect. Try again later.")
            }
            if status.isReadyForLogin {
                return
            }
            if attempt < maxAttempts - 1 {
                try await pauses.wait(attempt)
                status = try await api.bridgeStatus(service: service)
            }
        }
        throw WitlyBridgeConnectError.timedOut
    }
    
    func ensureBridgeReady(service: BridgeService, onProgress: (@Sendable (String) -> Void)? = nil) async throws -> BridgeStatusResponse {
        onProgress?("Setting things up…")
        var status = try await api.postBridge(service: service)
        
        // `postBridge` is idempotent — if a *previous* deploy attempt already failed, it just
        // returns that stale ERROR row forever without retrying. Delete it once and recreate so a
        // "Retry" actually triggers a fresh deployment instead of re-showing the old failure.
        if status.deployStatus == "ERROR" {
            WitlyLog.warning("Bridge \(service.rawValue) was already in ERROR; deleting and redeploying")
            onProgress?("Getting things ready…")
            try await api.deleteBridge(service: service)
            status = try await api.postBridge(service: service)
        }
        
        for attempt in 0..<maxAttempts {
            if status.deployStatus == "ERROR" {
                throw WitlyBridgeConnectError.failed("We couldn't connect. Try again later.")
            }
            if status.isReadyForLogin {
                return status
            }
            try await pauses.wait(attempt)
            status = try await api.bridgeStatus(service: service)
        }
        
        throw WitlyBridgeConnectError.timedOut
    }
    
    /// "Try again" after a failed setup, from Settings. The failed bridge is deleted and set up again only
    /// when the server shows nothing was ever linked to it; otherwise nothing is deleted. Never for Slack.
    func redeployNeverLinkedBridge(service: BridgeService) async throws {
        var status = try await api.postBridge(service: service)
        if status.deployStatus == "ERROR" || status.registrationStatus == "ERROR" {
            guard service != .slack, status.loginStatus == "LOGGED_OUT", status.remoteState == .notProvisioned else {
                throw WitlyBridgeConnectError.failed("We couldn't connect. Try again later.")
            }
            try await api.deleteBridge(service: service)
            status = try await api.postBridge(service: service)
        }
        
        for attempt in 0..<maxAttempts {
            if status.deployStatus == "ERROR" {
                throw WitlyBridgeConnectError.failed("We couldn't connect. Try again later.")
            }
            if status.isReadyForLogin {
                return
            }
            if attempt < maxAttempts - 1 {
                try await pauses.wait(attempt)
                status = try await api.bridgeStatus(service: service)
            }
        }
        throw WitlyBridgeConnectError.timedOut
    }
    
    /// Readiness for a bridge that already exists (reconnecting): only reads status, never `POST`s, so a
    /// valid bridge is not re-created and a failed one is not deleted.
    func awaitExistingBridgeReady(service: BridgeService) async throws {
        for attempt in 0..<maxAttempts {
            let status = try await api.bridgeStatus(service: service)
            if status.deployStatus == "ERROR" {
                throw WitlyBridgeConnectError.failed("We couldn't connect. Try again later.")
            }
            if status.isReadyForLogin {
                return
            }
            if attempt < maxAttempts - 1 {
                try await pauses.wait(attempt)
            }
        }
        throw WitlyBridgeConnectError.timedOut
    }
}
