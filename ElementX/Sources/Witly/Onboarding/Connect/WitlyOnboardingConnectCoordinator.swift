//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

struct WitlyOnboardingConnectCoordinatorParameters {
    let witlySession: WitlySession
    var matrixDeviceID: String?
    var prepareBridge: (@Sendable () async throws -> Void)?
    var prepareInstagramBridge: (@Sendable () async throws -> Void)?
    var prepareSlackBridge: (@Sendable () async throws -> Void)?
    var instagramLogin: WitlyInstagramLogin?
    var diagnostics: WitlyDiagnosticsReporter = .unavailable
    /// When set, the picker is skipped and this platform's login starts straight away.
    var initialPlatform: WitlyConnectPlatform?
}

enum WitlyOnboardingConnectCoordinatorAction {
    case connected
    case skipped
}

/// The final onboarding step: connect WhatsApp (phone number → pairing code) or Instagram (username and
/// password, plus any verification step), or skip for now. Slack is listed where its sign-in is enabled.
final class WitlyOnboardingConnectCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyOnboardingConnectViewModelProtocol
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingConnectCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingConnectCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyOnboardingConnectCoordinatorParameters) {
        viewModel = WitlyOnboardingConnectViewModel(witlySession: parameters.witlySession,
                                                    matrixDeviceID: parameters.matrixDeviceID,
                                                    prepareBridge: parameters.prepareBridge,
                                                    prepareInstagramBridge: parameters.prepareInstagramBridge,
                                                    prepareSlackBridge: parameters.prepareSlackBridge,
                                                    instagramLogin: parameters.instagramLogin,
                                                    diagnostics: parameters.diagnostics,
                                                    initialPlatform: parameters.initialPlatform,
                                                    recentConnections: .shared,
                                                    leftLogins: .shared)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            switch action {
            case .connected:
                self?.actionsSubject.send(.connected)
            case .skipped:
                self?.actionsSubject.send(.skipped)
            }
        }
        .store(in: &cancellables)
    }
    
    func stop() {
        viewModel.stop()
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyOnboardingConnectScreen(context: viewModel.context))
    }
}
