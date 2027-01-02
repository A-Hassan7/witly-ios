//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyOnboardingConnectViewModelType = StateStoreViewModelV2<WitlyOnboardingConnectViewState, WitlyOnboardingConnectViewAction>

private let whatsAppFlowID = "phone"

/// Drives the connect step: deploy/register the bridge, then either WhatsApp's phone-number login and
/// pairing-code long-poll, or Instagram's username/password login (plus any verification step the
/// bridge raises) — mirroring the web fork's `ConnectDialog` state machine against the same
/// `/bridges/{service}/...` provisioning endpoints.
final class WitlyOnboardingConnectViewModel: WitlyOnboardingConnectViewModelType,
    WitlyOnboardingConnectViewModelProtocol {
    private enum PairingFailure: Error {
        case invalidStep
    }
    
    private struct RecoveryNotReadyError: Error { }
    
    private let whatsAppLogin: any WitlyBridgeLoginAPI
    private let prepareBridge: @Sendable () async throws -> Void
    private let prepareInstagramBridge: @Sendable () async throws -> Void
    private let prepareSlackBridge: @Sendable () async throws -> Void
    private let waitForRecovery: () async -> Bool
    private let instagramLogin: WitlyInstagramLogin
    private let slackLogin: WitlySlackLogin
    private let slackAccountID: @Sendable () async -> String?
    private let isSlackLoginEnabled: Bool
    private let now: @Sendable () -> Date
    private let slackCooldown: Duration
    private let loginWaitTiming: WitlyLoginWaiter.Timing
    private let diagnostics: WitlyDiagnosticsReporter
    private let recentConnections: WitlyRecentConnections
    
    private var loginId: String?
    private var currentStep: LoginStep?
    private var slackPrompt: WitlySlackPrompt?
    private var slackOwnerID: String?
    private var slackThrottle = WitlySlackCodeThrottle()
    private var slackLastStart: Date?
    private var slackCooldownTask: Task<Void, Never>?
    /// Bumped whenever an attempt starts, restarts or ends, so work from an older attempt can tell it's stale.
    private var generation = 0
    private var workTask: Task<Void, Never>?
    private var pairingTask: Task<Void, Never>?
    private var loginWaiter: WitlyLoginWaiter?
    private var isInBackground = false
    private let openLogins: WitlyOpenLogins
    private var hasLeft = false
    
    private var isAwaitingInstagramApproval: Bool {
        if case .instagramWaiting = state.phase {
            true
        } else {
            false
        }
    }
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingConnectViewModelAction, Never> =
        .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingConnectViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// `prepareBridge`/`prepareInstagramBridge`/`prepareSlackBridge` replace the real bridge deploy/poll
    /// step; `nil` uses the production controller (for Slack: one `POST`, then status reads, never a
    /// delete). `waitForRecovery` is asked after it and before any login. `whatsAppLogin`, `instagramLogin` and `slackLogin` are injectable for the same reason.
    init(witlySession: WitlySession,
         matrixDeviceID: String? = nil,
         prepareBridge: (@Sendable () async throws -> Void)? = nil,
         prepareInstagramBridge: (@Sendable () async throws -> Void)? = nil,
         prepareSlackBridge: (@Sendable () async throws -> Void)? = nil,
         waitForRecovery: (() async -> Bool)? = nil,
         whatsAppLogin: (any WitlyBridgeLoginAPI)? = nil,
         instagramLogin: WitlyInstagramLogin? = nil,
         slackLogin: WitlySlackLogin? = nil,
         slackAccountID: (@Sendable () async -> String?)? = nil,
         isSlackLoginEnabled: Bool = WitlyConfig.isSlackLoginEnabled,
         now: @escaping @Sendable () -> Date = { Date() },
         slackCooldown: Duration = .seconds(30),
         loginWaitTiming: WitlyLoginWaiter.Timing = .init(),
         diagnostics: WitlyDiagnosticsReporter = .unavailable,
         initialPlatform: WitlyConnectPlatform? = nil,
         isFirstApp: Bool = false,
         recentConnections: WitlyRecentConnections = .init(),
         leftLogins: WitlyLeftLogins? = nil) {
        self.recentConnections = recentConnections
        let api = AGChatAPIClient(session: witlySession, matrixDeviceID: matrixDeviceID)
        let connectController = WitlyBridgeConnectController(api: api)
        let openLogins = WitlyOpenLogins(leftLogins: leftLogins)
        self.openLogins = openLogins
        self.whatsAppLogin = openLogins.tracking(whatsAppLogin ?? api)
        self.prepareBridge =
            prepareBridge ?? {
                _ = try await connectController.ensureBridgeReady(service: .whatsapp)
            }
        self.prepareInstagramBridge =
            prepareInstagramBridge ?? {
                _ = try await connectController.ensureBridgeReady(service: .instagram)
            }
        self.prepareSlackBridge =
            prepareSlackBridge ?? {
                try await connectController.ensureNewBridgeReadyWithoutRecreate(service: .slack)
            }
        self.waitForRecovery = waitForRecovery ?? { true }
        self.instagramLogin = (instagramLogin ?? WitlyInstagramLogin(api: api)).tracked(by: openLogins)
        self.slackLogin = (slackLogin ?? WitlySlackLogin(api: api, matrixDeviceID: matrixDeviceID)).tracked(by: openLogins)
        self.slackAccountID = slackAccountID ?? { await witlySession.userID }
        self.isSlackLoginEnabled = isSlackLoginEnabled
        self.now = now
        self.slackCooldown = slackCooldown
        self.loginWaitTiming = loginWaitTiming
        self.diagnostics = diagnostics
        super.init(initialViewState: .init(isFirstApp: isFirstApp, isSlackOffered: isSlackLoginEnabled, bindings: .init()))
        
        // Entered for a specific platform: skip the picker.
        if let initialPlatform {
            state.platform = initialPlatform
            if initialPlatform == .slack, !isSlackLoginEnabled {
                state.phase = .slackUnavailable
            } else {
                prepare()
            }
        }
    }
    
    func stop() {
        hasLeft = true
        // Setting up a bridge goes on without the page. For Slack a login would follow by itself.
        if state.phase != .preparing || state.platform == .slack {
            beginAttempt()
        }
        endOpenLogins()
    }
    
    override func process(viewAction: WitlyOnboardingConnectViewAction) {
        guard !processWithinAttempt(viewAction) else { return }
        
        // Any new attempt or navigation drops a pending diagnostics draft.
        clearDiagnostics()
        
        switch viewAction {
        case .choose(let platform):
            actionsSubject.send(.chose(platform))
        case .retryPrepare:
            prepare()
        case .confirmReady:
            state.phase = .phone
        case .submitPhone:
            guard !state.isLoading else { return }
            let generation = beginAttempt()
            workTask = Task { await startLogin(generation: generation) }
        case .submitInstagramCredentials:
            guard !state.isLoading else { return }
            let generation = beginAttempt()
            workTask = Task { await startInstagramLogin(generation: generation) }
        case .submitInstagramVerification:
            guard !state.isLoading, case .instagramVerification(let prompt) = state.phase else {
                return
            }
            let generation = beginAttempt()
            workTask = Task { await submitInstagramVerification(prompt, generation: generation) }
        case .finishWebChallenge(let cookies):
            guard case .instagramWebChallenge(let challenge) = state.phase else { return }
            state.bindings.isShowingWebChallenge = false
            let generation = beginAttempt()
            workTask = Task {
                await submitWebChallenge(challenge, cookies: cookies, generation: generation)
            }
        case .cancelWebChallenge:
            state.bindings.isShowingWebChallenge = false
        case .reopenWebChallenge:
            guard case .instagramWebChallenge = state.phase else { return }
            state.bindings.isShowingWebChallenge = true
        case .startOver:
            guard state.platform != .slack else { return }
            beginAttempt()
            endOpenLogins()
            loginId = nil
            currentStep = nil
            state.errorMessage = nil
            state.pairingCode = nil
            state.isLoading = false
            state.bindings.isShowingWebChallenge = false
            clearInstagramSecrets()
            state.phase = state.platform == .instagram ? .instagramLogin : .phone
        case .skip:
            endStep(.skipped)
        case .finish:
            endStep(.connected)
        case .submitSlackEmail:
            submitSlackEmail()
        case .submitSlackEmailCode:
            submitSlackCode(.emailCode)
        case .submitSlackMFA:
            submitSlackCode(.mfa)
        case .chooseSlackWorkspace(let option):
            chooseSlackWorkspace(option)
        case .requestSlackStartOver:
            guard state.platform == .slack, !state.isLoading else { return }
            state.bindings.isConfirmingSlackStartOver = true
        case .confirmSlackStartOver:
            confirmSlackStartOver()
        case .openSlackCaptcha:
            openSlackCaptcha()
        case .cancelSlackCaptcha:
            closeSlackCaptcha()
        case .finishSlackCaptcha(let presentationID, let token):
            finishSlackCaptcha(presentationID: presentationID, token: token)
        case .slackSceneInactive:
            closeSlackCaptcha()
            clearSlackSecrets(keepEmail: false)
        case .slackSceneInvalidated:
            invalidateSlackAttempt()
        case .shareDiagnostics, .dismissDiagnostics, .enteredBackground, .becameActive:
            break
        }
    }
    
    // MARK: - Private
    
    /// The actions that leave the attempt, and a pending diagnostics draft, as they are.
    private func processWithinAttempt(_ viewAction: WitlyOnboardingConnectViewAction) -> Bool {
        switch viewAction {
        case .shareDiagnostics:
            shareDiagnostics()
        case .dismissDiagnostics:
            clearDiagnostics()
        case .enteredBackground:
            isInBackground = true
        case .becameActive:
            if isInBackground {
                isInBackground = false
                loginWaiter?.askAgainNow()
            }
        default:
            return false
        }
        return true
    }
    
    private func endStep(_ action: WitlyOnboardingConnectViewModelAction) {
        beginAttempt()
        clearInstagramSecrets()
        dropSlackAttempt()
        hasLeft = true
        endOpenLogins()
        actionsSubject.send(action)
    }
    
    /// Ends in the bridge what the user leaves unfinished, without making them wait. If that login finished in the
    /// same moment, the app is connected and is shown like that.
    private func endOpenLogins() {
        guard let ending = openLogins.end() else { return }
        let platform = state.platform.settingsPlatform
        Task { [weak self, recentConnections] in
            guard await ending.value else { return }
            guard let self, !hasLeft else {
                recentConnections.record(platform)
                return
            }
            clearDiagnostics()
            clearInstagramSecrets()
            dropSlackAttempt()
            state.errorMessage = nil
            state.bindings.isShowingWebChallenge = false
            showConnected()
        }
    }
    
    @discardableResult
    private func beginAttempt() -> Int {
        workTask?.cancel()
        pairingTask?.cancel()
        loginWaiter = nil
        generation += 1
        return generation
    }
    
    private func isCurrent(_ generation: Int) -> Bool {
        !Task.isCancelled && generation == self.generation
    }
    
    private func reportFailure(_ error: Error, stage: WitlyDiagnosticsStage, startedAt: Date) {
        let code =
            error is PairingFailure ? .invalidResponse : WitlyDiagnosticsFailureCode.classify(error)
        guard let code else { return }
        state.diagnosticsPrompt = diagnostics.capture(flow: .whatsAppConnect, stage: stage, code: code, startedAt: startedAt)
    }
    
    private func shareDiagnostics() {
        guard var prompt = state.diagnosticsPrompt,
              prompt.phase == .offer || prompt.phase == .notSent
        else { return }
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
    
    /// Only what this page offers. The choice of the first app shares the reporter with the page of the app on top of it, and goes out of sight
    /// when that may already have a report to offer.
    private func clearDiagnostics() {
        guard state.diagnosticsPrompt != nil else { return }
        state.diagnosticsPrompt = nil
        diagnostics.discard()
    }
    
    private func prepare() {
        if state.platform == .slack, !isSlackLoginEnabled {
            beginAttempt()
            state.phase = .slackUnavailable
            return
        }
        let generation = beginAttempt()
        state.phase = .preparing
        state.errorMessage = nil
        let platform = state.platform
        let startedAt = Date()
        
        workTask = Task {
            do {
                switch platform {
                case .whatsapp:
                    try await prepareBridge()
                case .instagram:
                    try await prepareInstagramBridge()
                case .slack:
                    guard await checkSlackAccount(generation: generation, allowBinding: true) else { return }
                    try await prepareSlackBridge()
                    try await requireRecovery()
                    guard isCurrent(generation) else { return }
                    await startSlackLogin(generation: generation)
                    return
                }
                try await requireRecovery()
                guard isCurrent(generation) else { return }
                // I2-3: WhatsApp doesn't auto-advance — the wait shows how connecting works, so let the
                // user confirm. Instagram has nothing to read, so go straight to the login form.
                state.phase = platform == .instagram ? .instagramLogin : .ready
            } catch {
                guard isCurrent(generation) else { return }
                let isBridgeReady = error is RecoveryNotReadyError
                WitlyLog.error(isBridgeReady ? "The recovery set-up isn't done, so \(platform.name) can't be signed in to yet" : "Failed preparing \(platform.name) bridge")
                state.errorMessage = platform == .slack
                    ? UntranslatedL10n.screenWitlySlackErrorSetup
                    : "That didn't work. Please try again."
                if platform == .whatsapp, !isBridgeReady {
                    reportFailure(error, stage: .bridgePrepare, startedAt: startedAt)
                }
            }
        }
    }
    
    private func requireRecovery() async throws {
        guard await waitForRecovery() else { throw RecoveryNotReadyError() }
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
            var step = try await whatsAppLogin.startBridgeLogin(service: .whatsapp, flowId: whatsAppFlowID)
            guard isCurrent(generation) else { return }
            loginId = step.loginId
            
            if step.type == "user_input", let id = loginId {
                step = try await whatsAppLogin.submitBridgeLoginStep(service: .whatsapp, loginId: id, stepId: step.stepId,
                                                                     stepType: step.type, data: ["phone_number": phone])
                guard isCurrent(generation) else { return }
                loginId = step.loginId ?? loginId
            }
            
            try apply(step)
            waitForPairing(generation: generation, startedAt: Date())
        } catch {
            guard isCurrent(generation) else { return }
            WitlyLog.error("Failed starting WhatsApp login")
            state.errorMessage = "Couldn't start the connection. Please try again."
            reportFailure(error, stage: .bridgeStart, startedAt: startedAt)
        }
    }
    
    /// Waits for `display_and_wait` until the bridge reports `complete`. Interim `display_and_wait` answers
    /// (e.g. a refreshed code) just update the code and wait again. A request that breaks off meanwhile is
    /// `WitlyLoginWaiter`'s to repeat.
    private func waitForPairing(generation: Int, startedAt: Date) {
        guard state.phase == .pairing, let loginId, let stepId = currentStep?.stepId else { return }
        let txnId = currentStep?.txnId
        let login = whatsAppLogin
        let waiter = currentLoginWaiter()
        pairingTask?.cancel()
        pairingTask = Task { [weak self] in
            let result: Result<LoginStep?, Error>
            do {
                result = try await .success(waiter.answer {
                    try await login.submitBridgeLoginStep(service: .whatsapp, loginId: loginId,
                                                          stepId: stepId, stepType: "display_and_wait", txnId: txnId, data: [:])
                } status: {
                    try await login.bridgeStatus(service: .whatsapp)
                })
            } catch {
                result = .failure(error)
            }
            guard let self, isCurrent(generation) else { return }
            
            do {
                if let step = try result.get() {
                    try apply(step)
                    waitForPairing(generation: generation, startedAt: startedAt)
                } else {
                    showConnected()
                }
            } catch {
                WitlyLog.error("Lost the WhatsApp pairing long-poll")
                state.errorMessage = WitlyLoginWaiter.isInterruption(error)
                    ? UntranslatedL10n.screenWitlyConnectErrorUnfinished
                    : "We didn't hear back from WhatsApp in time. Please try again."
                reportFailure(error, stage: .bridgePairing, startedAt: startedAt)
            }
        }
    }
    
    /// One for all waits of an attempt, so that its pauses and limits go on when the bridge answers with a step
    /// to wait for again. `beginAttempt()` drops it.
    private func currentLoginWaiter() -> WitlyLoginWaiter {
        if let loginWaiter {
            return loginWaiter
        }
        let waiter = WitlyLoginWaiter(timing: loginWaitTiming, now: now)
        loginWaiter = waiter
        return waiter
    }
    
    private func apply(_ step: LoginStep) throws {
        loginId = step.loginId ?? loginId
        currentStep = step
        switch step.type {
        case "display_and_wait":
            guard loginId != nil, !step.stepId.isEmpty,
                  let pairingCode = step.displayAndWait?.data ?? state.pairingCode,
                  !pairingCode.isEmpty
            else { throw PairingFailure.invalidStep }
            state.pairingCode = pairingCode
            state.phase = .pairing
        case "complete":
            showConnected()
        default:
            throw PairingFailure.invalidStep
        }
    }
    
    // MARK: - Slack
    
    private enum SlackCodeKind {
        case emailCode
        case mfa
    }
    
    /// A Connect screen belongs to a single Witly account, even across a local Start over.
    private func checkSlackAccount(generation: Int, allowBinding: Bool = false) async -> Bool {
        let accountID = await slackAccountID()
        guard isCurrent(generation) else { return false }
        guard let accountID, !accountID.isEmpty, slackOwnerID == accountID || (allowBinding && slackOwnerID == nil) else {
            dropSlackAttempt()
            makeSlackUnavailable(message: UntranslatedL10n.screenWitlySlackErrorInterrupted)
            return false
        }
        slackOwnerID = accountID
        return true
    }
    
    private func startSlackLogin(generation: Int) async {
        guard await checkSlackAccount(generation: generation) else { return }
        slackLastStart = now()
        do {
            let progress = try await slackLogin.start()
            guard await checkSlackAccount(generation: generation) else { return }
            // Starting only ever yields the email step, and the bridge has emailed nothing at this point. It is
            // complete if an earlier login had finished (`WitlyOpenLogins`).
            switch progress {
            case .complete, .stage(.email): handleSlack(progress)
            case .stage: throw WitlySlackLoginError.unsupportedStep
            }
        } catch {
            guard await checkSlackAccount(generation: generation) else { return }
            handleSlackFailure(error)
        }
    }
    
    private func submitSlackEmail() {
        guard !state.isLoading, !state.isSlackCoolingDown, case .slackEmail = state.phase, let prompt = slackPrompt else { return }
        guard let email = WitlySlackInput.email(state.bindings.slackEmail) else {
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorEmailInvalid
            return
        }
        runSlackSubmit { try await $0.submit(prompt, value: email) }
    }
    
    private func submitSlackCode(_ kind: SlackCodeKind) {
        guard !state.isLoading, let prompt = slackPrompt else { return }
        let value: String?
        switch kind {
        case .emailCode:
            guard case .slackEmailCode = state.phase else { return }
            value = WitlySlackInput.emailCode(state.bindings.slackEmailCode)
            if value == nil {
                state.errorMessage = UntranslatedL10n.screenWitlySlackErrorCodeInvalid
            }
        case .mfa:
            guard case .slackMFA = state.phase else { return }
            value = WitlySlackInput.mfa(state.bindings.slackMFACode)
            if value == nil {
                state.errorMessage = UntranslatedL10n.screenWitlySlackErrorMfaInvalid
            }
        }
        guard let value else { return }
        guard !state.isSlackCoolingDown, slackThrottle.canSubmit(at: now()) else {
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorWait
            return
        }
        slackThrottle.recordSubmit(at: now())
        clearSlackSecrets(keepEmail: false)
        runSlackSubmit { try await $0.submit(prompt, value: value) }
    }
    
    private func chooseSlackWorkspace(_ option: String) {
        guard !state.isLoading, case .slackWorkspace(let options) = state.phase, options.contains(option),
              let prompt = slackPrompt else { return }
        runSlackSubmit { try await $0.chooseWorkspace(prompt, options: options, choice: option) }
    }
    
    /// Opening the sheet is the only thing that starts the human check, and only the user's tap does it.
    /// Every opening is a fresh challenge: nothing is resent and no earlier result is reused.
    private func openSlackCaptcha() {
        guard state.platform == .slack, isSlackLoginEnabled, !state.isLoading, !state.isSlackCoolingDown,
              case .slackCaptcha(let challenge) = state.phase, slackPrompt == challenge.prompt else { return }
        state.errorMessage = nil
        state.slackCaptchaPresentationID = UUID()
        state.bindings.isShowingSlackCaptcha = true
    }
    
    /// The widget's pass result goes to the bridge once, for the very challenge on screen. A result for a
    /// sheet that was cancelled, a step that moved on, or an attempt that was dropped is ignored.
    private func finishSlackCaptcha(presentationID: UUID?, token: String) {
        guard state.platform == .slack, isSlackLoginEnabled, !state.isLoading, !state.isSlackCoolingDown,
              state.bindings.isShowingSlackCaptcha, let presentationID, presentationID == state.slackCaptchaPresentationID,
              case .slackCaptcha(let challenge) = state.phase, slackPrompt == challenge.prompt else { return }
        closeSlackCaptcha()
        runSlackSubmit { try await $0.submitCaptcha(challenge, token: token) }
    }
    
    private func closeSlackCaptcha() {
        state.slackCaptchaPresentationID = nil
        state.bindings.isShowingSlackCaptcha = false
    }
    
    /// One request at a time, tied to its own attempt: a result that arrives after the attempt was dropped,
    /// restarted or superseded is ignored.
    private func runSlackSubmit(_ operation: @escaping @Sendable (WitlySlackLogin) async throws -> WitlySlackProgress) {
        let generation = beginAttempt()
        state.isLoading = true
        state.errorMessage = nil
        let login = slackLogin
        workTask = Task {
            defer {
                if generation == self.generation {
                    state.isLoading = false
                }
            }
            guard await checkSlackAccount(generation: generation) else { return }
            do {
                let progress = try await operation(login)
                guard await checkSlackAccount(generation: generation) else { return }
                handleSlack(progress)
            } catch {
                guard await checkSlackAccount(generation: generation) else { return }
                handleSlackFailure(error)
            }
        }
    }
    
    private func handleSlack(_ progress: WitlySlackProgress) {
        state.errorMessage = nil
        switch progress {
        case .complete:
            slackPrompt = nil
            clearSlackSecrets(keepEmail: false)
            showConnected()
        case .stage(let stage):
            let previousStepID = slackPrompt?.stepID
            slackPrompt = stage.prompt
            state.phase = Self.phase(for: stage)
            if let previousStepID, previousStepID == stage.prompt?.stepID {
                // The same step again with a success status means the bridge didn't accept the input.
                applySlackRejection()
                return
            }
            clearSlackSecrets(keepEmail: false)
        }
    }
    
    private func handleSlackFailure(_ error: Error) {
        // Never log the error: it can describe the user's account or the code they typed.
        WitlyLog.error("Slack sign-in step failed")
        let isEmailStep = state.phase == .slackEmail
        let isCaptchaStep = Self.isSlackCaptcha(state.phase)
        switch WitlySlackLoginError.classify(error) {
        case .rejected:
            applySlackRejection()
        case .expired:
            requireSlackStartOver(message: UntranslatedL10n.screenWitlySlackErrorExpired)
        case .rateLimited:
            clearSlackSecrets(keepEmail: isEmailStep)
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorRateLimited
            startSlackCooldown()
        case .encryptionNotReady:
            clearSlackSecrets(keepEmail: isEmailStep)
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorEncryptionNotReady
        case .unavailable:
            clearSlackSecrets(keepEmail: isEmailStep)
            // The email may have been sent even though the answer was lost, so this never claims otherwise.
            state.errorMessage = isEmailStep || isCaptchaStep
                ? UntranslatedL10n.screenWitlySlackErrorEmailUnconfirmed
                : UntranslatedL10n.screenWitlySlackErrorUnavailable
        case .deviceNotReady:
            makeSlackUnavailable(message: UntranslatedL10n.screenWitlySlackErrorDeviceNotReady)
        case .notConnected:
            makeSlackUnavailable(message: UntranslatedL10n.screenWitlySlackErrorNotConfirmed)
        case .emailLoginUnavailable, .unsupportedStep:
            makeSlackUnavailable(message: nil)
        }
    }
    
    private func applySlackRejection() {
        let phase = state.phase
        clearSlackSecrets(keepEmail: phase == .slackEmail)
        switch phase {
        case .slackEmail:
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorEmailRejected
        case .slackEmailCode:
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorCodeRejected
            recordRejectedSlackCode()
        case .slackMFA:
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorMfaRejected
            recordRejectedSlackCode()
        case .slackWorkspace:
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorWorkspaceRejected
        case .slackCaptcha:
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorCaptchaRejected
        default:
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorSetup
        }
    }
    
    private func recordRejectedSlackCode() {
        slackThrottle.recordRejection()
        if slackThrottle.requiresStartOver {
            requireSlackStartOver(message: UntranslatedL10n.screenWitlySlackErrorTooManyAttempts)
        }
    }
    
    private func requireSlackStartOver(message: String) {
        slackPrompt = nil
        clearSlackSecrets(keepEmail: false)
        state.phase = .slackStartOverRequired
        state.errorMessage = message
    }
    
    private func makeSlackUnavailable(message: String?) {
        slackPrompt = nil
        clearSlackSecrets(keepEmail: false)
        state.phase = .slackUnavailable
        state.errorMessage = message
    }
    
    private func startSlackCooldown() {
        state.isSlackCoolingDown = true
        slackCooldownTask?.cancel()
        let cooldown = slackCooldown
        slackCooldownTask = Task {
            try? await Task.sleep(for: cooldown)
            guard !Task.isCancelled else { return }
            state.isSlackCoolingDown = false
        }
    }
    
    /// A start over is always the user's choice and is never repeated faster than the code interval.
    private func confirmSlackStartOver() {
        state.bindings.isConfirmingSlackStartOver = false
        guard state.platform == .slack, isSlackLoginEnabled else { return }
        if let slackLastStart, now().timeIntervalSince(slackLastStart) < WitlySlackCodeThrottle.minimumInterval {
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorWait
            return
        }
        dropSlackAttempt()
        endOpenLogins()
        let generation = beginAttempt()
        state.phase = .preparing
        state.errorMessage = nil
        workTask = Task { await startSlackLogin(generation: generation) }
    }
    
    /// Ends the attempt and its login. Nothing else in the bridge: no delete, no logout, nothing provisioned.
    private func invalidateSlackAttempt() {
        guard state.platform == .slack else { return }
        let wasActive = Self.isSlackAttemptActive(state.phase)
        dropSlackAttempt()
        endOpenLogins()
        if wasActive {
            state.phase = .slackStartOverRequired
            state.errorMessage = UntranslatedL10n.screenWitlySlackErrorInterrupted
        }
    }
    
    private func dropSlackAttempt() {
        beginAttempt()
        slackCooldownTask?.cancel()
        slackCooldownTask = nil
        state.isSlackCoolingDown = false
        state.isLoading = false
        state.bindings.isConfirmingSlackStartOver = false
        closeSlackCaptcha()
        slackPrompt = nil
        slackThrottle = WitlySlackCodeThrottle()
        clearSlackSecrets(keepEmail: false)
    }
    
    private func clearSlackSecrets(keepEmail: Bool) {
        state.bindings.slackEmailCode = ""
        state.bindings.slackMFACode = ""
        if !keepEmail {
            state.bindings.slackEmail = ""
        }
    }
    
    private static func phase(for stage: WitlySlackStage) -> WitlyOnboardingConnectPhase {
        switch stage {
        case .email: .slackEmail
        case .emailCode: .slackEmailCode
        case .workspace(_, let options): .slackWorkspace(options)
        case .mfa: .slackMFA
        case .captcha(let challenge): .slackCaptcha(challenge)
        case .browserRequired: .slackBrowserRequired
        }
    }
    
    private static func isSlackCaptcha(_ phase: WitlyOnboardingConnectPhase) -> Bool {
        if case .slackCaptcha = phase {
            return true
        }
        return false
    }
    
    private static func isSlackAttemptActive(_ phase: WitlyOnboardingConnectPhase) -> Bool {
        switch phase {
        case .preparing, .slackEmail, .slackEmailCode, .slackWorkspace, .slackMFA, .slackCaptcha: true
        default: false
        }
    }
    
    // MARK: - Instagram
    
    private func startInstagramLogin(generation: Int) async {
        let username = state.bindings.instagramUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = state.bindings.instagramPassword
        guard !username.isEmpty, !password.isEmpty else {
            state.errorMessage = "Enter your Instagram username and password."
            return
        }
        
        state.isLoading = true
        state.errorMessage = nil
        defer {
            if generation == self.generation {
                state.isLoading = false
            }
        }
        
        do {
            let progress = try await instagramLogin.start(username: username, password: password)
            guard isCurrent(generation) else { return }
            handleInstagram(progress, generation: generation)
        } catch {
            guard isCurrent(generation) else { return }
            handleInstagramFailure(error)
        }
    }
    
    private func submitInstagramVerification(_ prompt: WitlyLoginPrompt, generation: Int) async {
        var values: [String: String] = [:]
        for field in prompt.fields {
            values[field.id] =
                state.bindings.verificationValues[field.id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        guard values.values.allSatisfy({ !$0.isEmpty }) else {
            state.errorMessage = "Enter the code to continue."
            return
        }
        
        state.isLoading = true
        state.errorMessage = nil
        defer {
            if generation == self.generation {
                state.isLoading = false
            }
        }
        
        do {
            let progress = try await instagramLogin.submit(prompt, values: values)
            guard isCurrent(generation) else { return }
            handleInstagram(progress, generation: generation)
        } catch {
            guard isCurrent(generation) else { return }
            handleInstagramFailure(error)
        }
    }
    
    /// Resumes the same bridge login with the cookies the in-app browser collected. They are only passed
    /// through to the backend: never stored in state, logged or shown.
    private func submitWebChallenge(_ challenge: WitlyWebChallenge, cookies: [String: String], generation: Int) async {
        state.isLoading = true
        state.errorMessage = nil
        defer {
            if generation == self.generation {
                state.isLoading = false
            }
        }
        
        do {
            let progress = try await instagramLogin.submitCookies(challenge, values: cookies)
            guard isCurrent(generation) else { return }
            handleInstagram(progress, generation: generation)
        } catch {
            guard isCurrent(generation) else { return }
            handleInstagramFailure(error)
        }
    }
    
    /// Waits while Instagram waits for the user to approve the login elsewhere, mostly in its own app. That
    /// takes Witly out of the foreground, which breaks the request off: `WitlyLoginWaiter` repeats it.
    private func waitForInstagramApproval(_ wait: WitlyLoginWait, generation: Int) {
        let login = instagramLogin
        let waiter = currentLoginWaiter()
        pairingTask?.cancel()
        pairingTask = Task { [weak self] in
            let result: Result<WitlyLoginProgress?, Error>
            do {
                result = try await .success(waiter.answer {
                    try await login.wait(wait)
                } status: {
                    try await login.status()
                })
            } catch {
                result = .failure(error)
            }
            guard let self, isCurrent(generation) else { return }
            
            switch result {
            case .success(let progress):
                handleInstagram(progress ?? .complete, generation: generation)
            case .failure(let error):
                handleInstagramFailure(error)
            }
        }
    }
    
    private func handleInstagram(_ progress: WitlyLoginProgress, generation: Int) {
        let wasAwaitingApproval = isAwaitingInstagramApproval
        state.errorMessage = nil
        switch progress {
        case .input(let prompt) where prompt.isCredentials:
            // The bridge asking for credentials again means it didn't accept them. After an approval they were right.
            state.phase = .instagramLogin
            state.errorMessage = Self.instagramMessage(for: wasAwaitingApproval ? .notApproved : .rejected, verifying: false)
        case .input(let prompt):
            state.bindings.instagramPassword = ""
            state.bindings.verificationValues = [:]
            state.phase = .instagramVerification(prompt)
        case .wait(let wait):
            state.bindings.instagramPassword = ""
            state.phase = .instagramWaiting(wait)
            waitForInstagramApproval(wait, generation: generation)
        case .complete:
            clearInstagramSecrets()
            showConnected()
        case .webChallenge(let challenge):
            state.bindings.instagramPassword = ""
            state.phase = .instagramWebChallenge(challenge)
            state.bindings.isShowingWebChallenge = true
        }
    }
    
    private func handleInstagramFailure(_ error: Error) {
        // Never log the error itself: it can describe a user's credentials or account.
        WitlyLog.error("Instagram login step failed")
        let failure = WitlyInstagramLoginError.classify(error, isAwaitingApproval: isAwaitingInstagramApproval)
        let verifying: Bool
        if case .instagramVerification = state.phase {
            verifying = true
        } else {
            verifying = false
        }
        
        state.errorMessage = Self.instagramMessage(for: failure, verifying: verifying)
        // A wrong code can be retried on the same step; any other failure ends the bridge's login.
        if !(verifying && failure == .rejected) {
            state.phase = .instagramLogin
        }
    }
    
    /// The login succeeded; the old chats are still on their way, so remember when for the status screens.
    private func showConnected() {
        openLogins.forget()
        recentConnections.record(state.platform.settingsPlatform)
        state.phase = .connected
    }
    
    private func clearInstagramSecrets() {
        state.bindings.instagramPassword = ""
        state.bindings.verificationValues = [:]
    }
    
    static func instagramMessage(for failure: WitlyInstagramLoginError, verifying: Bool) -> String {
        switch failure {
        case .passwordLoginUnavailable:
            "Logging in to Instagram isn't available right now. Please try again later."
        case .verificationRequiredInInstagram:
            "Instagram needs a verification Witly can't complete right now. Please try again later."
        case .rateLimited:
            "Instagram is limiting login attempts right now. Wait a few minutes, then try again."
        case .accountSuspended:
            "Instagram says this account is suspended. Open Instagram to review it."
        case .expired:
            "That login expired. Please log in again."
        case .notApproved:
            UntranslatedL10n.screenWitlyInstagramErrorNotApproved
        case .rejected:
            verifying
                ? "That code didn't work. Check it and try again."
                : "That didn't work. Check your username and password and try again."
        case .unsupportedStep:
            "Instagram asked for a step Witly can't complete yet. Please try again later."
        case .stepFailed:
            "Instagram couldn't complete that sign-in step. Please try again."
        case .failed:
            UntranslatedL10n.screenWitlyConnectErrorUnfinished
        }
    }
}
