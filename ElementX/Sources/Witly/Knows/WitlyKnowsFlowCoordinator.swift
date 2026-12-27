//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What Witly knows, for the signed-in session. `WitlyAssistant` owns it, so every part of the app can reach it.
///
/// To open a screen from a navigation stack use `WitlyKnowsFlowCoordinator.open(_:)`, from anywhere else
/// `WitlyAssistant.openKnows(_:)`. Both ask for the lock first.
final class WitlyKnows {
    let lock: WitlyKnowsLock
    let loader: WitlyKnowsLoader
    let seen: WitlyKnowsSeen
    /// Reads the messages behind Witly's lines.
    let sources: WitlyAskSourceLoaderProtocol?
    /// Leaves these screens for a message. `WitlyAssistant` sets it.
    var openMessage: (WitlyContextSource) -> Void = { _ in }
    
    init(lock: WitlyKnowsLock, loader: WitlyKnowsLoader, seen: WitlyKnowsSeen = .init(), sources: WitlyAskSourceLoaderProtocol? = nil) {
        self.lock = lock
        self.loader = loader
        self.seen = seen
        self.sources = sources
        lock.onClose = { [weak loader] in loader?.forget() }
    }
    
    convenience init(clientProxy: ClientProxyProtocol, appLockService: AppLockServiceProtocol) {
        self.init(lock: WitlyKnowsLock(appLockService: appLockService),
                  loader: WitlyKnowsLoader(service: WitlyContextService(), directory: WitlyKnowsDirectory(clientProxy: clientProxy)),
                  seen: WitlyKnowsSeen(clientProxy: clientProxy),
                  sources: WitlyAskSourceLoader(clientProxy: clientProxy))
    }
    
    /// Whether a chat's card has a line the user hasn't seen. This shows outside the lock, so it says nothing else.
    func hasNews(in roomID: String) async -> Bool {
        guard let newest = try? await loader.newestDate(in: roomID) else { return false }
        return await newest > seen.date(for: .chat(roomID: roomID)) ?? .distantPast
    }
}

/// Opens the screens of What Witly knows behind the lock, and closes them when the lock says so.
final class WitlyKnowsFlowCoordinator {
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let knows: WitlyKnows
    private let mediaProvider: MediaProviderProtocol?
    
    /// Takes everything this opened off the screen.
    private var close: (() -> Void)?
    private var isOpening = false
    private var cancellables = Set<AnyCancellable>()
    
    private var lock: WitlyKnowsLock {
        knows.lock
    }
    
    init(navigationStackCoordinator: NavigationStackCoordinator, knows: WitlyKnows, mediaProvider: MediaProviderProtocol?) {
        self.navigationStackCoordinator = navigationStackCoordinator
        self.knows = knows
        self.mediaProvider = mediaProvider
        
        knows.lock.events
            .sink { [weak self] event in
                guard case .closeScreens = event else { return }
                self?.close?()
            }
            .store(in: &cancellables)
    }
    
    /// Pushes a screen once the user has proved it's them. Otherwise nothing changes.
    func open(_ destination: WitlyKnowsDestination) {
        guard !isOpening else { return }
        isOpening = true
        Task {
            defer { isOpening = false }
            guard await unlock() else { return }
            let previous = navigationStackCoordinator.stackCoordinators.last ?? navigationStackCoordinator.rootCoordinator
            close = { [weak self, weak previous] in
                guard let previous else { return }
                self?.navigationStackCoordinator.pop(to: previous)
            }
            navigationStackCoordinator.push(coordinator(for: destination)) { [weak self] in
                self?.close = nil
            }
        }
    }
    
    /// Fills a navigation stack of its own, as in a sheet. It is covered until the user has proved it's them.
    func start(with destination: WitlyKnowsDestination, onClose: @escaping () -> Void) {
        close = onClose
        navigationStackCoordinator.setRootCoordinator(coordinator(for: destination, onClose: onClose))
        guard !lock.isOpen else { return }
        Task {
            if await !unlock() {
                onClose()
            }
        }
    }
    
    // MARK: - Private
    
