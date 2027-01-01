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
    private let leftLogins: WitlyLeftLogins?
    
    /// - Parameter leftLogins: keeps the logins for when they can't be ended on leaving.
    init(leftLogins: WitlyLeftLogins? = nil) {
        self.leftLogins = leftLogins
    }
    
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
        let logins = state.withLock { state in
            defer { state = State() }
            return state.logins
        }
        guard !logins.isEmpty, let leftLogins else { return }
        Task {
            for login in logins {
                if let id = await login.id {
                    await leftLogins.left(id, isOver: true)
                }
            }
        }
    }
    
    // MARK: - Private
    
    /// Starts a login once the earlier ones have ended, so that ending one never gets in the way of the next.
    fileprivate func start(service: BridgeService, flowID: String, api: any WitlyBridgeLoginAPI) async throws -> LoginStep {
        if let ending = state.withLock({ $0.ending }), await ending.value {
            // The app is connected after all, which the page is about to show.
            throw CancellationError()
        }
        if let leftLogins, await leftLogins.endEarlier(service: service, api: api) {
            return .alreadyFinished
        }
        
        // A task of its own: if the user leaves meanwhile, the answer still has to arrive, as only that has the ID.
        let login = try state.withLock { state in
            // Inside the lock, or a login could be noted just after `end()` had looked.
            try Task.checkCancellation()
            let login = WitlyOpenLogin(service: service, api: api, leftLogins: leftLogins, start: Task { [leftLogins] in
                let step = try await api.startBridgeLogin(service: service, flowId: flowID)
                if let id = step.loginId, !id.isEmpty {
                    await leftLogins?.started(id, service: service)
                }
                return step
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
    let leftLogins: WitlyLeftLogins?
    let start: Task<LoginStep, Error>
    
    /// Nil if it never started.
    var id: String? {
        get async {
            guard let id = try? await start.value.loginId, !id.isEmpty else { return nil }
            return id
        }
    }
    
    /// Returns whether the login had finished just before.
    func end() async -> Bool {
        guard let id = await id else { return false }
        await leftLogins?.leaving(id)
        let ending = await api.endLogin(id, service: service)
        await leftLogins?.left(id, isOver: ending != .failed)
        return ending == .hadFinished
    }
}

private nonisolated extension LoginStep {
    /// For a login that isn't needed any more, as an earlier one had finished while the app was closed.
    static let alreadyFinished = LoginStep(loginId: nil, stepId: "", type: "complete", instructions: nil,
                                           displayAndWait: nil, userInput: nil, cookies: nil)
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
