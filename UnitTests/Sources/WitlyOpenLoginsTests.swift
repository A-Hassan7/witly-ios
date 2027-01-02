//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// A made-up backend with one login that waits for the user, in Instagram or for a code in WhatsApp.
private actor FakeBridge: WitlyBridgeLoginAPI {
    /// What ending a login answers: a `login_status`, or `nil` for a server that has no such route yet.
    private let statusAfterCancel: String?
    private var isStartHeld: Bool
    private var isCancelHeld: Bool
    private let isApproved: Bool
    private var isAway = false
    
    private(set) var starts = 0
    private(set) var submits = 0
    private(set) var cancelled: [String] = []
    
    init(statusAfterCancel: String? = "LOGGED_OUT", isStartHeld: Bool = false, isCancelHeld: Bool = false, isApproved: Bool = false) {
        self.statusAfterCancel = statusAfterCancel
        self.isStartHeld = isStartHeld
        self.isCancelHeld = isCancelHeld
        self.isApproved = isApproved
    }
    
    func setAway(_ isAway: Bool) {
        self.isAway = isAway
    }
    
    func holdCancel() {
        isCancelHeld = true
    }
    
    func letGo() {
        isStartHeld = false
        isCancelHeld = false
    }
    
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        [BridgeLoginFlow(id: "instagram-password", name: nil, description: nil)]
    }
    
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        starts += 1
        let loginID = "l\(starts)"
        while isStartHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        let types = service == .instagram ? ["username", "password"] : ["phone_number"]
        return LoginStep(loginId: loginID, stepId: "first", type: "user_input", instructions: nil, displayAndWait: nil,
                         userInput: .init(fields: types.map { LoginStepField(type: $0, id: $0, name: $0, description: nil) }), cookies: nil)
    }
    
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep {
        submits += 1
        if stepType == "display_and_wait" {
            guard isApproved else {
                try await Task.sleep(for: .seconds(60))
                throw URLError(.timedOut)
            }
            return LoginStep(loginId: loginId, stepId: "done", type: "complete", instructions: nil, displayAndWait: nil,
                             userInput: nil, cookies: nil)
        }
        let isCode = service == .whatsapp
        return LoginStep(loginId: loginId, stepId: "wait", type: "display_and_wait", instructions: nil,
                         displayAndWait: .init(type: isCode ? "code" : "nothing", data: isCode ? "ABCD-EFGH" : nil, imageUrl: nil),
                         userInput: nil, cookies: nil)
    }
    
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse {
        cancelled.append(loginId)
        while isCancelHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        guard !isAway else { throw URLError(.notConnectedToInternet) }
        guard let statusAfterCancel else { throw AGChatAPIError(status: 404, detail: "Not Found") }
        return try status(statusAfterCancel, of: service)
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        try status("CONNECTED", of: service)
    }
    
    private func status(_ loginStatus: String, of service: BridgeService) throws -> BridgeStatusResponse {
        try JSONDecoder().decode(BridgeStatusResponse.self, from: Data("""
        {"bridge_id": "b", "service": "\(service.rawValue)", "deploy_status": "READY", "registration_status": "REGISTERED",
         "login_status": "\(loginStatus)", "remote_state": "\(loginStatus == "CONNECTED" ? "CONNECTED" : "LOGGED_OUT")",
         "remote_state_checked_at": null, "status_stale": false}
        """.utf8))
    }
}

nonisolated enum Way: CaseIterable {
    case startOver
    case skip
    case leavePage
}

nonisolated enum Nothing: CaseIterable {
    case connected
    case ranOut
    case signedOut
    case olderServer
}

