//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

@MainActor
struct WitlyEmptyInboxTests {
    // MARK: - What shows when
    
    struct Line {
        let status: WitlyPlatformStatus
        let title: String
        let message: String
        let action: WitlyEmptyInboxState.Action?
    }
    
    @Test(arguments: [
        Line(status: .connectedImportingHistory, title: "Bringing in your chats…", message: "They'll appear here as they arrive. This takes a few minutes.", action: nil),
        Line(status: .needsAttention, title: "WhatsApp setup didn't finish", message: "Open Connected apps to see what to do next.", action: .openConnectedApps),
        Line(status: .disconnected, title: "WhatsApp is disconnected", message: "Reconnect to get new messages.", action: .openConnectedApps),
        Line(status: .interrupted, title: "WhatsApp is reconnecting…", message: "New messages will arrive once it’s back.", action: nil),
        Line(status: .connected, title: "No chats yet", message: "WhatsApp is connected. Your chats will appear here.", action: .connectAnother),
        Line(status: .unknown, title: "No chats yet", message: "We can't check your apps right now.", action: .tryAgain),
        Line(status: .notConfigured, title: "Connect your first app", message: "Your chats will appear here.", action: .connectFirst),
        Line(status: .readyToLink, title: "Connect your first app", message: "Your chats will appear here.", action: .connectFirst),
        Line(status: .settingUp, title: "Connect your first app", message: "Your chats will appear here.", action: .connectFirst),
        Line(status: .removing, title: "Connect your first app", message: "Your chats will appear here.", action: .connectFirst)
    ])
    func eachStateHasItsOwnWordsAndButton(line: Line) {
        let state = state([.whatsapp: line.status])
        
        #expect(state.title == line.title)
        #expect(state.message == line.message)
        #expect(state.action == line.action)
        #expect(state.isInProgress == (line.action == nil))
    }
    
    @Test
    func theFirstLineThatFitsWins() {
        let inOrder: [WitlyPlatformStatus] = [.connectedImportingHistory, .needsAttention, .disconnected, .interrupted,
                                              .connected, .unknown, .notConfigured]
        for (index, status) in inOrder.enumerated() {
            for other in inOrder.dropFirst(index + 1) {
                // Whichever app comes first in the usual order.
                #expect(state([.whatsapp: other, .instagram: status, .slack: other]).kind == .init(status))
            }
        }
    }
    
    @Test
    func theFirstAppIsNamedAndAllInThatStateShow() {
        let two = state([.instagram: .disconnected, .slack: .disconnected])
        #expect(two.title == "Instagram is disconnected")
        #expect(two.logos == [.instagram, .slack])
        
        #expect(state([:]).logos == [.whatsapp, .instagram, .slack])
        #expect(state([:], connectable: [.whatsapp, .instagram]).logos == [.whatsapp, .instagram])
    }
    
    @Test
    func severalConnectedAppsAreNotNamed() {
        let message = "Your apps are connected. Your chats will appear here."
        #expect(state([.whatsapp: .connected, .instagram: .connected]).message == message)
        #expect(state([.instagram: .connected, .slack: .connected]).message == message)
        #expect(state([.instagram: .connected]).message == "Instagram is connected. Your chats will appear here.")
    }
    
    @Test
    func anotherAppIsOnlyOfferedWhenThereIsOneLeft() {
        #expect(state([.whatsapp: .connected, .instagram: .connected]).action == .connectAnother)
        #expect(state([.whatsapp: .connected, .instagram: .connected], connectable: [.whatsapp, .instagram]).action == nil)
        #expect(state([.whatsapp: .connected, .instagram: .connected, .slack: .connected]).action == nil)
    }
    
    // MARK: - The answer
    
    @Test
    func nothingIsSaidBeforeTheAnswerIsIn() async {
        let service = StandInService([.success(list(.whatsapp))])
        await service.hold()
        let emptyInbox = makeInbox(service)
        
        let load = Task { await emptyInbox.load() }
        await service.waitUntilAsked()
        #expect(emptyInbox.state == nil)
        
        await service.release()
        await load.value
        #expect(emptyInbox.state?.kind == .connected)
    }
    
