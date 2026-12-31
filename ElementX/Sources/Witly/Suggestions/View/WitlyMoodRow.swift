//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The moods of a round in the row under its idea card, any number of them. It takes the width that is left, and scrolls when they don't fit, with
/// the chosen one in view. A single one takes no more than it needs.
struct WitlyMoodRow: View {
    let moods: [WitlyMood]
    /// Nil while the idea on the card has no mood.
    let chosen: WitlyMood.ID?
    /// Those that the server has switched off, where no more ideas can be made.
    var endedMoods: Set<WitlyMood.ID> = []
    /// The one that one more idea is being made in.
    var moodInProgress: WitlyMood.ID?
    /// Whether holding a mood shows it large, as at the accessibility text sizes. The text in the row itself doesn't get that large.
    var isHoldToRead = false
    let onTap: (WitlyMood) -> Void
    
    @State private var width: CGFloat?
    @State private var touch = WitlyMoodTouch()
    
    var body: some View {
        ScrollViewReader { scroller in
            Group {
                if moods.count == 1 {
                    buttons
                } else {
                    ScrollView(.horizontal) {
                        buttons
                            // The chosen one is wider than the others, so where it is isn't known before.
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in reveal(with: scroller) }
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
            .witlySwipeBeforeBack(isExclusive: false, onTouch: { touch.began() }, onTouchEnd: { touch.ended() },
                                  onChange: { touch.swiped($0.state) })
            .modifier(WitlyDubKeyBackground(shape: shape))
            .onChange(of: chosen, initial: true) { reveal(with: scroller) }
        }
        // A tap on a button comes with an animation of the system, in which the emoji would slide over the name.
        .transaction { transaction in
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
        // As the filters over the chats. Holding a mood shows it large.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyIdeasMoods)
    }
    
    private var buttons: some View {
        HStack(spacing: 2) {
            ForEach(moods) { mood in
                WitlyMoodButton(touch: touch, isHoldToRead: isHoldToRead, mood: mood, isChosen: mood.id == chosen, canMakeMore: !endedMoods.contains(mood.id),
                                isInProgress: mood.id == moodInProgress, isAlone: moods.count == 1,
                                maxWidth: width.map { max(WitlyTokens.tapSize, $0 - WitlyMoodButton.roomBeside) }) { onTap(mood) }
                    .id(mood.id)
            }
        }
        .padding(2)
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

/// Tells a tap on a mood from a swipe that ends near where it began, and from holding it. A button takes a finger that has moved 60 or even
/// 100 points for a tap, and one that rests for any time. One more idea costs credits.
@Observable final class WitlyMoodTouch {
    /// The finger has moved further than in a tap, which is about 10 points. It stays a swipe wherever the finger goes after that.
    private(set) var isSwipe = false
    @ObservationIgnored private var beganAt: Date?
    /// Nil while a finger is there.
    @ObservationIgnored private var endedAt: Date?
    
    func began(at date: Date = .now) {
        beganAt = date
        endedAt = nil
        if isSwipe {
            isSwipe = false
        }
    }
    
    func ended(at date: Date = .now) {
        endedAt = date
    }
    
    /// - Parameter state: Of the recognizer for swipes over the row.
    func swiped(_ state: UIGestureRecognizer.State) {
        if [.began, .changed].contains(state), !isSwipe {
            isSwipe = true
        }
    }
    
    /// Whether a button that is triggered now is meant. The one under the finger is triggered as the finger goes, just before or after
    /// `ended`. Later it can only be something without a finger, such as a keyboard.
    /// - Parameter isHoldToRead: Whether holding a mood shows it large, as at the accessibility text sizes.
    func isTap(at date: Date = .now, isHoldToRead: Bool) -> Bool {
        guard let beganAt else { return true }
        if let endedAt, date.timeIntervalSince(endedAt) > 0.3 {
            return true
        }
        let isHold = (endedAt ?? date).timeIntervalSince(beganAt) >= 0.5
        return !isSwipe && !(isHoldToRead && isHold)
    }
}

private struct WitlyMoodButton: View {
    /// So that there is always some of the next mood to see.
    static let roomBeside: CGFloat = 62
    
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .body) private var emojiSize: CGFloat = 22
    
    let touch: WitlyMoodTouch
    let isHoldToRead: Bool
    let mood: WitlyMood
    let isChosen: Bool
    let canMakeMore: Bool
    let isInProgress: Bool
    /// Not in something that scrolls, so that the row itself says how wide it may be.
    let isAlone: Bool
    let maxWidth: CGFloat?
    let action: () -> Void
    
    private var asksForMore: Bool {
        isChosen && canMakeMore
    }
    
    var body: some View {
        Button {
            if touch.isTap(isHoldToRead: isHoldToRead) {
                action()
            }
        } label: {
            Group {
                if isAlone {
                    words
                } else {
                    WitlyAtMostWide(maxWidth: maxWidth) { words }
                }
            }
            .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
            .foregroundStyle(accent.text)
            .background(isChosen ? accent.tint : .clear, in: .rect(cornerRadius: WitlyTokens.tapSize / 2))
            .contentShape(.rect(cornerRadius: WitlyTokens.tapSize / 2))
        }
        .buttonStyle(WitlyMoodButtonStyle(isSwipe: touch.isSwipe))
        // For VoiceOver and all others that need no finger, whatever the last one did.
        .accessibilityAction { action() }
        .accessibilityLabel(asksForMore ? UntranslatedL10n.screenWitlyIdeasMoodMore(mood.name) : mood.name)
        .accessibilityValue(isInProgress ? UntranslatedL10n.screenWitlyAskStepThinking : "")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        // Without the emoji, which iOS shows as a grey dot there.
        .accessibilityShowsLargeContentViewer { Text(mood.name) }
        .accessibilityIdentifier("witly-mood-\(mood.id)")
    }
    
    private var words: some View {
        HStack(spacing: 6) {
            Text(mood.emoji)
                .font(.system(size: emojiSize))
                .fixedSize()
            if isChosen {
                Text(mood.name)
                    .font(WitlyTokens.Fonts.mood)
                    .multilineTextAlignment(.center)
                    // A longer one ends with "…". VoiceOver says it whole, and holding it at the accessibility text sizes shows it whole.
                    .lineLimit(2)
                    .padding(.vertical, 5)
            }
            if asksForMore {
                CompoundIcon(\.restart, size: .custom(15), relativeTo: WitlyTokens.Fonts.mood)
            }
        }
        .padding(.leading, isChosen ? 9 : 2)
        .padding(.trailing, isChosen ? 10 : 2)
    }
}

private struct WitlyMoodButtonStyle: ButtonStyle {
    /// The finger only moves over it, though the button counts as pressed.
    let isSwipe: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed && !isSwipe ? 0.6 : 1)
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
            WitlyMoodRow(moods: Array(moods.prefix(1)), chosen: "dry") { _ in }
        }
        .padding()
        .background(WitlyTokens.Chat.wall)
    }
}
