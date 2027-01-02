//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Takes the user from Witly's screens to the rest of the app and back. `UserSessionFlowCoordinator` owns one.
final class WitlyAssistantNavigator<Tab: Hashable> {
    /// Long enough for a sheet to be gone, as another can't be shown before that.
    private static var sheetDismissal: Duration {
        .milliseconds(600)
    }
    
    /// After that it goes on without knowing that the sheet is gone, rather than do nothing.
    private static var longestSheetDismissal: Duration {
        .seconds(3)
    }
    
    private static var readyToastDuration: Duration {
        .seconds(6)
    }
    
    private let assistant: WitlyAssistant
    private let userSession: UserSessionProtocol
    private let navigationTabCoordinator: NavigationTabCoordinator<Tab>
    private let userIndicatorController: UserIndicatorControllerProtocol
    private let appMediator: AppMediatorProtocol
    private let diagnosticsURL: URL?
    private let makeReport: ((NavigationStackCoordinator) -> BugReportFlowCoordinator)?
    private let askTab: WitlyAskTab?
    private let openRoute: (AppRoute) -> Void
    private let showCredits: () -> Void
    private let showRecoveryCode: () -> Void
    private let forceLogout: () -> Void
    
    private weak var sheetCoordinator: CoordinatorProtocol?
    private var knowsFlowCoordinator: WitlyKnowsFlowCoordinator?
    private var platformsFlowCoordinator: WitlyPlatformsFlowCoordinator?
    private var reportFlowCoordinator: BugReportFlowCoordinator?
    private var cancellables = Set<AnyCancellable>()
    
    /// - Parameter makeReport: "Report a problem" on a stack, nil where Witly can't take reports.
    init(assistant: WitlyAssistant,
         userSession: UserSessionProtocol,
         navigationTabCoordinator: NavigationTabCoordinator<Tab>,
         userIndicatorController: UserIndicatorControllerProtocol,
         appMediator: AppMediatorProtocol,
         diagnosticsURL: URL?,
         makeReport: ((NavigationStackCoordinator) -> BugReportFlowCoordinator)?,
         askTab: WitlyAskTab? = nil,
         openRoute: @escaping (AppRoute) -> Void,
         showCredits: @escaping () -> Void,
         showRecoveryCode: @escaping () -> Void = { },
         forceLogout: @escaping () -> Void) {
        self.assistant = assistant
        self.userSession = userSession
        self.navigationTabCoordinator = navigationTabCoordinator
        self.userIndicatorController = userIndicatorController
        self.appMediator = appMediator
        self.diagnosticsURL = diagnosticsURL
        self.makeReport = makeReport
        self.askTab = askTab
        self.openRoute = openRoute
        self.showCredits = showCredits
        self.showRecoveryCode = showRecoveryCode
        self.forceLogout = forceLogout
    }
    
    func start() {
        guard cancellables.isEmpty else { return }
        assistant.creations.onAvailabilityChange = { WitlyMakeSomething.isAvailable = $0 }
        assistant.makeChatPicker = { [userSession, appMediator, userIndicatorController] in
            .picker(userSession: userSession, appMediator: appMediator, userIndicatorController: userIndicatorController)
        }
        
        assistant.actions
            .sink { [weak self] action in self?.handle(action) }
            .store(in: &cancellables)
        assistant.creations.readyPublisher
            .sink { [weak self] creation in self?.announce(creation) }
            .store(in: &cancellables)
        assistant.knows.lock.events
            .sink { [weak self] event in
                switch event {
                case .refused: self?.userIndicatorController.submitIndicator(.init(title: UntranslatedL10n.screenWitlyKnowsLockFailed))
                case .forgotPIN: self?.forceLogout()
                case .closeScreens: break
                }
            }
            .store(in: &cancellables)
        
        Task { await assistant.refresh() }
    }
    
    /// Makes room for something else that was asked for, such as a chat from a notification.
    func dismissSheet(animated: Bool) {
        guard sheetCoordinator != nil else { return }
        navigationTabCoordinator.setSheetCoordinator(nil, animated: animated)
    }
    
    // MARK: - Private
    
    private func handle(_ action: WitlyAssistantAction) {
        if case .sendAtOnce(let file, _) = action {
            // A log-out can come before the chat is open.
            WitlySendAtOnce.announce(file, to: userSession.clientProxy.witlySends)
        }
        // Nothing can be shown while the page Ask Witly has a sheet of its own, such as Create.
        guard askTab?.closeSheets() == true else { return perform(action) }
        Task { [weak self] in
            try? await Task.sleep(for: Self.sheetDismissal)
            self?.perform(action)
        }
    }
    
