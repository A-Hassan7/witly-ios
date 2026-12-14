//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

struct WitlyAppearanceScreenViewState: BindableState {
    var appearance: AppAppearance
    var theme: WitlyColorScheme
}

enum WitlyAppearanceScreenViewAction {
    case selectAppearance(AppAppearance)
    case selectTheme(WitlyColorScheme)
}

typealias WitlyAppearanceScreenViewModelType = StateStoreViewModelV2<WitlyAppearanceScreenViewState, WitlyAppearanceScreenViewAction>

/// Light/dark mode stays in the app setting; the Witly colour theme stays in `WitlyThemeStore`.
/// Both persist as soon as they're selected, so this only forwards the choices.
class WitlyAppearanceScreenViewModel: WitlyAppearanceScreenViewModelType {
    private let appSettings: AppSettings
    private let themeStore: WitlyThemeStore
    
    init(appSettings: AppSettings, themeStore: WitlyThemeStore = .shared) {
        self.appSettings = appSettings
        self.themeStore = themeStore
        
        super.init(initialViewState: .init(appearance: appSettings.appAppearance, theme: themeStore.current))
        
        appSettings.appAppearancePublisher
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.appearance, on: self)
            .store(in: &cancellables)
    }
    
    override func process(viewAction: WitlyAppearanceScreenViewAction) {
        switch viewAction {
        case .selectAppearance(let appearance):
            appSettings.appAppearance = appearance
            state.appearance = appearance
        case .selectTheme(let theme):
            themeStore.select(theme)
            state.theme = theme
        }
    }
}
