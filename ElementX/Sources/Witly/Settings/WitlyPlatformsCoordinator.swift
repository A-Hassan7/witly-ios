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
    let onReport: (() -> Void)?
    private let userIndicatorController: UserIndicatorControllerProtocol?
    
    var context: WitlyPlatformsViewModelType.Context {
        viewModel.context
    }
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyPlatformsCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPlatformsCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// - Parameters:
    ///   - appsWithChats: `witlyAppsWithChats` of the client.
    ///   - onReport: opens "Report a problem", where the app has that.
    ///   - onClose: set where the page is a sheet of its own, which then has a close button.
    init(service: any WitlyPlatformsService, appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never>,
         userIndicatorController: UserIndicatorControllerProtocol? = nil, onReport: (() -> Void)? = nil, onClose: (() -> Void)? = nil) {
        self.onClose = onClose
        self.onReport = onReport
        self.userIndicatorController = userIndicatorController
        viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: appsWithChats, recentConnections: .shared)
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
        let page = WitlyRedesign.showsBoard
            ? AnyView(WitlyAppsScreen(context: context, onClose: onClose, onReport: onReport,
                                      onCheckAgain: { [weak self] in Task { await self?.checkAgain() } },
                                      onOpen: { context.send(viewAction: .openPage($0)) }))
            : AnyView(WitlyPlatformsScreen(context: context, onClose: onClose))
        // Reloads on every appearance, so returning from a connect login shows the new status.
        return AnyView(page.task { context.send(viewAction: .refresh) })
    }
    
    /// Says that it has checked only if it has: without an answer the rows say so.
    private func checkAgain() async {
        await viewModel.refresh(isQuiet: false)
        guard context.viewState.rows.allSatisfy({ $0.status != .unknown && $0.status != .checking }) else { return }
        userIndicatorController?.submitIndicator(.init(title: UntranslatedL10n.screenWitlyPlatformsChecked))
    }
}

/// One app's page. It shares the list's view model, so status and removal stay in step.
final class WitlyPlatformDetailCoordinator: CoordinatorProtocol {
    private let platform: WitlyPlatform
    private let context: WitlyPlatformsViewModelType.Context
    let onReport: (() -> Void)?
    
    init(platform: WitlyPlatform, context: WitlyPlatformsViewModelType.Context, onReport: (() -> Void)?) {
        self.platform = platform
        self.context = context
        self.onReport = onReport
    }
    
