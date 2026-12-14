//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

struct WitlyAccountManagementScreenViewState: BindableState {
    enum Identity: Equatable {
        case loading
        case unavailable
        case available(WitlyAccountIdentity)
    }
    
    var identity = Identity.loading
    var credits = WitlyCreditsState.loading
    /// Whether the deletion flow is available in this build; the row is hidden otherwise.
    var canDeleteAccount = false
}

enum WitlyAccountManagementScreenViewAction {
    case reload
    case logout
    case deleteAccount
}

enum WitlyAccountManagementScreenViewModelAction {
    case logout
    case deleteAccount
}

typealias WitlyAccountManagementScreenViewModelType = StateStoreViewModelV2<WitlyAccountManagementScreenViewState, WitlyAccountManagementScreenViewAction>

/// Loads the sign-up identity and credit balance. Deletion is delegated to the flow coordinator.
class WitlyAccountManagementScreenViewModel: WitlyAccountManagementScreenViewModelType {
    private let accountService: WitlyAccountServiceProtocol
    
    private let actionsSubject = PassthroughSubject<WitlyAccountManagementScreenViewModelAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountManagementScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(accountService: WitlyAccountServiceProtocol, canDeleteAccount: Bool = false) {
        self.accountService = accountService
        var initialState = WitlyAccountManagementScreenViewState()
        initialState.canDeleteAccount = canDeleteAccount
        super.init(initialViewState: initialState)
        Task { await load() }
    }
    
    override func process(viewAction: WitlyAccountManagementScreenViewAction) {
        switch viewAction {
        case .reload:
            Task { await load() }
        case .logout:
            actionsSubject.send(.logout)
        case .deleteAccount:
            guard state.canDeleteAccount else { return }
            actionsSubject.send(.deleteAccount)
        }
    }
    
    /// Exposed so tests can await the initial load.
    func load() async {
        state.identity = .loading
        state.credits = .loading
        
        async let identity = try? accountService.identity()
        async let credits = try? accountService.credits()
        
        if let identity = await identity {
            state.identity = .available(identity)
        } else {
            state.identity = .unavailable
        }
        state.credits = await credits ?? .unavailable
    }
}

enum WitlyAccountManagementScreenCoordinatorAction {
    case logout
    case deleteAccount
}

final class WitlyAccountManagementScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyAccountManagementScreenViewModel
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject = PassthroughSubject<WitlyAccountManagementScreenCoordinatorAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountManagementScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyAccountManagementScreenCoordinatorParameters) {
        viewModel = WitlyAccountManagementScreenViewModel(accountService: parameters.accountService,
                                                          canDeleteAccount: parameters.canDeleteAccount)
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .logout: self?.actionsSubject.send(.logout)
                case .deleteAccount: self?.actionsSubject.send(.deleteAccount)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyAccountManagementScreen(context: viewModel.context))
    }
}

struct WitlyAccountManagementScreenCoordinatorParameters {
    let accountService: WitlyAccountServiceProtocol
    var canDeleteAccount = false
}
