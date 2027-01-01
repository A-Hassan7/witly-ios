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
    /// The user logs out of the session that the onboarding has restored, before it is complete.
    func witlyOnboardingFlowCoordinatorWillLogOut()
}

struct WitlyOnboardingFlowCoordinatorParameters {
    let navigationRootCoordinator: NavigationRootCoordinator
    let presentationAnchor: UIWindow
    let userSessionManager: UserSessionManagerProtocol
    let networkMonitor: NetworkMonitorProtocol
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
    private var firstAppFlow: WitlyFirstAppFlow?
    private var cancellables = Set<AnyCancellable>()
    
    private let witlySession: WitlySession
    private lazy var apiClient = AGChatAPIClient(session: witlySession)
    private lazy var provisioning = WitlyProvisioning(api: apiClient)
    private lazy var installationProvisioning = WitlyInstallationSessionProvisioning(api: apiClient)
    private lazy var sessionRestorer = WitlySessionRestorer(userSessionManager: parameters.userSessionManager,
                                                            appSettings: parameters.appSettings,
                                                            appHooks: parameters.appHooks)
    
    /// Provisioning, session restore and encryption setup, started as soon as auth succeeds. Connect
    /// is only shown once it's ready, so the bridge can share its history keys with this device.
    private var sessionGate: WitlyOnboardingSessionGate?
    /// Somebody who has connected an app before sees no page for the setup, so a toast says when it fails.
    private var skipsConnecting = false
    
    /// The page "Setting up", until the setup is done or the user logs out.
    private var setupCoordinator: WitlyOnboardingAccountSetupCoordinator?
    private let logoutRun = WitlyLogoutRun()
    private let logOutQuestionID = UUID()
    
    /// Bounded window for `markIfGenuinelyVerifiedFirstInstall` to observe the restored first-install
    /// session's own cross-signing bootstrap (`ClientFactory`'s `autoEnableCrossSigning(true)`)
    /// settle on `.verified` — deliberately short (and always awaited before handing off to
    /// `RootFlowCoordinator`, so `OnboardingFlowCoordinator`'s routing decision is made with the result
    /// already known) rather than an indefinite wait.
    private static let firstInstallVerificationTimeout: Duration = .seconds(3)
    private static let firstInstallVerificationPollInterval: Duration = .milliseconds(150)
    private static let loadingIndicatorID = "\(WitlyOnboardingFlowCoordinator.self)-Loading"
    
    init(parameters: WitlyOnboardingFlowCoordinatorParameters, witlySession: WitlySession = WitlySession()) {
        self.parameters = parameters
        self.witlySession = witlySession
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
                skipsConnecting = true
                if let failure = sessionGate?.failurePublisher.value, failure != .accountDeletion { // `finishOnboarding` opens the page for that.
                    showFailureIndicator()
                }
                finishOnboarding()
                return
            }
            
            if await isSessionLikelyReady() {
                presentConnect()
            } else if let sessionGate {
                presentAccountSetup(waitingFor: sessionGate)
            }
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
    
