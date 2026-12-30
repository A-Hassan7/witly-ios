//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A reply idea in full. A tap uses it, and a swipe down puts it away.
struct WitlyIdeaCardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var emojiSize: CGFloat = 38
    @GestureState(resetTransaction: .init(animation: .easeOut(duration: 0.2))) private var dragged: CGFloat = 0
    /// It comes out of the mascot in the mascot's colour.
    @State private var hasGrown = false
    /// While it scrolls.
    @State private var hasMoreBelow = true
    
    let text: String
    /// Of the card. Nil for as high as the idea needs.
    var maxHeight: CGFloat?
    let onUse: () -> Void
    let onPutAway: () -> Void
    
    private let shape = UnevenRoundedRectangle(topLeadingRadius: WitlyTokens.Radius.group,
                                               bottomLeadingRadius: WitlyTokens.Radius.group,
                                               bottomTrailingRadius: WitlyTokens.Radius.ideaCardTail,
                                               topTrailingRadius: WitlyTokens.Radius.group)
    
    /// Emoji and nothing else.
    private var isEmoji: Bool {
        text.filter { !$0.isWhitespace }.allSatisfy { $0.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F } }
    }
    
    private var verticalPadding: CGFloat {
        isEmoji ? 4 : 10
    }
    
    private var lineHeight: CGFloat {
        if isEmoji {
            UIFont.systemFont(ofSize: emojiSize).witlyTextLine
        } else {
            UIFont.preferredFont(forTextStyle: .body, compatibleWith: .init(preferredContentSizeCategory: .init(dynamicTypeSize))).witlyTextLine
        }
    }
    
    /// Of the card, with only whole lines on it.
    private var maxHeightOfLines: CGFloat? {
        maxHeight.map { max(48, WitlyWholeLines.height(in: $0 - 2 * verticalPadding, line: lineHeight) + 2 * verticalPadding) }
    }
    
    var body: some View {
        WitlyIdeaCardLayout(maxHeight: maxHeightOfLines) {
            // Only an idea that is higher than the room above the field scrolls.
            ViewThatFits(in: .vertical) {
                words
                    .padding(.vertical, verticalPadding)
                    .frame(minHeight: 48)
                scrollingWords
            }
            .background(hasGrown ? WitlyTokens.Chat.paper : accent.fill, in: shape)
            .overlay { shape.strokeBorder(accent.text, style: .init(lineWidth: 2, dash: [5, 4])) }
            .clipShape(shape)
            .background { shape.fill(WitlyTokens.Chat.paper).shadow(color: accent.fill.opacity(0.3), radius: 8, y: 5) }
            .contentShape(shape)
            .onTapGesture(perform: onUse)
            .gesture(swipeDown)
            .offset(y: dragged)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityHint(UntranslatedL10n.screenWitlySuggestionsInsertHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onUse)
            .accessibilityAction(named: UntranslatedL10n.screenWitlyIdeasPutAway, onPutAway)
        }
        .onAppear {
            withElementAnimation(reduceMotion ? nil : WitlyTokens.Motion.cardColour) { hasGrown = true }
        }
    }
    
    /// Whole lines, which end in a short fade while there are more.
    private var scrollingWords: some View {
        ScrollView {
            words.frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollTargetBehavior(WitlyWholeLinesBehavior(line: lineHeight))
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: Bool.self) { [lineHeight] geometry in
            geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - lineHeight / 2
        } action: { _, isMoreBelow in
            withElementAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
        }
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: hasMoreBelow ? lineHeight / 2 : 0)
            }
        }
        .padding(.vertical, verticalPadding)
    }
    
    private var words: some View {
        WitlyAddressText(text)
            .font(isEmoji ? .system(size: emojiSize) : WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .multilineTextAlignment(.leading)
            .opacity(hasGrown ? 1 : 0)
            .padding(.horizontal, isEmoji ? 16 : 15)
    }
    
    private var swipeDown: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($dragged) { value, dragged, _ in
                guard !reduceMotion, value.translation.height > abs(value.translation.width) else { return }
                dragged = value.translation.height
            }
            .onEnded { value in
                if WitlyIdeaCard.isSwipeDown(value.translation, predicted: value.predictedEndTranslation) {
                    onPutAway()
                }
            }
    }
}

/// Puts the card at the trailing side, at most 80% wide and with 70 free beside it.
struct WitlyIdeaCardLayout: Layout {
    /// Doesn't come from the proposal: a stack also proposes the height that the card has already, and a share of that would
    /// cut the idea.
    let maxHeight: CGFloat?
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let card = subviews.first else { return .zero }
        let size = card.sizeThatFits(limited(proposal.width))
        return .init(width: proposal.replacingUnspecifiedDimensions(by: size).width, height: size.height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: .init(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing,
                              proposal: limited(bounds.width))
    }
    
    private func limited(_ width: CGFloat?) -> ProposedViewSize {
        .init(width: width.map { max(0, min($0 * 0.8, $0 - 70)) }, height: maxHeight)
    }
}

/// Grows out of the mascot in the message field and shrinks back into it.
struct WitlyIdeaCardTransition: Transition {
    let isRightToLeft: Bool
    /// Of all that is under the card, when the mascot is in the row of buttons at the end of that.
    var fieldHeight: CGFloat?
    
    func body(content: Content, phase: TransitionPhase) -> some View {
        // The middle of the mascot, from the side of the screen that it is at and from the bottom of the card's area.
        let fromSide: CGFloat = fieldHeight == nil ? 96 : 102
        let below: CGFloat = fieldHeight.map { max(0, $0 - 38) } ?? 30
        let isAtLeft = isRightToLeft == (fieldHeight == nil)
        let scale: CGFloat = switch phase {
        case .willAppear: 0.08
        case .identity: 1
        case .didDisappear: 0.06
        }
        let opacity: Double = phase == .didDisappear ? 0.5 : 1
        return content
            .visualEffect { view, geometry in
                let side = geometry.size.width > 0 ? fromSide / geometry.size.width : 0
                let bottom = geometry.size.height > 0 ? below / geometry.size.height : 0
                return view
                    .scaleEffect(scale, anchor: .init(x: isAtLeft ? side : 1 - side, y: 1 + bottom))
                    .opacity(opacity)
            }
            .animation(phase == .didDisappear ? WitlyTokens.Motion.putAway : WitlyTokens.Motion.cardGrows, value: phase)
    }
}
