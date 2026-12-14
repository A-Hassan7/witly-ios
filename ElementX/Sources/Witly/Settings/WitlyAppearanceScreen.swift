//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

struct WitlyAppearanceScreen: View {
    @Bindable var context: WitlyAppearanceScreenViewModel.Context
    
    var body: some View {
        Form {
            Section {
                ListRow(label: .plain(title: UntranslatedL10n.screenWitlyPreferencesAppearanceMode),
                        kind: .picker(selection: appearanceBinding,
                                      items: [AppAppearance.system, .light, .dark].map { (title: $0.name, tag: $0) }))
            }
            
            Section {
                ListRow(label: .plain(title: UntranslatedL10n.screenWitlyPreferencesAppearanceTheme),
                        kind: .picker(selection: themeBinding,
                                      items: WitlyColorScheme.all.map { (title: $0.localizedName, tag: $0.id) }))
            }
        }
        .compoundList()
        .navigationTitle(L10n.commonAppearance)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private var appearanceBinding: Binding<AppAppearance> {
        Binding(get: { context.viewState.appearance },
                set: { context.send(viewAction: .selectAppearance($0)) })
    }
    
    private var themeBinding: Binding<String> {
        Binding(get: { context.viewState.theme.id },
                set: { id in
                    guard let theme = WitlyColorScheme.all.first(where: { $0.id == id }) else { return }
                    context.send(viewAction: .selectTheme(theme))
                })
    }
}

private extension AppAppearance {
    var name: String {
        switch self {
        case .system: L10n.themeSystem
        case .light: L10n.themeLight
        case .dark: L10n.themeDark
        }
    }
}

private extension WitlyColorScheme {
    var localizedName: String {
        switch id {
        case WitlyColorScheme.midnight.id: UntranslatedL10n.screenWitlyPreferencesAppearanceThemeMidnight
        default: UntranslatedL10n.screenWitlyPreferencesAppearanceThemeViolet
        }
    }
}

// MARK: - Previews

struct WitlyAppearanceScreen_Previews: PreviewProvider {
    static let viewModel = WitlyAppearanceScreenViewModel(appSettings: .volatile())
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyAppearanceScreen(context: viewModel.context)
        }
    }
}
