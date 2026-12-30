//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct RoomMemberDetailsScreenCoordinatorParameters {
    let userID: String
    let roomProxy: JoinedRoomProxyProtocol
    let userSession: UserSessionProtocol
    let analytics: AnalyticsServiceProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    var witlyLinks: WitlyPersonLinks? // WITLY SEAM (groups): nil for Element's page.
}

enum RoomMemberDetailsScreenCoordinatorAction {
    case openUserProfile
    case openDirectChat(roomID: String)
    case verifyUser(userID: String)
    case witlyClose // WITLY SEAM (groups): the person was removed.
}

final class RoomMemberDetailsScreenCoordinator: CoordinatorProtocol {
    private var viewModel: RoomMemberDetailsScreenViewModelProtocol
    let witlyPerson: WitlyPersonModel? // WITLY SEAM (groups): not private, for the tests.
    
    private let actionsSubject: PassthroughSubject<RoomMemberDetailsScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<RoomMemberDetailsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: RoomMemberDetailsScreenCoordinatorParameters) {
        // WITLY SEAM (groups)
        witlyPerson = parameters.witlyLinks.map { [actionsSubject] links in
            WitlyPersonModel(parameters: parameters, links: links) { actionsSubject.send(.openDirectChat(roomID: $0)) } close: { actionsSubject.send(.witlyClose) }
        }
        viewModel = RoomMemberDetailsScreenViewModel(userID: parameters.userID,
                                                     roomProxy: parameters.roomProxy,
                                                     userSession: parameters.userSession,
                                                     analytics: parameters.analytics,
                                                     userIndicatorController: parameters.userIndicatorController)
    }
    
    func start() {
        viewModel.actions.sink { [weak self] action in
            guard let self else { return }
            
            switch action {
            case .openUserProfile:
                actionsSubject.send(.openUserProfile)
            case .openDirectChat(let roomID):
                actionsSubject.send(.openDirectChat(roomID: roomID))
            case .verifyUser(let userID):
                actionsSubject.send(.verifyUser(userID: userID))
            }
        }
        .store(in: &cancellables)
    }
    
    func stop() {
        viewModel.stop()
    }
    
    func toPresentable() -> AnyView {
        if let witlyPerson { return AnyView(WitlyPersonScreen(context: viewModel.context, model: witlyPerson)) } // WITLY SEAM (groups)
        return AnyView(RoomMemberDetailsScreen(context: viewModel.context))
    }
}
