//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

struct WitlyOnboardingAuthCoordinatorParameters {
    let witlySession: WitlySession
    let presentationAnchor: UIWindow
    /// Whether the user tapped "Get started" or "Sign in" on the intro screen — see
    /// `WitlyOnboardingAuthIntent`.
    let intent: WitlyOnboardingAuthIntent
    var authService: SupabaseAuthService = .init()
    var diagnostics: WitlyDiagnosticsReporter = .unavailable
}

enum WitlyOnboardingAuthCoordinatorAction {
    case authenticated
}

final class WitlyOnboardingAuthCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyOnboardingAuthViewModelProtocol
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAuthCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAuthCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyOnboardingAuthCoordinatorParameters) {
        viewModel = WitlyOnboardingAuthViewModel(witlySession: parameters.witlySession,
                                                 presentationAnchor: parameters.presentationAnchor,
                                                 intent: parameters.intent,
                                                 authService: parameters.authService,
                                                 diagnostics: parameters.diagnostics)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            switch action {
            case .authenticated:
                self?.actionsSubject.send(.authenticated)
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyOnboardingAuthScreen(context: viewModel.context))
    }
}