    /// Not private, for the tests.
    func presentAccountSetup(waitingFor gate: WitlyOnboardingSessionGate) {
        sessionGate = gate
        let coordinator = WitlyOnboardingAccountSetupCoordinator(parameters: .init(sessionGate: gate))
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .finished: self?.finishAccountSetup()
                case .logOut: self?.logOut()
                }
            }
            .store(in: &cancellables)
        setupCoordinator = coordinator
        navigationStackCoordinator.push(coordinator)
    }
    
    private func finishAccountSetup() {
        guard setupCoordinator != nil else { return }
        setupCoordinator = nil
        if parameters.navigationRootCoordinator.alertInfo?.id == logOutQuestionID {
            parameters.navigationRootCoordinator.alertInfo = nil
        }
        navigationStackCoordinator.pop()
        presentConnect()
    }
    
    private func presentConnect() {
        let flow = WitlyFirstAppFlow(navigationStackCoordinator: navigationStackCoordinator,
                                     parameters: .init(witlySession: witlySession,
                                                       matrixDeviceID: sessionGate?.deviceID,
                                                       diagnostics: makeDiagnosticsReporter())) { [weak self] in
            self?.finishOnboarding()
        }
        firstAppFlow = flow
        flow.start()
    }
    
    // MARK: - Log out of an unfinished setup
    
    /// Asks only if this phone already has keys. If it had no chats before, the small question is enough, and otherwise, or if that isn't
    /// certain, it is the one of every other log-out.
    private func logOut() {
        guard let gate = sessionGate else { return }
        guard gate.holdsKeys else {
            leaveAccountSetup(gate)
            return
        }
        guard !gate.hadNoChats else {
            parameters.navigationRootCoordinator.alertInfo = .witlyLogOut(id: logOutQuestionID,
                                                                          title: UntranslatedL10n.screenWitlySetupLogOutTitle,
                                                                          warning: UntranslatedL10n.screenWitlySetupLogOutMessage,
                                                                          unsent: nil) { [weak self] in
                self?.leaveAccountSetup(gate)
            }
            return
        }
        
        logoutRun.start { [weak self, logOutQuestionID] in
            var hasAsked = false
            await WitlyLogoutCheck(clientProxy: gate.restoredSession?.clientProxy, backupTimeout: .seconds(1))
                .ask(id: logOutQuestionID, show: { [weak self] question in
                    // The setup can be done by now. Then only a log-out that was confirmed goes on, which asks again if it has to warn of more.
                    guard let self, hasAsked ? sessionGate === gate : setupCoordinator != nil else { return }
                    hasAsked = true
                    parameters.navigationRootCoordinator.alertInfo = question
                }, logOut: { [weak self] in
                    self?.leaveAccountSetup(gate)
                })
        }
    }
    
    /// Ends on Welcome, also without a connection, and also from "Connect your first app", if the setup was done just after the user confirmed.
    private func leaveAccountSetup(_ gate: WitlyOnboardingSessionGate) {
        guard sessionGate === gate else { return }
        setupCoordinator = nil
        sessionGate = nil
        
        guard gate.holdsKeys else {
            gate.cancel()
            endWitlySession()
            navigationStackCoordinator.popToRoot()
            return
        }
        
        // As at every other log-out Welcome waits for it: a new sign-in must not meet the old keys, or be ended with the old one.
        showLoadingIndicator()
        Task {
            if let userSession = await gate.end() {
                delegate?.witlyOnboardingFlowCoordinatorWillLogOut()
                parameters.userSessionManager.addNewSession(userSession)
                await parameters.userSessionManager.logout(userID: userSession.clientProxy.userID)
            } else {
                endWitlySession()
            }
            hideLoadingIndicator()
            navigationStackCoordinator.popToRoot()
        }
    }
    
    /// The sign-in leaves this phone at once. Only the server may hear of it later.
    private func endWitlySession() {
        Task { [witlySession] in
            let outcome = await witlySession.signOutCurrentSession()
            WitlyLog.info("Logged out of an unfinished setup: server revocation \(outcome.serverRevocation), local cleared: \(outcome.localCleared)")
        }
    }
    
    // MARK: - Provisioning & session restore
    
    /// Fires as soon as auth succeeds: provision, restore the session once, start sync and wait for
    /// the device's encryption keys. Usually done by the time the user reaches "Connect".
    private func beginProvisioning() {
        sessionGate?.cancel()
        skipsConnecting = false
        let preparer = WitlyMatrixSessionPreparer(restore: { [sessionRestorer] credentials in
            await sessionRestorer.restore(credentials: credentials)
        }, readiness: { clientProxy in
            await WitlyEncryptionReadiness().prepare(clientProxy: clientProxy)
        })
        let gate = WitlyOnboardingSessionGate(provision: { [witlySession, provisioning, installationProvisioning] in
            guard let userID = await witlySession.userID else { throw WitlyInstallationSessionError.missingSupabaseAccount }
            try await provisioning.waitForHomeserverReady()
            return try await installationProvisioning.provisionInstallationSession(supabaseUserID: userID)
        }, preparer: preparer, isNewDevice: { WitlyCryptoIdentityStore().isNew(deviceID: $0.deviceID) }, isOffline: { [networkMonitor = parameters.networkMonitor] in
            networkMonitor.reachabilityPublisher.value == .unreachable
        }, onFailure: { [weak self] in
            guard self?.skipsConnecting == true else { return } // The page "Setting up" says it itself.
            self?.showFailureIndicator()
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
                if let sessionGate, sessionGate.failurePublisher.value == .accountDeletion {
                    presentAccountSetup(waitingFor: sessionGate)
                    return
                }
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
    
    private func showLoadingIndicator() {
        parameters.userIndicatorController.submitIndicator(UserIndicator(id: Self.loadingIndicatorID, type: .modal, title: L10n.commonLoading, persistent: true))
    }
    
    private func hideLoadingIndicator() {
        parameters.userIndicatorController.retractIndicatorWithId(Self.loadingIndicatorID)
    }
    
    private func showFailureIndicator() {
        parameters.userIndicatorController.submitIndicator(UserIndicator(title: "Something went wrong. Please try again.",
                                                                         icon: \.close))
    }
}
