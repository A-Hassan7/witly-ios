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
    let userSessionStore: UserSessionStoreProtocol
    let appSettings: AppSettings
    let appHooks: AppHooks
    let userIndicatorController: UserIndicatorControllerProtocol
}

/// Drives Witly's onboarding — intro → auth → connect — replacing Element's own
/// `AuthenticationFlowCoordinator` at the seam in `AppCoordinator.startAuthentication()`.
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
    private lazy var sessionRestorer = WitlySessionRestorer(userSessionStore: parameters.userSessionStore,
                                                            appSettings: parameters.appSettings,
                                                            appHooks: parameters.appHooks)
    
    /// Kicked off as soon as auth succeeds so it can run in parallel with the connect step.
    private var provisioningTask: Task<WitlyInstallationMatrixCredentials, Error>?
    /// Set (success or failure) when `provisioningTask` finishes; checked synchronously by
    /// `isProvisioningLikelyReady()` after its grace period, since a `Task` exposes no such flag.
    private var isProvisioningComplete = false
    
    /// Bounded window for `markIfGenuinelyVerifiedFirstInstall` to observe the restored first-install
    /// session's own cross-signing bootstrap (`ClientFactory`'s `autoEnableCrossSigning(true)`)
    /// settle on `.verified` — deliberately short (and always awaited before handing off to
    /// `AppCoordinator`, so `OnboardingFlowCoordinator`'s routing decision is made with the result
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
            // Re-login (e.g. after signing out) re-provisions the *same* homeserver and leaves any
            // previously connected bridge in place server-side — the user already did platform
            // setup, so don't make them repeat it. Checked here rather than inside
            // WitlyOnboardingConnectCoordinator's own flow since skipping must bypass presenting it
            // at all, not just skip a step within it.
            if await hasConnectedBridge() {
                WitlyLog.info("Existing connected bridge found — skipping the platform connect step")
                finishOnboarding()
                return
            }
            
            if await isProvisioningLikelyReady() {
                presentConnect()
            } else {
                presentAccountSetup()
            }
        }
    }
    
    /// True only when the bridge has actually completed a login before (`login_status == CONNECTED`).
    /// Any other state — no bridge yet, still deploying, mid-login, logged out, or the status call
    /// itself failing (network error, 404 for a first-time user, etc.) — falls back to showing the
    /// connect step as normal, so this can only ever skip a genuinely redundant setup, never hide a
    /// real failure.
    private func hasConnectedBridge() async -> Bool {
        for service in [BridgeService.whatsapp, .instagram] {
            if let status = try? await apiClient.bridgeStatus(service: service), status.loginStatus == "CONNECTED" {
                return true
            }
        }
        return false
    }
    
    private func presentAccountSetup() {
        let coordinator = WitlyOnboardingAccountSetupCoordinator()
        navigationStackCoordinator.push(coordinator)
        
        Task {
            // Errors surface later at the actual restore step; this screen has no error UI (I2-2).
            _ = try? await provisioningTask?.value
            navigationStackCoordinator.pop()
            presentConnect()
        }
    }
    
    private func presentConnect() {
        let coordinator = WitlyOnboardingConnectCoordinator(parameters: .init(witlySession: witlySession,
                                                                              diagnostics: makeDiagnosticsReporter()))
        coordinator.actionsPublisher.sink { [weak self] action in
            switch action {
            case .finished:
                self?.finishOnboarding()
            }
        }
        .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    // MARK: - Provisioning & session restore
    
    /// Fires as soon as auth succeeds so it's likely already `READY` by the time the user finishes
    /// the connect step, avoiding any loading UI in the common case.
    private func beginProvisioning() {
        isProvisioningComplete = false
        provisioningTask = Task {
            defer { isProvisioningComplete = true }
            guard let userID = await witlySession.userID else { throw WitlyInstallationSessionError.missingSupabaseAccount }
            try await provisioning.waitForHomeserverReady()
            return try await installationProvisioning.provisionInstallationSession(supabaseUserID: userID)
        }
    }
    
    /// Waits out a short grace period so a fast provision never flashes the account-setup screen
    /// at all. Deliberately doesn't race against `provisioningTask` directly in a `TaskGroup`: an
    /// unbounded `await task.value` inside a task-group child doesn't respect `cancelAll()` (it
    /// only stops checking for cancellation at its own suspension points, of which there are none
    /// here), so `withTaskGroup` wouldn't actually return until the real (potentially 30-60s)
    /// provisioning finished — silently defeating the whole point of the race.
    private func isProvisioningLikelyReady() async -> Bool {
        try? await Task.sleep(for: .milliseconds(300))
        return isProvisioningComplete
    }
    
    private func finishOnboarding() {
        Task {
            do {
                guard let credentials = try await provisioningTask?.value else {
                    throw WitlyInstallationSessionError.requestFailed
                }
                
                switch await sessionRestorer.restore(credentials: credentials) {
                case .success(let userSession):
                    if credentials.isFirstInstall {
                        await markIfGenuinelyVerifiedFirstInstall(userSession: userSession)
                    }
                    delegate?.witlyOnboardingFlowCoordinator(didLoginWithSession: userSession)
                case .failure(let error):
                    WitlyLog.error("Failed restoring provisioned session: \(error)")
                    showFailureIndicator()
                }
            } catch {
                WitlyLog.error("Provisioning failed: \(error)")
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
