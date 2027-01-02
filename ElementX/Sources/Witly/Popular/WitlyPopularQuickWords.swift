//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Words to search for with one tap. The same for everybody and in this order, never taken from a chat.
nonisolated enum WitlyPopularQuickWord: String, CaseIterable {
    case haha, yes, no, love, thanks, wow, sad, hi
}

extension WitlyPopularQuickWord {
    /// What it says, and what KLIPY is asked for.
    var title: String {
        switch self {
        case .haha: UntranslatedL10n.screenWitlyPopularQuickHaha
        case .yes: UntranslatedL10n.screenWitlyPopularQuickYes
        case .no: UntranslatedL10n.screenWitlyPopularQuickNo
        case .love: UntranslatedL10n.screenWitlyPopularQuickLove
        case .thanks: UntranslatedL10n.screenWitlyPopularQuickThanks
        case .wow: UntranslatedL10n.screenWitlyPopularQuickWow
        case .sad: UntranslatedL10n.screenWitlyPopularQuickSad
        case .hi: UntranslatedL10n.screenWitlyPopularQuickHi
        }
    }
}

/// The quick words in a row that scrolls sideways. They look like the filters in Chats, a little lower.
struct WitlyPopularQuickWords: View {
    let chosen: WitlyPopularQuickWord?
    /// At both ends of the row.
    var margin: CGFloat = 0
    let onTap: (WitlyPopularQuickWord) -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(WitlyPopularQuickWord.allCases, id: \.self, content: button)
                }
            }
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .scrollIndicators(.hidden)
            // Larger, hardly one of them would fit, as in Chats.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .onAppear {
                guard let chosen else { return }
                // The row isn't laid out yet.
                DispatchQueue.main.async { proxy.scrollTo(chosen) }
            }
        }
    }
    
    private func button(for word: WitlyPopularQuickWord) -> some View {
        let isChosen = word == chosen
        return WitlySteadyButton { onTap(word) } label: {
            Text(word.title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(isChosen ? accent.text : WitlyTokens.muted)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .frame(minWidth: WitlyTokens.tapSize, minHeight: 36)
                .background(isChosen ? AnyShapeStyle(accent.tint) : AnyShapeStyle(WitlyTokens.soft), in: .capsule)
                .frame(minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("witly-popular-quick-\(word.rawValue)")
    }
}