    private func perform(_ action: WitlyAssistantAction) {
        switch action {
        case .showConversation(let scope):
            afterDismissingPanel { $0.showConversation(scope) }
        case .showCreation(let id):
            afterDismissingPanel { $0.present(.creation(id)) }
        case .showMakePage(let id):
            afterDismissingPanel { $0.present(.makePage(id)) }
        case .openMessage(let roomID, let eventID):
            leaving { $0.openRoute(.event(eventID: eventID, roomID: roomID, via: [])) }
        case .showIdeas(let roomID):
            // Closes Settings as well, or what You has open.
            openRoute(.room(roomID: roomID, via: []))
        case .send(let file, let roomID):
            share(file, with: roomID)
        case .sendAtOnce(let file, let roomID):
            // The chat knows from `WitlySendAtOnce` that it doesn't ask again.
            share(file, with: roomID)
        case .showCredits:
            leaving { $0.showCredits() }
        case .showKnows(let destination):
            afterDismissingPanel { $0.present(destination) }
        case .showConnectedApps(let step):
            presentConnectedApps(opening: step)
        case .showRecoveryCode:
            leaving { $0.showRecoveryCode() }
        }
    }
    
    private func share(_ file: URL, with roomID: String?) {
        afterDismissingSheets { $0.openRoute(.share(.mediaFiles(roomID: roomID, mediaFiles: [.init(url: file, suggestedName: nil)]))) }
    }
    
    /// Another sheet, such as Settings, is left alone.
    private var canPresent: Bool {
        (navigationTabCoordinator.sheetCoordinator == nil || sheetCoordinator != nil) && askTab?.isFree() != false
    }
    
    private func showConversation(_ scope: WitlyAskScope) {
        guard let askTab, scope == .inbox else { return present(.conversation(scope)) }
        guard canPresent else { return }
        dismissSheet(animated: true)
        askTab.show()
    }
    
    private func present(_ content: WitlyAssistantSheet.Content) {
        guard canPresent else { return }
        let coordinator = WitlyAssistantSheetCoordinator(content: content, assistant: assistant, room: room(of: content),
                                                         mediaProvider: userSession.mediaProvider) { [weak self] in
            self?.dismissSheet(animated: true)
        }
        sheetCoordinator = coordinator
        navigationTabCoordinator.setSheetCoordinator(coordinator)
    }
    
    /// The chat that a conversation is about.
    private func room(of content: WitlyAssistantSheet.Content) -> WitlyAskRoom? {
        guard case .conversation(.room(let id)) = content, let summary = userSession.clientProxy.roomSummaryForIdentifier(id) else { return nil }
        return .init(id: id, name: summary.name, isDirect: summary.isDirect)
    }
    
    private func present(_ destination: WitlyKnowsDestination) {
        guard canPresent else { return }
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = WitlyKnowsFlowCoordinator(navigationStackCoordinator: stackCoordinator, knows: assistant.knows,
                                                        mediaProvider: userSession.mediaProvider)
        knowsFlowCoordinator = flowCoordinator
        sheetCoordinator = stackCoordinator
        flowCoordinator.start(with: destination) { [weak self] in
            self?.dismissSheet(animated: true)
        }
        navigationTabCoordinator.setSheetCoordinator(stackCoordinator) { [weak self, weak flowCoordinator] in
            guard let self, knowsFlowCoordinator === flowCoordinator else { return }
            knowsFlowCoordinator = nil
        }
    }
    
