//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct ReportRoomScreenCoordinatorParameters {
    let roomProxy: JoinedRoomProxyProtocol
    let clientProxy: ClientProxyProtocol // WITLY SEAM (report words)
    let userIndicatorController: UserIndicatorControllerProtocol
}

enum ReportRoomScreenCoordinatorAction {
    case dismiss(shouldLeaveRoom: Bool)
}

final class ReportRoomScreenCoordinator: CoordinatorProtocol {
    private let viewModel: ReportRoomScreenViewModelProtocol
    private let witlyFoot: String // WITLY SEAM (report words)
    private let witlyLeave: String // WITLY SEAM (report words)
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<ReportRoomScreenCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<ReportRoomScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: ReportRoomScreenCoordinatorParameters) {
        witlyFoot = WitlyReportWords.foot(roomID: parameters.roomProxy.id, clientProxy: parameters.clientProxy)
        witlyLeave = WitlyReportWords.leave(roomID: parameters.roomProxy.id, clientProxy: parameters.clientProxy)
        viewModel = ReportRoomScreenViewModel(roomProxy: parameters.roomProxy,
                                              userIndicatorController: parameters.userIndicatorController,
                                              witlyPlatform: parameters.clientProxy.roomSummaryForIdentifier(parameters.roomProxy.id)?.platform ?? .unknown)
    }
    
    func start() {
        viewModel.actionsPublisher.sink { [weak self] action in
            guard let self else { return }
            switch action {
            case .dismiss(let shouldLeaveRoom):
                actionsSubject.send(.dismiss(shouldLeaveRoom: shouldLeaveRoom))
            }
        }
        .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(ReportRoomScreen(context: viewModel.context, witlyFoot: witlyFoot, witlyLeave: witlyLeave))
    }
}
