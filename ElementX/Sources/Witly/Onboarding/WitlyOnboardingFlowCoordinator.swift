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
    let appSettings: AppSettings
    let appHooks: AppHooks
    let userIndicatorController: UserIndicatorControllerProtocol
    var witlySession = WitlySession()
    var urlSession: URLSession = .witly
    var unfinishedSetup = WitlyUnfinishedSetup()
    /// How long the set-up may take before the user can leave it.
    var usualSetupTime = Duration.seconds(120)
    /// How long the early answer about the connected apps counts. After that, another phone may have connected one.
    var appsAnswerLifetime = Duration.seconds(30)
    /// What does the recovery set-up once the session is ready.
    var makeRecoverySetup: (UserSessionProtocol) -> WitlyRecoverySetup? = { WitlyRecoverySetup(userSession: $0) }
    /// In the place of the servers and the Matrix SDK, for tests.
    var setupSteps: WitlyOnboardingSetupSteps?
}

struct WitlyOnboardingSetupSteps {
    let provision: WitlyOnboardingSessionGate.Provision
    let restore: WitlyMatrixSessionPreparer.Restore
    let readiness: WitlyMatrixSessionPreparer.Readiness
    /// Before the sign-in to any app.
    var prepareApp: (@Sendable () async throws -> Void)?
}

/// Drives Witly's onboarding — intro → auth → connect — replacing Element's own
/// `AuthenticationFlowCoordinator` at the seam in `RootFlowCoordinator.startAuthenticationFlow(isAddingAccount:)`.
///
/// Per product decision there's no Wit-selection step. Provisioning is kicked off as soon as auth succeeds, and the I2-2
/// account-setup screen shows until it has finished, right before "Connect your chats".
final class WitlyOnboardingFlowCoordinator: FlowCoordinatorProtocol {
    weak var delegate: WitlyOnboardingFlowCoordinatorDelegate?
    
    private let parameters: WitlyOnboardingFlowCoordinatorParameters
    private let navigationStackCoordinator: NavigationStackCoordinator
    private var firstAppFlow: WitlyFirstAppFlow?
    private var cancellables = Set<AnyCancellable>()
    
    private let witlySession: WitlySession
    private lazy var apiClient = AGChatAPIClient(session: witlySession, urlSession: parameters.urlSession)
    private lazy var provisioning = WitlyProvisioning(api: apiClient)
    private lazy var installationProvisioning = WitlyInstallationSessionProvisioning(api: apiClient)
    private lazy var sessionRestorer = WitlySessionRestorer(userSessionManager: parameters.userSessionManager,
                                                            appSettings: parameters.appSettings,
                                                            appHooks: parameters.appHooks)
    
    /// Provisioning, session restore and encryption setup, started as soon as auth succeeds. Connect
    /// is only shown once it's ready, so the bridge can share its history keys with this device.
    private var sessionGate: WitlyOnboardingSessionGate?
    private var setupStartedAt: ContinuousClock.Instant?
    /// Whether an app is connected, asked while the session is still being opened.
    private var earlyAppsQuestion: (askedAt: ContinuousClock.Instant, task: Task<Bool?, Never>)?
    /// From when the session is ready until the chats take it over. Only signing in to an app waits for it.
    private var recoverySetup: WitlyRecoverySetup?
    /// The page of that wait, "Setting up", while it shows. Taken away before this flow itself closes it, so that anything else is Back.
    private var setupPage: WitlyOnboardingAccountSetupCoordinator?
    /// Cleans up after a set-up that was left. The next one waits for it.
    private var endingTask: Task<Void, Never>?
    
    private let logoutRun = WitlyLogoutRun()
    private let logOutQuestionID = UUID()
    /// From "Log out" in the question until it has looked once more what that costs. The set-up doesn't end with another page meanwhile.
    private var isLogOutConfirmed = false
    
