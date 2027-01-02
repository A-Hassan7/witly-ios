//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// "Start fresh" over everything else: opens its pages, leads back to a start that was interrupted, and keeps the pages there until they end.
/// It also asks "Was this you?" after one on another device, and for a new sign-in to Witly where that is needed first.
final class WitlyStartFreshFlow {
    /// "Finish" on the page Recovery code, which is far from here.
    struct Request {
        let userID: String
        /// Nil once the pages are open, or nothing is left to finish.
        let onAnswer: (WitlyStartFreshModel.Problem?) -> Void
    }
    
    static let requests = PassthroughSubject<Request, Never>()
    
    private let startFresh: WitlyStartingFresh?
    private let wasThisYou: WitlyWasThisYou?
    private let userID: String
    private let tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
    private let firstPages: NavigationStackCoordinator
    private let retryDelay: Duration
    private let defaults: UserDefaults
    private let notice: WitlyWayBackNotice
    private let question: WitlyWasThisYouNotice
    /// How long the page for the new code waits for the question, which would be behind it otherwise.
    private let patience: Duration
    private let makeModel: (WitlyStartingFresh, @escaping (WitlyStartFreshModel.End) -> Void) -> WitlyStartFreshModel
    /// The page for signing in to Witly again. It says whether somebody did. Nil where nobody can.
    private let makeSignIn: ((_ onEnd: @escaping (Bool) -> Void) -> CoordinatorProtocol)?
    private let makeRoom: () async -> Bool
    private let onEnd: (WitlyStartFreshModel.End) -> Void
    /// The first pages may open now.
    private let onAsked: () -> Void
    
    private var cover: NavigationStackCoordinator?
    private weak var model: WitlyStartFreshModel?
    private var isPhoneConfirmed = false
    /// The first pages after a sign-in were done behind these, so they close together.
    private var endsFirstPages = false
    private(set) var looking: Task<Void, Never>?
    private(set) var asking: Task<Void, Never>?
    /// While the first pages wait for the question.
    private var waiting: Task<Void, Never>?
    /// The first pages have waited for the question since the phone was confirmed last.
    private var hasWaited = false
    /// "Not now" on the page for signing in again. It comes once more at the next start of the app.
    private var hasPutOffSignIn = false
    private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - startFresh: nil where there is no real account, as in most tests.
    ///   - wasThisYou: nil where nothing can be asked.
    ///   - firstPages: those after a sign-in. Where they show, the pages open over them.
    ///   - phoneConfirmed: whether this phone is confirmed. Before a start that closes the pages.
    ///   - makeSignIn: the page for signing in to Witly again. It says whether somebody did.
    ///   - makeRoom: closes what is open, and waits until it is gone. False when something has to stay.
    init(startFresh: WitlyStartingFresh?, wasThisYou: WitlyWasThisYou? = nil, userID: String, tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>, firstPages: NavigationStackCoordinator,
         phoneConfirmed: AnyPublisher<Bool, Never>, retryDelay: Duration = .seconds(3), defaults: UserDefaults = .standard, notice: WitlyWayBackNotice = .shared,
         question: WitlyWasThisYouNotice = .shared, patience: Duration = .seconds(4),
         makeModel: @escaping (WitlyStartingFresh, @escaping (WitlyStartFreshModel.End) -> Void) -> WitlyStartFreshModel,
         makeSignIn: ((_ onEnd: @escaping (Bool) -> Void) -> CoordinatorProtocol)? = nil,
         makeRoom: @escaping () async -> Bool, onEnd: @escaping (WitlyStartFreshModel.End) -> Void, onAsked: @escaping () -> Void = { }) {
        self.startFresh = startFresh
        self.wasThisYou = wasThisYou
        self.userID = userID
        self.tabs = tabs
        self.firstPages = firstPages
        self.retryDelay = retryDelay
        self.defaults = defaults
        self.notice = notice
        self.question = question
        self.patience = patience
        self.makeModel = makeModel
        self.makeSignIn = makeSignIn
        self.makeRoom = makeRoom
        self.onEnd = onEnd
        self.onAsked = onAsked
        // They can be of an account that was here before.
        notice.close()
        question.close()
        
        phoneConfirmed
            .sink { [weak self] isConfirmed in
                self?.isPhoneConfirmed = isConfirmed
                if isConfirmed {
                    self?.hasWaited = false
                    self?.model?.phoneWasConfirmed()
                    self?.askAboutReplaced()
                }
            }
            .store(in: &cancellables)
        Self.requests
            .filter { $0.userID == userID }
            .sink { [weak self] request in
                Task { [weak self] in await request.onAnswer(self?.lookAndOpen(beginsAtOnce: true)) }
            }
            .store(in: &cancellables)
        WitlyChatLogin.questions
            .filter { $0 == userID }
            .sink { [weak self] _ in
                self?.ask()
                self?.letChatsGo()
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.resume() }
            .store(in: &cancellables)
    }
    
