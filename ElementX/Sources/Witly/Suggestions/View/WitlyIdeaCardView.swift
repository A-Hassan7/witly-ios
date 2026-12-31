//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A reply idea in full. A tap uses it, a swipe to the side goes to the next one, and a swipe down puts it away.
struct WitlyIdeaCardView: View {
    /// Of the idea in its round.
    struct Place {
        let id: WitlySuggestion.ID
        let number: Int
        let count: Int
        /// Whether it comes after the one that was there before it.
        var isAfterLast = true
    }
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var emojiSize = Self.emojiSize
    @State private var dragged = CGSize.zero
    /// It comes out of the mascot in the mascot's colour.
    @State private var hasGrown = false
    
    /// At the usual text size.
    static let emojiSize: CGFloat = 38
    
    let text: String
    /// Of the card. Nil for as high as the idea needs.
    var maxHeight: CGFloat?
    /// Nil for an idea by itself.
    var place: Place?
    let onUse: () -> Void
    let onPutAway: () -> Void
    /// To the next idea with 1, and back with -1.
    var onStep: ((Int) -> Void)?
    
    private let shape = UnevenRoundedRectangle(topLeadingRadius: WitlyTokens.Radius.group,
                                               bottomLeadingRadius: WitlyTokens.Radius.group,
                                               bottomTrailingRadius: WitlyTokens.Radius.ideaCardTail,
                                               topTrailingRadius: WitlyTokens.Radius.group)
    
    private var isEmoji: Bool {
        Self.isEmoji(text)
    }
    
    private var verticalPadding: CGFloat {
        Self.verticalPadding(isEmoji: isEmoji)
    }
    
    private var lineHeight: CGFloat {
        Self.lineHeight(isEmoji: isEmoji, dynamicTypeSize: dynamicTypeSize, emojiSize: emojiSize)
    }
    
    /// Of the card while it scrolls, with only whole lines on it.
    private var maxHeightOfLines: CGFloat? {
        maxHeight.map { max(48, WitlyWholeLines.height(in: $0 - 2 * verticalPadding, line: lineHeight) + 2 * verticalPadding) }
    }
    
    /// With one whole line of this idea.
    /// - Parameter emojiSize: Scaled with the text.
    static func leastHeight(for text: String, dynamicTypeSize: DynamicTypeSize, emojiSize: CGFloat) -> CGFloat {
        let isEmoji = isEmoji(text)
        let line = lineHeight(isEmoji: isEmoji, dynamicTypeSize: dynamicTypeSize, emojiSize: emojiSize)
        return max(48, ceil(line) + 2 * verticalPadding(isEmoji: isEmoji))
    }
    
    /// Emoji and nothing else.
    fileprivate static func isEmoji(_ text: String) -> Bool {
        text.filter { !$0.isWhitespace }.allSatisfy { $0.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F } }
    }
    
    fileprivate static func verticalPadding(isEmoji: Bool) -> CGFloat {
        isEmoji ? 4 : 10
    }
    
    private static func lineHeight(isEmoji: Bool, dynamicTypeSize: DynamicTypeSize, emojiSize: CGFloat) -> CGFloat {
        if isEmoji {
            UIFont.systemFont(ofSize: emojiSize).witlyTextLine
        } else {
            UIFont.preferredFont(forTextStyle: .body, compatibleWith: .init(preferredContentSizeCategory: .init(dynamicTypeSize))).witlyTextLine
        }
    }
    
    var body: some View {
        WitlyIdeaCardLayout(maxHeight: maxHeight.map { max(48, $0) }) {
            // Only an idea that is higher than the room above the field scrolls.
            ViewThatFits(in: .vertical) {
                WitlyIdeaWords(text: text)
                    .opacity(hasGrown ? 1 : 0)
                scrollingWords
                    .frame(maxHeight: maxHeightOfLines)
            }
            .background(hasGrown ? WitlyTokens.Chat.paper : accent.fill, in: shape)
            .overlay { shape.strokeBorder(accent.text, style: .init(lineWidth: 2, dash: [5, 4])) }
            .clipShape(shape)
            .background { shape.fill(WitlyTokens.Chat.paper).shadow(color: accent.fill.opacity(0.3), radius: 8, y: 5) }
            .background {
                if hasOthers {
                    cardBehind
                }
            }
            .contentShape(shape)
            .onTapGesture(perform: onUse)
            .witlySwipeBeforeBack(isExclusive: true, onChange: swiped)
            .offset(dragged)
            .modifier(WitlyNextIdea(id: place?.id, offset: reduceMotion ? nil : arrivalOffset))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenText)
            .accessibilityHint(UntranslatedL10n.screenWitlySuggestionsInsertHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onUse)
            .accessibilityAction(named: UntranslatedL10n.screenWitlyIdeasPutAway, onPutAway)
            .accessibilityActions {
                if hasOthers {
                    Button(L10n.actionNext) { onStep?(1) }
                }
            }
        }
        // VoiceOver may be on a mood below it.
        .onChange(of: place?.id) { AccessibilityNotification.Announcement(spokenText).post() }
        .onAppear {
            WitlyTokens.Motion.play(reduceMotion ? nil : WitlyTokens.Motion.cardColour) { hasGrown = true }
        }
    }
    
    private var hasOthers: Bool {
        onStep != nil && (place?.count ?? 0) > 1
    }
    
    /// Back stops at the first idea, though after the last one the first comes again.
    private var hasPrevious: Bool {
        hasOthers && (place?.number ?? 1) > 1
    }
    
    /// Where the next idea comes in from: the side it was behind.
    private var arrivalOffset: CGFloat {
        let isFromRight = (place?.isAfterLast ?? true) == (layoutDirection == .leftToRight)
        return isFromRight ? WitlyTokens.Motion.nextIdeaOffset : -WitlyTokens.Motion.nextIdeaOffset
    }
    
    private var cardBehind: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(WitlyTokens.Chat.paper)
            .strokeBorder(accent.text.opacity(0.45), style: .init(lineWidth: 2, dash: [5, 4]))
            .padding(.init(top: 7, leading: -7, bottom: 7, trailing: 10))
    }
    
    private var spokenText: String {
        guard hasOthers, let place else { return text }
        return UntranslatedL10n.screenWitlyIdeasPosition(place.number, place.count, text)
    }
    
    private var scrollingWords: some View {
        WitlyWholeLinesScrollView(line: lineHeight) {
            WitlyIdeaWords(text: text, isScrolling: true)
                .opacity(hasGrown ? 1 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, verticalPadding)
    }
    
    private func swiped(_ recognizer: UIPanGestureRecognizer) {
        let moved = recognizer.translation(in: nil)
        let translation = CGSize(width: moved.x, height: moved.y)
        let isRightToLeft = layoutDirection == .rightToLeft
        switch recognizer.state {
        case .began, .changed:
            guard !reduceMotion else { return }
            dragged = WitlyIdeaCard.cardOffset(translation, hasNext: hasOthers, hasPrevious: hasPrevious, isRightToLeft: isRightToLeft)
        case .ended:
            let velocity = recognizer.velocity(in: nil)
            // Where the finger would be a quarter of a second later.
            let predicted = CGSize(width: moved.x + velocity.x / 4, height: moved.y + velocity.y / 4)
            switch WitlyIdeaCard.swipe(translation, predicted: predicted, isRightToLeft: isRightToLeft) {
            case .putAway:
                withElementAnimation(.easeOut(duration: 0.2)) { dragged = .zero }
                onPutAway()
            case .next where hasOthers:
                // The next one comes in instead of this one going back.
                dragged = .zero
                onStep?(1)
            case .previous where hasPrevious:
                dragged = .zero
                onStep?(-1)
            default:
                springBack()
            }
        case .cancelled, .failed:
            springBack()
        default:
            break
        }
    }
    
    private func springBack() {
        withElementAnimation(.spring(duration: 0.3, bounce: 0.3)) { dragged = .zero }
    }
}