    @Test
    func aFailedCheckKeepsTheLastAnswer() async {
        let emptyInbox = makeInbox(StandInService([.failure(URLError(.timedOut)), .success(list(.whatsapp)), .failure(URLError(.timedOut))]))
        
        await emptyInbox.load()
        #expect(emptyInbox.state?.action == .tryAgain)
        
        await emptyInbox.retry()
        #expect(emptyInbox.state?.kind == .connected)
        #expect(!emptyInbox.isRetrying)
        
        await emptyInbox.load()
        #expect(emptyInbox.state?.kind == .connected)
    }
    
    @Test
    func anAppConnectedOnThisPhoneIsBringingInChats() async {
        let recentConnections = WitlyRecentConnections()
        recentConnections.record(.whatsapp)
        let emptyInbox = makeInbox(StandInService([.success(list(.whatsapp))]), recentConnections: recentConnections)
        
        await emptyInbox.load()
        
        #expect(emptyInbox.state?.kind == .bringingIn)
    }
    
    @Test(.timeLimit(.minutes(1)))
    func itAsksAgainOnlyWhileSomethingIsInProgress() async {
        let service = StandInService([.success(list(.whatsapp, isBackfilling: true)), .success(list(.whatsapp, isBackfilling: true)), .success(list(.whatsapp))])
        let emptyInbox = makeInbox(service)
        
        let updates = Task { await emptyInbox.keepCurrent() }
        while emptyInbox.state?.kind != .connected {
            await Task.yield()
        }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(await service.askCount == 3)
        
        updates.cancel()
        await updates.value
    }
    
    /// In the inbox of the redesign: an app can stop while there are chats.
    @Test(.timeLimit(.minutes(1)))
    func itKeepsAskingAlsoWhenNothingIsInProgress() async {
        let service = StandInService([.success(list(.whatsapp)), .success(stopped(.whatsapp)), .success(list(.whatsapp))])
        let emptyInbox = WitlyEmptyInbox(service: service, isSlackLoginEnabled: false, recentConnections: .init(),
                                         interval: .milliseconds(5), calmInterval: .milliseconds(5))
        
        let updates = Task { await emptyInbox.watch() }
        while await service.askCount < 4 {
            await Task.yield()
        }
        updates.cancel()
        await updates.value
        
        #expect(emptyInbox.report?.stoppedApps() == nil)
        #expect(emptyInbox.report?.connectedApps == [.whatsapp])
    }
    
    /// A stopped app is asked about often, so that the notice goes soon after the user has signed in again.
    @Test(.timeLimit(.minutes(1)))
    func aStoppedAppIsAskedAboutMoreOften() async {
        let service = StandInService([.success(stopped(.whatsapp)), .success(list(.whatsapp))])
        let emptyInbox = WitlyEmptyInbox(service: service, isSlackLoginEnabled: false, recentConnections: .init(),
                                         interval: .milliseconds(5), calmInterval: .seconds(600))
        
        let updates = Task { await emptyInbox.watch() }
        while emptyInbox.report?.connectedApps != [.whatsapp] {
            await Task.yield()
        }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(await service.askCount == 2)
        
        updates.cancel()
        await updates.value
    }
    
    @Test
    func anAnswerThatComesAfterTheFirstChatIsDropped() async {
        let service = StandInService([.success(list())])
        await service.hold()
        let emptyInbox = makeInbox(service)
        let load = Task { await emptyInbox.load() }
        await service.waitUntilAsked()
        
        emptyInbox.reset()
        await service.release()
        await load.value
        
        #expect(emptyInbox.state == nil)
        #expect(emptyInbox.report == nil)
    }
    
    /// Two checks can be on their way at once, for example when the app opens again.
    @Test
    func anEarlierCheckThatAnswersLateStillCounts() async {
        let service = StandInService([.success(list(.whatsapp)), .failure(URLError(.timedOut))])
        await service.hold()
        let emptyInbox = makeInbox(service)
        let first = Task { await emptyInbox.load() }
        await service.waitUntilAsked()
        await service.answerAtOnce(1)
        await emptyInbox.load()
        // It failed, and the first may still bring something.
        #expect(emptyInbox.state?.kind == .unknown)
        
        await service.release()
        await first.value
        #expect(emptyInbox.state?.kind == .connected)
    }
    