    deinit {
        looking?.cancel()
        asking?.cancel()
        waiting?.cancel()
    }
    
    /// Nothing else may open over the pages or close them.
    var isOpen: Bool {
        cover != nil
    }
    
    /// From "Your messages are locked".
    func open(beginsAtOnce: Bool = false) {
        open(beginsAtOnce: beginsAtOnce, about: startFresh?.state == nil ? nil : wasThisYou?.takingBack)
    }
    
    /// Witly was opened. For half a minute it asks whether something is left to finish, and without an answer once more the next time.
    /// If nothing is, it asks the same way about fresh starts of other devices.
    func resume() {
        ask()
        guard looking == nil, cover == nil, startFresh?.state != nil else { return }
        looking = Task { [weak self, retryDelay] in
            for _ in 0..<10 {
                guard !Task.isCancelled, let self, self.startFresh?.state != nil, self.cover == nil else { break }
                if await self.lookAndOpen() == nil { break }
                try? await Task.sleep(for: retryDelay)
            }
            self?.looking = nil
            self?.ask() // If nothing was left after all.
        }
    }
    
    /// The page for the new code covers the whole app, so the question has to come before it. For some seconds, and then `onAsked` is called.
    /// - Parameter isPhoneConfirmed: The page doesn't come then, so nothing waits.
    /// - Returns: Whether the first pages have to wait.
    func asksFirst(isPhoneConfirmed: Bool) -> Bool {
        guard wasThisYou != nil, startFresh?.state == nil, !isPhoneConfirmed else { return false }
        guard waiting == nil else { return true }
        guard !hasWaited else { return false }
        hasWaited = true
        waiting = Task { [weak self, patience] in
            guard await (try? Task.sleep(for: patience)) != nil else { return }
            self?.letFirstPagesIn()
        }
        ask()
        return true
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
    
    private func open(beginsAtOnce: Bool = false, about freshStart: WitlyFreshStart?, isTakingBack: Bool = false) {
        guard let startFresh, cover == nil else { return }
        let model = makeModel(startFresh) { [weak self] in self?.close($0) }
        model.signInAgain = { [weak self] in await self?.signInAgain() ?? false }
        // Until then it is behind the page for the new code.
        model.canOpenDevices = { [weak self] in self?.isPhoneConfirmed == true }
        if let freshStart, let wasThisYou {
            model.ask(about: freshStart, isTakingBack: isTakingBack, with: wasThisYou)
            if startFresh.state == nil {
                WitlyChatLogin.questionOpened(userID: userID)
            }
        }
        let cover = NavigationStackCoordinator()
        cover.setRootCoordinator(WitlyStartFreshScreenCoordinator(model: model, beginsAtOnce: beginsAtOnce))
        self.model = model
        show(cover)
        if isPhoneConfirmed { // Since the tap.
            model.phoneWasConfirmed()
        }
    }
    
    private func show(_ cover: NavigationStackCoordinator) {
        self.cover = cover
        if showsFirstPages {
            firstPages.setFullScreenCoverCoordinator(cover)
        } else {
            tabs.setFullScreenCoverCoordinator(cover)
        }
    }
    
    private func ask() {
        guard let wasThisYou, asking == nil, cover == nil, startFresh?.state == nil else { return }
        if wasThisYou.takingBack != nil { // Closed before anything had begun.
            wasThisYou.stopTakingBack(isSignedOut: false)
        }
        asking = Task { [weak self, retryDelay, userID] in
            var tries = 0
            while tries < 10 {
                let look = await wasThisYou.look()
                guard !Task.isCancelled, let self else { return }
                showQuestion()
                let chatsWait = WitlyChatLogin.isWaiting(userID: userID)
                let isDone = switch look {
                case .known: await openQuestion()
                case .later: false
                case .signInNeeded where chatsWait: true // They go now, and the sign-in page with them.
                case .signInNeeded: await openSignIn()
                }
                if isDone { break }
                // Chats that wait for the question also wait for the connection. `WitlyChatLogin` ends that.
                if look != .later || !chatsWait {
                    tries += 1
                }
                try? await Task.sleep(for: retryDelay)
            }
            self?.asking = nil
            self?.letFirstPagesIn()
            self?.letChatsGo()
        }
    }
    
    /// If the question didn't open. Chats without a login only stay for that.
    private func letChatsGo() {
        guard asking == nil, cover == nil else { return }
        WitlyChatLogin.questionClosed(userID: userID)
    }
    
    /// - Returns: false if it has to wait, as something is open that has to stay.
    private func openQuestion() async -> Bool {
        guard next != nil, cover == nil, startFresh?.state == nil else { return true }
        guard await makeRoom() else { return false }
        if let next, cover == nil, startFresh?.state == nil {
            open(about: next)
        }
        return true
    }
    
    /// - Returns: false if it has to wait, as above.
    private func openSignIn() async -> Bool {
        guard let makeSignIn, !hasPutOffSignIn, cover == nil, startFresh?.state == nil else { return true }
        guard await makeRoom() else { return false }
        guard cover == nil, startFresh?.state == nil else { return true }
        let cover = NavigationStackCoordinator()
        cover.setRootCoordinator(makeSignIn { [weak self] isSignedIn in
            guard let self, self.cover != nil else { return }
            hasPutOffSignIn = !isSignedIn
            if isSignedIn {
                hasWaited = false // The question can come now.
            }
            close(.closed)
        })
        show(cover)
        return true
    }
    
    /// Over the pages, which go on after it.
    private func signInAgain() async -> Bool {
        guard let makeSignIn, let cover else { return false }
        return await cover.witlySignInAgain(on: makeSignIn)
    }
    
    /// The next one to ask about. Your devices is behind the page for the new code, so what leads there waits until the phone is confirmed.
    private var next: WitlyFreshStart? {
        wasThisYou?.next.flatMap { mayAsk(about: $0) ? $0 : nil }
    }
    
    private func mayAsk(about freshStart: WitlyFreshStart) -> Bool {
        isPhoneConfirmed || wasThisYou?.isReplaced(freshStart) != true
    }
    
    /// Once the phone is confirmed.
    private func askAboutReplaced() {
        if wasThisYou?.next != nil || wasThisYou?.lastPutOff != nil {
            ask()
        }
    }
    
    private func letFirstPagesIn() {
        guard let waiting else { return }
        waiting.cancel()
        self.waiting = nil
        onAsked()
    }
    
    /// In Chats, and on the page for the new code. Only once it was put off.
    private func showQuestion() {
        guard let wasThisYou, let freshStart = wasThisYou.lastPutOff, mayAsk(about: freshStart) else { return question.close() }
        question.show(freshStart, onOpen: { [weak self] in self?.open(about: freshStart) }, onAnswer: { [weak self] itWasMe in
            guard let self, cover == nil else { return }
            if itWasMe {
                wasThisYou.itWasMe(freshStart)
                showQuestion()
            } else if wasThisYou.isReplaced(freshStart) {
                wasThisYou.answer(freshStart)
                showQuestion()
                onEnd(.devices)
            } else {
                open(about: freshStart, isTakingBack: true)
            }
        })
    }
    
    private func close(_ end: WitlyStartFreshModel.End) {
        switch end {
        case .loggedOut:
            WitlyChatLogin.questionClosed(userID: userID)
            return onEnd(end) // The pages go with the session.
        case .done(isCodeKept: true):
            Task { [userID, defaults] in await WitlyCodeReminder.codeWasKeptByHand(userID: userID, defaults: defaults) }
        case .done(isCodeKept: false):
            WitlyCodeReminder.codeWasPutOff(userID: userID, defaults: defaults)
        case .wayBack:
            sayWayBack()
        case .startedElsewhere, .changed:
            hasWaited = false // What is asked next comes before the first pages again.
        case .itWasMe, .putOff, .devices:
            hasWaited = next == nil
            if next == nil {
                WitlyChatLogin.questionClosed(userID: userID)
            }
        case .closed:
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
        showQuestion()
        onEnd(end)
        ask()
        letChatsGo() // Unless it looks for the next question now.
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
    /// - Parameters:
    ///   - startFresh: Only for tests. Otherwise that of the session.
    ///   - wasThisYou: The same.
    convenience init(flowParameters: CommonFlowParameters, startFresh: WitlyStartingFresh?, wasThisYou: WitlyWasThisYou?,
                     tabs: NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>,
                     firstPages: NavigationStackCoordinator, makeRoom: @escaping () async -> Bool, onEnd: @escaping (WitlyStartFreshModel.End) -> Void,
                     onAsked: @escaping () -> Void) {
        let clientProxy = flowParameters.userSession.clientProxy
        let network = flowParameters.appMediator.networkMonitor.reachabilityPublisher
        let session = WitlySession()
        let apiClient = AGChatAPIClient(session: session, matrixDeviceID: clientProxy.deviceID)
        let service = WitlyStartFreshService(session: session) { [windowManager = flowParameters.windowManager] provider in
            await SupabaseOAuthPresenter(presentationAnchor: windowManager.mainWindow, prefersEphemeralSession: true).signIn(with: provider)
        }
        let ownQuestion = WitlyWasThisYou(userID: clientProxy.userID, session: session, apiClient: apiClient)
        let ownStart = clientProxy.deviceID.flatMap { deviceID in
            let chatLogin = WitlyChatLogin(userID: clientProxy.userID, deviceID: deviceID, session: session, apiClient: apiClient)
            return WitlyStartFresh(clientProxy: clientProxy, service: service,
                                   otherDevices: .init(deviceID: deviceID, session: session, apiClient: apiClient, chatLogin: chatLogin)) {
                ownQuestion.startedFresh(at: $0)
            }
        }
        self.init(startFresh: startFresh ?? ownStart, wasThisYou: wasThisYou ?? (ownStart == nil ? nil : ownQuestion),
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
                                           }, hasMoreDevices: { deviceID in
                                               guard let devices = try? await apiClient.devices() else { return nil }
                                               return devices.contains { ![deviceID, clientProxy.deviceID].contains($0.id) }
                                           }, isReachable: {
                                               network.value == .reachable && clientProxy.homeserverReachabilityPublisher.value == .reachable
                                           }, isOwner: {
                                               await WitlyOwnerQuestion().isConfirmed(reason: WitlyRecoveryCodeRevealRow.reason)
                                           }, askLogOut: { show, logOut in
                                               await WitlyLogoutCheck(clientProxy: clientProxy).ask(id: "logOut", show: show, logOut: logOut)
                                           }), onEnd: onEnd)
                  }, makeSignIn: { [windowManager = flowParameters.windowManager] onEnd in
                      WitlySignInAgainCoordinator(signIn: .init(userID: clientProxy.userID, session: session),
                                                  presentationAnchor: windowManager.mainWindow, onEnd: onEnd)
                  }, makeRoom: makeRoom, onEnd: onEnd, onAsked: onAsked)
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
            .navigationTitle(WitlySetting.recovery.title)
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
