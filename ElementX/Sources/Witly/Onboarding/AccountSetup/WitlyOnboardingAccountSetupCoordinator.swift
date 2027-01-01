//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

struct WitlyOnboardingAccountSetupCoordinatorParameters {
    let sessionGate: WitlyOnboardingSessionGate
    let connection: WitlySetupConnection
    let usualTime: Duration
}

enum WitlyOnboardingAccountSetupCoordinatorAction {
    case finished
    case logOut
}

/// The "account setup" waiting state (I2-2): shown from the sign-in until the account is
/// ready, right before "Connect your chats". No Matrix/homeserver terminology, no
/// percentage/timers. After two minutes, or when the setup fails, the user can log out.
final class WitlyOnboardingAccountSetupCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyOnboardingAccountSetupViewModelProtocol
    private var cancellables = Set<AnyCancellable>()
    
    var context: WitlyOnboardingAccountSetupViewModelType.Context {
        viewModel.context
    }
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAccountSetupCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAccountSetupCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyOnboardingAccountSetupCoordinatorParameters) {
        viewModel = WitlyOnboardingAccountSetupViewModel(sessionGate: parameters.sessionGate, connection: parameters.connection, usualTime: parameters.usualTime)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            switch action {
            case .finished:
                self?.actionsSubject.send(.finished)
            case .logOut:
                self?.actionsSubject.send(.logOut)
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyOnboardingAccountSetupScreen(context: viewModel.context))
    }
}
