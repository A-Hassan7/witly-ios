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
    /// The page that takes this one's place once it is switched on.
    let look: WitlyLookScreenCoordinator?
    
    init(parameters: WitlyAppearanceScreenCoordinatorParameters, showsLook: Bool = WitlyRedesign.showsLook) {
        viewModel = WitlyAppearanceScreenViewModel(appSettings: parameters.appSettings)
        look = showsLook ? .init(parameters: .init(appSettings: parameters.appSettings)) : nil
    }
    
    func toPresentable() -> AnyView {
        if let look {
            look.toPresentable()
        } else {
            AnyView(WitlyAppearanceScreen(context: viewModel.context))
        }
    }
}
