//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// "Start fresh" over everything else: opens its pages, leads back to a start that was interrupted, and keeps the pages there until they end.
final class WitlyStartFreshFlow {
    /// "Finish" on the page Recovery code, which is far from here.
    struct Request {
        let userID: String
        /// Nil once the pages are open, or nothing is left to finish.
        let onAnswer: (WitlyStartFreshModel.Problem?) -> Void
    }
    
    static let requests = PassthroughSubject<Request, Never>()
    
    private let startFresh: WitlyStartingFresh?
    private let userID: String
    private let tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
    private let firstPages: NavigationStackCoordinator
    private let retryDelay: Duration
    private let defaults: UserDefaults
    private let notice: WitlyWayBackNotice
    private let makeModel: (WitlyStartingFresh, @escaping (WitlyStartFreshModel.End) -> Void) -> WitlyStartFreshModel
    private let makeRoom: () async -> Bool
    private let onEnd: (WitlyStartFreshModel.End) -> Void
    
    private var cover: NavigationStackCoordinator?
    private weak var model: WitlyStartFreshModel?
    private var isPhoneConfirmed = false
    /// The first pages after a sign-in were done behind these, so they close together.
    private var endsFirstPages = false
    private(set) var looking: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - startFresh: nil where there is no real account, as in most tests.
    ///   - firstPages: those after a sign-in. Where they show, the pages open over them.
    ///   - phoneConfirmed: whether this phone is confirmed. Before a start that closes the pages.
    ///   - makeRoom: closes what is open, and waits until it is gone. False when something has to stay.
    init(startFresh: WitlyStartingFresh?, userID: String, tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>, firstPages: NavigationStackCoordinator,
         phoneConfirmed: AnyPublisher<Bool, Never>, retryDelay: Duration = .seconds(3), defaults: UserDefaults = .standard, notice: WitlyWayBackNotice = .shared,
         makeModel: @escaping (WitlyStartingFresh, @escaping (WitlyStartFreshModel.End) -> Void) -> WitlyStartFreshModel,
         makeRoom: @escaping () async -> Bool, onEnd: @escaping (WitlyStartFreshModel.End) -> Void) {
        self.startFresh = startFresh
        self.userID = userID
        self.tabs = tabs
        self.firstPages = firstPages
        self.retryDelay = retryDelay
        self.defaults = defaults
        self.notice = notice
        self.makeModel = makeModel
        self.makeRoom = makeRoom
        self.onEnd = onEnd
        notice.close() // It can be of an account that was here before.
        
        phoneConfirmed
            .sink { [weak self] isConfirmed in
                self?.isPhoneConfirmed = isConfirmed
                if isConfirmed {
                    self?.model?.phoneWasConfirmed()
                }
            }
            .store(in: &cancellables)
        Self.requests
            .filter { $0.userID == userID }
            .sink { [weak self] request in
                Task { [weak self] in await request.onAnswer(self?.lookAndOpen(beginsAtOnce: true)) }
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.resume() }
            .store(in: &cancellables)
    }
    
    deinit {
        looking?.cancel()
    }
    
    /// Nothing else may open over the pages or close them.
    var isOpen: Bool {
        cover != nil
    }
    
    /// From "Your messages are locked".
    func open(beginsAtOnce: Bool = false) {
        guard let startFresh, cover == nil else { return }
        let model = makeModel(startFresh) { [weak self] in self?.close($0) }
        let cover = NavigationStackCoordinator()
        cover.setRootCoordinator(WitlyStartFreshScreenCoordinator(model: model, beginsAtOnce: beginsAtOnce))
        self.cover = cover
        self.model = model
        if showsFirstPages {
            firstPages.setFullScreenCoverCoordinator(cover)
        } else {
            tabs.setFullScreenCoverCoordinator(cover)
        }
        if isPhoneConfirmed { // Since the tap.
            model.phoneWasConfirmed()
        }
    }
    