    private func coordinator(for destination: WitlyKnowsDestination, isDescribing: Bool = false, onClose: (() -> Void)? = nil) -> CoordinatorProtocol {
        let onOpen: (WitlyKnowsSubject) -> Void = { [weak self] subject in
            guard let self else { return }
            navigationStackCoordinator.push(coordinator(for: .card(subject)))
        }
        // The card, with the box for the user's own words.
        let onDescribe: (WitlyKnowsSubject) -> Void = { [weak self] subject in
            guard let self else { return }
            navigationStackCoordinator.push(coordinator(for: .card(subject), isDescribing: true))
        }
        switch destination {
        case .list:
            let model = WitlyKnowsListModel(loader: knows.loader)
            return WitlyKnowsScreenCoordinator(view: WitlyKnowsListScreen(model: model, lock: lock, mediaProvider: mediaProvider,
                                                                          onOpen: onOpen, onDescribe: { onDescribe(.you) }, onClose: onClose))
        case .card(let subject):
            let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader, seen: knows.seen, isDescribing: isDescribing)
            return WitlyKnowsScreenCoordinator(view: WitlyKnowsCardScreen(model: model, lock: lock, mediaProvider: mediaProvider,
                                                                          sources: knows.sources, onOpen: onOpen,
                                                                          onOpenMessage: { [weak knows] in knows?.openMessage($0) }, onClose: onClose))
        case .trace(let subject):
            let model = WitlyKnowsTraceModel(subject: subject, loader: knows.loader)
            return WitlyKnowsScreenCoordinator(view: WitlyKnowsTraceScreen(model: model, lock: lock, mediaProvider: mediaProvider,
                                                                           onOpen: onOpen, onDescribe: { onDescribe(.chat(roomID: subject.roomID)) }, onClose: onClose))
        }
    }
    
    private func unlock() async -> Bool {
        switch await lock.check() {
        case .passed: true
        case .refused: false
        case .needsPIN: await enterPIN()
        case .needsSetup: await setPIN()
        }
    }
    
    /// `AppLockScreen` only calls `AppLockService.unlock`, which does nothing else while the app is unlocked.
    private func enterPIN() async -> Bool {
        let isVerified = await answer { finish in
            let coordinator = AppLockScreenCoordinator(parameters: .init(appLockService: lock.appLockService, mode: .verifyDeviceOwner))
            coordinator.actions
                .sink { [weak self] action in
                    switch action {
                    case .appUnlocked:
                        finish(true)
                    case .cancelVerifyDeviceOwner:
                        self?.lock.events.send(.refused)
                        finish(false)
                    case .forceLogout:
                        self?.lock.events.send(.forgotPIN)
                        finish(false)
                    }
                }
                .store(in: &cancellables)
            
            let stackCoordinator = NavigationStackCoordinator()
            stackCoordinator.setRootCoordinator(coordinator)
            navigationStackCoordinator.setFullScreenCoverCoordinator(stackCoordinator) { finish(false) }
        }
        navigationStackCoordinator.setFullScreenCoverCoordinator(nil)
        if isVerified {
            lock.open()
        }
        return isVerified
    }
    
    private func setPIN() async -> Bool {
        let isSet = await answer { finish in
            let stackCoordinator = NavigationStackCoordinator()
            let onSet = { [weak self, weak stackCoordinator] in
                guard let self else { return }
                let coordinator = AppLockSetupPINScreenCoordinator(parameters: .init(initialMode: .create, isMandatory: false,
                                                                                     appLockService: lock.appLockService))
                coordinator.actions
                    .sink { action in
                        if case .complete = action {
                            finish(true)
                        } else {
                            finish(false)
                        }
                    }
                    .store(in: &cancellables)
                stackCoordinator?.setRootCoordinator(coordinator)
            }
            stackCoordinator.setRootCoordinator(WitlyKnowsScreenCoordinator(view: WitlyKnowsSetPINScreen(onSet: onSet) { finish(false) }))
            navigationStackCoordinator.setSheetCoordinator(stackCoordinator) { finish(false) }
        }
        navigationStackCoordinator.setSheetCoordinator(nil)
        if isSet {
            lock.open()
        }
        return isSet
    }
    
    /// Waits for the first answer. Later ones, such as the screen going away because of the first, don't count.
    private func answer(_ ask: (@escaping (Bool) -> Void) -> Void) async -> Bool {
        await withCheckedContinuation { continuation in
            var pending: CheckedContinuation<Bool, Never>? = continuation
            ask { answer in
                pending?.resume(returning: answer)
                pending = nil
            }
        }
    }
}

private final class WitlyKnowsScreenCoordinator: CoordinatorProtocol {
    private let view: AnyView
    
    init(view: some View) {
        self.view = AnyView(view)
    }
    
    func toPresentable() -> AnyView {
        view
    }
}
