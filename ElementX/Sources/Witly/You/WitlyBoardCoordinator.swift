//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

extension WitlyRedesign {
    /// The Board in place of Element's settings list. Off in every build. A debug build can be started with `WITLY_BOARD=1`.
    static let showsBoard = isOn("WITLY_BOARD")
}

struct WitlyBoardCoordinatorParameters {
    let navigationStackCoordinator: NavigationStackCoordinator
    let userSession: UserSessionProtocol
    let appSettings: AppSettings
    let appLockService: AppLockServiceProtocol
    let assistant: WitlyAssistant
    let isBugReportServiceEnabled: Bool
    let userIndicatorController: UserIndicatorControllerProtocol
    var notificationCenter: UserNotificationCenterProtocol = UNUserNotificationCenter.current()
    var platformsService: WitlyPlatformsService = AGChatAPIClient(session: WitlySession())
    var devicesService: WitlyDevicesService = AGChatAPIClient(session: WitlySession())
    var accountService: WitlyAccountServiceProtocol = WitlyAccountService(session: WitlySession())
    var recoveryStorage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore()
}

/// The Board and the pages of its own: Find a setting, AI credits and Your rules. For every other page it sends the action
/// that Element's settings list sends.
final class WitlyBoardCoordinator: CoordinatorProtocol {
    /// Long enough for the settings to be gone, as in `WitlyAssistantNavigator`.
    private static let sheetDismissal = Duration.milliseconds(600)
    
    private let parameters: WitlyBoardCoordinatorParameters
    private let model: WitlyBoardModel
    // periphery:ignore - retaining purpose
    private var knowsFlowCoordinator: WitlyKnowsFlowCoordinator?
    // periphery:ignore - retaining purpose
    private var inChatFlowCoordinator: WitlyInChatFlowCoordinator?
    
    private let actionsSubject: PassthroughSubject<SettingsScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SettingsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// Those that this build doesn't have.
    var hiddenSettings: Set<WitlySetting> {
        var hidden = Set<WitlySetting>()
        if !parameters.isBugReportServiceEnabled {
            hidden.insert(.report)
        }
        if !parameters.appSettings.developerOptionsEnabled {
            hidden.insert(.developerOptions)
        }
        if !WitlyRedesign.showsWitlyInChat {
            hidden.insert(.flirting)
        }
        return hidden
    }
    
    init(parameters: WitlyBoardCoordinatorParameters) {
        self.parameters = parameters
        model = WitlyBoardModel(userSession: parameters.userSession, appSettings: parameters.appSettings, appLockService: parameters.appLockService,
                                notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                accountService: parameters.accountService, devicesService: parameters.devicesService,
                                recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage))
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyBoardScreen(model: model, onOpen: { [weak self] in self?.open($0) }, onFind: { [weak self] in self?.find() }))
    }
    
    func open(_ setting: WitlySetting) {
        switch setting {
        case .rules: openRules()
        case .flirting: openFlirting()
        case .credits, .creations, .pastQuestions: openCredits()
        case .notifications, .sound, .allChats: actionsSubject.send(.notifications)
        case .knows: actionsSubject.send(.witlyKnows)
        case .connectedApps, .slack, .whatsapp, .instagram: actionsSubject.send(.witlyPlatforms)
        case .look: actionsSubject.send(.witlyAppearance)
        case .privacy: actionsSubject.send(.witlyPrivacySecurity)
        case .blocked: actionsSubject.send(.blockedUsers)
        case .lock: actionsSubject.send(.appLock)
        case .recovery: actionsSubject.send(.secureBackup)
        case .account, .deleteAccount: actionsSubject.send(.witlyAccountManagement)
        case .devices: actionsSubject.send(.witlyDevices)
        case .profile, .status: actionsSubject.send(.userDetails)
        case .help: actionsSubject.send(.about)
        case .report: actionsSubject.send(.bugReport)
        case .developerOptions: actionsSubject.send(.developerOptions)
        }
    }
    
    // MARK: - Private
    
    private func find() {
        push(.find, WitlyFindSettingScreen(hidden: hiddenSettings) { [weak self] in self?.open($0) })
    }
    
    private func openCredits() {
        push(.credits, WitlyCreditsScreen(model: model, assistant: parameters.assistant))
    }
    
    private func openRules() {
        let knowsFlowCoordinator = WitlyKnowsFlowCoordinator(navigationStackCoordinator: parameters.navigationStackCoordinator,
                                                             knows: parameters.assistant.knows, mediaProvider: parameters.userSession.mediaProvider)
        self.knowsFlowCoordinator = knowsFlowCoordinator
        knowsFlowCoordinator.onRulesSaved = { [userIndicatorController = parameters.userIndicatorController] in
            userIndicatorController.submitIndicator(.init(title: UntranslatedL10n.screenWitlySettingsSaved, icon: \.check))
        }
        knowsFlowCoordinator.open(.rules)
    }
    
    /// The settings are a sheet, which nothing else can be shown over. So what leads out of them closes them first.
    private func openFlirting() {
        let assistant = parameters.assistant
        let flowCoordinator = WitlyInChatFlowCoordinator(navigationStackCoordinator: parameters.navigationStackCoordinator,
                                                         assistant: assistant, mediaProvider: parameters.userSession.mediaProvider,
                                                         onConnectApp: { [weak self] in self?.open(.connectedApps) },
                                                         onAsk: { [weak self] roomID in
                                                             self?.actionsSubject.send(.dismiss)
                                                             Task {
                                                                 try? await Task.sleep(for: Self.sheetDismissal)
                                                                 assistant.actions.send(.showConversation(.room(id: roomID)))
                                                             }
                                                         },
                                                         onShowIdeas: { assistant.showIdeas(in: $0) })
        inChatFlowCoordinator = flowCoordinator
        let directory = WitlyKnowsDirectory(clientProxy: parameters.userSession.clientProxy)
        flowCoordinator.openFlirting { directory.chats }
    }
    
    private func push(_ page: WitlyBoardPageCoordinator.Page, _ view: some View) {
        parameters.navigationStackCoordinator.push(WitlyBoardPageCoordinator(page: page, view: AnyView(view)))
    }
}

/// A page of the Board's own.
final class WitlyBoardPageCoordinator: CoordinatorProtocol {
    enum Page {
        case find
        case credits
    }
    
    let page: Page
    private let view: AnyView
    
    init(page: Page, view: AnyView) {
        self.page = page
        self.view = view
    }
    
    func toPresentable() -> AnyView {
        view
    }
}
