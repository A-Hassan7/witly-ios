//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct RoomMembersListScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let roomProxy: JoinedRoomProxyProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    let analytics: AnalyticsServiceProtocol
}

enum RoomMembersListScreenCoordinatorAction {
    case invite
    case selectedMember(RoomMemberProxyProtocol)
}

final class RoomMembersListScreenCoordinator: CoordinatorProtocol {
    private(set) var viewModel: RoomMembersListScreenViewModelProtocol // WITLY SEAM (groups): read by a test.
    private let witlyOwnUserID: String? // WITLY SEAM (groups): nil where Element's page shows.
    
    private let actionsSubject: PassthroughSubject<RoomMembersListScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<RoomMembersListScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: RoomMembersListScreenCoordinatorParameters) {
        witlyOwnUserID = WitlyRedesign.showsGroups(in: parameters.roomProxy) ? parameters.roomProxy.ownUserID : nil // WITLY SEAM (groups)
        viewModel = RoomMembersListScreenViewModel(userSession: parameters.userSession,
                                                   roomProxy: parameters.roomProxy,
                                                   userIndicatorController: parameters.userIndicatorController,
                                                   analytics: parameters.analytics)
    }
    
    func start() {
        viewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case let .selectMember(member):
                    actionsSubject.send(.selectedMember(member))
                case .invite:
                    actionsSubject.send(.invite)
                }
            }
            .store(in: &cancellables)
    }
    
    func stop() {
        viewModel.stop()
    }
    
    func toPresentable() -> AnyView {
        if let witlyOwnUserID { return AnyView(WitlyPeopleScreen(context: viewModel.context, ownUserID: witlyOwnUserID)) } // WITLY SEAM (groups)
        return AnyView(RoomMembersListScreen(context: viewModel.context))
    }
}
