//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Synchronization

/// The logins that a chat app's sign-in page has started in the bridge, so that they end when the user leaves
/// before one is finished.
///
/// Otherwise the bridge goes on with a login for up to 30 minutes, with the name and password in its memory, and
/// a late approval or an old code still connects the account.
final nonisolated class WitlyOpenLogins: Sendable {
    private struct State {
        var logins: [WitlyOpenLogin] = []
        /// Answers whether one of the logins had finished just before it was ended.
        var ending: Task<Bool, Never>?
    }
    
    private let state = Mutex(State())
    
    /// The same calls, with every login that is started through them noted here.
    func tracking(_ api: any WitlyBridgeLoginAPI) -> any WitlyBridgeLoginAPI {
        WitlyTrackedLoginAPI(api: api, openLogins: self)
    }
    
    /// Ends all logins in the bridge. Nobody has to wait for it, and a failure is ignored: a server that can't end
    /// a login yet answers `404`, and the login then runs out by itself.
    ///
    /// Returns a task that says whether one of them had finished just before, so that the app is connected.
    /// `nil` if there was nothing to end.
    @discardableResult
    func end() -> Task<Bool, Never>? {
        state.withLock { state in
            guard !state.logins.isEmpty else { return nil }
            let logins = state.logins
            let earlier = state.ending
            let ending = Task {
                var hadFinished = await earlier?.value ?? false
                await withTaskGroup(of: Bool.self) { group in
                    for login in logins {
                        group.addTask { await login.end() }
                    }
                    for await isConnected in group where isConnected {
                        hadFinished = true
                    }
                }
                return hadFinished
            }
            state.logins = []
            state.ending = ending
            return ending
        }
    }
    
    /// For when the app is connected: there is nothing left to end.
    func forget() {
        state.withLock { $0 = State() }
    }
    
    // MARK: - Private
    
    /// Starts a login once the earlier ones have ended, so that ending one never gets in the way of the next.
    fileprivate func start(service: BridgeService, flowID: String, api: any WitlyBridgeLoginAPI) async throws -> LoginStep {
        if let ending = state.withLock({ $0.ending }), await ending.value {
            // The app is connected after all, which the page is about to show.
            throw CancellationError()
        }
        
        // A task of its own: if the user leaves meanwhile, the answer still has to arrive, as only that has the ID.
        let login = try state.withLock { state in
            // Inside the lock, or a login could be noted just after `end()` had looked.
            try Task.checkCancellation()
            let login = WitlyOpenLogin(service: service, api: api, start: Task {
                try await api.startBridgeLogin(service: service, flowId: flowID)
            })
            state.logins.append(login)
            return login
        }
        let step = try await login.start.value
        try Task.checkCancellation()
        return step
    }
}

private nonisolated struct WitlyOpenLogin: Sendable {
    let service: BridgeService
    let api: any WitlyBridgeLoginAPI
    let start: Task<LoginStep, Error>
    
    /// Returns whether the login had finished just before.
    func end() async -> Bool {
        guard let loginID = try? await start.value.loginId, !loginID.isEmpty else { return false }
        let status = try? await api.cancelBridgeLogin(service: service, loginId: loginID)
        return status?.loginStatus == "CONNECTED"
    }
}

private nonisolated struct WitlyTrackedLoginAPI: WitlyBridgeLoginAPI {
    let api: any WitlyBridgeLoginAPI
    let openLogins: WitlyOpenLogins
    
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        try await api.bridgeLoginFlows(service: service)
    }
    
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        try await openLogins.start(service: service, flowID: flowId, api: api)
    }
    
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep {
        try await api.submitBridgeLoginStep(service: service, loginId: loginId, stepId: stepId, stepType: stepType,
                                            txnId: txnId, data: data)
    }
    
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse {
        try await api.cancelBridgeLogin(service: service, loginId: loginId)
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        try await api.bridgeStatus(service: service)
    }
}
