//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

@MainActor
struct WitlyAppearanceScreenViewModelTests {
    @Test
    func startsFromTheStoredAppearanceAndTheActiveTheme() {
        let appSettings = AppSettings.volatile()
        appSettings.appAppearance = .dark
        let viewModel = WitlyAppearanceScreenViewModel(appSettings: appSettings)
        
        #expect(viewModel.context.viewState.appearance == .dark)
        #expect(viewModel.context.viewState.theme == WitlyThemeStore.shared.current)
    }
    
    @Test
    func selectingAnAppearanceIsPersistedImmediately() {
        let appSettings = AppSettings.volatile()
        let viewModel = WitlyAppearanceScreenViewModel(appSettings: appSettings)
        
        for appearance in [AppAppearance.light, .dark, .system] {
            viewModel.context.send(viewAction: .selectAppearance(appearance))
            #expect(appSettings.appAppearance == appearance)
            #expect(viewModel.context.viewState.appearance == appearance)
        }
    }
    
    @Test
    func selectingAThemeUsesTheThemeStoreAndLeavesAppearanceAlone() {
        let themeStore = WitlyThemeStore.shared
        let original = themeStore.current
        defer { themeStore.select(original) }
        
        let appSettings = AppSettings.volatile()
        appSettings.appAppearance = .light
        let viewModel = WitlyAppearanceScreenViewModel(appSettings: appSettings)
        
        viewModel.context.send(viewAction: .selectTheme(.midnight))
        #expect(themeStore.current.id == WitlyColorScheme.midnight.id)
        #expect(viewModel.context.viewState.theme.id == WitlyColorScheme.midnight.id)
        #expect(appSettings.appAppearance == .light)
        
        viewModel.context.send(viewAction: .selectTheme(.violet))
        #expect(themeStore.current.id == WitlyColorScheme.violet.id)
    }
}