    /// Witly was opened. For half a minute it asks whether something is left to finish, and without an answer once more the next time.
    func resume() {
        guard looking == nil, cover == nil, startFresh?.state != nil else { return }
        looking = Task { [weak self, retryDelay] in
            for _ in 0..<10 {
                guard !Task.isCancelled, let self, self.startFresh?.state != nil, self.cover == nil else { break }
                if await self.lookAndOpen() == nil { break }
                try? await Task.sleep(for: retryDelay)
            }
            self?.looking = nil
        }
    }
    
    /// The first pages are done. They stay while these are open over them, as they would take these along.
    func holdsFirstPages() -> Bool {
        guard let cover, firstPages.fullScreenCoverCoordinator === cover else { return false }
        endsFirstPages = true
        return true
    }
    
    // MARK: - Private
    
    private var showsFirstPages: Bool {
        tabs.fullScreenCoverCoordinator === firstPages
    }
    
    /// Another phone can have finished it, so nobody is led there before the homeserver was asked.
    private func lookAndOpen(beginsAtOnce: Bool = false) async -> WitlyStartFreshModel.Problem? {
        guard let startFresh, cover == nil else { return nil }
        let reason = await startFresh.lookAgain()
        guard startFresh.state != nil, cover == nil else { return nil }
        guard reason == nil else { return reason == .connection ? .noConnection : .notConfirmed }
        guard await makeRoom() else { return .notConfirmed }
        guard startFresh.state != nil else { return nil }
        open(beginsAtOnce: beginsAtOnce)
        return nil
    }
    
    private func close(_ end: WitlyStartFreshModel.End) {
        switch end {
        case .loggedOut:
            return onEnd(end) // The pages go with the session.
        case .done(isCodeKept: true):
            Task { [userID, defaults] in await WitlyCodeReminder.codeWasKeptByHand(userID: userID, defaults: defaults) }
        case .done(isCodeKept: false):
            WitlyCodeReminder.codeWasPutOff(userID: userID, defaults: defaults)
        case .wayBack:
            sayWayBack()
        case .closed, .startedElsewhere, .changed:
            break
        }
        
        guard let cover else { return }
        self.cover = nil
        let isOverFirstPages = firstPages.fullScreenCoverCoordinator === cover
        if isOverFirstPages {
            firstPages.setFullScreenCoverCoordinator(nil)
        }
        if !isOverFirstPages || endsFirstPages {
            tabs.setFullScreenCoverCoordinator(nil)
        }
        endsFirstPages = false
        onEnd(end)
    }
    
    /// Not if the phone was confirmed for an account that was started fresh elsewhere: the old messages stay locked then.
    private func sayWayBack() {
        Task { [startFresh, notice] in
            guard await startFresh?.wasStartedElsewhere() == false else { return }
            notice.show()
        }
    }
}

extension WitlyStartFreshFlow {
    /// - Parameter startFresh: Only for tests. Otherwise that of the session.
    convenience init(flowParameters: CommonFlowParameters, startFresh: WitlyStartingFresh?, tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>,
                     firstPages: NavigationStackCoordinator, makeRoom: @escaping () async -> Bool, onEnd: @escaping (WitlyStartFreshModel.End) -> Void) {
        let clientProxy = flowParameters.userSession.clientProxy
        let network = flowParameters.appMediator.networkMonitor.reachabilityPublisher
        let session = WitlySession()
        let apiClient = AGChatAPIClient(session: session, matrixDeviceID: clientProxy.deviceID)
        let service = WitlyStartFreshService(session: session) { [windowManager = flowParameters.windowManager] provider in
            await SupabaseOAuthPresenter(presentationAnchor: windowManager.mainWindow, prefersEphemeralSession: true).signIn(with: provider)
        }
        self.init(startFresh: startFresh ?? WitlyStartFresh(clientProxy: clientProxy, service: service, apiClient: apiClient),
                  userID: clientProxy.userID, tabs: tabs, firstPages: firstPages,
                  phoneConfirmed: flowParameters.userSession.sessionSecurityStatePublisher
                      .receive(on: DispatchQueue.main)
                      .map { $0.verificationState == .verified }
                      .removeDuplicates()
                      .eraseToAnyPublisher(),
                  makeModel: { startFresh, onEnd in
                      WitlyStartFreshModel(startFresh: startFresh, accountService: WitlyAccountService(session: session), signInService: service.signIn,
                                           actions: .init(loadApps: {
                                               guard let statuses = try? await apiClient.bridgeList().statuses() else { return nil }
                                               let connected = WitlyAppsReport(statuses: statuses).connectedApps
                                               return WitlyPlatform.allCases.filter { connected.contains($0.identity) }
                                           }, isReachable: {
                                               network.value == .reachable && clientProxy.homeserverReachabilityPublisher.value == .reachable
                                           }, isOwner: {
                                               await WitlyOwnerQuestion().isConfirmed(reason: WitlyRecoveryCodeRevealRow.reason)
                                           }, askLogOut: { show, logOut in
                                               await WitlyLogoutCheck(clientProxy: clientProxy).ask(id: "logOut", show: show, logOut: logOut)
                                           }), onEnd: onEnd)
                  }, makeRoom: makeRoom, onEnd: onEnd)
    }
}

