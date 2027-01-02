//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// "Connect your first app" in onboarding, and the app that is chosen there as a page of its own on top of it. So the arrow and the swipe back
/// lead from every page of the app to the choice, and leaving ends what was begun, as in Connected apps (`WitlyPlatformsFlowCoordinator`).
final class WitlyFirstAppFlow {
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let parameters: WitlyOnboardingConnectCoordinatorParameters
    private let startAppsEarly: (@Sendable () async throws -> Void)?
    private let onEnd: () -> Void
    private var isAppOpen = false
    private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - parameters: for both pages.
    ///   - startAppsEarly: sent once when the choice opens, `AGChatAPIClient.prepareBridges()`. Nobody waits for it.
    ///   - onEnd: an app was connected, or the user doesn't want to connect one now.
    init(navigationStackCoordinator: NavigationStackCoordinator, parameters: WitlyOnboardingConnectCoordinatorParameters,
         startAppsEarly: (@Sendable () async throws -> Void)? = nil, onEnd: @escaping () -> Void) {
        self.navigationStackCoordinator = navigationStackCoordinator
        self.parameters = parameters
        self.startAppsEarly = startAppsEarly
        self.onEnd = onEnd
    }
    
    func start() {
        navigationStackCoordinator.push(makePage(for: nil))
        if let startAppsEarly {
            Task { try? await startAppsEarly() }
        }
    }
    
    /// - Parameter platform: nil for the choice.
    private func makePage(for platform: WitlyConnectPlatform?) -> WitlyOnboardingConnectCoordinator {
        var parameters = parameters
        parameters.initialPlatform = platform
        parameters.isFirstApp = true
        let coordinator = WitlyOnboardingConnectCoordinator(parameters: parameters)
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .chose(let platform): self?.open(platform)
                case .connected, .skipped: self?.onEnd()
                }
            }
            .store(in: &cancellables)
        return coordinator
    }
    
    private func open(_ platform: WitlyConnectPlatform) {
        // A second quick tap, also on another app. It would start a sign-in beside the first one.
        guard !isAppOpen else { return }
        isAppOpen = true
        navigationStackCoordinator.push(makePage(for: platform)) { [weak self] in
            self?.isAppOpen = false
        }
    }
}
