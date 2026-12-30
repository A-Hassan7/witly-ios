//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

struct WitlyLookScreenViewState: BindableState {
    var mascot: WitlyMascot
    var accent: WitlyAccent
    var appearance: AppAppearance
}

enum WitlyLookScreenViewAction {
    case selectMascot(WitlyMascot)
    case selectAccent(WitlyAccent)
    case selectAppearance(AppAppearance)
}

typealias WitlyLookScreenViewModelType = StateStoreViewModelV2<WitlyLookScreenViewState, WitlyLookScreenViewAction>

/// Every choice counts and is kept as soon as it is made.
class WitlyLookScreenViewModel: WitlyLookScreenViewModelType {
    private let look: WitlyLook
    private let appSettings: AppSettings
    
    init(appSettings: AppSettings, look: WitlyLook = .shared) {
        self.look = look
        self.appSettings = appSettings
        
        super.init(initialViewState: .init(mascot: look.mascot, accent: look.accent, appearance: appSettings.appAppearance))
    }
    
    override func process(viewAction: WitlyLookScreenViewAction) {
        switch viewAction {
        case .selectMascot(let mascot):
            look.select(mascot)
            state.mascot = mascot
        case .selectAccent(let accent):
            look.select(accent)
            state.accent = accent
        case .selectAppearance(let appearance):
            appSettings.appAppearance = appearance
            state.appearance = appearance
        }
    }
}
