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
    
    convenience init(userSession: UserSessionProtocol, appLockService: AppLockServiceProtocol) {
        let clientProxy = userSession.clientProxy
        let service = WitlyContextService()
        let chatsOff = WitlyChatsOff(service: service, userID: clientProxy.userID, defaults: .standard)
        chatsOff.keepCurrent()
        self.init(lock: WitlyKnowsLock(appLockService: appLockService),
                  loader: WitlyKnowsLoader(service: service, directory: WitlyKnowsDirectory(clientProxy: clientProxy), chatsOff: chatsOff),
                  seen: WitlyKnowsSeen(clientProxy: clientProxy),
                  sources: WitlyAskSourceLoader(clientProxy: clientProxy, userSettings: userSession.userSettings))
    }
    
    /// Whether a chat's page has a line the user hasn't seen. This shows outside the lock, so it says nothing else.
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
    /// Shows a message on top of the page. Nil where these screens have to go for it, as in a sheet.
    private let onOpenMessage: ((WitlyContextSource) -> Void)?
    
    var onRulesSaved: () -> Void = { }
    
    /// Takes everything this opened off the screen.
    private var close: (() -> Void)?
    /// Whether something it opened is still there. It has to be kept until then.
    var hasScreens: Bool {
        close != nil
    }
    
    private var isOpening = false
    /// The page that a message was opened from, while the message may be on top of it.
    private weak var pageUnderMessage: CoordinatorProtocol?
    private var cancellables = Set<AnyCancellable>()
    
    private var lock: WitlyKnowsLock {
        knows.lock
    }
    
    init(navigationStackCoordinator: NavigationStackCoordinator, knows: WitlyKnows, mediaProvider: MediaProviderProtocol?,
         onOpenMessage: ((WitlyContextSource) -> Void)? = nil) {
        self.navigationStackCoordinator = navigationStackCoordinator
        self.knows = knows
        self.mediaProvider = mediaProvider
        self.onOpenMessage = onOpenMessage
        
        knows.lock.events
            .sink { [weak self] event in
                guard case .closeScreens = event, let self else { return }
                // The message isn't behind the lock, so it stays. The page under it asks on the way back.
                guard !isMessageOnTop else { return }
                close?()
            }
            .store(in: &cancellables)
    }
    
    /// Pushes a screen. It is covered, and loads nothing, until the user has proved it's them. If they cancel the iPhone's question
    /// it stays covered, with a button that asks again. If they cancel the PIN it goes again.
    func open(_ destination: WitlyKnowsDestination) {
        guard !isOpening else { return }
        let previous = navigationStackCoordinator.stackCoordinators.last ?? navigationStackCoordinator.rootCoordinator
        close = { [weak self, weak previous] in
            guard let previous else { return }
            self?.navigationStackCoordinator.pop(to: previous)
        }
        navigationStackCoordinator.push(coordinator(for: destination)) { [weak self] in
            self?.close = nil
        }
        guard !lock.isOpen else { return }
        lock.startOver()
        isOpening = true
        Task {
            defer { isOpening = false }
            if await !canStay() {
                close?()
            }
        }
    }
    
    /// Fills a navigation stack of its own, as in a sheet. It is covered until the user has proved it's them.
    func start(with destination: WitlyKnowsDestination, onClose: @escaping () -> Void) {
        close = onClose
        navigationStackCoordinator.setRootCoordinator(coordinator(for: destination, onClose: onClose))
        guard !lock.isOpen else { return }
        lock.startOver()
        Task {
            if await !canStay() {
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
        // The page, with the box for the user's own words.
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
            let onOpenTopic: (WitlyKnowsTopic.Kind) -> Void = { [weak self] kind in
                guard let self else { return }
                let view = WitlyKnowsTopicScreen(model: model, kind: kind, lock: lock, mediaProvider: mediaProvider, sources: knows.sources,
                                                 onOpen: onOpen, onOpenMessage: { [weak knows] in knows?.openMessage($0) })
                navigationStackCoordinator.push(WitlyKnowsScreenCoordinator(view: view))
            }
            let onOpenEverything = { [weak self] in
                guard let self else { return }
                navigationStackCoordinator.push(WitlyKnowsScreenCoordinator(view: WitlyKnowsTopicsScreen(model: model, lock: lock, onOpen: onOpenTopic)))
            }
            // The page says itself that they are saved.
            let onOpenRules = { [weak self] in
                guard let self else { return }
                navigationStackCoordinator.push(rulesCoordinator { rules in Task { await model.rulesSaved(rules) } })
            }
            return WitlyKnowsScreenCoordinator(view: WitlyKnowsCardScreen(model: model, lock: lock, mediaProvider: mediaProvider,
                                                                          onOpenEverything: onOpenEverything, onOpenTopic: onOpenTopic,
                                                                          onOpenRules: onOpenRules, onClose: onClose))
        case .trace(let subject):
            let model = WitlyKnowsTraceModel(subject: subject, loader: knows.loader)
            // The page loads again by itself once they are saved.
            let onOpenRules = { [weak self] in
                guard let self else { return }
                navigationStackCoordinator.push(rulesCoordinator { _ in })
            }
            return WitlyKnowsScreenCoordinator(view: WitlyKnowsTraceScreen(model: model, lock: lock, mediaProvider: mediaProvider, sources: knows.sources,
                                                                           onOpen: onOpen, onDescribe: { onDescribe(.chat(roomID: subject.roomID)) },
                                                                           onOpenRules: onOpenRules,
                                                                           onOpenMessage: { [weak self] in self?.openMessage($0) },
                                                                           onShown: { [weak self] in await self?.returnedFromMessage(roomID: subject.roomID) },
                                                                           onClose: onClose))
        case .rules:
            return rulesCoordinator { [onRulesSaved] _ in onRulesSaved() }
        }
    }
    
    private func rulesCoordinator(onSaved: @escaping (String) -> Void) -> CoordinatorProtocol {
        WitlyKnowsScreenCoordinator(view: WitlyRulesScreen(model: .init(loader: knows.loader), lock: lock, onSaved: onSaved))
    }
    
    // MARK: A message on top of a page
    
    private var topCoordinator: CoordinatorProtocol? {
        navigationStackCoordinator.stackCoordinators.last ?? navigationStackCoordinator.rootCoordinator
    }
    
    private var isMessageOnTop: Bool {
        // One of these screens on top means that no message came, or that the user went on from it.
        guard let pageUnderMessage, !(topCoordinator is WitlyKnowsScreenCoordinator) else { return false }
        return topCoordinator !== pageUnderMessage && navigationStackCoordinator.stackCoordinators.contains { $0 === pageUnderMessage }
    }
    
    func openMessage(_ source: WitlyContextSource) { // Not private, for the tests.
        guard let onOpenMessage else { return knows.openMessage(source) }
        pageUnderMessage = topCoordinator
        onOpenMessage(source)
    }
    
    /// Back from the message. If the lock has closed meanwhile, the user is asked again before the page shows anything.
    func returnedFromMessage(roomID: String) async { // Not private, for the tests.
        guard pageUnderMessage != nil else { return }
        // A page appears as soon as a finger starts to swipe back, and the message can still win. Then this is cancelled.
        while isMessageOnTop {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
        }
        guard pageUnderMessage != nil else { return }
        pageUnderMessage = nil
        // Witly was switched off in the chat, so there are no replies to explain.
        guard !knows.loader.chatsOff.isOff(roomID) else {
            close?()
            return
        }
        guard !lock.isOpen, !isOpening else { return }
        lock.startOver()
        isOpening = true
        // Not a part of this task, as the check can take the page off the screen for a moment.
        Task {
            defer { isOpening = false }
            if await !canStay() {
                close?()
            }
        }
    }
    
    // MARK: The lock
    
    /// Asks the user to prove it's them. Whether the screen can stay: open, or covered with "Unlock".
    private func canStay() async -> Bool {
        switch await lock.check() {
        case .passed, .refused: true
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
