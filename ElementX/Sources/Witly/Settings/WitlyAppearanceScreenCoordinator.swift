//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

struct WitlyAppearanceScreenCoordinatorParameters {
    let appSettings: AppSettings
}

final class WitlyAppearanceScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyAppearanceScreenViewModel
    
    init(parameters: WitlyAppearanceScreenCoordinatorParameters) {
        viewModel = WitlyAppearanceScreenViewModel(appSettings: parameters.appSettings)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyAppearanceScreen(context: viewModel.context))
    }
}
