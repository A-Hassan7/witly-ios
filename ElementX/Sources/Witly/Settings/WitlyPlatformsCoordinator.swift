//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyPlatformsCoordinatorAction {
    case connect(WitlyPlatform, reusingExistingBridge: Bool)
}

final class WitlyPlatformsCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyPlatformsViewModelProtocol
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyPlatformsCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPlatformsCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(service: any WitlyPlatformsService) {
        viewModel = WitlyPlatformsViewModel(service: service)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            switch action {
            case .connect(let platform, let reusingExistingBridge):
                self?.actionsSubject.send(.connect(platform, reusingExistingBridge: reusingExistingBridge))
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        let context = viewModel.context
        // Reloads on every appearance, so returning from a connect login shows the new status.
        return AnyView(WitlyPlatformsScreen(context: context)
            .task { context.send(viewAction: .refresh) })
    }
}

/// Settings → Connected: pushes the platforms list and, for Connect/Reconnect, the existing onboarding
/// Connect step for just that platform. Reconnecting reuses the existing bridge (status reads only);
/// only a platform with no bridge goes through the idempotent provisioning `POST`.
final class WitlyPlatformsFlowCoordinator {
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let witlySession: WitlySession
    private let matrixDeviceID: String?
    private let diagnostics: WitlyDiagnosticsReporter
    private let service: any WitlyPlatformsService
    private var cancellables = Set<AnyCancellable>()
    
    init(navigationStackCoordinator: NavigationStackCoordinator,
         witlySession: WitlySession,
         matrixDeviceID: String?,
         diagnostics: WitlyDiagnosticsReporter,
         service: (any WitlyPlatformsService)? = nil) {
        self.navigationStackCoordinator = navigationStackCoordinator
        self.witlySession = witlySession
        self.matrixDeviceID = matrixDeviceID
        self.diagnostics = diagnostics
        self.service = service ?? AGChatAPIClient(session: witlySession, matrixDeviceID: matrixDeviceID)
    }
    
    func start() {
        let coordinator = WitlyPlatformsCoordinator(service: service)
        coordinator.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .connect(let platform, let reusingExistingBridge):
                    self?.presentConnect(platform, reusingExistingBridge: reusingExistingBridge)
                }
            }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(coordinator)
    }
    
    private func presentConnect(_ platform: WitlyPlatform, reusingExistingBridge: Bool) {
        guard WitlyPlatform.connectable(isSlackLoginEnabled: WitlyConfig.isSlackLoginEnabled).contains(platform) else { return }
        var prepareBridge: (@Sendable () async throws -> Void)?
        var prepareInstagramBridge: (@Sendable () async throws -> Void)?
        var prepareSlackBridge: (@Sendable () async throws -> Void)?
        
        if reusingExistingBridge {
            let controller = WitlyBridgeConnectController(api: AGChatAPIClient(session: witlySession, matrixDeviceID: matrixDeviceID))
            prepareBridge = { try await controller.awaitExistingBridgeReady(service: .whatsapp) }
            prepareInstagramBridge = { try await controller.awaitExistingBridgeReady(service: .instagram) }
            prepareSlackBridge = { try await controller.awaitExistingBridgeReady(service: .slack) }
        }
        
        let connectCoordinator = WitlyOnboardingConnectCoordinator(parameters: .init(witlySession: witlySession,
                                                                                     matrixDeviceID: matrixDeviceID,
                                                                                     prepareBridge: prepareBridge,
                                                                                     prepareInstagramBridge: prepareInstagramBridge,
                                                                                     prepareSlackBridge: prepareSlackBridge,
                                                                                     diagnostics: diagnostics,
                                                                                     initialPlatform: platform.connectPlatform))
        connectCoordinator.actionsPublisher
            .sink { [weak self] _ in self?.navigationStackCoordinator.pop() }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(connectCoordinator)
    }
}
