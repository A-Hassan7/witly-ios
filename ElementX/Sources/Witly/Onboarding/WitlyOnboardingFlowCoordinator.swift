//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import UIKit

protocol WitlyOnboardingFlowCoordinatorDelegate: AnyObject {
    /// Onboarding is complete and the provisioned Matrix session has been restored.
    func witlyOnboardingFlowCoordinator(didLoginWithSession userSession: UserSessionProtocol)
}

struct WitlyOnboardingFlowCoordinatorParameters {
    let navigationRootCoordinator: NavigationRootCoordinator
    let presentationAnchor: UIWindow
    let userSessionManager: UserSessionManagerProtocol
    let appSettings: AppSettings
    let appHooks: AppHooks
    let userIndicatorController: UserIndicatorControllerProtocol
}

/// Drives Witly's onboarding — intro → auth → connect — replacing Element's own
/// `AuthenticationFlowCoordinator` at the seam in `RootFlowCoordinator.startAuthenticationFlow(isAddingAccount:)`.
///
/// Per product decision there's no Wit-selection step and no unconditional "loading" screen:
/// provisioning is kicked off in the background as soon as auth succeeds, and the I2-2 account-setup
/// screen is only shown (right before "Connect your chats") if it hasn't finished yet.
final class WitlyOnboardingFlowCoordinator: FlowCoordinatorProtocol {
    weak var delegate: WitlyOnboardingFlowCoordinatorDelegate?
    
    private let parameters: WitlyOnboardingFlowCoordinatorParameters
    private let navigationStackCoordinator: NavigationStackCoordinator
    private var cancellables = Set<AnyCancellable>()
    
    private let witlySession = WitlySession()
    private lazy var apiClient = AGChatAPIClient(session: witlySession)
    private lazy var provisioning = WitlyProvisioning(api: apiClient)
    private lazy var installationProvisioning = WitlyInstallationSessionProvisioning(api: apiClient)
    private lazy var sessionRestorer = WitlySessionRestorer(userSessionManager: parameters.userSessionManager,
                                                            appSettings: parameters.appSettings,
                                                            appHooks: parameters.appHooks)
    
    /// Provisioning, session restore and encryption setup, started as soon as auth succeeds. Connect
    /// is only shown once it's ready, so the bridge can share its history keys with this device.
    private var sessionGate: WitlyOnboardingSessionGate?
    
    /// Bounded window for `markIfGenuinelyVerifiedFirstInstall` to observe the restored first-install
    /// session's own cross-signing bootstrap (`ClientFactory`'s `autoEnableCrossSigning(true)`)
    /// settle on `.verified` — deliberately short (and always awaited before handing off to
    /// `RootFlowCoordinator`, so `OnboardingFlowCoordinator`'s routing decision is made with the result
    /// already known) rather than an indefinite wait.
    private static let firstInstallVerificationTimeout: Duration = .seconds(3)
    private static let firstInstallVerificationPollInterval: Duration = .milliseconds(150)
    
    init(parameters: WitlyOnboardingFlowCoordinatorParameters) {
        self.parameters = parameters
        navigationStackCoordinator = NavigationStackCoordinator()
    }
    
    func start(animated: Bool) {
        presentIntro()
        parameters.navigationRootCoordinator.setRootCoordinator(navigationStackCoordinator, animated: animated)
    }
    
    func handleAppRoute(_ appRoute: AppRoute, animated: Bool) {
        // Witly onboarding doesn't handle deep links (QR login, provisioning links, etc).
    }
    
    func clearRoute(animated: Bool) { }
    
    // MARK: - Steps
    
    private func presentIntro() {
        let coordinator = WitlyOnboardingIntroCoordinator()
        coordinator.actionsPublisher.sink { [weak self] action in
            switch action {
            case .getStarted:
                self?.presentAuth(intent: .signUp)
            case .signIn:
                self?.presentAuth(intent: .signIn)
            }
        }
        .store(in: &cancellables)
        
        navigationStackCoordinator.setRootCoordinator(coordinator)
    }
    
    private func makeDiagnosticsReporter() -> WitlyDiagnosticsReporter {
        WitlyDiagnosticsReporter.live(dsn: parameters.appSettings.bugReportSentryURL?.absoluteString)
    }
    
