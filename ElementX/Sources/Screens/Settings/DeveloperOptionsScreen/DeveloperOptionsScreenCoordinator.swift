//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

enum DeveloperOptionsScreenCoordinatorAction {
    case clearCache
    case labs
}

final class DeveloperOptionsScreenCoordinator: CoordinatorProtocol {
    private var viewModel: DeveloperOptionsScreenViewModelProtocol
    private let advancedSettingsViewModel: AdvancedSettingsScreenViewModel?
    
    private let actionsSubject: PassthroughSubject<DeveloperOptionsScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<DeveloperOptionsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// `advancedSettingsParameters` is nil when signed out, which hides Labs and the Advanced controls.
    init(appSettings: AppSettings, appHooks: AppHooks, clientProxy: ClientProxyProtocol?,
         advancedSettingsParameters: AdvancedSettingsScreenCoordinatorParameters? = nil) {
        viewModel = DeveloperOptionsScreenViewModel(developerOptions: appSettings,
                                                    appHooks: appHooks,
                                                    clientProxy: clientProxy)
        advancedSettingsViewModel = advancedSettingsParameters.map {
            AdvancedSettingsScreenViewModel(advancedSettings: $0.appSettings,
                                            analytics: $0.analytics,
                                            clientProxy: $0.clientProxy,
                                            userIndicatorController: $0.userIndicatorController)
        }
        
        viewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .clearCache:
                    actionsSubject.send(.clearCache)
                case .labs:
                    actionsSubject.send(.labs)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(DeveloperOptionsScreen(context: viewModel.context,
                                       advancedSettingsContext: advancedSettingsViewModel?.context))
    }
}
