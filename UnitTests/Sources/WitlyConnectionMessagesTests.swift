//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Testing

/// Element's messages over the app about the connection stay away while a page that can be seen says the same.
struct WitlyConnectionMessagesTests {
    private let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
    private let server = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
    private let loading = CurrentValueSubject<ClientProxyLoadingState, Never>(.notLoading)
    private let said = CurrentValueSubject<WitlyNoSignal.Said, Never>(.nothing)
    private let messages = Messages()
    private let coordinator: UserSessionFlowCoordinator
    
    init() {
        let clientProxy = ClientProxyMock(.init(userID: "@me:example.com", deviceID: "ME", roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded([])))))
        clientProxy.homeserverReachabilityPublisher = server.asCurrentValuePublisher()
        clientProxy.loadingStatePublisher = loading.asCurrentValuePublisher()
        let appMediator = AppMediatorMock(.init())
        appMediator.networkMonitor = NetworkMonitorMock(.init(reachabilityPublisher: network.asCurrentValuePublisher()))
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        let userIndicatorController = UserIndicatorControllerMock()
        userIndicatorController.submitIndicatorDelayClosure = { [messages] indicator, _ in messages.shown[indicator.id] = indicator.title }
        userIndicatorController.retractIndicatorWithIdClosure = { [messages] id in messages.shown[id] = nil }
        let flowParameters = CommonFlowParameters(userSession: userSession,
                                                  availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                  emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                  appMediator: appMediator,
                                                  analytics: AnalyticsServiceMock(.init()),
                                                  userIndicatorController: userIndicatorController,
                                                  stateMachineFactory: StateMachineFactory())
        coordinator = UserSessionFlowCoordinator(isNewLogin: false,
                                                 navigationRootCoordinator: NavigationRootCoordinator(),
                                                 appLockService: AppLockServiceMock(),
                                                 flowParameters: flowParameters,
                                                 witlySaidByPages: said.eraseToAnyPublisher())
        coordinator.start()
    }
    
    @Test("\"Server unreachable\" goes while an open chat says it, and is back once something covers the name")
    func serverUnreachable() async throws {
        server.send(.unreachable)
        try await waitUntil(shows: "Server unreachable")
        said.send(.everything)
        try await waitUntil(shows: nil)
        said.send(.nothing)
        try await waitUntil(shows: "Server unreachable")
        server.send(.reachable)
        try await waitUntil(shows: nil)
    }
    
    @Test("Chats only says that there is no signal, so \"Server unreachable\" and \"Syncing\" show over it")
    func inChats() async throws {
        said.send(.noSignal)
        network.send(.unreachable)
        try await settle()
        #expect(messages.shown.isEmpty)
        
        server.send(.unreachable)
        network.send(.reachable)
        try await waitUntil(shows: "Server unreachable")
        server.send(.reachable)
        try await waitUntil(shows: nil)
        loading.send(.loading)
        try await waitUntil(shows: "Syncing")
    }
    
    @Test("\"Offline\" goes while an open chat says it, and is back once something covers the name")
    func offline() async throws {
        network.send(.unreachable)
        try await waitUntil(shows: "Offline")
        said.send(.everything)
        try await waitUntil(shows: nil)
        said.send(.nothing)
        try await waitUntil(shows: "Offline")
    }
    
    @Test("\"Syncing\" goes while an open chat says it, is back once something covers the name, and ends as before")
    func syncing() async throws {
        loading.send(.loading)
        try await waitUntil(shows: "Syncing")
        said.send(.everything)
        try await waitUntil(shows: nil)
        said.send(.nothing)
        try await waitUntil(shows: "Syncing")
        loading.send(.notLoading)
        try await waitUntil(shows: nil)
        // Nothing is wrong any more, so covering the name shows nothing.
        said.send(.everything)
        said.send(.nothing)
        try await settle()
        #expect(messages.shown.isEmpty)
    }
    
    @Test("Trouble that starts in an open chat never shows a message, not even for a moment")
    func startsInAChat() async throws {
        said.send(.everything)
        try await settle()
        messages.all = []
        server.send(.unreachable)
        try await settle()
        network.send(.unreachable)
        try await settle()
        network.send(.reachable)
        server.send(.reachable)
        loading.send(.loading)
        try await settle()
        #expect(messages.all.isEmpty)
    }
    
    // MARK: - Helpers
    
    private final class Messages {
        var all: [String] = []
        var shown: [String: String] = [:] {
            didSet {
                all += shown.values.filter { !oldValue.values.contains($0) }
            }
        }
    }
    
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(100))
    }
    
    /// The only message, or none.
    private func waitUntil(shows title: String?) async throws {
        let titles = title.map { [$0] } ?? []
        for _ in 0..<300 where Array(messages.shown.values) != titles {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(Array(messages.shown.values) == titles)
    }
}