    @Test
    func anOldAnswerDoesNotReplaceANewerOne() async {
        let service = StandInService([.success(stopped(.whatsapp)), .success(list(.whatsapp))])
        await service.hold()
        let emptyInbox = makeInbox(service)
        let first = Task { await emptyInbox.load() }
        await service.waitUntilAsked()
        await service.answerAtOnce(1)
        await emptyInbox.load()
        #expect(emptyInbox.state?.kind == .connected)
        
        await service.release()
        await first.value
        #expect(emptyInbox.state?.kind == .connected)
    }
    
    /// VoiceOver says what stands on the page, which has other words in the redesign.
    @Test
    func bringingInIsAnnouncedInTheWordsOfThePage() async {
        let emptyInbox = makeInbox(StandInService([.success(list(.whatsapp, isBackfilling: true)), .success(list(.whatsapp))]))
        #expect(emptyInbox.bringingInTitle(isRedesign: true) == nil)
        await emptyInbox.load()
        #expect(emptyInbox.bringingInTitle(isRedesign: true) == "Bringing in your chats")
        #expect(emptyInbox.bringingInTitle(isRedesign: false) == emptyInbox.state?.title)
        await emptyInbox.load()
        #expect(emptyInbox.bringingInTitle(isRedesign: true) == nil)
        #expect(emptyInbox.bringingInTitle(isRedesign: false) == nil)
    }
    
    // MARK: - Connected apps
    
    @Test
    func takeMeToMyChatsClosesTheSheetOverTheInbox() {
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = makeFlowCoordinator(stackCoordinator)
        var closeCount = 0
        flowCoordinator.startAsRoot { closeCount += 1 }
        #expect(stackCoordinator.rootCoordinator is WitlyPlatformsCoordinator)
        
        stackCoordinator.push(BlankCoordinator())
        flowCoordinator.connectEnded(.skipped)
        #expect(stackCoordinator.stackCoordinators.isEmpty)
        #expect(closeCount == 0)
        
        stackCoordinator.push(BlankCoordinator())
        flowCoordinator.connectEnded(.connected)
        #expect(closeCount == 1)
    }
    
    /// "Reconnect" in the inbox. Back leads to the list.
    @Test
    func aStepOpensAtOnceOverTheList() {
        for (step, count) in [(WitlyConnectedAppsStep.reconnect(.whatsapp), 1), (.retrySetup(.instagram), 1), (nil, 0)] {
            let stackCoordinator = NavigationStackCoordinator()
            let flowCoordinator = makeFlowCoordinator(stackCoordinator)
            flowCoordinator.startAsRoot(opening: step) { }
            #expect(stackCoordinator.rootCoordinator is WitlyPlatformsCoordinator)
            #expect(stackCoordinator.stackCoordinators.count == count)
            #expect(stackCoordinator.stackCoordinators.allSatisfy { $0 is WitlyOnboardingConnectCoordinator })
        }
    }
    
    /// "Reconnect" on Flirting, which is in the settings. Back leads to the list, and from there to Flirting.
    @Test
    func aStepOpensAtOnceOverTheListInSettings() {
        for (step, count) in [(WitlyConnectedAppsStep.reconnect(.whatsapp), 1), (nil, 0)] {
            let stackCoordinator = NavigationStackCoordinator()
            let flirting = BlankCoordinator()
            stackCoordinator.setRootCoordinator(BlankCoordinator())
            stackCoordinator.push(flirting)
            let flowCoordinator = makeFlowCoordinator(stackCoordinator)
            
            flowCoordinator.start(opening: step)
            
            let pages = stackCoordinator.stackCoordinators
            #expect(pages.first === flirting)
            #expect(pages.dropFirst().first is WitlyPlatformsCoordinator)
            #expect(pages.dropFirst(2).count == count)
            #expect(pages.dropFirst(2).allSatisfy { $0 is WitlyOnboardingConnectCoordinator })
        }
    }
    
