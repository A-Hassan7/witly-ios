//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyOnboardingConnectViewModelType = StateStoreViewModelV2<WitlyOnboardingConnectViewState, WitlyOnboardingConnectViewAction>

private let whatsAppFlowID = "phone"

/// Drives the WhatsApp connect step: deploy/register the bridge, phone-number login, pairing-code
/// long-poll, then completion — mirroring the web fork's `ConnectDialog` state machine against the
/// same `/bridges/whatsapp/...` provisioning endpoints.
final class WitlyOnboardingConnectViewModel: WitlyOnboardingConnectViewModelType,
    WitlyOnboardingConnectViewModelProtocol {
    private enum PairingFailure: Error {
        case invalidStep
    }
    
    private let api: AGChatAPIClient
    private let prepareBridge: @Sendable () async throws -> Void
    private let diagnostics: WitlyDiagnosticsReporter
    
    private var loginId: String?
    private var currentStep: LoginStep?
    /// Bumped whenever an attempt starts, restarts or ends, so work from an older attempt can tell it's stale.
    private var generation = 0
    private var workTask: Task<Void, Never>?
    private var pairingTask: Task<Void, Never>?
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingConnectViewModelAction, Never> =
        .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingConnectViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// `prepareBridge` replaces the real bridge deploy/poll step; `nil` uses the production controller.
    init(witlySession: WitlySession,
         prepareBridge: (@Sendable () async throws -> Void)? = nil,
         diagnostics: WitlyDiagnosticsReporter = .unavailable) {
        let api = AGChatAPIClient(session: witlySession)
        let connectController = WitlyBridgeConnectController(api: api)
        self.api = api
        self.prepareBridge = prepareBridge ?? { _ = try await connectController.ensureBridgeReady(service: .whatsapp) }
        self.diagnostics = diagnostics
        super.init(initialViewState: .init(bindings: .init()))
    }
    
    override func process(viewAction: WitlyOnboardingConnectViewAction) {
        switch viewAction {
        case .shareDiagnostics:
            shareDiagnostics()
            return
        case .dismissDiagnostics:
            clearDiagnostics()
            return
        default:
            break
        }
        
        // Any new attempt or navigation drops a pending diagnostics draft.
        clearDiagnostics()
        
        switch viewAction {
        case .connectWhatsApp, .retryPrepare:
            prepare()
        case .confirmReady:
            state.phase = .phone
        case .submitPhone:
            guard !state.isLoading else { return }
            let generation = beginAttempt()
            workTask = Task { await startLogin(generation: generation) }
        case .startOver:
            beginAttempt()
            loginId = nil
            currentStep = nil
            state.errorMessage = nil
            state.pairingCode = nil
            state.isLoading = false
            state.phase = .phone
        case .skip, .finish:
            beginAttempt()
            actionsSubject.send(.finished)
        case .shareDiagnostics, .dismissDiagnostics:
            break
        }
    }
    
    // MARK: - Private
    
    @discardableResult
    private func beginAttempt() -> Int {
        workTask?.cancel()
        pairingTask?.cancel()
        generation += 1
        return generation
    }
    
    private func isCurrent(_ generation: Int) -> Bool {
        !Task.isCancelled && generation == self.generation
    }
    
    private func reportFailure(_ error: Error, stage: WitlyDiagnosticsStage, startedAt: Date) {
        let code = error is PairingFailure ? .invalidResponse : WitlyDiagnosticsFailureCode.classify(error)
        guard let code else { return }
        state.diagnosticsPrompt = diagnostics.capture(flow: .whatsAppConnect, stage: stage, code: code, startedAt: startedAt)
    }
    
    private func shareDiagnostics() {
        guard var prompt = state.diagnosticsPrompt, prompt.phase == .offer || prompt.phase == .notSent else { return }
        prompt.phase = .sending
        state.diagnosticsPrompt = prompt
        
        Task {
            let sent = await diagnostics.send(eventID: prompt.eventID)
            guard state.diagnosticsPrompt?.eventID == prompt.eventID else { return }
            if sent {
                state.diagnosticsPrompt?.phase = .sent
            } else if diagnostics.hasDraft(eventID: prompt.eventID) {
                state.diagnosticsPrompt?.phase = .notSent
            } else {
                state.diagnosticsPrompt = nil
            }
        }
    }
    
    private func clearDiagnostics() {
        state.diagnosticsPrompt = nil
        diagnostics.discard()
    }
    
    private func prepare() {
        let generation = beginAttempt()
        state.phase = .preparing
        state.errorMessage = nil
        let startedAt = Date()
        
        workTask = Task {
            do {
                try await prepareBridge()
                guard isCurrent(generation) else { return }
                // I2-3: don't auto-advance — let the user confirm before moving to phone entry.
                state.phase = .ready
            } catch {
                guard isCurrent(generation) else { return }
                WitlyLog.error("Failed preparing WhatsApp bridge")
                state.errorMessage = "That didn't work. Please try again."
                reportFailure(error, stage: .bridgePrepare, startedAt: startedAt)
            }
        }
    }
    
    private func startLogin(generation: Int) async {
        let phone = state.bindings.phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard phone.count > 4 else {
            state.errorMessage = "Enter a valid phone number."
            return
        }
        
        state.isLoading = true
        state.errorMessage = nil
        let startedAt = Date()
        defer {
            if generation == self.generation {
                state.isLoading = false
            }
        }
        
        do {
            var step = try await api.startBridgeLogin(service: .whatsapp, flowId: whatsAppFlowID)
            guard isCurrent(generation) else { return }
            loginId = step.loginId
            
            if step.type == "user_input", let id = loginId {
                step = try await api.submitBridgeLoginStep(service: .whatsapp, loginId: id, stepId: step.stepId,
                                                           stepType: step.type, data: ["phone_number": phone])
                guard isCurrent(generation) else { return }
                loginId = step.loginId ?? loginId
            }
            
            try apply(step)
            if state.phase == .pairing {
                startPairingPoll(generation: generation)
            }
        } catch {
            guard isCurrent(generation) else { return }
            WitlyLog.error("Failed starting WhatsApp login")
            state.errorMessage = "Couldn't start the connection. Please try again."
            reportFailure(error, stage: .bridgeStart, startedAt: startedAt)
        }
    }
    
    private func startPairingPoll(generation: Int) {
        pairingTask?.cancel()
        pairingTask = Task { await pollPairing(generation: generation) }
    }
    
    /// Long-polls `display_and_wait` until the bridge reports `complete`. A single loop per attempt:
    /// interim `display_and_wait` responses (e.g. a refreshed code) just update the code and keep polling.
    private func pollPairing(generation: Int) async {
        let startedAt = Date()
        
        while isCurrent(generation), state.phase == .pairing, let loginId, let stepId = currentStep?.stepId {
            do {
                let step = try await api.submitBridgeLoginStep(service: .whatsapp, loginId: loginId,
                                                               stepId: stepId, stepType: "display_and_wait", data: [:])
                guard isCurrent(generation) else { return }
                try apply(step)
            } catch {
                guard isCurrent(generation) else { return }
                WitlyLog.error("Lost the WhatsApp pairing long-poll")
                state.errorMessage = "We didn't hear back from WhatsApp in time. Please try again."
                reportFailure(error, stage: .bridgePairing, startedAt: startedAt)
                return
            }
        }
    }
    
    private func apply(_ step: LoginStep) throws {
        loginId = step.loginId ?? loginId
        currentStep = step
        switch step.type {
        case "display_and_wait":
            guard loginId != nil, !step.stepId.isEmpty,
                  let pairingCode = step.displayAndWait?.data ?? state.pairingCode, !pairingCode.isEmpty
            else { throw PairingFailure.invalidStep }
            state.pairingCode = pairingCode
            state.phase = .pairing
        case "complete":
            state.phase = .connected
        default:
            throw PairingFailure.invalidStep
        }
    }
}
