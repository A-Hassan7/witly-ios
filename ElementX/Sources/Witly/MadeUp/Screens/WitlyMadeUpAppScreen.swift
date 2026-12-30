//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The whole app on the invented chats, in the bottom bar with `WITLY_BAR=1`. A subclass opens it on one of its screens.
class WitlyMadeUpAppScreen: WitlyMadeUpScreen {
    private static var session: UserSessionFlowCoordinator?
    
    override class var name: String {
        "app"
    }
    
    /// What to open. Nil for the inbox.
    var route: AppRoute? {
        nil
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let appSettings = context.appSettings
        appSettings.hasRunIdentityConfirmationOnboarding = true
        appSettings.hasRunNotificationPermissionsOnboarding = true
        appSettings.analyticsConsentState = .optedOut
        
        let appMediator = AppMediatorMock(.init())
        appMediator.windowManager = context.windowManager
        let flowParameters = CommonFlowParameters(userSession: UserSessionMock(.init(clientProxy: WitlyMadeUp.clientProxy)),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  elementCallService: ElementCallServiceMock(.init()),
                                                  timelineControllerFactory: WitlyMadeUp.timelineControllerFactory,
                                                  emojiProvider: EmojiProvider(appSettings: appSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(),
                                                  appMediator: appMediator,
                                                  appSettings: appSettings,
                                                  appHooks: AppHooks(),
                                                  analytics: context.analytics,
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  notificationManager: NotificationManagerMock(),
                                                  stateMachineFactory: StateMachineFactory())
        let session = UserSessionFlowCoordinator(isNewLogin: false, navigationRootCoordinator: context.navigationRootCoordinator,
                                                 appLockService: AppLockService(keychainController: KeychainControllerMock(), appSettings: appSettings),
                                                 flowParameters: flowParameters)
        Self.session = session
        session.start()
        if let route {
            session.handleAppRoute(route, animated: false)
        }
        return nil
    }
}
#endif
