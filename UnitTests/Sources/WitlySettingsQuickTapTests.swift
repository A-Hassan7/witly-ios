//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

/// Two quick taps on a row of Settings whose page needs its flow coordinator.
struct WitlySettingsQuickTapTests {
    private let stack = NavigationStackCoordinator()
    
    @Test("A second quick tap on Connected apps opens nothing more, and the rows of the list still work")
    func connectedApps() throws {
        let settings = makeSettings()
        #expect(stack.stackCoordinators.isEmpty)
        
        settings.presentWitlyPlatforms()
        settings.presentWitlyPlatforms()
        #expect(stack.stackCoordinators.count == 1)
        
        let list = try #require(stack.stackCoordinators.first as? WitlyPlatformsCoordinator)
        list.context.send(viewAction: .openPage(.whatsapp))
        #expect(stack.stackCoordinators.count == 2)
        settings.presentWitlyPlatforms()
        #expect(stack.stackCoordinators.count == 2, "The list is still open below the page of the app")
        
        stack.popToRoot(animated: false)
        #expect(stack.stackCoordinators.isEmpty)
        settings.presentWitlyPlatforms()
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    @Test("A second quick tap on the recovery code opens nothing more")
    func recoveryCode() {
        let settings = makeSettings()
        #expect(stack.stackCoordinators.isEmpty)
        
        settings.handleAppRoute(.chatBackupSettings, animated: false)
        settings.handleAppRoute(.chatBackupSettings, animated: false)
        #expect(stack.stackCoordinators.count == 1)
        #expect(stack.stackCoordinators.first is SecureBackupScreenCoordinator)
        
        stack.pop(animated: false)
        #expect(stack.stackCoordinators.isEmpty)
        settings.handleAppRoute(.chatBackupSettings, animated: false)
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    @Test("A second quick tap on Report a problem opens nothing more")
    func reportAProblem() {
        let settings = makeSettings()
        #expect(stack.stackCoordinators.isEmpty)
        
        settings.presentBugReport()
        settings.presentBugReport()
        #expect(stack.stackCoordinators.count == 1)
        #expect(stack.stackCoordinators.first is BugReportScreenCoordinator)
        
        stack.pop(animated: false)
        #expect(stack.stackCoordinators.isEmpty)
        settings.presentBugReport()
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    // MARK: - Private
    
    /// Its root is a stand-in for the settings list.
    private func makeSettings() -> SettingsFlowCoordinator {
        stack.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@me:example.com"))))
        let flowParameters = CommonFlowParameters(userSession: userSession,
                                                  availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                  emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                  appMediator: AppMediatorMock(.init()),
                                                  analytics: AnalyticsServiceMock(.init()),
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  stateMachineFactory: StateMachineFactory())
        return SettingsFlowCoordinator(appLockService: AppLockServiceMock(), isInSecondaryWindow: false,
                                       navigationStackCoordinator: stack, flowParameters: flowParameters)
    }
}