    /// Bounded window for `markIfGenuinelyVerifiedFirstInstall` to observe the restored first-install
    /// session's own cross-signing bootstrap (`ClientFactory`'s `autoEnableCrossSigning(true)`)
    /// settle on `.verified` — deliberately short (and always awaited before handing off to
    /// `RootFlowCoordinator`, so `OnboardingFlowCoordinator`'s routing decision is made with the result
    /// already known) rather than an indefinite wait.
    private static let firstInstallVerificationTimeout: Duration = .seconds(3)
    private static let firstInstallVerificationPollInterval: Duration = .milliseconds(150)
    private static let loadingIndicatorID = "\(WitlyOnboardingFlowCoordinator.self)-Loading"
    
    init(parameters: WitlyOnboardingFlowCoordinatorParameters) {
        self.parameters = parameters
        witlySession = parameters.witlySession
        navigationStackCoordinator = NavigationStackCoordinator()
    }
    
    func start(animated: Bool) {
        presentIntro()
        guard let userID = parameters.unfinishedSetup.userID else {
            parameters.navigationRootCoordinator.setRootCoordinator(navigationStackCoordinator, animated: animated)
            return
        }
        Task {
            // Before the page shows, so that the start page doesn't flash.
            if await witlySession.userID == userID {
                WitlyLog.info("Going on with a set-up that the app was closed in")
                presentAccountSetup(waitingFor: beginProvisioning(), isResumed: true)
            }
            parameters.navigationRootCoordinator.setRootCoordinator(navigationStackCoordinator, animated: animated)
        }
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
    
    func presentAuth(intent: WitlyOnboardingAuthIntent) {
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
    
    /// I2-2: waits for the account right here, before "Connect your chats". Always on the page for that, as it's the one
    /// that says when nothing answers.
    func handleAuthenticated() {
        let gate = beginProvisioning()
        
        Task {
            if let userID = await witlySession.userID {
                parameters.unfinishedSetup.begin(userID: userID)
            }
            
            guard sessionGate === gate else { return }
            presentAccountSetup(waitingFor: gate)
        }
    }
    
    /// Re-login (e.g. after signing out) re-provisions the *same* homeserver and leaves any previously connected bridge in place
    /// server-side — the user already did platform setup, so they don't have to repeat it. Checked here rather than inside
    /// WitlyOnboardingConnectCoordinator's own flow since skipping must bypass presenting it at all, not just skip a step within it.
    ///
    /// Only once the session is ready, and for as long as it takes: without an answer nobody is sent to "Connect", as they
    /// might connect an app a second time.
    private func finishSetup(of gate: WitlyOnboardingSessionGate) async {
        var isConnected = await earlyAppsAnswer()
        if isConnected == nil, sessionGate === gate {
            isConnected = await hasConnectedBridge()
        }
        while isConnected == nil, sessionGate === gate {
            guard await witlySession.isAuthenticated else {
                await leaveSetupIfSignedOut()
                return
            }
            try? await Task.sleep(for: .seconds(3))
            isConnected = await hasConnectedBridge()
        }
        while isLogOutConfirmed {
            try? await Task.sleep(for: .milliseconds(50))
        }
        // Left meanwhile. Another page is there now, perhaps with something typed.
        guard sessionGate === gate, let isConnected else { return }
        
        if parameters.navigationRootCoordinator.alertInfo?.id == logOutQuestionID {
            parameters.navigationRootCoordinator.alertInfo = nil
        }
        if isConnected {
            WitlyLog.info("Existing connected bridge found — skipping the platform connect step")
            finishOnboarding()
        } else {
            setupPage = nil
            navigationStackCoordinator.pop()
            presentConnect()
        }
    }
    
    /// As soon as the server runs, so that nobody waits for the answer once the session is ready.
    private func askEarlyAboutApps() {
        guard !Task.isCancelled else { return }
        earlyAppsQuestion?.task.cancel()
        earlyAppsQuestion = (.now, Task { [weak self] in await self?.hasConnectedBridge() })
    }
    
    /// `nil` without an answer, or if it is too old.
    private func earlyAppsAnswer() async -> Bool? {
        guard let question = earlyAppsQuestion.take(), ContinuousClock.now - question.askedAt < parameters.appsAnswerLifetime else { return nil }
        return await question.task.value
    }
    
    /// True only when the bridge has actually completed a login before (`login_status == CONNECTED`), and `nil` without an
    /// answer from AGChat. Any other answer (no bridge yet, still deploying, mid-login, logged out, a failure of AGChat
    /// itself) leads to the connect step as normal, so this can only ever skip a genuinely redundant setup.
    private func hasConnectedBridge() async -> Bool? {
        let services: [BridgeService] = WitlyConfig.isSlackLoginEnabled ? [.whatsapp, .instagram, .slack] : [.whatsapp, .instagram]
        do {
            // One question for all apps, as everybody who signs in waits for the answer.
            return try await apiClient.bridgeList(timeout: 15).entries.contains { entry in
                guard case .platform(let platform, let row?) = entry else { return false }
                return services.contains(platform.service) && row.login == .connected
            }
        } catch let error as AGChatAPIError where error.status > 0 && !WitlySetupConnection.isAway(status: error.status) {
            return false
        } catch is DecodingError {
            return false
        } catch {
            return nil
        }
    }
    
    /// Not private, for the tests.
    func presentAccountSetup(waitingFor gate: WitlyOnboardingSessionGate, isResumed: Bool = false) {
        sessionGate = gate
        let connection = WitlySetupConnection { [weak self] in await self?.isServerAnswering() ?? true }
        let coordinator = WitlyOnboardingAccountSetupCoordinator(parameters: .init(sessionGate: gate, connection: connection,
                                                                                   usualTime: parameters.usualSetupTime))
        coordinator.actionsPublisher
            // The subscription stays as long as this flow, and must not keep the session of a set-up that was left.
            .sink { [weak self, weak gate] action in
                switch action {
                case .finished:
                    guard let gate else { return }
                    Task { await self?.finishSetup(of: gate) }
                case .logOut: self?.logOut()
                }
            }
            .store(in: &cancellables)
        setupPage = coordinator
        // The page has no arrow and no swipe back, so this is only for what else can close it.
        navigationStackCoordinator.push(coordinator, animated: !isResumed) { [weak self, weak coordinator] in
            guard let self, let coordinator, setupPage === coordinator else { return }
            WitlyLog.info("The set-up was left with Back")
            setupPage = nil
            parameters.unfinishedSetup.end()
            endSetup()
        }
    }
    
    /// Whether the server answers that the set-up waits for: the homeserver once it runs, and AGChat before that and at the
    /// end, for the connected apps.
    func isServerAnswering() async -> Bool {
        let homeserverURL = sessionGate?.isReady == true ? nil : sessionGate?.homeserverURL
        guard let url = URL(string: homeserverURL.map { "\($0)/_matrix/client/versions" } ?? WitlyConfig.apiBase) else { return true }
        return await WitlySetupConnection.answers(at: url, urlSession: parameters.urlSession)
    }
    
    private func presentConnect() {
        let prepareApp = parameters.setupSteps?.prepareApp
        // Not through this flow, which lets go of it when the set-up is left. A page that still waits then hears that it is stopped.
        let recoverySetup = recoverySetup
        let startAppsEarly: @Sendable () async throws -> Void = { [apiClient] in try await apiClient.prepareBridges() }
        let flow = WitlyFirstAppFlow(navigationStackCoordinator: navigationStackCoordinator,
                                     parameters: .init(witlySession: witlySession,
                                                       matrixDeviceID: sessionGate?.deviceID,
                                                       prepareBridge: prepareApp,
                                                       prepareInstagramBridge: prepareApp,
                                                       prepareSlackBridge: prepareApp,
                                                       waitForRecovery: { await recoverySetup?.finish() ?? true },
                                                       diagnostics: makeDiagnosticsReporter()),
                                     startAppsEarly: startAppsEarly) { [weak self] in
            self?.finishOnboarding()
        }
        firstAppFlow = flow
        flow.start()
        if let setupStartedAt {
            WitlyLog.info("Connect page shown after \(String(format: "%.1f", (ContinuousClock.now - setupStartedAt) / .seconds(1))) s")
        }
    }
    
    // MARK: - Log out of an unfinished set-up
    
    /// Asks only if this phone already has keys. If it had no chats before, the small question is enough, and otherwise, or if that isn't
    /// certain, it is the one of every other log-out.
    private func logOut() {
        guard let gate = sessionGate else { return }
        guard gate.holdsKeys else {
            leaveSetup(gate)
            return
        }
        guard !gate.hadNoChats else {
            parameters.navigationRootCoordinator.alertInfo = .witlyLogOut(id: logOutQuestionID,
                                                                          words: .init(title: UntranslatedL10n.screenWitlySetupLogOutTitle,
                                                                                       message: UntranslatedL10n.screenWitlySetupLogOutMessage),
                                                                          unsent: nil) { [weak self, weak gate] in
                guard let gate else { return }
                self?.leaveSetup(gate)
            }
            return
        }
        
        logoutRun.start { [weak self, logOutQuestionID] in
            var hasAsked = false
            await WitlyLogoutCheck(clientProxy: gate.restoredSession?.clientProxy, backupTimeout: .seconds(1))
                .ask(id: logOutQuestionID, show: { [weak self] question in
                    self?.isLogOutConfirmed = false
                    // The set-up can be done by now. Then only a log-out that was confirmed goes on, which asks again if it has to warn of more.
                    guard let self, hasAsked ? sessionGate === gate : setupPage != nil else { return }
                    hasAsked = true
                    var question = question
                    let logOut = question.primaryButton
                    question.primaryButton = .init(title: logOut.title, role: logOut.role) { [weak self] in
                        self?.isLogOutConfirmed = true
                        logOut.action?()
                    }
                    parameters.navigationRootCoordinator.alertInfo = question
                }, logOut: { [weak self] in
                    self?.isLogOutConfirmed = false
                    self?.leaveSetup(gate)
                })
        }
    }
    
    /// Ends on Welcome, also without a connection, and also from "Connect your first app", if the set-up was done just after the user confirmed.
    private func leaveSetup(_ gate: WitlyOnboardingSessionGate) {
        guard sessionGate === gate else { return }
        setupPage = nil
        parameters.unfinishedSetup.end()
        
        // Nothing is lost then: the same account goes on with the same device, whose keys stay.
        guard gate.holdsKeys, !gate.hadNoChats else {
            endSetup()
            endWitlySession()
            navigationStackCoordinator.popToRoot()
            return
        }
        
        // As at every other log-out with chats Welcome waits for it: a new sign-in must not meet the old keys, or be ended with the old one.
        sessionGate = nil
        earlyAppsQuestion.take()?.task.cancel()
        let recoveryTry = recoverySetup.take()?.stop()
        showLoadingIndicator()
        endingTask = Task { [endingTask] in
            await endingTask?.value
            await recoveryTry?.value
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
    private func beginProvisioning() -> WitlyOnboardingSessionGate {
        endSetup()
        setupStartedAt = .now
        let steps = parameters.setupSteps
        let preparer = WitlyMatrixSessionPreparer(restore: steps?.restore ?? { [sessionRestorer] credentials in
            await sessionRestorer.restore(credentials: credentials)
        }, readiness: steps?.readiness ?? { clientProxy in
            await WitlyEncryptionReadiness().prepare(clientProxy: clientProxy)
        })
        let gate = WitlyOnboardingSessionGate(provision: { [witlySession, provisioning, installationProvisioning, endingTask, unfinishedSetup = parameters.unfinishedSetup, weak self] in
            await endingTask?.value
            let credentials: WitlyInstallationMatrixCredentials
            if let steps {
                self?.askEarlyAboutApps()
                credentials = try await steps.provision()
            } else {
                guard let userID = await witlySession.userID else { throw WitlyInstallationSessionError.missingSupabaseAccount }
                try await provisioning.waitForHomeserverReady()
                self?.askEarlyAboutApps()
                credentials = try await installationProvisioning.provisionInstallationSession(supabaseUserID: userID)
            }
            // What is saved from here on is a new sign-in, which the next start of the app must not take for the old one.
            unfinishedSetup.forgetLeft(matrixUserID: credentials.userID)
            return credentials
        }, preparer: preparer, isNewDevice: { WitlyCryptoIdentityStore().isNew(deviceID: $0.deviceID) }, isServerAnswering: { [weak self] in
            await self?.isServerAnswering() ?? true
        }, onFailure: { [weak self] in
            // Otherwise the page says itself what is wrong.
            await self?.leaveSetupIfSignedOut()
        }, onReady: { [weak self] userSession, credentials in
            self?.goOnWithRecovery(of: userSession)
            if credentials.isFirstInstall {
                await self?.markIfGenuinelyVerifiedFirstInstall(userSession: userSession)
            }
        })
        sessionGate = gate
        gate.start()
        return gate
    }
    
    /// The restore only waits for the device, so this makes the message backup and the code. Also for a set-up that the app was closed in,
    /// which isn't the first sign-in of this device any more. Without anything left to do it stays idle.
    private func goOnWithRecovery(of userSession: UserSessionProtocol) {
        guard sessionGate != nil, !Task.isCancelled else { return }
        recoverySetup = parameters.makeRecoverySetup(userSession)
    }
    
    /// Ends a set-up that was left, by "Log out" or by signing in again, and removes the Matrix sign-in that it saved. Otherwise the
    /// app would open that account beside the next one.
    ///
    /// Only the sign-in goes. The device's keys stay for when the same account signs in again, see `WitlyCryptoIdentityStore`.
    private func endSetup() {
        guard let gate = sessionGate else { return }
        sessionGate = nil
        gate.cancel()
        earlyAppsQuestion.take()?.task.cancel()
        let recoveryTry = recoverySetup.take()?.stop()
        // The app can be closed during the wait. Its next start then removes the sign-in.
        let unfinishedSetup = parameters.unfinishedSetup
        let leftUserID = gate.holdsKeys ? gate.userID : nil
        if let leftUserID {
            unfinishedSetup.leave(matrixUserID: leftUserID)
        }
        endingTask = Task { [endingTask, userSessionManager = parameters.userSessionManager] in
            await endingTask?.value
            await recoveryTry?.value
            guard let userSession = await gate.end() else {
                // Nothing was saved.
                if let leftUserID {
                    unfinishedSetup.forgetLeft(matrixUserID: leftUserID)
                }
                return
            }
            await userSession.clientProxy.pauseServices()
            guard let keychain = userSessionManager.clientSessionDelegate as? KeychainControllerProtocol else {
                WitlyLog.error("Couldn't remove the sign-in of a set-up that was left")
                return
            }
            keychain.removeRestorationTokenForUsername(userSession.clientProxy.userID)
            if let leftUserID {
                unfinishedSetup.forgetLeft(matrixUserID: leftUserID)
            }
            WitlyLog.info("Removed the sign-in of a set-up that was left")
        }
    }
    
    /// Without a sign-in no further attempt can work, so the person has to get back to the start page to sign in.
    private func leaveSetupIfSignedOut() async {
        guard let gate = sessionGate, await !witlySession.isAuthenticated, sessionGate === gate else { return }
        WitlyLog.warning("The sign-in is gone; leaving the set-up")
        setupPage = nil
        parameters.unfinishedSetup.end()
        endSetup()
        navigationStackCoordinator.popToRoot()
    }
    
    private func finishOnboarding() {
        let gate = sessionGate
        Task {
            do {
                guard let userSession = try await gate?.readySession() else {
                    throw WitlyInstallationSessionError.requestFailed
                }
                guard sessionGate === gate else { return }
                setupPage = nil // The chats take its place, which isn't Back.
                recoverySetup.take()?.handOver(with: userSession)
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
