//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyPreferencesA11yIdentifiers {
    static let settingsRow = "witly-settings-preferences"
    static let appearanceRow = "witly-preferences-appearance"
}

struct WitlyPreferencesScreen: View {
    @Bindable var context: WitlyPreferencesScreenViewModel.Context
    
    var body: some View {
        Form {
            Section {
                ListRow(label: .default(title: L10n.commonAppearance,
                                        icon: \.textFormatting),
                        kind: .navigationLink { context.send(viewAction: .appearance) })
                    .accessibilityIdentifier(WitlyPreferencesA11yIdentifiers.appearanceRow)
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyPreferencesTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Previews

struct WitlyPreferencesScreen_Previews: PreviewProvider {
    static let viewModel = WitlyPreferencesScreenViewModel()
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyPreferencesScreen(context: viewModel.context)
        }
    }
}