    func toPresentable() -> AnyView {
        let context = context
        let page = WitlyRedesign.showsBoard
            ? AnyView(WitlyAppScreen(platform: platform, context: context, onReport: onReport))
            : AnyView(WitlyPlatformDetailScreen(platform: platform, context: context))
        return AnyView(page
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
    private let appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never>
    private let diagnostics: WitlyDiagnosticsReporter
    private let service: any WitlyPlatformsService
    private let prepareApp: (@Sendable () async throws -> Void)?
    private let startAppsEarly: (@Sendable () async throws -> Void)?
    /// Asked before any sign-in to an app, see `WitlyRecoverySetup.waitInConnectedApps(of:)`.
    private let waitForRecovery: (() async -> Bool)?
    /// Closes the whole sheet, where there is one.
    private var onClose: (() -> Void)?
    /// Opens "Report a problem", where the app has that. Only the redesign shows it: on the page of an app, and in the list for an app
    /// whose setup must not be started again.
    var onReport: (() -> Void)?
    /// Shows "Checked just now", which only the redesign has.
    var userIndicatorController: UserIndicatorControllerProtocol?
    private weak var detailCoordinator: WitlyPlatformDetailCoordinator?
    /// Whether the list that `start()` opened is still on the stack. Then the flow has to be kept, as the list needs it for its rows.
    private(set) var hasScreens = false
    private var isConnectOpen = false
    private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - appsWithChats: `witlyAppsWithChats` of the client.
    ///   - service: in the place of the server, for tests. Then nothing is sent when the list opens either, unless `startAppsEarly` is set.
    ///   - prepareApp: in the place of the server, for tests.
    ///   - startAppsEarly: sent once when the list opens, in place of `AGChatAPIClient.prepareBridges()`. Nobody waits for it.
    init(navigationStackCoordinator: NavigationStackCoordinator,
         witlySession: WitlySession,
         matrixDeviceID: String?,
         appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never>,
         diagnostics: WitlyDiagnosticsReporter,
         waitForRecovery: (() async -> Bool)? = nil,
         service: (any WitlyPlatformsService)? = nil,
         prepareApp: (@Sendable () async throws -> Void)? = nil,
         startAppsEarly: (@Sendable () async throws -> Void)? = nil) {
        self.waitForRecovery = waitForRecovery
        self.prepareApp = prepareApp
        self.navigationStackCoordinator = navigationStackCoordinator
        self.witlySession = witlySession
        self.matrixDeviceID = matrixDeviceID
        self.appsWithChats = appsWithChats
        self.diagnostics = diagnostics
        if let service {
            self.service = service
            self.startAppsEarly = startAppsEarly
        } else {
            let apiClient = AGChatAPIClient(session: witlySession, matrixDeviceID: matrixDeviceID)
            self.service = apiClient
            self.startAppsEarly = startAppsEarly ?? { try await apiClient.prepareBridges() }
        }
    }
    
    func start(opening step: WitlyConnectedAppsStep? = nil) {
        hasScreens = true
        navigationStackCoordinator.push(makeListCoordinator()) { [weak self] in
            self?.hasScreens = false
        }
        tellServer()
        open(step)
    }
    
    /// Fills a navigation stack of its own, in a sheet that `onClose` closes.
    func startAsRoot(opening step: WitlyConnectedAppsStep? = nil, onClose: @escaping () -> Void) {
        self.onClose = onClose
        navigationStackCoordinator.setRootCoordinator(makeListCoordinator())
        tellServer()
        open(step)
    }
    
    // MARK: - Private
    
    private func tellServer() {
        guard let startAppsEarly else { return }
        Task { try? await startAppsEarly() }
    }
    
    private func open(_ step: WitlyConnectedAppsStep?) {
        switch step {
        case .reconnect(let platform): presentConnect(platform, mode: .existingBridge)
        case .retrySetup(let platform): presentConnect(platform, mode: .retrySetup)
        case nil: break
        }
    }
    
    private func makeListCoordinator() -> WitlyPlatformsCoordinator {
        let coordinator = WitlyPlatformsCoordinator(service: service, appsWithChats: appsWithChats, userIndicatorController: userIndicatorController,
                                                    onReport: reportAction, onClose: onClose)
        coordinator.actionsPublisher
            .sink { [weak self, weak coordinator] action in
                switch action {
                case .connect(let platform, let reusingExistingBridge):
                    self?.presentConnect(platform, mode: reusingExistingBridge ? .existingBridge : .newBridge)
                case .retrySetup(let platform):
                    self?.presentConnect(platform, mode: .retrySetup)
                case .showDetail(let platform):
                    guard let self, let context = coordinator?.context else { return }
                    let detailCoordinator = WitlyPlatformDetailCoordinator(platform: platform, context: context, onReport: reportAction)
                    self.detailCoordinator = detailCoordinator
                    navigationStackCoordinator.push(detailCoordinator) {
                        context.send(viewAction: .detailClosed)
                    }
                case .closeDetail:
                    // Never what lies on top of it, such as a report that the user is writing.
                    guard let self, let detailCoordinator, navigationStackCoordinator.stackCoordinators.last === detailCoordinator else { return }
                    navigationStackCoordinator.pop()
                }
            }
            .store(in: &cancellables)
        return coordinator
    }
    
    /// Opens the report once, also after a fast double tap: only while one of the pages here is on top.
    private var reportAction: (() -> Void)? {
        guard let onReport else { return nil }
        return { [weak navigationStackCoordinator] in
            // In a sheet the list is the root.
            guard let top = navigationStackCoordinator?.stackCoordinators.last ?? navigationStackCoordinator?.rootCoordinator,
                  top is WitlyPlatformsCoordinator || top is WitlyPlatformDetailCoordinator else { return }
            onReport()
        }
    }
    
    private enum ConnectMode {
        case newBridge, existingBridge, retrySetup
    }
    
    private func presentConnect(_ platform: WitlyPlatform, mode: ConnectMode) {
        // A second quick tap, also on another app. It would start a sign-in beside the first one.
        guard !isConnectOpen, WitlyPlatform.connectable(isSlackLoginEnabled: WitlyConfig.isSlackLoginEnabled).contains(platform) else { return }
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
        if let prepareApp {
            (prepareBridge, prepareInstagramBridge, prepareSlackBridge) = (prepareApp, prepareApp, prepareApp)
        }
        
        let connectCoordinator = WitlyOnboardingConnectCoordinator(parameters: .init(witlySession: witlySession,
                                                                                     matrixDeviceID: matrixDeviceID,
                                                                                     prepareBridge: prepareBridge,
                                                                                     prepareInstagramBridge: prepareInstagramBridge,
                                                                                     prepareSlackBridge: prepareSlackBridge,
                                                                                     waitForRecovery: waitForRecovery,
                                                                                     diagnostics: diagnostics,
                                                                                     initialPlatform: platform.connectPlatform))
        connectCoordinator.actionsPublisher
            .sink { [weak self] action in
                // The app is known here, so there is no picker.
                if case .chose = action { return }
                self?.connectEnded(action)
            }
            .store(in: &cancellables)
        
        isConnectOpen = true
        navigationStackCoordinator.push(connectCoordinator) { [weak self] in
            self?.isConnectOpen = false
        }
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
