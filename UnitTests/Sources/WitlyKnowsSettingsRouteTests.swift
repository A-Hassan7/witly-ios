//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import SwiftUI
import Testing

/// What Witly knows with more than a few chats, and a backend that takes a moment.
///
/// These caught a crash that only optimised builds have, so run them in Release too when `WitlyKnowsLoader` changes:
/// `xcodebuild test -scheme UnitTests -configuration Release ENABLE_TESTABILITY=YES -only-testing:UnitTests/WitlyKnowsSettingsRouteTests`
@MainActor
struct WitlyKnowsSettingsRouteTests {
    @Test
    func openingItFromSettingsShowsEveryChat() async throws {
        let service = SlowContextService()
        let directory = makeDirectory(count: 60)
        let appLock = AppLockServiceMock.mock(pinCode: nil)
        appLock.verifyDeviceOwnerReasonReturnValue = .verified
        let knows = WitlyKnows(lock: .init(appLockService: appLock, notificationCenter: NotificationCenter()),
                               loader: .init(service: service, directory: directory))
        let root = NavigationRootCoordinator()
        let flow = makeSession(root: root, appLock: appLock, knows: knows)
        flow.start()
        let window = try show(root)
        defer { window.isHidden = true }
        
        flow.handleAppRoute(.settings, animated: false)
        var settings: SettingsScreenCoordinator?
        try await waitUntil {
            settings = stack(in: root)?.rootCoordinator as? SettingsScreenCoordinator
            return settings != nil
        }
        // What a tap on the row sends.
        let screen = try #require(settings)
        let viewModel = try #require(Mirror(reflecting: screen).descendant("viewModel") as? SettingsScreenViewModelProtocol)
        viewModel.context.send(viewAction: .witlyKnows)
        
        try await waitUntil { stack(in: root)?.stackCoordinators.count == 1 }
        try await waitUntil { service.answered >= directory.chats.count }
        // Those that failed are asked for again, the others are there already.
        let overview = try await knows.loader.overview()
        #expect(overview.entries.count == directory.chats.count)
        withExtendedLifetime(flow) { }
    }
    
    @Test
    func aGroupWithManyPeopleLoads() async throws {
        let directory = makeDirectory(count: 60)
        let loader = WitlyKnowsLoader(service: SlowContextService(), directory: directory)
        
        let people = try await loader.people(in: "!group:example.com")
        
        #expect(people.talkMost.count + people.alsoHere.count == 40)
        #expect(people.others.count == 20)
    }
    
    // MARK: - Helpers
    
    private func makeDirectory(count: Int) -> WitlyPreviewKnowsDirectory {
        let numbers = Array(0..<count)
        return .init(chats: numbers.map { .init(id: "!\($0):example.com", name: "Person \($0)",
                                                avatar: .room(id: "!\($0):example.com", name: "Person \($0)", avatarURL: nil),
                                                contactID: "@\($0):example.com") },
                     members: ["!group:example.com": numbers.map { .init(id: "@\($0):example.com", name: "Person \($0)") }])
    }
    
    private func makeSession(root: NavigationRootCoordinator, appLock: AppLockServiceMock, knows: WitlyKnows) -> UserSessionFlowCoordinator {
        let clientProxy = ClientProxyMock(.init(userID: "@me:example.com", roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded([])))))
        let appSettings = AppSettings.volatile()
        let parameters = CommonFlowParameters(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                              bugReportService: BugReportServiceMock(.init()),
                                              elementCallService: ElementCallServiceMock(.init()),
                                              timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                              emojiProvider: EmojiProvider(appSettings: appSettings),
                                              linkMetadataProvider: LinkMetadataProvider(),
                                              appMediator: AppMediatorMock(.init()),
                                              appSettings: appSettings,
                                              appHooks: AppHooks(),
                                              analytics: AnalyticsServiceMock(.init()),
                                              userIndicatorController: UserIndicatorControllerMock(),
                                              notificationManager: NotificationManagerMock(),
                                              stateMachineFactory: PublishedStateMachineFactory(),
                                              witlyAssistant: .inert(knows: knows))
        return UserSessionFlowCoordinator(isNewLogin: false, navigationRootCoordinator: root, appLockService: appLock, flowParameters: parameters)
    }
    
    /// The list only loads once it is on screen.
    private func show(_ root: NavigationRootCoordinator) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: root.toPresentable())
        window.isHidden = false
        return window
    }
    
    private func stack(in root: NavigationRootCoordinator) -> NavigationStackCoordinator? {
        let tabs = root.rootCoordinator as? NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>
        return tabs?.sheetCoordinator as? NavigationStackCoordinator
    }
}

/// Knows something about every chat, but fails for one of three the first time.
private final nonisolated class SlowContextService: WitlyContextServiceProtocol {
    private let asked = OSAllocatedUnfairLock(initialState: Set<String>())
    var answered: Int {
        asked.withLock { $0.count }
    }
    
    func notes() async throws -> [WitlyContextNote] {
        try await Task.sleep(for: .milliseconds(3))
        return []
    }
    
    func save(_ note: WitlyContextNote) async throws { }
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        throw CancellationError()
    }
    
    func forget(roomID: String, id: String?, code: String) async throws {
        throw CancellationError()
    }
    
    func offChats() async throws -> [String] {
        []
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        .sample
    }
    
    func turnOff(roomID: String, code: String) async throws { }
    
    func turnOn(roomID: String) async throws { }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        ""
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try await Task.sleep(for: .milliseconds(Int.random(in: 1...6)))
        let isFirst = asked.withLock { $0.insert(roomID).inserted }
        if isFirst, let number = Int(roomID.filter(\.isNumber)), number.isMultiple(of: 3) {
            throw CocoaError(.coderInvalidValue)
        }
        return .init(sections: ["tone": [.init(text: "Likes tea", isGuess: false, sources: [], lastSeen: nil)]])
    }
    
    func summary() async throws -> WitlyContextSections {
        try await Task.sleep(for: .milliseconds(3))
        return .init()
    }
}
