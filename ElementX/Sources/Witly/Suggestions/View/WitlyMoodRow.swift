//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The moods of a round under its idea card, any number of them. It scrolls when they don't fit, with the chosen one in view.
struct WitlyMoodRow: View {
    /// Of a row with names of one line, at the usual text size.
    static let height: CGFloat = 50
    static let spaceBelow: CGFloat = 8
    
    let moods: [WitlyMood]
    /// Nil while the idea on the card has no mood.
    let chosen: WitlyMood.ID?
    /// Those that the server has switched off, where no more ideas can be made.
    var endedMoods: Set<WitlyMood.ID> = []
    /// The one that one more idea is being made in.
    var moodInProgress: WitlyMood.ID?
    let onTap: (WitlyMood) -> Void
    
    @State private var width: CGFloat?
    
    var body: some View {
        ScrollViewReader { scroller in
            WitlyMoodRowLayout {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(moods) { mood in
                            WitlyMoodButton(mood: mood, isChosen: mood.id == chosen, canMakeMore: !endedMoods.contains(mood.id),
                                            isInProgress: mood.id == moodInProgress,
                                            maxWidth: width.map { WitlyMoodRowLayout.maxWidth(in: $0) - WitlyMoodButton.roomBeside }) { onTap(mood) }
                                .id(mood.id)
                        }
                    }
                    .padding(3)
                    // The chosen one is wider than the others, so where it is isn't known before.
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in reveal(with: scroller) }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .background(WitlyTokens.Chat.paper, in: shape)
                .clipShape(shape)
                .contentShape(shape)
                .witlySwipeBeforeBack()
                .overlay { shape.stroke(Color(white: 0.53).opacity(0.27), lineWidth: 0.5) }
                .background { shape.fill(WitlyTokens.Chat.paper).shadow(color: .black.opacity(0.13), radius: 2.5, y: 1) }
            }
            .onChange(of: chosen, initial: true) { reveal(with: scroller) }
        }
        // As the filters over the chats. Holding a mood shows it large.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyIdeasMoods)
    }
    
    private var shape: RoundedRectangle {
        .init(cornerRadius: 25)
    }
    
    private func reveal(with scroller: ScrollViewProxy) {
        if let chosen {
            scroller.scrollTo(chosen, anchor: .center)
        }
    }
}

private struct WitlyMoodButton: View {
    /// So that there is always some of the next mood to see.
    static let roomBeside: CGFloat = 62
    
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .body) private var emojiSize: CGFloat = 23
    
    let mood: WitlyMood
    let isChosen: Bool
    let canMakeMore: Bool
    let isInProgress: Bool
    let maxWidth: CGFloat?
    let action: () -> Void
    
    private var asksForMore: Bool {
        isChosen && canMakeMore
    }
    
    var body: some View {
        Button(action: action) {
            WitlyAtMostWide(maxWidth: maxWidth) {
                HStack(spacing: 6) {
                    Text(mood.emoji)
                        .font(.system(size: emojiSize))
                        .fixedSize()
                    if isChosen {
                        Text(mood.name)
                            .font(WitlyTokens.Fonts.mood)
                            .multilineTextAlignment(.center)
                            .padding(.vertical, 5)
                    }
                    if asksForMore {
                        CompoundIcon(\.restart, size: .xSmall, relativeTo: WitlyTokens.Fonts.mood)
                    }
                }
                .padding(.leading, isChosen ? 9 : 2)
                .padding(.trailing, isChosen ? 10 : 2)
            }
            .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
            .foregroundStyle(accent.text)
            .background(isChosen ? accent.tint : .clear, in: .rect(cornerRadius: WitlyTokens.tapSize / 2))
            .contentShape(.rect(cornerRadius: WitlyTokens.tapSize / 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(asksForMore ? UntranslatedL10n.screenWitlyIdeasMoodMore(mood.name) : mood.name)
        .accessibilityValue(isInProgress ? UntranslatedL10n.screenWitlyAskStepThinking : "")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text("\(mood.emoji) \(mood.name)") }
        .accessibilityIdentifier("witly-mood-\(mood.id)")
    }
}

/// Puts the row at the trailing side, as wide as its moods and at most as wide as fits beside the stickers. They peek out at the
/// other side.
struct WitlyMoodRowLayout: Layout {
    nonisolated static func maxWidth(in width: CGFloat) -> CGFloat {
        max(0, width - 64)
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let row = subviews.first else { return .zero }
        let size = row.sizeThatFits(self.proposal(for: row, in: proposal.width))
        return .init(width: proposal.width ?? size.width, height: size.height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let row = subviews.first else { return }
        row.place(at: .init(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing, proposal: self.proposal(for: row, in: bounds.width))
    }
    
    /// What scrolls takes all the width it is offered, so it is offered no more than it needs.
    private func proposal(for row: LayoutSubview, in width: CGFloat?) -> ProposedViewSize {
        let needed = row.sizeThatFits(.unspecified).width
        return .init(width: width.map { min(needed, Self.maxWidth(in: $0)) } ?? needed, height: nil)
    }
}

/// Lets a long name wrap, also inside something that scrolls to the side and so offers any width.
struct WitlyAtMostWide: Layout {
    let maxWidth: CGFloat?
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(limited(subviews.first)) ?? .zero
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: .init(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: limited(subviews.first))
    }
    
    private func limited(_ view: LayoutSubview?) -> ProposedViewSize {
        guard let maxWidth, let view, view.sizeThatFits(.unspecified).width > maxWidth else { return .unspecified }
        return .init(width: maxWidth, height: nil)
    }
}

// MARK: - Previews

struct WitlyMoodRow_Previews: PreviewProvider {
    private static let moods = [WitlyMood(id: "dry", name: "Dry", emoji: "😏"),
                                WitlyMood(id: "kind", name: "Kind", emoji: "🫶"),
                                WitlyMood(id: "daft", name: "Daft", emoji: "💀"),
                                WitlyMood(id: "punchline", name: "Punchline", emoji: "🥁"),
                                WitlyMood(id: "encouraging", name: "Gently encouraging", emoji: "🌤️")]
    
    static var previews: some View {
        VStack(spacing: 20) {
            ForEach(moods) { mood in
                WitlyMoodRow(moods: moods, chosen: mood.id) { _ in }
            }
            WitlyMoodRow(moods: moods, chosen: "dry", endedMoods: ["dry"]) { _ in }
            WitlyMoodRow(moods: moods, chosen: nil) { _ in }
        }
        .padding()
        .background(WitlyTokens.Chat.wall)
    }
}
