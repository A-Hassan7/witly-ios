//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct HomeScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let availableSessionsPublisher: CurrentValuePublisher<[UserSessionDetails], Never>
    let bugReportService: BugReportServiceProtocol
    let selectedRoomPublisher: CurrentValuePublisher<String?, Never>
    let analyticsService: AnalyticsServiceProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    let witlyNetwork: CurrentValuePublisher<NetworkMonitorReachability, Never> // WITLY SEAM (no-signal)
    let witlyAssistant: WitlyAssistant // WITLY SEAM (assistant)
}

enum HomeScreenCoordinatorAction {
    case presentRoom(roomIdentifier: String)
    case detachRoom(roomIdentifier: String)
    case presentRoomDetails(roomIdentifier: String)
    case presentReportRoom(roomIdentifier: String)
    case presentDeclineAndBlock(userID: String, roomID: String)
    case presentSpace(SpaceRoomListProxyProtocol)
    case roomLeft(roomIdentifier: String)
    case transferOwnership(roomIdentifier: String)
    case presentSettingsScreen
    case switchAccount(userID: String)
    case presentFeedbackScreen
    case presentRecoveryKeyScreen
    case witlyPresentRecovery // WITLY SEAM (lost-backup)
    case presentWitlyRecoveryCode // WITLY SEAM (kept-code)
    case presentEncryptionResetScreen
    case presentStartChatScreen
    // WITLY SEAM (assistant)
    case presentAskWitly(question: String? = nil)
    // WITLY SEAM (empty-inbox)
    case presentWitlyConnectedApps(opening: WitlyConnectedAppsStep? = nil)
    case addAccount
    // WITLY SEAM (requests)
    case presentWitlyRequests(CoordinatorProtocol)
}

final class HomeScreenCoordinator: CoordinatorProtocol {
    private var viewModel: HomeScreenViewModelProtocol
    private let witlyEmptyInbox = WitlyEmptyInbox(service: AGChatAPIClient(session: WitlySession())) // WITLY SEAM (empty-inbox)
    private let witlyPlatformIndex: CurrentValuePublisher<WitlyPlatformIndexSnapshot, Never> // WITLY SEAM (inbox-screen)
    private let witlyAppsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never> // WITLY SEAM (inbox-screen)
    private let witlyListUpdates: AnyPublisher<Void, Never> // WITLY SEAM (inbox-screen)
    private let witlyNewsUpdates: AnyPublisher<WitlyInboxNews, Never> // WITLY SEAM (inbox-screen)
    private let witlyCanReport: Bool // WITLY SEAM (inbox-screen)
    let witlyRequests: WitlyRequests // WITLY SEAM (requests)
    private let witlyInvitationAnswer: WitlyInvitationAnswer.Maker? // WITLY SEAM (requests)
    private let witlyIsOffline: AnyPublisher<Bool, Never> // WITLY SEAM (no-signal)
    private let witlyChatActions: WitlyChatActions // WITLY SEAM (inbox-screen)
    private let witlyPhoneWait: WitlyPhoneWait // WITLY SEAM (inbox-screen)
    private let witlyDrafts: WitlyDrafts // WITLY SEAM (drafts)
    private let witlyAssistant: WitlyAssistant // WITLY SEAM (assistant)
    
