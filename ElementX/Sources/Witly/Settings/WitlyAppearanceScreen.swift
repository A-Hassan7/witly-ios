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
                ForEach([AppAppearance.system, .light, .dark], id: \.self) { appearance in
                    ListRow(label: .plain(title: appearance.name),
                            kind: .selection(isSelected: context.viewState.appearance == appearance) {
                                context.send(viewAction: .selectAppearance(appearance))
                            })
                }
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
            } footer: {
                Text(UntranslatedL10n.screenWitlyPreferencesAppearanceThemeFooter)
                    .compoundListSectionFooter()
            }
        }
        .compoundList()
        .navigationTitle(L10n.commonAppearance)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Two equal cards side by side; stacked when text is at an accessibility size.
private struct WitlyThemeGrid: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let themes: [WitlyColorScheme]
    let selectedThemeID: String
    let onSelect: (WitlyColorScheme) -> Void
    
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            ForEach(themes) { theme in
                WitlyThemePreviewCard(theme: theme, isSelected: selectedThemeID == theme.id) {
                    onSelect(theme)
                }
            }
        }
        .padding(.horizontal, ListRowPadding.horizontal)
    }
}

private struct WitlyThemePreviewCard: View {
    private static let cornerRadius: CGFloat = 12
    
    let theme: WitlyColorScheme
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                preview
                details
            }
            .frame(maxWidth: .infinity)
            .background(Color.compound.bgCanvasDefault)
            .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .stroke(isSelected ? theme.accent : Color.compound.borderDisabled, lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.localizedName), \(theme.localizedAccents)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("witlyTheme.\(theme.id)")
    }
    
    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: theme.gradientStops, startPoint: .leading, endPoint: .trailing))
                .frame(width: 40, height: 4)
            bubble(UntranslatedL10n.screenWitlyPreferencesAppearancePreviewIncoming, color: theme.bubbleIncoming)
            bubble(UntranslatedL10n.screenWitlyPreferencesAppearancePreviewOutgoing, color: theme.bubbleOutgoing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.compound.bgSubtleSecondary)
        .accessibilityHidden(true)
    }
    
    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(theme.localizedName)
                    .font(.compound.bodyLGSemibold)
                    .foregroundColor(.compound.textPrimary)
                if isSelected {
                    CompoundIcon(\.check)
                        .foregroundColor(theme.accent)
                }
            }
            Text(theme.localizedAccents)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
    
    private func bubble(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.compound.bodySM)
            .foregroundColor(.compound.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color, in: RoundedRectangle(cornerRadius: 10))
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
