//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

struct WitlyPrivacySecurityScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let appSettings: AppSettings
}

enum WitlyPrivacySecurityScreenCoordinatorAction {
    case recoveryCode
    case screenLock
    case shareAnalytics
}

final class WitlyPrivacySecurityScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyPrivacySecurityScreenViewModel
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyPrivacySecurityScreenCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPrivacySecurityScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyPrivacySecurityScreenCoordinatorParameters) {
        viewModel = WitlyPrivacySecurityScreenViewModel(userSession: parameters.userSession,
                                                        appSettings: parameters.appSettings,
                                                        area: WitlyAskArea(userID: parameters.userSession.clientProxy.userID,
                                                                           locator: WitlyCoreLocator()))
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .recoveryCode:
                    self?.actionsSubject.send(.recoveryCode)
                case .screenLock:
                    self?.actionsSubject.send(.screenLock)
                case .shareAnalytics:
                    self?.actionsSubject.send(.shareAnalytics)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyPrivacySecurityScreen(context: viewModel.context))
    }
}
