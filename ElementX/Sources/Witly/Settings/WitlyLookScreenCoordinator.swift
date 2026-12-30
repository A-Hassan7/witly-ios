//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

struct WitlyLookScreenCoordinatorParameters {
    let appSettings: AppSettings
}

final class WitlyLookScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyLookScreenViewModel
    
    init(parameters: WitlyLookScreenCoordinatorParameters) {
        viewModel = WitlyLookScreenViewModel(appSettings: parameters.appSettings)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyLookScreen(context: viewModel.context))
    }
}
