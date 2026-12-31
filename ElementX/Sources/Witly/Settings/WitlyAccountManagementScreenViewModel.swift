//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

struct WitlyAccountManagementScreenViewState: BindableState {
    var credits = WitlyCreditsState.loading
    /// Whether the deletion flow is available in this build; the row is hidden otherwise.
    var canDeleteAccount = false
    /// Log out was tapped, and its question isn't there yet.
    var isCheckingLogout = false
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

/// Loads the credit balance. Logout and deletion are delegated to the flow coordinator.
class WitlyAccountManagementScreenViewModel: WitlyAccountManagementScreenViewModelType {
    private let accountService: WitlyAccountServiceProtocol
    
    private let actionsSubject = PassthroughSubject<WitlyAccountManagementScreenViewModelAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountManagementScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(accountService: WitlyAccountServiceProtocol, canDeleteAccount: Bool = false,
         isCheckingLogout: CurrentValuePublisher<Bool, Never> = .init(false)) {
        self.accountService = accountService
        var initialState = WitlyAccountManagementScreenViewState()
        initialState.canDeleteAccount = canDeleteAccount
        super.init(initialViewState: initialState)
        isCheckingLogout
            .weakAssign(to: \.state.isCheckingLogout, on: self)
            .store(in: &cancellables)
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
        state.credits = .loading
        state.credits = await (try? accountService.credits()) ?? .unavailable
    }
}

enum WitlyAccountManagementScreenCoordinatorAction {
    case logout
    case deleteAccount
}

final class WitlyAccountManagementScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyAccountManagementScreenViewModel
    private var cancellables = Set<AnyCancellable>()
    /// The redesign's page over the same view model, once it is on.
    var redesignedPage: ((WitlyAccountManagementScreenViewModel.Context) -> AnyView)?
    
    private let actionsSubject = PassthroughSubject<WitlyAccountManagementScreenCoordinatorAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountManagementScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyAccountManagementScreenCoordinatorParameters) {
        viewModel = WitlyAccountManagementScreenViewModel(accountService: parameters.accountService,
                                                          canDeleteAccount: parameters.canDeleteAccount,
                                                          isCheckingLogout: parameters.isCheckingLogout)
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
        redesignedPage?(viewModel.context) ?? AnyView(WitlyAccountManagementScreen(context: viewModel.context))
    }
}

struct WitlyAccountManagementScreenCoordinatorParameters {
    let accountService: WitlyAccountServiceProtocol
    var canDeleteAccount = false
    var isCheckingLogout = CurrentValuePublisher<Bool, Never>(false)
}