/// What is written on the card, with the space around it.
struct WitlyIdeaWords: View {
    @ScaledMetric private var emojiSize = WitlyIdeaCardView.emojiSize
    
    let text: String
    var lineLimit: Int?
    /// The space above and below then belongs to the card, so that the text goes under it.
    var isScrolling = false
    
    var body: some View {
        let isEmoji = WitlyIdeaCardView.isEmoji(text)
        WitlyAddressText(text)
            .font(isEmoji ? .system(size: emojiSize) : WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .multilineTextAlignment(.leading)
            .lineLimit(lineLimit)
            .padding(.horizontal, isEmoji ? 16 : 15)
            .padding(.vertical, isScrolling ? 0 : WitlyIdeaCardView.verticalPadding(isEmoji: isEmoji))
            .frame(minHeight: isScrolling ? nil : 48)
    }
}

/// Another idea on the same card comes in from the side.
private struct WitlyNextIdea: ViewModifier {
    let id: WitlySuggestion.ID?
    /// Nil to swap them at once.
    let offset: CGFloat?
    
    func body(content: Content) -> some View {
        let start = offset ?? 0
        content.keyframeAnimator(initialValue: 1.0, trigger: id) { [start] view, progress in
            view
                .offset(x: start * (1 - progress))
                .opacity(progress)
        } keyframes: { _ in
            KeyframeTrack {
                MoveKeyframe(offset == nil ? 1 : 0)
                LinearKeyframe(1, duration: WitlyTokens.Motion.nextIdea.duration, timingCurve: WitlyTokens.Motion.nextIdea.curve)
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
    /// Says whether it goes at once. That isn't known yet when the card comes.
    let card: WitlyIdeaCard
    let isRightToLeft: Bool
    /// Of all that is under the card, when the mascot is in the row of buttons at the end of that.
    var fieldHeight: CGFloat?
    /// Of the moods between the card and the field.
    var moodsHeight: CGFloat = 0
    
    func body(content: Content, phase: TransitionPhase) -> some View {
        // The middle of the mascot, from the side of the screen that it is at and from the bottom of the card's area.
        let fromSide: CGFloat = fieldHeight == nil ? 96 : 102
        let below: CGFloat = (fieldHeight.map { max(0, $0 - 38) } ?? 30) + moodsHeight
        let isAtLeft = isRightToLeft == (fieldHeight == nil)
        let scale: CGFloat = switch phase {
        case .willAppear: 0.08
        case .identity: 1
        case .didDisappear: 0.06
        }
        let goesAtOnce = phase == .didDisappear && card.goesAtOnce
        let opacity: Double = goesAtOnce ? 0 : phase == .didDisappear ? 0.5 : 1
        return content
            .visualEffect { view, geometry in
                let side = geometry.size.width > 0 ? fromSide / geometry.size.width : 0
                let bottom = geometry.size.height > 0 ? below / geometry.size.height : 0
                return view
                    .scaleEffect(scale, anchor: .init(x: isAtLeft ? side : 1 - side, y: 1 + bottom))
                    .opacity(opacity)
            }
            .animation(goesAtOnce ? nil : phase == .didDisappear ? WitlyTokens.Motion.putAway : WitlyTokens.Motion.cardGrows, value: phase)
    }
}
