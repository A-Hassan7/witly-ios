//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyPlatformsCoordinatorAction {
    case connect(WitlyPlatform, reusingExistingBridge: Bool)
    case retrySetup(WitlyPlatform)
    case showDetail(WitlyPlatform)
    case closeDetail
}

final class WitlyPlatformsCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyPlatformsViewModelProtocol
    private let onClose: (() -> Void)?
    
    var context: WitlyPlatformsViewModelType.Context {
        viewModel.context
    }
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyPlatformsCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPlatformsCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// - Parameter onClose: set where the page is a sheet of its own, which then has a close button.
    init(service: any WitlyPlatformsService, onClose: (() -> Void)? = nil) {
        self.onClose = onClose
        viewModel = WitlyPlatformsViewModel(service: service, recentConnections: .shared)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            switch action {
            case .connect(let platform, let reusingExistingBridge):
                self?.actionsSubject.send(.connect(platform, reusingExistingBridge: reusingExistingBridge))
            case .retrySetup(let platform):
                self?.actionsSubject.send(.retrySetup(platform))
            case .showDetail(let platform):
                self?.actionsSubject.send(.showDetail(platform))
            case .closeDetail:
                self?.actionsSubject.send(.closeDetail)
            }
        }
        .store(in: &cancellables)
    }
    
    func stop() {
        NotificationCenter.default.post(name: .witlyConnectedAppsClosed, object: nil)
    }
    
    func toPresentable() -> AnyView {
        let context = viewModel.context
        // Reloads on every appearance, so returning from a connect login shows the new status.
        return AnyView(WitlyPlatformsScreen(context: context, onClose: onClose)
            .task { context.send(viewAction: .refresh) })
    }
}

/// One connected app's page. It shares the list's view model, so status and removal stay in step.
private final class WitlyPlatformDetailCoordinator: CoordinatorProtocol {
    private let platform: WitlyPlatform
    private let context: WitlyPlatformsViewModelType.Context
    
    init(platform: WitlyPlatform, context: WitlyPlatformsViewModelType.Context) {
        self.platform = platform
        self.context = context
    }
    
    func toPresentable() -> AnyView {
        let context = context
        return AnyView(WitlyPlatformDetailScreen(platform: platform, context: context)
            .task {
                context.send(viewAction: .refresh)
                context.send(viewAction: .loadAccounts)
            })
    }
}

/// A step of Connected apps that something else can open at once, with the list below it.
enum WitlyConnectedAppsStep: Equatable {
    case reconnect(WitlyPlatform)
    /// Only for an app that `retryableSetupPlatforms()` has.
    case retrySetup(WitlyPlatform)
}

/// Connected apps, from Settings or as a sheet over the inbox: shows the platforms list and, for Connect/Reconnect, the existing onboarding
/// Connect step for just that platform. Reconnecting reuses the existing bridge (status reads only);
/// only a platform with no bridge goes through the idempotent provisioning `POST`.
final class WitlyPlatformsFlowCoordinator {
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let witlySession: WitlySession
    private let matrixDeviceID: String?
    private let diagnostics: WitlyDiagnosticsReporter
    private let service: any WitlyPlatformsService
    /// Closes the whole sheet, where there is one.
    private var onClose: (() -> Void)?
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
        navigationStackCoordinator.push(makeListCoordinator())
    }
    
    /// Fills a navigation stack of its own, in a sheet that `onClose` closes.
    func startAsRoot(opening step: WitlyConnectedAppsStep? = nil, onClose: @escaping () -> Void) {
        self.onClose = onClose
        navigationStackCoordinator.setRootCoordinator(makeListCoordinator())
        switch step {
        case .reconnect(let platform): presentConnect(platform, mode: .existingBridge)
        case .retrySetup(let platform): presentConnect(platform, mode: .retrySetup)
        case nil: break
        }
    }
    
    // MARK: - Private
    
    private func makeListCoordinator() -> WitlyPlatformsCoordinator {
        let coordinator = WitlyPlatformsCoordinator(service: service, onClose: onClose)
        coordinator.actionsPublisher
            .sink { [weak self, weak coordinator] action in
                switch action {
                case .connect(let platform, let reusingExistingBridge):
                    self?.presentConnect(platform, mode: reusingExistingBridge ? .existingBridge : .newBridge)
                case .retrySetup(let platform):
                    self?.presentConnect(platform, mode: .retrySetup)
                case .showDetail(let platform):
                    guard let context = coordinator?.context else { return }
                    self?.navigationStackCoordinator.push(WitlyPlatformDetailCoordinator(platform: platform, context: context)) {
                        context.send(viewAction: .detailClosed)
                    }
                case .closeDetail:
                    self?.navigationStackCoordinator.pop()
                }
            }
            .store(in: &cancellables)
        return coordinator
    }
    
    private enum ConnectMode {
        case newBridge, existingBridge, retrySetup
    }
    
    private func presentConnect(_ platform: WitlyPlatform, mode: ConnectMode) {
        guard WitlyPlatform.connectable(isSlackLoginEnabled: WitlyConfig.isSlackLoginEnabled).contains(platform) else { return }
        var prepareBridge: (@Sendable () async throws -> Void)?
        var prepareInstagramBridge: (@Sendable () async throws -> Void)?
        var prepareSlackBridge: (@Sendable () async throws -> Void)?
        
        let controller = WitlyBridgeConnectController(api: AGChatAPIClient(session: witlySession, matrixDeviceID: matrixDeviceID))
        switch mode {
        case .newBridge:
            break
        case .retrySetup:
            prepareBridge = { try await controller.redeployNeverLinkedBridge(service: .whatsapp) }
            prepareInstagramBridge = { try await controller.redeployNeverLinkedBridge(service: .instagram) }
        case .existingBridge:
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
            .sink { [weak self] action in self?.connectEnded(action) }
            .store(in: &cancellables)
        
        navigationStackCoordinator.push(connectCoordinator)
    }
    
    /// "Take me to my chats" leads to the inbox where this is a sheet over it, and back to the list in Settings.
    func connectEnded(_ action: WitlyOnboardingConnectCoordinatorAction) {
        if action == .connected, let onClose {
            onClose()
        } else {
            navigationStackCoordinator.pop()
        }
    }
}
