//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyPreferencesScreenViewModelAction {
    case appearance
}

enum WitlyPreferencesScreenViewAction {
    case appearance
}

struct WitlyPreferencesScreenViewState: BindableState { }

typealias WitlyPreferencesScreenViewModelType = StateStoreViewModelV2<WitlyPreferencesScreenViewState, WitlyPreferencesScreenViewAction>

/// The compact Preferences menu; it only routes to the dedicated screens.
class WitlyPreferencesScreenViewModel: WitlyPreferencesScreenViewModelType {
    private let actionsSubject: PassthroughSubject<WitlyPreferencesScreenViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPreferencesScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init() {
        super.init(initialViewState: .init())
    }
    
    override func process(viewAction: WitlyPreferencesScreenViewAction) {
        switch viewAction {
        case .appearance:
            actionsSubject.send(.appearance)
        }
    }
}
