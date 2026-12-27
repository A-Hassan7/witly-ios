//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

final class WitlyDevicesScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyDevicesViewModel
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<WitlyDevicesViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyDevicesViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(service: any WitlyDevicesService) {
        viewModel = WitlyDevicesViewModel(service: service)
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] in self?.actionsSubject.send($0) }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyDevicesScreen(context: viewModel.context))
    }
}