final class WitlyStartFreshScreenCoordinator: CoordinatorProtocol {
    let model: WitlyStartFreshModel
    /// "Finish" was tapped already, on another page.
    private let beginsAtOnce: Bool
    
    init(model: WitlyStartFreshModel, beginsAtOnce: Bool = false) {
        self.model = model
        self.beginsAtOnce = beginsAtOnce
    }
    
    func start() {
        if beginsAtOnce {
            model.begin()
        }
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyStartFreshScreen(model: model))
    }
}

/// In place of the page Recovery code while a start isn't finished: the old code doesn't open anything any more, and there is no new one yet.
struct WitlyUnfinishedStartPage<Page: View>: View {
    let userID: String
    let isUnfinished: () -> Bool
    @ViewBuilder let page: Page
    
    @State private var isLeft: Bool
    @State private var isAsking = false
    @State private var problem: WitlyStartFreshModel.Problem?
    
    init(userID: String, isUnfinished: @escaping () -> Bool, @ViewBuilder page: () -> Page) {
        self.userID = userID
        self.isUnfinished = isUnfinished
        self.page = page()
        _isLeft = State(initialValue: isUnfinished())
    }
    
    var body: some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: DispatchQueue.main)) { _ in
                let isLeft = isUnfinished()
                if isLeft != self.isLeft {
                    self.isLeft = isLeft
                }
            }
    }
    
    @ViewBuilder
    private var content: some View {
        if isLeft {
            WitlyStepPage(title: UntranslatedL10n.screenWitlyStartFreshUnfinishedTitle) {
                Text(UntranslatedL10n.screenWitlyStartFreshUnfinishedMessage)
                if let problem {
                    WitlyStepProblem(message: problem == .noConnection ? UntranslatedL10n.screenWitlyLockedAccountNoAnswer
                        : UntranslatedL10n.screenWitlyStartFreshNotConfirmedFinishing, hasNoSignal: problem == .noConnection)
                }
            } buttons: {
                WitlyMainButton(title: L10n.actionFinish, action: finish)
                    .disabled(isAsking)
            }
            .navigationTitle(UntranslatedL10n.screenWitlySecurityTitle)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            page
        }
    }
    
    private func finish() {
        isAsking = true
        problem = nil
        WitlyStartFreshFlow.requests.send(.init(userID: userID) {
            isAsking = false
            problem = $0
        })
    }
}

extension WitlyStartFreshMark {
    /// What this phone remembers, without asking anybody.
    static func isLeft(of clientProxy: ClientProxyProtocol) -> Bool {
        guard let recovery = (clientProxy as? ClientProxy)?.witlyFirstDeviceRecovery else { return false }
        return WitlyStartFreshMark(session: recovery.session, defaults: .standard).state != nil
    }
}
