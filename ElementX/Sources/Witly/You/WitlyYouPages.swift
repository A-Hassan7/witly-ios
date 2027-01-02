//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Opens the pages behind the Board that have the redesign's look. Each shows what today's page does, through the same view
/// model. For the others `open` says no, and the Board sends the action of Element's settings list.
final class WitlyYouPages {
    private let parameters: WitlyBoardCoordinatorParameters
    private let model: WitlyBoardModel
    private let onOpen: (WitlySetting) -> Void
    /// Kept after its page is closed, as a choice may still be on its way to the server.
    let readMarks: WitlyReadMarksModel
    
    private lazy var rules = WitlyNotificationRules(clientProxy: parameters.userSession.clientProxy)
    private lazy var notifications = NotificationSettingsScreenViewModel(userSettings: parameters.userSession.userSettings,
                                                                         userNotificationCenter: parameters.notificationCenter,
                                                                         notificationToneManager: NotificationToneManager(userSettings: parameters.userSession.userSettings),
                                                                         notificationSettingsProxy: parameters.userSession.clientProxy.notificationSettings,
                                                                         userIndicatorController: parameters.userIndicatorController,
                                                                         isModallyPresented: false)
    /// Only for the status, which Element has in its settings list. Made before its page is opened, as it asks the server once
    /// whether people can have one, and Profile shows the row only after a yes.
    private let settings: SettingsScreenViewModel
    // Those of the page that was opened last, as a view doesn't keep them.
    private var privacy: WitlyPrivacySecurityScreenViewModel?
    private var analytics: AnalyticsSettingsScreenViewModel?
    
    /// - Parameter onOpen: for a row that leads to another setting.
    init(parameters: WitlyBoardCoordinatorParameters, model: WitlyBoardModel, onOpen: @escaping (WitlySetting) -> Void) {
        self.parameters = parameters
        self.model = model
        self.onOpen = onOpen
        readMarks = WitlyReadMarksModel(userID: parameters.userSession.clientProxy.userID, service: parameters.readMarksService,
                                        defaults: parameters.readMarksDefaults)
        settings = SettingsScreenViewModel(userSession: parameters.userSession,
                                           availableSessionsPublisher: .init([.init(userSession: parameters.userSession)]),
                                           isInSecondaryWindow: false, userIndicatorController: parameters.userIndicatorController)
    }
    
    /// False for a page that isn't here.
    func open(_ setting: WitlySetting) -> Bool {
        // It has no page of its own.
        let setting = setting == .reads ? .privacy : setting
        // A second quick tap. The page needs the view models that are kept here, and a new page would replace them.
        guard setting != .privacy || !isOpen(.privacy) else { return true }
        guard let page = page(for: setting) else { return false }
        parameters.navigationStackCoordinator.push(WitlyBoardPageCoordinator(page: .setting(setting), view: page))
        return true
    }
    
    func page(for setting: WitlySetting) -> AnyView? {
        switch setting {
        case .notifications:
            notifications.fetchInitialContent()
            return AnyView(WitlyNotificationsScreen(context: notifications.context, rules: rules, mediaProvider: model.mediaProvider, onOpen: onOpen) { [weak self] id in
                Task { await self?.openRule(ofChat: id) }
            })
        case .allChats:
            return AnyView(WitlyAllChatsRuleScreen(rules: rules))
        case .sound:
            return AnyView(WitlySoundScreen(context: notifications.context))
        case .privacy:
            return AnyView(privacyPage())
        case .status:
            return AnyView(WitlyStatusScreen(context: settings.context))
        case .help:
            return AnyView(WitlyHelpScreen(appSettings: parameters.userSession.userSettings.app, canReport: parameters.isBugReportServiceEnabled,
                                           hasDeveloperOptions: parameters.hasDeveloperOptions, onOpen: onOpen))
        default:
            return nil
        }
    }
    
    /// Takes the place of Element's page, whose coordinator opens the photo picker.
    func profilePage(_ context: UserDetailsEditScreenViewModel.Context) -> AnyView {
        AnyView(WitlyProfileScreen(context: context, statusContext: settings.context) { [onOpen] in onOpen(.status) })
    }
    
    // MARK: - Private
    
    private func isOpen(_ setting: WitlySetting) -> Bool {
        parameters.navigationStackCoordinator.stackCoordinators.contains { ($0 as? WitlyBoardPageCoordinator)?.page == .setting(setting) }
    }
    
    private func privacyPage() -> some View {
        let userSession = parameters.userSession
        let userSettings = userSession.userSettings
        let area = WitlyAskArea(userID: userSession.clientProxy.userID, locator: WitlyCoreLocator())
        let privacy = WitlyPrivacySecurityScreenViewModel(userSession: userSession, appSettings: userSettings.app, area: area)
        let analytics = AnalyticsSettingsScreenViewModel(userSettings: userSettings, analytics: parameters.analytics)
        self.privacy = privacy
        self.analytics = analytics
        return WitlyPrivacyScreen(context: privacy.context, analytics: analytics.context,
                                  model: model, readMarks: readMarks, onOpen: onOpen)
    }
    
    /// Element's page for the rule of one chat.
    private func openRule(ofChat id: String) async {
        let clientProxy = parameters.userSession.clientProxy
        guard case let .joined(room) = await clientProxy.roomForIdentifier(id) else { return }
        let coordinator = RoomNotificationSettingsScreenCoordinator(parameters: .init(navigationStackCoordinator: parameters.navigationStackCoordinator,
                                                                                      notificationSettingsProxy: clientProxy.notificationSettings,
                                                                                      roomProxy: room,
                                                                                      displayAsUserDefinedRoomSettings: true))
        parameters.navigationStackCoordinator.push(coordinator)
    }
}