    /// The page from Settings, over the inbox.
    private func presentConnectedApps(opening step: WitlyConnectedAppsStep?) {
        guard canPresent else { return }
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stackCoordinator,
                                                            witlySession: WitlySession(),
                                                            matrixDeviceID: userSession.clientProxy.deviceID,
                                                            appsWithChats: userSession.clientProxy.witlyAppsWithChats,
                                                            diagnostics: .live(dsn: diagnosticsURL?.absoluteString),
                                                            waitForRecovery: WitlyRecoverySetup.waitInConnectedApps(of: userSession))
        flowCoordinator.userIndicatorController = userIndicatorController
        if let makeReport {
            flowCoordinator.onReport = { [weak self, weak stackCoordinator] in
                guard let self, let stackCoordinator else { return }
                present(makeReport(stackCoordinator))
            }
        }
        platformsFlowCoordinator = flowCoordinator
        sheetCoordinator = stackCoordinator
        flowCoordinator.startAsRoot(opening: step) { [weak self] in
            self?.dismissSheet(animated: true)
        }
        navigationTabCoordinator.setSheetCoordinator(stackCoordinator) { [weak self, weak flowCoordinator] in
            guard let self, platformsFlowCoordinator === flowCoordinator else { return }
            platformsFlowCoordinator = nil
        }
    }
    
    /// The page needs its coordinator to close after sending.
    private func present(_ report: BugReportFlowCoordinator) {
        report.actionsPublisher
            .sink { [weak self, weak report] action in
                guard let self, action == .complete, reportFlowCoordinator === report else { return }
                reportFlowCoordinator = nil
            }
            .store(in: &cancellables)
        reportFlowCoordinator = report
        report.start()
    }
    
    private func afterDismissingPanel(_ action: @escaping (WitlyAssistantNavigator) -> Void) {
        guard assistant.isPanelPresented else { return action(self) }
        afterDismissingSheets(action)
    }
    
    /// From the tab there may be nothing in the way.
    private func leaving(_ action: @escaping (WitlyAssistantNavigator) -> Void) {
        guard askTab?.isShown() == true, sheetCoordinator == nil else { return afterDismissingSheets(action) }
        action(self)
    }
    
    /// Sheets of a chat, such as its Witly panel, dismiss themselves at the same time.
    private func afterDismissingSheets(_ action: @escaping (WitlyAssistantNavigator) -> Void) {
        let presence = (sheetCoordinator as? WitlyAssistantSheetCoordinator)?.presence
        dismissSheet(animated: true)
        Task { [weak self] in
            try? await Task.sleep(for: Self.sheetDismissal)
            await presence?.waitUntilGone(atMost: Self.longestSheetDismissal)
            guard let self else { return }
            action(self)
        }
    }
    
    private func announce(_ creation: WitlyCreation) {
        // The pill on every page says it.
        guard !WitlyRedesign.showsCreations else { return }
        // Where it was asked for, it shows by itself.
        if let scope = assistant.scope(showing: creation.id), assistant.shownScopes.contains(scope) {
            return
        }
        Task { [weak self] in
            guard let thumbnail = await self?.assistant.creations.image(for: creation), let self else { return }
            let id = "witly-creation-ready-\(creation.id)"
            let toast = WitlyReadyToast(kind: creation.kind, image: thumbnail) { [weak self] in
                guard let self else { return }
                userIndicatorController.retractIndicatorWithId(id)
                assistant.actions.send(assistant.scope(showing: creation.id).map { .showConversation($0) } ?? .showCreation(creation.id))
            }
            userIndicatorController.submitIndicator(.init(id: id, title: toast.title, persistent: true, witlyReadyToast: toast))
            AccessibilityNotification.Announcement(toast.title).post()
            try? await Task.sleep(for: Self.readyToastDuration)
            userIndicatorController.retractIndicatorWithId(id)
        }
    }
}

/// Whether a sheet is still on the screen, also while it closes. Its coordinator is gone by then.
final class WitlyAssistantSheetPresence {
    var isOnScreen = false
    
    /// Opening a chat under a sheet that is still closing can leave its page empty.
    func waitUntilGone(atMost limit: Duration) async {
        let end = ContinuousClock.now + limit
        while isOnScreen, ContinuousClock.now < end {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

final class WitlyAssistantSheetCoordinator: CoordinatorProtocol {
    let sheet: WitlyAssistantSheet
    let presence = WitlyAssistantSheetPresence()
    
    init(content: WitlyAssistantSheet.Content, assistant: WitlyAssistant, room: WitlyAskRoom?, mediaProvider: MediaProviderProtocol?,
         onClose: @escaping () -> Void) {
        sheet = WitlyAssistantSheet(content: content, assistant: assistant, room: room, mediaProvider: mediaProvider, onClose: onClose)
    }
    
    func toPresentable() -> AnyView {
        AnyView(sheet
            .onAppear { [presence] in presence.isOnScreen = true }
            .onDisappear { [presence] in presence.isOnScreen = false })
    }
}

/// The sheet over the app: Ask Witly, or what was made.
struct WitlyAssistantSheet: View {
    enum Content {
        case conversation(WitlyAskScope)
        case creation(WitlyCreation.ID)
        /// What is being made, opened at this one.
        case makePage(WitlyCreation.ID)
    }
    
    let content: Content
    let assistant: WitlyAssistant
    /// The chat that the conversation is about, for the new page.
    var room: WitlyAskRoom?
    let mediaProvider: MediaProviderProtocol?
    var showsAskPage = WitlyRedesign.showsAskPage
    let onClose: () -> Void
    
    var body: some View {
        switch content {
        // The one about all chats is a tab where the new page is on.
        case .conversation(.room(let id)) where showsAskPage:
            ElementNavigationStack {
                WitlyAskPage(conversation: assistant.conversation(for: .room(id: id)), assistant: assistant, room: room, onBack: onClose)
            }
            .presentationDragIndicator(.visible)
        case .conversation(let scope):
            WitlyAskScreen(conversation: assistant.conversation(for: scope), assistant: assistant,
                           mediaProvider: mediaProvider, onClose: onClose)
        case .creation(let id):
            WitlyCreationsScreen(assistant: assistant, openedID: id, onClose: onClose)
        case .makePage(let id):
            WitlyMakePageSheet(start: .init(id: id), assistant: assistant, onClose: onClose)
        }
    }
}
