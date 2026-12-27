//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyAppearanceA11yIdentifiers {
    static let settingsRow = "witly-settings-appearance"
}

struct WitlyAppearanceScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var context: WitlyAppearanceScreenViewModel.Context
    
    var body: some View {
        Form {
            Section {
                modeSwitch
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            } header: {
                Text(UntranslatedL10n.screenWitlyPreferencesAppearanceMode)
                    .compoundListSectionHeader()
            } footer: {
                Text(UntranslatedL10n.screenWitlyPreferencesAppearanceModeFooter)
                    .compoundListSectionFooter()
            }
            
            Section {
                WitlyThemeGrid(themes: WitlyColorScheme.all,
                               selectedThemeID: context.viewState.theme.id) { theme in
                    context.send(viewAction: .selectTheme(theme))
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } header: {
                Text(UntranslatedL10n.screenWitlyPreferencesAppearanceTheme)
                    .compoundListSectionHeader()
            }
        }
        .compoundList()
        .navigationTitle(L10n.commonAppearance)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
    }
    
    /// One three-way switch; stacked at accessibility text sizes so the words stay whole.
    private var modeSwitch: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            ForEach([AppAppearance.system, .light, .dark], id: \.self) { appearance in
                let isSelected = context.viewState.appearance == appearance
                Button {
                    context.send(viewAction: .selectAppearance(appearance))
                } label: {
                    Text(appearance.name)
                        .font(isSelected ? .compound.bodyMDSemibold : .compound.bodyMD)
                        .foregroundColor(isSelected ? .compound.textPrimary : .compound.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? Color.compound.bgSubtleSecondary : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: 26))
    }
}

/// Two equal chat previews side by side; stacked when text is at an accessibility size.
private struct WitlyThemeGrid: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let themes: [WitlyColorScheme]
    let selectedThemeID: String
    let onSelect: (WitlyColorScheme) -> Void
    
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            ForEach(themes) { theme in
                WitlyThemePreviewCard(theme: theme, isSelected: selectedThemeID == theme.id) {
                    onSelect(theme)
                }
            }
        }
    }
}

/// The chosen card has an outline, and a tick and bold name under it: never told apart by colour alone.
private struct WitlyThemePreviewCard: View {
    private static let cornerRadius: CGFloat = 24
    
    let theme: WitlyColorScheme
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                preview
                name
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.localizedName), \(theme.localizedAccents)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("witlyTheme.\(theme.id)")
    }
    
    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            bubble(UntranslatedL10n.screenWitlyPreferencesAppearancePreviewIncoming, color: theme.bubbleIncoming)
            bubble(UntranslatedL10n.screenWitlyPreferencesAppearancePreviewOutgoing, color: theme.bubbleOutgoing)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Capsule()
                .fill(theme.accent)
                .frame(height: 36)
                .padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: Self.cornerRadius))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(theme.accent, lineWidth: 3)
            }
        }
    }
    
    private var name: some View {
        HStack(spacing: 6) {
            if isSelected {
                CompoundIcon(\.check, size: .small, relativeTo: .compound.bodyLG)
            }
            Text(theme.localizedName)
                .font(isSelected ? .compound.bodyLGSemibold : .compound.bodyLG)
        }
        .foregroundColor(.compound.textPrimary)
    }
    
    private func bubble(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.compound.bodySM)
            .foregroundColor(.compound.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(color, in: RoundedRectangle(cornerRadius: 14))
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
    
    var localizedAccents: String {
        switch id {
        case WitlyColorScheme.midnight.id: UntranslatedL10n.screenWitlyPreferencesAppearanceThemeMidnightAccents
        default: UntranslatedL10n.screenWitlyPreferencesAppearanceThemeVioletAccents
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
        
        ElementNavigationStack {
            WitlyAppearanceScreen(context: viewModel.context)
        }
        .previewDisplayName("Dark, large text")
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
    }
}
