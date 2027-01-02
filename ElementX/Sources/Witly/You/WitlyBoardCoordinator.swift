//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

extension WitlyRedesign {
    /// The Board in place of Element's settings list. Off in the normal app. A debug build can be started with `WITLY_BOARD=1`.
    static let showsBoard = isOn("WITLY_BOARD")
}

struct WitlyBoardCoordinatorParameters {
    let navigationStackCoordinator: NavigationStackCoordinator
    let userSession: UserSessionProtocol
    let appLockService: AppLockServiceProtocol
    let analytics: AnalyticsServiceProtocol
    let assistant: WitlyAssistant
    let isBugReportServiceEnabled: Bool
    let userIndicatorController: UserIndicatorControllerProtocol
    var showsWitlyInChat = WitlyRedesign.showsWitlyInChat
    var hasDeveloperOptions = WitlyDevOnly.showsDeveloperOptions
    var notificationCenter: UserNotificationCenterProtocol = UNUserNotificationCenter.current()
    var platformsService: WitlyPlatformsService = AGChatAPIClient(session: WitlySession())
    var devicesService: WitlyDevicesService = AGChatAPIClient(session: WitlySession())
    var accountService: WitlyAccountServiceProtocol = WitlyAccountService(session: WitlySession())
    var recoveryStorage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore()
    var showsAskPage = WitlyRedesign.showsAskPage
    var checkSavedCopy: (ClientProxyProtocol) async -> WitlySavedRecoveryCode.Copy = { await WitlySavedRecoveryCode.copy(for: $0) }
    var readMarksService: WitlyReadMarksService = AGChatAPIClient(session: WitlySession())
    var readMarksDefaults: UserDefaults? = .standard
    var lateTaps = WitlyLateTaps.shared
}

/// The Board and the pages of its own: Find a setting, AI credits and Your rules. For every other page it sends the action
/// that Element's settings list sends.
final class WitlyBoardCoordinator: CoordinatorProtocol {
    /// Long enough for the settings to be gone, as in `WitlyAssistantNavigator`.
    private static let sheetDismissal = Duration.milliseconds(600)
    
    private let parameters: WitlyBoardCoordinatorParameters
    private let model: WitlyBoardModel
    private lazy var pages = WitlyYouPages(parameters: parameters, model: model) { [weak self] in self?.open($0) }
    private var knowsFlowCoordinator: WitlyKnowsFlowCoordinator?
    private var inChatFlowCoordinator: WitlyInChatFlowCoordinator?
    
    private let actionsSubject: PassthroughSubject<SettingsScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SettingsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// Those that this build doesn't have, that Developer options hide, or that aren't on their page.
    var hiddenSettings: Set<WitlySetting> {
        var hidden = Set<WitlySetting>()
        if !parameters.isBugReportServiceEnabled {
            hidden.insert(.report)
        }
        if !parameters.hasDeveloperOptions || !parameters.userSession.userSettings.app.developerOptionsEnabled {
            hidden.insert(.developerOptions)
        }
        if !parameters.showsWitlyInChat || !parameters.assistant.styleControls.showsFlirting {
            hidden.insert(.flirting)
        }
        if pages.readMarks.isMissing || model.hasNoApps {
            hidden.insert(.reads)
        }
        return hidden
    }
    
