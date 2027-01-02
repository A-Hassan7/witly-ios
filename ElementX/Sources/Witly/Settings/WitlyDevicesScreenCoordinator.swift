//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

final class WitlyDevicesScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyDevicesViewModel
    private var cancellables = Set<AnyCancellable>()
    /// The redesign's page over the same view model, once it is on.
    var redesignedPage: ((WitlyDevicesViewModelType.Context) -> AnyView)?
    
    private let actionsSubject: PassthroughSubject<WitlyDevicesViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyDevicesViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(ownDeviceID: String?, service: any WitlyDevicesService, asksWhatIsUnknown: Bool = false,
         signInAgain: @escaping @MainActor (WitlyDeviceSignOut) async -> Bool = { _ in false },
         confirmedDevices: @escaping @MainActor () async -> WitlyConfirmedDevices) {
        viewModel = WitlyDevicesViewModel(ownDeviceID: ownDeviceID, service: service, confirmedDevices: confirmedDevices, signInAgain: signInAgain,
                                          initialState: .init(asksWhatIsUnknown: asksWhatIsUnknown))
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] in self?.actionsSubject.send($0) }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        redesignedPage?(viewModel.context) ?? AnyView(WitlyDevicesScreen(context: viewModel.context))
    }
}