/// Leaving a sign-in that isn't finished ends it in the bridge, so that a late approval connects nothing.
@MainActor
final class WitlyOpenLoginsTests {
    private let recentConnections = WitlyRecentConnections()
    private let defaultsName = UUID().uuidString
    private let defaults: UserDefaults
    private var now = Date(timeIntervalSince1970: 0)
    private lazy var leftLogins = makeLeftLogins()
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: defaultsName))
    }
    
    deinit {
        UserDefaults().removePersistentDomain(forName: defaultsName)
    }
    
    @Test("Each way out ends the login in the bridge, once", arguments: Way.allCases, [WitlyConnectPlatform.instagram, .whatsapp])
    func ends(way: Way, platform: WitlyConnectPlatform) async {
        let bridge = FakeBridge()
        let viewModel = await waitingPage(bridge, platform: platform)
        
        leave(viewModel, by: way)
        
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        viewModel.stop()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await bridge.cancelled == ["l1"])
        #expect(viewModel.state.phase != .connected)
        #expect(viewModel.state.errorMessage == nil)
        #expect(!isConnected(platform))
    }
    
    @Test("The user doesn't wait for it, only the next login does")
    func nobodyWaits() async {
        let bridge = FakeBridge(isCancelHeld: true)
        let viewModel = await waitingPage(bridge, platform: .instagram)
        
        viewModel.process(viewAction: .startOver)
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(!viewModel.state.isLoading)
        
        submit(viewModel, platform: .instagram)
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await bridge.starts == 1)
        
        await bridge.letGo()
        #expect(await eventually { isWaiting(viewModel) })
        #expect(await bridge.starts == 2)
        #expect(await bridge.cancelled == ["l1"])
        viewModel.stop()
    }
    
    @Test("A login that finished in the same moment is shown as connected", arguments: Way.allCases)
    func finishedJustBefore(way: Way) async {
        let bridge = FakeBridge(statusAfterCancel: "CONNECTED")
        let viewModel = await waitingPage(bridge, platform: .instagram)
        
        leave(viewModel, by: way)
        
        #expect(await eventually { isConnected(.instagram) })
        // Only who stays on the page sees it there.
        #expect((viewModel.state.phase == .connected) == (way == .startOver))
        #expect(viewModel.state.errorMessage == nil)
    }
    
    @Test("It finished, and the user has already sent the form again: connected, and no second login")
    func finishedBeforeTheNextLogin() async {
        let bridge = FakeBridge(statusAfterCancel: "CONNECTED", isCancelHeld: true)
        let viewModel = await waitingPage(bridge, platform: .instagram)
        
        viewModel.process(viewAction: .startOver)
        submit(viewModel, platform: .instagram)
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        await bridge.letGo()
        
        #expect(await eventually { viewModel.state.phase == .connected })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(viewModel.state.phase == .connected)
        #expect(viewModel.state.errorMessage == nil)
        #expect(!viewModel.state.isLoading)
        #expect(await bridge.starts == 1)
    }
    
    @Test("A server that can't end a login yet: the user notices nothing and can log in again")
    func olderServer() async {
        let bridge = FakeBridge(statusAfterCancel: nil)
        let viewModel = await waitingPage(bridge, platform: .instagram)
        
        viewModel.process(viewAction: .startOver)
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.errorMessage == nil)
        
        submit(viewModel, platform: .instagram)
        #expect(await eventually { isWaiting(viewModel) })
        #expect(await bridge.starts == 2)
        viewModel.stop()
    }
    
    @Test("Going to the background ends nothing", arguments: [WitlyConnectPlatform.instagram, .whatsapp])
    func background(platform: WitlyConnectPlatform) async {
        let bridge = FakeBridge()
        let viewModel = await waitingPage(bridge, platform: platform)
        let phase = viewModel.state.phase
        
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        try? await Task.sleep(for: .milliseconds(50))
        
        #expect(await bridge.cancelled.isEmpty)
        #expect(viewModel.state.phase == phase)
        viewModel.stop()
    }
    
    @Test("Leaving while the login only starts: it is ended as soon as its ID is known, and gets no password", arguments: Way.allCases)
    func leavingDuringTheStart(way: Way) async {
        let bridge = FakeBridge(isStartHeld: true)
        let viewModel = makeViewModel(bridge)
        await openForm(viewModel, platform: .instagram)
        submit(viewModel, platform: .instagram)
        #expect(await eventually { await bridge.starts == 1 })
        
        leave(viewModel, by: way)
        await bridge.letGo()
        
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        #expect(await bridge.submits == 0)
    }
    
    @Test("A finished login is left alone")
    func connected() async {
        let bridge = FakeBridge(isApproved: true)
        let viewModel = makeViewModel(bridge)
        await openForm(viewModel, platform: .instagram)
        submit(viewModel, platform: .instagram)
        #expect(await eventually { viewModel.state.phase == .connected })
        
        viewModel.process(viewAction: .finish)
        viewModel.stop()
        try? await Task.sleep(for: .milliseconds(50))
        
        #expect(await bridge.cancelled.isEmpty)
    }
    
    // MARK: - The app was closed
    
    @Test("Closed during a login and opened again: the login goes on, as the user may be approving it",
          arguments: [WitlyConnectPlatform.instagram, .whatsapp])
    func openedAgain(platform: WitlyConnectPlatform) async {
        let bridge = FakeBridge()
        let closed = await waitingPage(bridge, platform: platform)
        #expect(defaults.data(forKey: WitlyLeftLogins.key) != nil)
        
        await makeLeftLogins().endLeft(api: bridge, recentConnections: recentConnections)
        
        #expect(await bridge.cancelled.isEmpty)
        withExtendedLifetime(closed) { }
    }
    
    @Test("Closed during a login, and the user starts again: the old login ends before the new one starts",
          arguments: [WitlyConnectPlatform.instagram, .whatsapp])
    func nextLogin(platform: WitlyConnectPlatform) async {
        let bridge = FakeBridge()
        let closed = await waitingPage(bridge, platform: platform)
        leftLogins = makeLeftLogins()
        
        await bridge.holdCancel()
        let viewModel = makeViewModel(bridge, platform: platform)
        await openForm(viewModel, platform: platform)
        submit(viewModel, platform: platform)
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await bridge.starts == 1)
        
        await bridge.letGo()
        #expect(await eventually { isWaiting(viewModel) })
        #expect(await bridge.starts == 2)
        #expect(await bridge.cancelled == ["l1"])
        withExtendedLifetime(closed) { }
    }
    
    @Test("Closed during a login, and the user starts one for another app: the first goes on")
    func nextLoginOfAnotherApp() async {
        let bridge = FakeBridge()
        let closed = await waitingPage(bridge, platform: .instagram)
        leftLogins = makeLeftLogins()
        
        let viewModel = await waitingPage(bridge, platform: .whatsapp)
        
        #expect(await bridge.starts == 2)
        #expect(await bridge.cancelled.isEmpty)
        withExtendedLifetime((closed, viewModel)) { }
    }
    
    @Test("Approved while the app was closed, and the user starts again: connected, and no second login",
          arguments: [WitlyConnectPlatform.instagram, .whatsapp])
    func approvedMeanwhile(platform: WitlyConnectPlatform) async {
        let bridge = FakeBridge(statusAfterCancel: "CONNECTED")
        let closed = await waitingPage(bridge, platform: platform)
        leftLogins = makeLeftLogins()
        
        let viewModel = makeViewModel(bridge, platform: platform)
        await openForm(viewModel, platform: platform)
        submit(viewModel, platform: platform)
        
        #expect(await eventually { viewModel.state.phase == .connected })
        #expect(viewModel.state.errorMessage == nil)
        #expect(isConnected(platform))
        #expect(await bridge.starts == 1)
        withExtendedLifetime(closed) { }
    }
    
    @Test("Back from the other app with the page still open: its login goes on")
    func stillOnThePage() async {
        let bridge = FakeBridge()
        let viewModel = await waitingPage(bridge, platform: .instagram)
        
        await leftLogins.endLeft(api: bridge, recentConnections: recentConnections)
        
        #expect(await bridge.cancelled.isEmpty)
        #expect(isWaiting(viewModel))
        viewModel.stop()
    }
    
    @Test("Left without a connection: it is ended the next time the app comes to the front, also after it was closed",
          arguments: [false, true])
    func leftOffline(isClosed: Bool) async {
        let bridge = FakeBridge()
        let viewModel = await waitingPage(bridge, platform: .instagram)
        await bridge.setAway(true)
        viewModel.stop()
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        try? await Task.sleep(for: .milliseconds(50))
        
        await bridge.setAway(false)
        if isClosed {
            leftLogins = makeLeftLogins()
        }
        await leftLogins.endLeft(api: bridge, recentConnections: recentConnections)
        await leftLogins.endLeft(api: bridge, recentConnections: recentConnections)
        
        #expect(await bridge.cancelled == ["l1", "l1"])
    }
    
    @Test("The app was closed before a login that the user left had ended: it is ended when the app is opened again")
    func closedWhileEnding() async {
        let bridge = FakeBridge(statusAfterCancel: "CONNECTED", isCancelHeld: true)
        let viewModel = await waitingPage(bridge, platform: .instagram)
        viewModel.stop()
        #expect(await eventually { await bridge.cancelled == ["l1"] })
        #expect(!isConnected(.instagram))
        
        let opened = makeLeftLogins()
        let ending = Task { await opened.endLeft(api: bridge, recentConnections: recentConnections) }
        #expect(await eventually { await bridge.cancelled == ["l1", "l1"] })
        await bridge.letGo()
        await ending.value
        
        #expect(isConnected(.instagram))
    }
    
    @Test("A login that this phone doesn't know goes on when its own ends")
    func anotherPhone() async {
        let bridge = FakeBridge()
        _ = try? await bridge.startBridgeLogin(service: .instagram, flowId: "instagram-password")
        let closed = await waitingPage(bridge, platform: .instagram)
        leftLogins = makeLeftLogins()
        
        let viewModel = await waitingPage(bridge, platform: .instagram)
        
        #expect(await bridge.starts == 3)
        #expect(await bridge.cancelled == ["l2"])
        withExtendedLifetime((closed, viewModel)) { }
    }
    
    @Test("Nothing is left to end", arguments: Nothing.allCases)
    func nothingLeft(why: Nothing) async {
        let bridge = FakeBridge(statusAfterCancel: why == .olderServer ? nil : "LOGGED_OUT", isApproved: why == .connected)
        let viewModel = makeViewModel(bridge)
        await openForm(viewModel, platform: .instagram)
        submit(viewModel, platform: .instagram)
        #expect(await eventually { viewModel.state.phase == .connected || isWaiting(viewModel) })
        
        switch why {
        case .connected: break
        case .ranOut: now += WitlyLeftLogins.lifetime
        case .signedOut: WitlyLeftLogins.forget(defaults: defaults)
        case .olderServer: viewModel.stop()
        }
        try? await Task.sleep(for: .milliseconds(50))
        let before = await bridge.cancelled
        
        let opened = makeLeftLogins()
        await opened.endLeft(api: bridge, recentConnections: recentConnections)
        #expect(await !opened.endEarlier(service: .instagram, api: bridge))
        
        #expect(await bridge.cancelled == before)
        withExtendedLifetime(viewModel) { }
    }
    
    // MARK: - Helpers
    
    private func makeLeftLogins() -> WitlyLeftLogins {
        WitlyLeftLogins(defaults: defaults) { [unowned self] in now }
    }
    
    private func makeViewModel(_ bridge: FakeBridge, platform: WitlyConnectPlatform = .instagram) -> WitlyOnboardingConnectViewModel {
        WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareBridge: { }, prepareInstagramBridge: { },
                                        whatsAppLogin: bridge, instagramLogin: WitlyInstagramLogin(api: bridge),
                                        initialPlatform: platform, recentConnections: recentConnections, leftLogins: leftLogins)
    }
    
    /// A page whose login waits for the user.
    private func waitingPage(_ bridge: FakeBridge, platform: WitlyConnectPlatform) async -> WitlyOnboardingConnectViewModel {
        let viewModel = makeViewModel(bridge, platform: platform)
        await openForm(viewModel, platform: platform)
        submit(viewModel, platform: platform)
        #expect(await eventually { isWaiting(viewModel) })
        return viewModel
    }
    
    private func openForm(_ viewModel: WitlyOnboardingConnectViewModel, platform: WitlyConnectPlatform) async {
        #expect(await eventually { viewModel.state.phase == (platform == .instagram ? .instagramLogin : .ready) })
        if platform == .whatsapp {
            viewModel.process(viewAction: .confirmReady)
        }
    }
    
    private func submit(_ viewModel: WitlyOnboardingConnectViewModel, platform: WitlyConnectPlatform) {
        if platform == .instagram {
            viewModel.context.instagramUsername = "someone"
            viewModel.context.instagramPassword = "pw"
            viewModel.process(viewAction: .submitInstagramCredentials)
        } else {
            viewModel.context.phoneNumber = "+15550100"
            viewModel.process(viewAction: .submitPhone)
        }
    }
    
    private func leave(_ viewModel: WitlyOnboardingConnectViewModel, by way: Way) {
        switch way {
        case .startOver: viewModel.process(viewAction: .startOver)
        case .skip: viewModel.process(viewAction: .skip)
        case .leavePage: viewModel.stop()
        }
    }
    
    private func isWaiting(_ viewModel: WitlyOnboardingConnectViewModel) -> Bool {
        switch viewModel.state.phase {
        case .instagramWaiting, .pairing: true
        default: false
        }
    }
    
    private func isConnected(_ platform: WitlyConnectPlatform) -> Bool {
        recentConnections.apply(to: .unknown, of: platform.settingsPlatform) == .connectedImportingHistory
    }
    
    private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
        for _ in 0..<500 {
            if await condition() {
                return true
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}

/// "Connect your first app" in onboarding. Below it is the form that made the account.
@MainActor
struct WitlyFirstAppFlowTests {
    private let stack = NavigationStackCoordinator()
    private let form = PlaceholderScreenCoordinator(hideBrandChrome: true)
    
    @Test("Back from an app leads to the choice, and another app can be chosen there", arguments: [WitlyConnectPlatform.whatsapp, .instagram, .slack])
    func backLeadsToTheChoice(platform: WitlyConnectPlatform) throws {
        let flow = makeFlow()
        flow.start()
        let choice = try #require(page)
        #expect(choice.context.viewState.phase == .picker)
        
        for platform in [platform, .whatsapp] {
            choice.context.send(viewAction: .choose(platform))
            
            #expect(stack.stackCoordinators.count == 3)
            let app = try #require(page)
            #expect(app !== choice)
            #expect(app.context.viewState.platform == platform)
            #expect(app.context.viewState.phase != .picker)
            
            // As the arrow and the swipe do.
            stack.pop(animated: false)
            #expect(page === choice)
            #expect(choice.context.viewState.phase == .picker)
        }
    }
    
    @Test("The server hears once that the choice is open, and a failure changes nothing there", arguments: [false, true])
    func startsAppsEarly(fails: Bool) async throws {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let startAppsEarly: @Sendable () async throws -> Void = {
            calls.withLock { $0 += 1 }
            if fails {
                throw AGChatAPIError(status: 404, detail: "Not Found")
            }
        }
        let flow = makeFlow(startAppsEarly: startAppsEarly)
        #expect(calls.withLock { $0 } == 0)
        
        flow.start()
        let choice = try #require(page)
        #expect(await eventually { calls.withLock { $0 } == 1 })
        
        // To an app and back.
        choice.context.send(viewAction: .choose(.whatsapp))
        #expect(stack.stackCoordinators.count == 3)
        stack.pop(animated: false)
        try await Task.sleep(for: .milliseconds(200))
        #expect(calls.withLock { $0 } == 1)
        #expect(page === choice)
        #expect(choice.context.viewState.phase == .picker)
        #expect(choice.context.viewState.errorMessage == nil)
        #expect(!choice.context.viewState.isLoading)
    }
    
    @Test("A second quick tap opens no second app")
    func quickTaps() throws {
        let flow = makeFlow()
        flow.start()
        let choice = try #require(page)
        
        choice.context.send(viewAction: .choose(.whatsapp))
        choice.context.send(viewAction: .choose(.instagram))
        
        #expect(stack.stackCoordinators.count == 3)
        #expect(page?.context.viewState.platform == .whatsapp)
    }
    
    @Test("Going back from an app ends the login that was begun there")
    func backEndsTheLogin() async throws {
        let bridge = FakeBridge()
        let atOnce: @Sendable () async throws -> Void = { }
        let flow = makeFlow(instagramLogin: WitlyInstagramLogin(api: bridge), prepare: atOnce)
        flow.start()
        page?.context.send(viewAction: .choose(.instagram))
        let context = try #require(page?.context)
        #expect(await eventually { context.viewState.phase == .instagramLogin })
        context.instagramUsername = "someone"
        context.instagramPassword = "pw"
        context.send(viewAction: .submitInstagramCredentials)
        #expect(await eventually {
            if case .instagramWaiting = context.viewState.phase {
                true
            } else {
                false
            }
        })
        #expect(await bridge.cancelled.isEmpty)
        
        stack.pop(animated: false)
        
        #expect(await eventually { await bridge.cancelled == ["l1"] })
    }
    
    @Test("If the recovery code isn't saved in time, the page says so and can try again or go back to Skip for now", arguments: [WitlyConnectPlatform.whatsapp, .instagram])
    func recoveryTakesTooLong(platform: WitlyConnectPlatform) async throws {
        var isSaved = false
        var ends = 0
        let onEnd = { ends += 1 }
        let atOnce: @Sendable () async throws -> Void = { }
        let flow = makeFlow(prepare: atOnce, waitForRecovery: { isSaved }, onEnd: onEnd)
        flow.start()
        let choice = try #require(page)
        choice.context.send(viewAction: .choose(platform))
        let context = try #require(page?.context)
        
        #expect(await eventually { context.viewState.errorMessage == "That didn't work. Please try again." })
        #expect(context.viewState.phase == .preparing, "No sign-in")
        #expect(context.viewState.diagnosticsPrompt == nil, "The app's own set-up didn't fail")
        
        isSaved = true
        context.send(viewAction: .retryPrepare)
        #expect(await eventually { context.viewState.phase == (platform == .whatsapp ? .ready : .instagramLogin) })
        #expect(context.viewState.errorMessage == nil)
        
        stack.pop(animated: false)
        #expect(page === choice)
        choice.context.send(viewAction: .skip)
        #expect(ends == 1)
    }
    
    @Test("Skipping and finishing both end the flow, from either page")
    func ends() throws {
        var ends = 0
        let onEnd = { ends += 1 }
        let flow = makeFlow(onEnd: onEnd)
        flow.start()
        let choice = try #require(page)
        choice.context.send(viewAction: .skip)
        #expect(ends == 1)
        
        choice.context.send(viewAction: .choose(.instagram))
        let app = try #require(page)
        #expect(app.context.viewState.isFirstApp)
        app.context.send(viewAction: .skip)
        #expect(ends == 2)
        app.context.send(viewAction: .finish)
        #expect(ends == 3)
    }
    
    private var page: WitlyOnboardingConnectCoordinator? {
        stack.stackCoordinators.last as? WitlyOnboardingConnectCoordinator
    }
    
    /// - Parameter prepare: takes as long as the tests, unless it is given.
    private func makeFlow(instagramLogin: WitlyInstagramLogin? = nil,
                          prepare: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(60)) },
                          waitForRecovery: (() async -> Bool)? = nil,
                          startAppsEarly: (@Sendable () async throws -> Void)? = nil,
                          onEnd: @escaping () -> Void = { }) -> WitlyFirstAppFlow {
        stack.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
        stack.push(form)
        return WitlyFirstAppFlow(navigationStackCoordinator: stack,
                                 parameters: .init(witlySession: WitlySession(keychainService: "witly.tests.firstApp"), prepareBridge: prepare,
                                                   prepareInstagramBridge: prepare, prepareSlackBridge: prepare, waitForRecovery: waitForRecovery, instagramLogin: instagramLogin,
                                                   isSlackLoginEnabled: true),
                                 startAppsEarly: startAppsEarly,
                                 onEnd: onEnd)
    }
    
    private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
        for _ in 0..<500 {
            if await condition() {
                return true
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}
