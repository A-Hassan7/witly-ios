//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What `RootFlowCoordinator` needs from Witly. Without one, which is how Element's own tests run it, the root flow is
/// Element's.
final class WitlyRootFlow: WitlyOnboardingFlowCoordinatorDelegate {
    let signOut: WitlySignOut
    /// Ask Witly and Create for a session. Tests hand in their own.
    let makeAssistant: (UserSessionProtocol, AppLockServiceProtocol) -> WitlyAssistant
    
    private let unfinishedSetup: WitlyUnfinishedSetup
    private var onboardingFlowCoordinator: WitlyOnboardingFlowCoordinator?
    private var onSignIn: ((UserSessionProtocol) -> Void)?
    private var becameActive: AnyCancellable?
    
    init(signOut: WitlySignOut,
         unfinishedSetup: WitlyUnfinishedSetup = .init(),
         makeAssistant: @escaping (UserSessionProtocol, AppLockServiceProtocol) -> WitlyAssistant = { .init(userSession: $0, appLockService: $1) }) {
        self.signOut = signOut
        self.unfinishedSetup = unfinishedSetup
        self.makeAssistant = makeAssistant
        
        becameActive = NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { _ in
                Task { await WitlyLeftLogins.shared.endLeft(api: AGChatAPIClient(session: WitlySession()), recentConnections: .shared) }
            }
    }
    
    // MARK: - Sign-in
    
    /// Shows Witly's onboarding (intro, sign-in, connect) as the app's root.
    func startOnboarding(parameters: WitlyOnboardingFlowCoordinatorParameters, onSignIn: @escaping (UserSessionProtocol) -> Void) {
        self.onSignIn = onSignIn
        let coordinator = WitlyOnboardingFlowCoordinator(parameters: parameters)
        coordinator.delegate = self
        onboardingFlowCoordinator = coordinator
        coordinator.start()
    }
    
    func witlyOnboardingFlowCoordinator(didLoginWithSession userSession: UserSessionProtocol) {
        onboardingFlowCoordinator = nil
        onSignIn.take()?(userSession)
    }
    
    /// The sign-out that follows is the user's own, as from Settings.
    func witlyOnboardingFlowCoordinatorWillLogOut() {
        signOut.mark(.explicitCustomerRequest)
    }
    
    // MARK: - Session
    
    func sessionStarted(_ userSession: UserSessionProtocol, appLockService: AppLockServiceProtocol) {
        appLockService.witlyLogoutCheck.clientProxy = userSession.clientProxy
        signOut.sessionStarted()
        unfinishedSetup.end()
    }
    
    // MARK: - Sign-out
    
    /// Tells the user what they should know about a sign-out, once the account is gone.
    /// - Returns: Whether the account went through Witly's sign-out, so that Element's own screen about it stays away.
    func showOutcome(userID: String,
                     navigationRootCoordinator: NavigationRootCoordinator,
                     userIndicatorController: UserIndicatorControllerProtocol) -> Bool {
        guard let outcome = signOut.takeOutcome(userID: userID) else { return false }
        
        if outcome.wasSignedOutElsewhere {
            navigationRootCoordinator.alertInfo = .init(id: .init(), title: UntranslatedL10n.screenWitlySignedOutElsewhere)
        } else if let signOut = outcome.signOut, !signOut.isFullyConfirmed {
            userIndicatorController.submitIndicator(UserIndicator(title: UntranslatedL10n.screenWitlyLogoutUnconfirmedTitle,
                                                                  message: UntranslatedL10n.screenWitlyLogoutUnconfirmedMessage))
        }
        return true
    }
}
