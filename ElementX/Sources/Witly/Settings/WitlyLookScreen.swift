//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Under You: the mascot, the colour, and light or dark.
struct WitlyLookScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var context: WitlyLookScreenViewModel.Context
    
    private var accent: WitlyAccent {
        context.viewState.accent
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sample
                
                heading(UntranslatedL10n.screenWitlyLookMascot)
                choices(WitlyMascot.allCases, selected: context.viewState.mascot, name: \.name) { mascot in
                    WitlyMascotView(.idea, size: 50).environment(\.witlyMascot, mascot)
                } action: { mascot in
                    context.send(viewAction: .selectMascot(mascot))
                }
                
                heading(UntranslatedL10n.screenWitlyLookColour)
                choices(WitlyAccent.allCases, selected: accent, name: \.name) { accent in
                    Circle().fill(accent.fill).frame(width: 32, height: 32)
                } action: { accent in
                    context.send(viewAction: .selectAccent(accent))
                }
                
                heading(UIDevice.current.isPhone ? UntranslatedL10n.screenWitlyLookOnThisIphone : UntranslatedL10n.screenWitlyLookOnThisIpad)
                appearances
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 40)
        }
        .foregroundStyle(WitlyTokens.ink)
        .background(WitlyTokens.paper)
        .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper, space: 12)
        .environment(\.witlyMascot, context.viewState.mascot)
        .environment(\.witlyAccent, accent)
        .navigationTitle(UntranslatedL10n.screenWitlyLookTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    /// What the choices look like together. Only to look at, so VoiceOver skips it.
    private var sample: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            Spacer(minLength: 0)
            WitlyMascotView(.idea, size: 82, isAnimated: true)
            Spacer(minLength: 0)
            Text(UntranslatedL10n.screenWitlyLookSample)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(accent.onBubble)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(accent.bubble, in: .rect(cornerRadii: .init(topLeading: WitlyTokens.Radius.bubble,
                                                                        bottomLeading: WitlyTokens.Radius.bubble,
                                                                        bottomTrailing: WitlyTokens.Radius.bubbleTail,
                                                                        topTrailing: WitlyTokens.Radius.bubble)))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(WitlyTokens.Space.insideTile)
        .background { WitlyWallpaper() }
        .clipShape(.rect(cornerRadius: 22))
        .accessibilityHidden(true)
    }
    
    /// Four beside each other, or two with large text.
    private func choices<Choice: Identifiable & Equatable>(_ choices: [Choice], selected: Choice, name: @escaping (Choice) -> String,
                                                           @ViewBuilder picture: @escaping (Choice) -> some View,
                                                           action: @escaping (Choice) -> Void) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: dynamicTypeSize >= .xxxLarge ? 2 : 4)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(choices) { choice in
                let isSelected = choice == selected
                Button { action(choice) } label: {
                    VStack(spacing: 6) {
                        picture(choice)
                        Text(name(choice))
                            .font(.compound.bodySMSemibold)
                            .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(isSelected ? accent.tint : WitlyTokens.soft, in: .rect(cornerRadius: 17))
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 17).strokeBorder(accent.text, lineWidth: 2)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("witly-look-\(choice.id)")
            }
        }
    }
    
    private var appearances: some View {
        VStack(spacing: 0) {
            ForEach([AppAppearance.system, .light, .dark], id: \.self) { appearance in
                let isSelected = context.viewState.appearance == appearance
                if appearance != .system {
                    WitlyTokens.edge
                        .frame(height: 1)
                        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                }
                Button { context.send(viewAction: .selectAppearance(appearance)) } label: {
                    HStack(spacing: 11) {
                        Text(appearance.lookName)
                            .font(WitlyTokens.Fonts.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if isSelected {
                            CompoundIcon(\.check)
                                // The row says itself that it is selected.
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
                    .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                    .padding(.vertical, WitlyTokens.Space.insideRowVertical)
                    .frame(minHeight: WitlyTokens.rowHeight)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("witly-look-\(String(describing: appearance))")
            }
        }
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
    }
    
    private func heading(_ title: String) -> some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2) // Twice the normal size.
            .foregroundStyle(WitlyTokens.muted)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 12)
            .padding(.top, 19)
            .padding(.bottom, 7)
    }
}

extension WitlyAccent {
    var name: String {
        switch self {
        case .coral: UntranslatedL10n.screenWitlyLookColourCoral
        case .violet: UntranslatedL10n.screenWitlyLookColourViolet
        case .blue: UntranslatedL10n.screenWitlyLookColourBlue
        case .mint: UntranslatedL10n.screenWitlyLookColourMint
        }
    }
}

private extension AppAppearance {
    var lookName: String {
        switch self {
        case .system: UIDevice.current.isPhone ? UntranslatedL10n.screenWitlyLookSameAsIphone : UntranslatedL10n.screenWitlyLookSameAsIpad
        case .light: L10n.themeLight
        case .dark: L10n.themeDark
        }
    }
}

// MARK: - Previews

struct WitlyLookScreen_Previews: PreviewProvider {
    static let viewModel = WitlyLookScreenViewModel(appSettings: .volatile(), look: .init(defaults: nil))
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyLookScreen(context: viewModel.context)
        }
        
        ElementNavigationStack {
            WitlyLookScreen(context: viewModel.context)
        }
        .previewDisplayName("Dark, large text")
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
    }
}
