//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Testing

/// Covers the Witly seam added to `OnboardingFlowCoordinator`: skipping Element's identity
/// confirmation screen for a genuinely-verified *first-install* session, while always falling back
/// to the normal verification path for anything else (unmarked/second devices, a claim that wasn't
/// backed by the live SDK state, etc).
@MainActor
struct OnboardingFlowCoordinatorWitlyFirstInstallTests {
    private func makeCoordinator(deviceID: String?,
                                 verificationState: SessionVerificationState,
                                 hasRunIdentityConfirmationOnboarding: Bool,
                                 observedVerifiedFirstInstall: Bool,
                                 userSettings: UserSettings) -> (coordinator: OnboardingFlowCoordinator, navigationStackCoordinator: NavigationStackCoordinator) {
        userSettings.account.hasRunIdentityConfirmationOnboarding = hasRunIdentityConfirmationOnboarding
        // Isolate from the other onboarding steps so routing is driven purely by identity
        // confirmation in these tests.
        userSettings.app.hasRunNotificationPermissionsOnboarding = true
        
        let clientProxy = ClientProxyMock(.init(deviceID: deviceID))
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, userSettings: userSettings))
        userSession.sessionSecurityStatePublisher = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: verificationState, recoveryState: .enabled)).asCurrentValuePublisher()
        
        let flowParameters = CommonFlowParameters(userSession: userSession,
                                                  availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                  emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                  appMediator: AppMediatorMock(.init()),
                                                  analytics: AnalyticsServiceMock(.init()),
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  stateMachineFactory: StateMachineFactory())
        
        let firstInstallVerificationSignal = WitlyFirstInstallVerificationSignal()
        if observedVerifiedFirstInstall {
            firstInstallVerificationSignal.markVerified(session: userSession)
        }
        
        let navigationStackCoordinator = NavigationStackCoordinator()
        let coordinator = OnboardingFlowCoordinator(isNewLogin: true,
                                                    appLockService: AppLockServiceMock(),
                                                    navigationStackCoordinator: navigationStackCoordinator,
                                                    flowParameters: flowParameters,
                                                    firstInstallVerificationSignal: firstInstallVerificationSignal)
        return (coordinator, navigationStackCoordinator)
    }
    
    /// Happy path: the bounded post-restore check observed `.verified` for this exact device, and
    /// the SDK still genuinely reports `.verified` right now — the identity confirmation screen
    /// must never be shown, and the global flag is persisted (matching the existing QR-login /
    /// Classic-app-import precedent) so future launches don't re-prompt either.
    @Test
    func happyPathSkipsIdentityConfirmationAndPersistsFlag() {
        let userSettings = UserSettings.mock()
        
        let (coordinator, navigationStackCoordinator) = makeCoordinator(deviceID: "FIRST_PHONE",
                                                                        verificationState: .verified,
                                                                        hasRunIdentityConfirmationOnboarding: false,
                                                                        observedVerifiedFirstInstall: true,
                                                                        userSettings: userSettings)
        
        coordinator.start(animated: false)
        
        #expect(!(navigationStackCoordinator.rootCoordinator is IdentityConfirmationScreenCoordinator))
        #expect(userSettings.account.hasRunIdentityConfirmationOnboarding)
    }
    
    /// False claim: the signal says this device was verified, but the *live* SDK state says
    /// otherwise right now (e.g. it never actually finished, or something invalidated it between
    /// the bounded check and this decision). The recheck must win — the identity confirmation
    /// screen is still shown, and the global flag is never persisted.
    @Test
    func falseClaimStillRequiresVerification() {
        let userSettings = UserSettings.mock()
        
        let (coordinator, navigationStackCoordinator) = makeCoordinator(deviceID: "FIRST_PHONE",
                                                                        verificationState: .unverified,
                                                                        hasRunIdentityConfirmationOnboarding: false,
                                                                        observedVerifiedFirstInstall: true,
                                                                        userSettings: userSettings)
        
        coordinator.start(animated: false)
        
        #expect(navigationStackCoordinator.rootCoordinator is IdentityConfirmationScreenCoordinator)
        #expect(!userSettings.account.hasRunIdentityConfirmationOnboarding)
    }
    
    /// Timeout: the bounded wait in `WitlyOnboardingFlowCoordinator` never observed `.verified`
    /// (bootstrap too slow, or it failed), so nothing was ever marked for this device — normal
    /// verification path applies even though the SDK has since caught up to `.verified`.
    @Test
    func timedOutBootstrapStillRequiresVerification() {
        let userSettings = UserSettings.mock()
        
        let (coordinator, navigationStackCoordinator) = makeCoordinator(deviceID: "FIRST_PHONE",
                                                                        verificationState: .verified,
                                                                        hasRunIdentityConfirmationOnboarding: false,
                                                                        observedVerifiedFirstInstall: false,
                                                                        userSettings: userSettings)
        
        coordinator.start(animated: false)
        
        #expect(navigationStackCoordinator.rootCoordinator is IdentityConfirmationScreenCoordinator)
        #expect(!userSettings.account.hasRunIdentityConfirmationOnboarding)
    }
    
    /// Untrusted / second device: `isFirstInstall` is only ever `true` for the one authorized
    /// installation, so a second phone's device ID is never marked in the signal at all — it must
    /// always see the normal verification screen, regardless of its own live verification state.
    @Test
    func secondDeviceAlwaysRequiresVerification() {
        let userSettings = UserSettings.mock()
        
        let (coordinator, navigationStackCoordinator) = makeCoordinator(deviceID: "SECOND_PHONE",
                                                                        verificationState: .unverified,
                                                                        hasRunIdentityConfirmationOnboarding: false,
                                                                        observedVerifiedFirstInstall: false,
                                                                        userSettings: userSettings)
        
        coordinator.start(animated: false)
        
        #expect(navigationStackCoordinator.rootCoordinator is IdentityConfirmationScreenCoordinator)
        #expect(!userSettings.account.hasRunIdentityConfirmationOnboarding)
    }
}
