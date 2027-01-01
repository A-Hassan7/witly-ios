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
    // WITLY SEAM (developer)
    case labs
    case moderationAndSafety
    case mediaUploadQuality
    case locationSharing
}

final class DeveloperOptionsScreenCoordinator: CoordinatorProtocol {
    private var viewModel: DeveloperOptionsScreenViewModelProtocol
    private let witlyClientProxy: ClientProxyProtocol? // WITLY SEAM (identity-reset)
    
    private let actionsSubject: PassthroughSubject<DeveloperOptionsScreenCoordinatorAction, Never> = .init()
    private var cancellables = Set<AnyCancellable>()
    
    var actions: AnyPublisher<DeveloperOptionsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(appSettings: AppSettings, screenHook: DeveloperOptionsScreenHookProtocol, clientProxy: ClientProxyProtocol?) {
        witlyClientProxy = clientProxy
        viewModel = DeveloperOptionsScreenViewModel(developerOptions: appSettings,
                                                    screenHook: screenHook,
                                                    clientProxy: clientProxy)
        
        viewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .clearCache:
                    actionsSubject.send(.clearCache)
                case .labs:
                    actionsSubject.send(.labs)
                case .moderationAndSafety:
                    actionsSubject.send(.moderationAndSafety)
                case .mediaUploadQuality:
                    actionsSubject.send(.mediaUploadQuality)
                case .locationSharing:
                    actionsSubject.send(.locationSharing)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        #if DEBUG || WITLY_DEV // WITLY SEAM (identity-reset): for testers.
        AnyView(DeveloperOptionsScreen(context: viewModel.context).modifier(WitlyStartFreshTest(clientProxy: witlyClientProxy, isOnlyToFinish: true)))
        #else
        AnyView(DeveloperOptionsScreen(context: viewModel.context))
        #endif
    }
}