    @Test
    func takeMeToMyChatsGoesBackToTheListInSettings() {
        let stackCoordinator = NavigationStackCoordinator()
        stackCoordinator.setRootCoordinator(BlankCoordinator())
        let flowCoordinator = makeFlowCoordinator(stackCoordinator)
        flowCoordinator.start()
        stackCoordinator.push(BlankCoordinator())
        
        flowCoordinator.connectEnded(.connected)
        
        #expect(stackCoordinator.stackCoordinators.count == 1)
        #expect(stackCoordinator.stackCoordinators.last is WitlyPlatformsCoordinator)
    }
    
    @Test
    func closingConnectedAppsTellsTheInbox() {
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = makeFlowCoordinator(stackCoordinator)
        flowCoordinator.startAsRoot { }
        var closeCount = 0
        let cancellable = NotificationCenter.default.publisher(for: .witlyConnectedAppsClosed).sink { _ in closeCount += 1 }
        
        stackCoordinator.stop()
        
        #expect(closeCount == 1)
        cancellable.cancel()
    }
    
    @Test
    func theConnectStepSaysHowItEnded() {
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession())
        var actions: [WitlyOnboardingConnectViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        
        viewModel.process(viewAction: .skip)
        viewModel.process(viewAction: .finish)
        
        #expect(actions == [.skipped, .connected])
        cancellable.cancel()
    }
    
    // MARK: - Helpers
    
    /// The apps that aren't named were never connected.
    private func state(_ statuses: [WitlyPlatform: WitlyPlatformStatus],
                       connectable: Set<WitlyPlatform> = Set(WitlyPlatform.allCases)) -> WitlyEmptyInboxState {
        let others = WitlyPlatform.allCases.map { ($0, WitlyPlatformStatus.notConfigured) }
        return .init(statuses: statuses.merging(others) { status, _ in status }, connectable: connectable)
    }
    
    private func list(_ connected: WitlyPlatform..., isBackfilling: Bool = false) -> WitlyBridgeList {
        .init(entries: connected.map {
            .platform($0, .init(deploy: .ready, registration: .registered, login: .connected, remote: .connected,
                                statusStale: false, backfilling: isBackfilling))
        })
    }
    
    private func stopped(_ platform: WitlyPlatform) -> WitlyBridgeList {
        .init(entries: [.platform(platform, .init(deploy: .ready, registration: .registered, login: .loggedOut, remote: .badCredentials, statusStale: false))])
    }
    
    private func makeInbox(_ service: StandInService, recentConnections: WitlyRecentConnections = .init()) -> WitlyEmptyInbox {
        .init(service: service, isSlackLoginEnabled: false, recentConnections: recentConnections, interval: .milliseconds(5))
    }
    
    private func makeFlowCoordinator(_ stackCoordinator: NavigationStackCoordinator) -> WitlyPlatformsFlowCoordinator {
        .init(navigationStackCoordinator: stackCoordinator, witlySession: WitlySession(), matrixDeviceID: nil,
              appsWithChats: Just([]).eraseToAnyPublisher(), diagnostics: .unavailable, service: StandInService([.success(list())]))
    }
}

private final class BlankCoordinator: CoordinatorProtocol { }

/// Answers in order, and then with the last one again.
private actor StandInService: WitlyPlatformsService {
    private let answers: [Result<WitlyBridgeList, Error>]
    private var isHeld = false
    /// Which question is answered at once although the others are held.
    private var answeredAtOnce: Int?
    private(set) var askCount = 0
    
    init(_ answers: [Result<WitlyBridgeList, Error>]) {
        self.answers = answers
    }
    
    func hold() {
        isHeld = true
    }
    
    func release() {
        isHeld = false
    }
    
    func answerAtOnce(_ index: Int) {
        answeredAtOnce = index
    }
    
    func waitUntilAsked() async {
        while askCount == 0 {
            await Task.yield()
        }
    }
    
    func bridgeList() async throws -> WitlyBridgeList {
        let index = askCount
        askCount += 1
        while isHeld, index != answeredAtOnce {
            await Task.yield()
        }
        return try answers[min(index, answers.count - 1)].get()
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        throw URLError(.unsupportedURL)
    }
    
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        throw URLError(.unsupportedURL)
    }
}
