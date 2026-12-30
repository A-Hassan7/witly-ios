//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct RoomNotificationSettingsScreenCoordinatorParameters {
    weak var navigationStackCoordinator: NavigationStackCoordinator?
    let notificationSettingsProxy: NotificationSettingsProxyProtocol
    let roomProxy: JoinedRoomProxyProtocol
    let displayAsUserDefinedRoomSettings: Bool
    var witlyMediaProvider: MediaProviderProtocol? // WITLY SEAM (chat-info)
}

enum RoomNotificationSettingsScreenCoordinatorAction {
    case presentGlobalNotificationSettingsScreen
}

final class RoomNotificationSettingsScreenCoordinator: CoordinatorProtocol {
    private let parameters: RoomNotificationSettingsScreenCoordinatorParameters
    private var viewModel: RoomNotificationSettingsScreenViewModelProtocol
    
    private let actionsSubject: PassthroughSubject<RoomNotificationSettingsScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<RoomNotificationSettingsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: RoomNotificationSettingsScreenCoordinatorParameters) {
        self.parameters = parameters
        viewModel = RoomNotificationSettingsScreenViewModel(notificationSettingsProxy: parameters.notificationSettingsProxy,
                                                            roomProxy: parameters.roomProxy,
                                                            displayAsUserDefinedRoomSettings: parameters.displayAsUserDefinedRoomSettings)
    }
    
    func start() {
        viewModel.actions.sink { [weak self] action in
            switch action {
            case .openGlobalSettings:
                self?.actionsSubject.send(.presentGlobalNotificationSettingsScreen)
            case .dismiss:
                self?.parameters.navigationStackCoordinator?.pop(animated: true)
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        if parameters.displayAsUserDefinedRoomSettings {
            return AnyView(RoomNotificationSettingsUserDefinedScreen(context: viewModel.context))
        } else if WitlyRedesign.showsChatInfo { // WITLY SEAM (chat-info)
            return AnyView(WitlyChatAlertsScreen(context: viewModel.context,
                                                 alerts: .init(roomProxy: parameters.roomProxy, settings: parameters.notificationSettingsProxy),
                                                 room: parameters.roomProxy.details, mediaProvider: parameters.witlyMediaProvider))
        } else {
            return AnyView(RoomNotificationSettingsScreen(context: viewModel.context))
        }
    }
}