    private func presentAuth(intent: WitlyOnboardingAuthIntent) {
        let authParameters = WitlyOnboardingAuthCoordinatorParameters(witlySession: witlySession,
                                                                      presentationAnchor: parameters.presentationAnchor,
                                                                      intent: intent,
                                                                      diagnostics: makeDiagnosticsReporter())
        let coordinator = WitlyOnboardingAuthCoordinator(parameters: authParameters)
        coordinator.actionsPublisher.sink { [weak self] action in
            switch action {
            case .authenticated:
                self?.handleAuthenticated()
            }
        }
        .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    /// I2-2: gate on account readiness right here, before "Connect your chats" — not with an
    /// unconditional loading screen, only if provisioning genuinely isn't ready yet.
    private func handleAuthenticated() {
        beginProvisioning()
        
        Task {
            if await isSessionLikelyReady() {
                await leaveSetup()
            } else {
                presentAccountSetup()
            }
        }
    }
    
    /// Re-login (e.g. after signing out) re-provisions the *same* homeserver and leaves any previously connected bridge in place
    /// server-side — the user already did platform setup, so they don't have to repeat it. Checked here rather than inside
    /// WitlyOnboardingConnectCoordinator's own flow since skipping must bypass presenting it at all, not just skip a step within it.
    ///
    /// Only once the session is ready: before that the answers can take long, and the page for signing in would stand still.
    private func leaveSetup() async {
        if await hasConnectedBridge() {
            WitlyLog.info("Existing connected bridge found — skipping the platform connect step")
            finishOnboarding()
        } else {
            if navigationStackCoordinator.stackCoordinators.last is WitlyOnboardingAccountSetupCoordinator {
                navigationStackCoordinator.pop()
            }
            presentConnect()
        }
    }
    
    /// True only when the bridge has actually completed a login before (`login_status == CONNECTED`).
    /// Any other state — no bridge yet, still deploying, mid-login, logged out, or the status call
    /// itself failing (network error, 404 for a first-time user, etc.) — falls back to showing the
    /// connect step as normal, so this can only ever skip a genuinely redundant setup, never hide a
    /// real failure.
    private func hasConnectedBridge() async -> Bool {
        for service in WitlyConfig.isSlackLoginEnabled ? [BridgeService.whatsapp, .instagram, .slack] : [.whatsapp, .instagram] {
            if let status = try? await apiClient.bridgeStatus(service: service), status.loginStatus == "CONNECTED" {
                return true
            }
        }
        return false
    }
    
    private func presentAccountSetup() {
        let connection = WitlySetupConnection { [weak self] in await self?.isServerAnswering() ?? true }
        let coordinator = WitlyOnboardingAccountSetupCoordinator(connection: connection)
        navigationStackCoordinator.push(coordinator)
        
        Task {
            // Waits through retries; the gate shows a failure indicator on each failed attempt.
            guard await (try? sessionGate?.readySession()) != nil else { return }
            await leaveSetup()
        }
    }
    
    /// AGChat until the homeserver runs, and then the homeserver.
    private func isServerAnswering() async -> Bool {
        guard let url = URL(string: sessionGate?.homeserverURL.map { "\($0)/_matrix/client/versions" } ?? WitlyConfig.apiBase) else { return true }
        return await WitlySetupConnection.answers(at: url)
    }
    
    private func presentConnect() {
        let coordinator = WitlyOnboardingConnectCoordinator(parameters: .init(witlySession: witlySession,
                                                                              matrixDeviceID: sessionGate?.deviceID,
                                                                              diagnostics: makeDiagnosticsReporter()))
        coordinator.actionsPublisher.sink { [weak self] action in
            switch action {
            case .connected, .skipped:
                self?.finishOnboarding()
            }
        }
        .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    // MARK: - Provisioning & session restore
    
    /// Fires as soon as auth succeeds: provision, restore the session once, start sync and wait for
    /// the device's encryption keys. Usually done by the time the user reaches "Connect".
    private func beginProvisioning() {
        sessionGate?.cancel()
        let preparer = WitlyMatrixSessionPreparer(restore: { [sessionRestorer] credentials in
            await sessionRestorer.restore(credentials: credentials)
        }, readiness: { clientProxy in
            await WitlyEncryptionReadiness().prepare(clientProxy: clientProxy)
        })
        let gate = WitlyOnboardingSessionGate(provision: { [witlySession, provisioning, installationProvisioning] in
            guard let userID = await witlySession.userID else { throw WitlyInstallationSessionError.missingSupabaseAccount }
            try await provisioning.waitForHomeserverReady()
            return try await installationProvisioning.provisionInstallationSession(supabaseUserID: userID)
        }, preparer: preparer, onFailure: { [weak self] in
            Task { [weak self] in
                // Without an answer the page says so itself, and there is nothing to try again.
                guard let self, await isServerAnswering() else { return }
                showFailureIndicator()
            }
        }, onReady: { [weak self] userSession, credentials in
            if credentials.isFirstInstall {
                await self?.markIfGenuinelyVerifiedFirstInstall(userSession: userSession)
            }
        })
        sessionGate = gate
        gate.start()
    }
    
    /// Waits out a short grace period so an already-ready session never flashes the account-setup screen.
    private func isSessionLikelyReady() async -> Bool {
        try? await Task.sleep(for: .milliseconds(300))
        return sessionGate?.isReady ?? false
    }
    
    private func finishOnboarding() {
        Task {
            do {
                guard let userSession = try await sessionGate?.readySession() else {
                    throw WitlyInstallationSessionError.requestFailed
                }
                delegate?.witlyOnboardingFlowCoordinator(didLoginWithSession: userSession)
            } catch {
                WitlyLog.error("Onboarding session not ready: \(error)")
                showFailureIndicator()
            }
        }
    }
    
    /// For a genuine first install only, `ClientFactory`'s existing `autoEnableCrossSigning(true)`
    /// lets the Rust SDK bootstrap and self-sign this brand new device as part of restoring the
    /// session above — no custom cross-signing or self-trust is performed here. This just gives
    /// that bootstrap a short, bounded window to finish and report `.verified` on the *same*
    /// restored `userSession`'s live `sessionSecurityStatePublisher` (not the global `AppSettings`
    /// flag, which proves nothing), so `OnboardingFlowCoordinator` can skip presenting Element's
    /// identity confirmation screen for the common case of a brand new, genuinely self-verified
    /// device. Second installs of the same account (`isFirstInstall == false`) never reach this at
    /// all, and always fall through to the normal verification path.
    ///
    /// Bounded clock-based poll rather than an indefinite wait: if the SDK never reports `.verified`
    /// within the window (slow bootstrap, failure, or it settles on `.unverified`/`.unknown`), this
    /// simply returns without marking anything, and the existing `OnboardingFlowCoordinator` logic
    /// runs exactly as it does today — no bypass, no suppressed backup warning. Awaited here (not
    /// detached) so the signal is already resolved one way or the other by the time
    /// `OnboardingFlowCoordinator` is created and makes its routing decision just after the
    /// `delegate?.witlyOnboardingFlowCoordinator(...)` call below — a detached check could easily
    /// lose that race. The window is short, and onboarding's hand-off already involves other
    /// unbounded-looking async work (session restore itself), so this adds at most a few bounded
    /// seconds on top, never an indefinite one.
    private func markIfGenuinelyVerifiedFirstInstall(userSession: UserSessionProtocol) async {
        let deadline = ContinuousClock.now.advanced(by: Self.firstInstallVerificationTimeout)
        
        while ContinuousClock.now < deadline {
            if Task.isCancelled {
                return
            }
            if userSession.sessionSecurityStatePublisher.value.verificationState == .verified {
                WitlyLog.info("First-install session verified within bounded wait")
                WitlyFirstInstallVerificationSignal.shared.markVerified(session: userSession as AnyObject)
                return
            }
            try? await Task.sleep(for: Self.firstInstallVerificationPollInterval)
        }
        
        WitlyLog.info("First-install session did not verify within the bounded wait; leaving normal verification path in place")
    }
    
    // MARK: - Indicators
    
    private func showFailureIndicator() {
        parameters.userIndicatorController.submitIndicator(UserIndicator(title: "Something went wrong. Please try again.",
                                                                         icon: \.close))
    }
}