    private let actionsSubject: PassthroughSubject<HomeScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<HomeScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: HomeScreenCoordinatorParameters) {
        witlyPlatformIndex = parameters.userSession.clientProxy.platformIndex.snapshotPublisher // WITLY SEAM (inbox-screen)
        witlyCanReport = parameters.userSession.userSettings.account.bugReportRageshakeConfiguration.publisher.value.isEnabled // WITLY SEAM (inbox-screen)
        witlyRequests = WitlyRedesign.showsInbox ? WitlyRequests(clientProxy: parameters.userSession.clientProxy, openChat: parameters.selectedRoomPublisher) : .inert() // WITLY SEAM (requests)
        witlyInvitationAnswer = WitlyInvitationAnswer.maker(userSession: parameters.userSession, userIndicatorController: parameters.userIndicatorController) // WITLY SEAM (requests)
        witlyAppsWithChats = parameters.userSession.clientProxy.witlyAppsWithChats // WITLY SEAM (inbox-screen)
        witlyListUpdates = parameters.userSession.clientProxy.roomSummaryProvider.witlyListUpdates // WITLY SEAM (inbox-screen)
        witlyNewsUpdates = parameters.userSession.clientProxy.staticRoomSummaryProvider.witlyNews(index: witlyPlatformIndex, requestIDs: witlyRequests.$requestIDs) // WITLY SEAM (inbox-screen)
        witlyIsOffline = parameters.witlyNetwork.map { $0 == .unreachable }.removeDuplicates().receive(on: DispatchQueue.main).eraseToAnyPublisher() // WITLY SEAM (no-signal)
        witlyChatActions = WitlyChatActions(clientProxy: parameters.userSession.clientProxy) // WITLY SEAM (inbox-screen)
        witlyPhoneWait = WitlyPhoneWait(clientProxy: parameters.userSession.clientProxy, network: parameters.witlyNetwork) // WITLY SEAM (inbox-screen)
        witlyDrafts = WitlyDrafts(of: parameters.userSession.clientProxy.roomSummaryProvider) // WITLY SEAM (drafts)
        witlyAssistant = parameters.witlyAssistant // WITLY SEAM (assistant)
        viewModel = HomeScreenViewModel(userSession: parameters.userSession,
                                        availableSessionsPublisher: parameters.availableSessionsPublisher,
                                        selectedRoomPublisher: parameters.selectedRoomPublisher,
                                        analyticsService: parameters.analyticsService,
                                        bugReportService: parameters.bugReportService,
                                        userIndicatorController: parameters.userIndicatorController)
        witlyIsOffline.sink { WitlyNoSignal.inboxes.isOffline = $0 }.store(in: &cancellables) // WITLY SEAM (no-signal)
        
        viewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .presentRoom(let roomIdentifier):
                    actionsSubject.send(.presentRoom(roomIdentifier: roomIdentifier))
                case .detachRoom(let roomIdentifier):
                    actionsSubject.send(.detachRoom(roomIdentifier: roomIdentifier))
                case .presentRoomDetails(roomIdentifier: let roomIdentifier):
                    actionsSubject.send(.presentRoomDetails(roomIdentifier: roomIdentifier))
                case .presentReportRoom(let roomIdentifier):
                    actionsSubject.send(.presentReportRoom(roomIdentifier: roomIdentifier))
                case .presentDeclineAndBlock(let userID, let roomID):
                    actionsSubject.send(.presentDeclineAndBlock(userID: userID, roomID: roomID))
                case .presentSpace(let spaceRoomListProxy):
                    actionsSubject.send(.presentSpace(spaceRoomListProxy))
                case .roomLeft(roomIdentifier: let roomIdentifier):
                    actionsSubject.send(.roomLeft(roomIdentifier: roomIdentifier))
                case .presentFeedbackScreen:
                    actionsSubject.send(.presentFeedbackScreen)
                case .presentSettingsScreen:
                    actionsSubject.send(.presentSettingsScreen)
                case .switchAccount(let userID):
                    actionsSubject.send(.switchAccount(userID: userID))
                case .presentRecoveryKeyScreen:
                    actionsSubject.send(.presentRecoveryKeyScreen)
                case .witlyPresentRecovery: // WITLY SEAM (lost-backup)
                    actionsSubject.send(.witlyPresentRecovery)
                case .presentWitlyRecoveryCode: // WITLY SEAM (kept-code)
                    actionsSubject.send(.presentWitlyRecoveryCode)
                case .presentEncryptionResetScreen:
                    actionsSubject.send(.presentEncryptionResetScreen)
                case .presentStartChatScreen:
                    actionsSubject.send(.presentStartChatScreen)
                case .addAccount:
                    actionsSubject.send(.addAccount)
                case .transferOwnership(let roomIdentifier):
                    actionsSubject.send(.transferOwnership(roomIdentifier: roomIdentifier))
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    func toPresentable() -> AnyView {
        // WITLY SEAM (inbox-screen)
        if WitlyRedesign.showsInbox {
            return AnyView(WitlyInboxScreen(context: viewModel.context,
                                            platformIndex: witlyPlatformIndex,
                                            appsWithChats: witlyAppsWithChats,
                                            listUpdates: witlyListUpdates,
                                            newsUpdates: witlyNewsUpdates,
                                            requests: witlyRequests,
                                            emptyInbox: witlyEmptyInbox,
                                            chatActions: witlyChatActions,
                                            phoneWait: witlyPhoneWait,
                                            drafts: witlyDrafts,
                                            assistant: witlyAssistant,
                                            isOfflineUpdates: witlyIsOffline,
                                            invitationAnswers: witlyInvitationAnswers,
                                            onShowRequests: { [weak self] in self?.showWitlyRequests() },
                                            onConnectApp: { [weak self] in self?.actionsSubject.send(.presentWitlyConnectedApps(opening: $0)) },
                                            onReportProblem: witlyCanReport ? { [weak self] in self?.actionsSubject.send(.presentFeedbackScreen) } : nil,
                                            onAskWitly: { [weak self] in self?.actionsSubject.send(.presentAskWitly(question: $0)) }))
        }
        
        // WITLY SEAM (assistant, empty-inbox)
        return AnyView(HomeScreen(context: viewModel.context,
                                  onAskWitly: { [weak self] in self?.actionsSubject.send(.presentAskWitly()) },
                                  emptyInbox: witlyEmptyInbox,
                                  onConnectApp: { [weak self] in self?.actionsSubject.send(.presentWitlyConnectedApps()) }))
    }
    
    /// WITLY SEAM (requests): for the searches, nil without `WITLY_BLOCK`.
    var witlyInvitationAnswers: WitlyInvitationAnswers? {
        witlyInvitationAnswer.map { WitlyInvitationAnswers(context: viewModel.context, makeAnswer: $0) }
    }
    
    /// WITLY SEAM (requests)
    private func showWitlyRequests() {
        guard !witlyRequests.isPageOpen else { return }
        actionsSubject.send(.presentWitlyRequests(WitlyRequestsCoordinator(requests: witlyRequests, context: viewModel.context, makeAnswer: witlyInvitationAnswer) { [weak self] userID, roomID in
            self?.actionsSubject.send(.presentDeclineAndBlock(userID: userID, roomID: roomID))
        }))
    }
}