    init(parameters: WitlyBoardCoordinatorParameters) {
        self.parameters = parameters
        model = WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                                notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                credits: parameters.assistant.credits, devicesService: parameters.devicesService,
                                recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage),
                                codeReminder: parameters.userSession.clientProxy.witlyCodeReminder,
                                checkSavedCopy: { await parameters.checkSavedCopy(parameters.userSession.clientProxy) })
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyBoardScreen(model: model, assistant: parameters.assistant, onOpen: { [weak self] in self?.open($0) }, onOpenNeed: { [weak self] in self?.openNeed($0) },
                                 onFind: { [weak self] in self?.find() }))
    }
    
    func openNeed(_ need: WitlyBoardModel.Need) {
        if let step = need.step {
            restRows()
            actionsSubject.send(.witlyPlatforms(opening: step))
        } else {
            open(need.setting)
        }
    }
    
    func open(_ setting: WitlySetting) {
        restRows()
        guard !pages.open(setting) else { return }
        switch setting {
        case .rules: openRules()
        case .flirting: openFlirting()
        case .credits, .creations, .pastQuestions: openCredits()
        case .notifications, .sound, .allChats: actionsSubject.send(.notifications)
        case .knows: actionsSubject.send(.witlyKnows)
        case .connectedApps, .slack, .whatsapp, .instagram: actionsSubject.send(.witlyPlatforms())
        case .look: actionsSubject.send(.witlyAppearance)
        case .privacy, .reads: actionsSubject.send(.witlyPrivacySecurity)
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
    
    /// The settings are a sheet, which nothing else can be shown over. So this closes them first.
    func ask(about roomID: String) {
        actionsSubject.send(.dismiss)
        Task { [assistant = parameters.assistant] in
            try? await Task.sleep(for: Self.sheetDismissal)
            assistant.actions.send(.showConversation(.room(id: roomID)))
        }
    }
    
    /// The user's profile, in place of Element's page.
    func profilePage(_ context: UserDetailsEditScreenViewModel.Context) -> AnyView {
        pages.profilePage(context)
    }
    
    /// In place of today's page, whose coordinator logs out and opens the deletion.
    func accountPage(_ context: WitlyAccountManagementScreenViewModel.Context) -> AnyView {
        AnyView(WitlyAccountScreen(context: context, model: model, accountService: parameters.accountService) { [weak self] in self?.open($0) })
    }
    
    /// In place of today's page, whose coordinator ends the session when this device was signed out elsewhere.
    func devicesPage(_ context: WitlyDevicesViewModelType.Context) -> AnyView {
        AnyView(WitlyYourDevicesScreen(context: context) { [weak self] in self?.open(.knows) })
    }
    
    /// - Parameter onClose: the page was closed, by the user or with everything else here.
    func openCredits(onClose: (() -> Void)? = nil) {
        push(.credits, WitlyCreditsScreen(model: model, assistant: parameters.assistant,
                                          onPastQuestions: parameters.showsAskPage ? { [weak self] in self?.openPastQuestions() } : nil), onClose: onClose)
    }
    
    /// From the AI credits, in place of today's sheet.
    func openPastQuestions() {
        // A second quick tap.
        guard !isInFront(.pastQuestions) else { return }
        let assistant = parameters.assistant
        push(.pastQuestions, WitlyPastQuestionsPage(list: .init(conversation: assistant.conversation(for: .inbox), assistant: assistant)) { [weak self] in
            self?.showPastQuestion()
        })
    }
    
    /// The one that the user chose is in the conversation of the tab Ask Witly.
    func showPastQuestion() {
        // They may have gone back while it was loading.
        guard isInFront(.pastQuestions) else { return }
        parameters.navigationStackCoordinator.pop(animated: false)
        parameters.assistant.actions.send(.showConversation(.inbox))
    }
    
    // MARK: - Private
    
    private func isInFront(_ page: WitlyBoardPageCoordinator.Page) -> Bool {
        (parameters.navigationStackCoordinator.stackCoordinators.last as? WitlyBoardPageCoordinator)?.page == page
    }
    
    /// Every row of You that opens a page, and of the pages behind it, comes through here. Until that page stands a tap on another row would open a second one.
    private func restRows() {
        parameters.lateTaps.stop(for: WitlyRestTime.page)
    }
    
    private func find() {
        restRows()
        push(.find, WitlyFindSettingScreen(styleControls: parameters.assistant.styleControls) { [weak self] in
            self?.hiddenSettings ?? []
        } onOpen: { [weak self] in
            self?.open($0)
        })
    }
    
    private func openRules() {
        // A second quick tap. The page needs its coordinator to go when the lock closes.
        guard knowsFlowCoordinator?.hasScreens != true else { return }
        let knowsFlowCoordinator = WitlyKnowsFlowCoordinator(navigationStackCoordinator: parameters.navigationStackCoordinator,
                                                             knows: parameters.assistant.knows, mediaProvider: parameters.userSession.mediaProvider)
        self.knowsFlowCoordinator = knowsFlowCoordinator
        knowsFlowCoordinator.onRulesSaved = { [userIndicatorController = parameters.userIndicatorController] in
            userIndicatorController.submitIndicator(.init(title: UntranslatedL10n.screenWitlySettingsSaved, icon: \.check))
        }
        knowsFlowCoordinator.open(.rules)
    }
    
    private func openFlirting() {
        guard parameters.assistant.styleControls.showsFlirting else { return }
        // A second quick tap. The page needs its coordinator to open a chat.
        guard inChatFlowCoordinator?.hasScreens != true else { return }
        let assistant = parameters.assistant
        let flowCoordinator = WitlyInChatFlowCoordinator(navigationStackCoordinator: parameters.navigationStackCoordinator,
                                                         assistant: assistant, mediaProvider: parameters.userSession.mediaProvider,
                                                         onConnectApp: { [weak self] in self?.actionsSubject.send(.witlyPlatforms(opening: $0)) },
                                                         onAsk: { [weak self] in self?.ask(about: $0) },
                                                         onShowIdeas: { assistant.showIdeas(in: $0) },
                                                         findField: WitlyIdeaCard.findField(clientProxy: parameters.userSession.clientProxy))
        inChatFlowCoordinator = flowCoordinator
        let directory = WitlyKnowsDirectory(clientProxy: parameters.userSession.clientProxy)
        flowCoordinator.openFlirting(appsWithChats: parameters.userSession.clientProxy.witlyAppsWithChats) { directory.chats }
    }
    
    private func push(_ page: WitlyBoardPageCoordinator.Page, _ view: some View, onClose: (() -> Void)? = nil) {
        parameters.navigationStackCoordinator.push(WitlyBoardPageCoordinator(page: page, view: AnyView(view)), dismissalCallback: onClose)
    }
}

/// A page of the Board's own.
final class WitlyBoardPageCoordinator: CoordinatorProtocol {
    enum Page: Equatable {
        case find
        case credits
        case pastQuestions
        /// One of `WitlyYouPages`.
        case setting(WitlySetting)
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
