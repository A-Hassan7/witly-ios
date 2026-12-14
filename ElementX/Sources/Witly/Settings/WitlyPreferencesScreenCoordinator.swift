//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyPreferencesScreenCoordinatorAction {
    case appearance
}

final class WitlyPreferencesScreenCoordinator: CoordinatorProtocol {
    private let viewModel = WitlyPreferencesScreenViewModel()
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyPreferencesScreenCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPreferencesScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .appearance:
                    self?.actionsSubject.send(.appearance)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyPreferencesScreen(context: viewModel.context))
    }
}
