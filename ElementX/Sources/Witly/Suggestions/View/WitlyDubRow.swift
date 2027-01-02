//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The one row under the idea card. A tap swaps what is in it, and the row stays where it is: "Make", "GIFs & memes" and "Suggestions", the moods,
/// what can be made, or a hint for Witly. It never says a price.
struct WitlyDubRow: View {
    /// At every text size, as the text in it grows no further than fits. Only the field for a hint can be higher, see `WitlyIdeaCard.dubRowHeight`.
    static let height: CGFloat = 48
    /// One line at the first accessibility text size, with as much around it as at the largest normal one.
    static let largestHintHeight: CGFloat = 54
    static let spaceBelow: CGFloat = 8
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Before the limit for this row.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    /// What is in it, from whoever draws the card, so that the two can't show different states.
    let row: WitlyIdeaCard.Row
    let isNarrow: Bool
    /// Under a note in place of a reply: only "GIFs & memes".
    var hasOnlyPopular = false
    
    @AccessibilityFocusState private var focused: WitlyIdeaCard.Row?
    
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            HStack(spacing: isNarrow ? 5 : 7) {
                switch row {
                case .makeAndSuggestions: makeAndSuggestions
                case .moods: moods
                case .make: kinds
                case .hint: WitlyDubHint(card: card, isNarrow: isNarrow, canSend: viewModel.canGiveHint, onSend: viewModel.giveHint)
                }
            }
            // As the filters over the chats. Holding a button shows its words large, but what one types can't be held.
            .dynamicTypeSize(...(row == .hint ? DynamicTypeSize.accessibility1 : .xxxLarge))
            .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .trailing)
            .id(row)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97)))
        }
        .animation(WitlyTokens.Motion.dubRow(reduceMotion: reduceMotion), value: row)
        .onChange(of: row) { focused = row }
        .accessibilityElement(children: .contain)
        // As on the card. Without it the gesture would leave the chat.
        .accessibilityAction(.escape, card.putAway)
    }
    
    private var makeAndSuggestions: some View {
        WitlyDubFirstPills(hasMake: card.offersMaking && !hasOnlyPopular, hasPopular: hasOnlyPopular || viewModel.hasPopularPill,
                           hasSuggestions: !hasOnlyPopular, isNarrow: isNarrow, focused: $focused,
                           onMake: { card.show(.make) }, onPopular: viewModel.openPopular, onSuggestions: viewModel.openMoods)
    }
    
    @ViewBuilder
    private var moods: some View {
        let moods = viewModel.rowMoods
        WitlyDubBackButton(label: UntranslatedL10n.screenWitlyDubBack) { card.show(.makeAndSuggestions) }
            .accessibilityFocused($focused, equals: .moods)
        if !moods.isEmpty {
            WitlyMoodRow(moods: moods, chosen: viewModel.idea?.mood?.id, endedMoods: viewModel.state.deck.endedMoods,
                         moodInProgress: viewModel.moodInProgress, isHoldToRead: dynamicTypeSize.isAccessibilitySize, onTap: viewModel.moodTapped)
                .disabled(viewModel.idea == nil)
        }
        // Ideas from an older server have no moods, and then there is nothing that it could be all of.
        let hasNoMoods = moods.isEmpty && !viewModel.isRoundInProgress
        WitlyDubRowButton(title: hasNoMoods ? UntranslatedL10n.screenWitlyDubMore : UntranslatedL10n.screenWitlyDubAll, icon: \.restart, iconSize: 17, spacing: 5,
                          sides: isNarrow ? 10 : 12, action: viewModel.refreshAllMoods)
            .disabled(viewModel.isRoundInProgress || viewModel.moodInProgress != nil)
            .accessibilityLabel(hasNoMoods ? UntranslatedL10n.screenWitlyDubMoreSuggestions : UntranslatedL10n.screenWitlyDubAllMoods)
            .accessibilityIdentifier("witly-dub-all")
            .fixedSize(horizontal: true, vertical: false)
    }
    
    @ViewBuilder
    private var kinds: some View {
        WitlyDubBackButton(label: UntranslatedL10n.screenWitlyDubBack) { card.show(.makeAndSuggestions) }
            .accessibilityFocused($focused, equals: .make)
        ForEach(viewModel.kindsToMake, id: \.self) { kind in
            WitlyDubRowButton(title: Self.title(of: kind), icon: Self.icon(of: kind), iconSize: isNarrow ? 16 : 18, spacing: isNarrow ? 3 : 5,
                              sides: isNarrow ? 4 : 8, isWide: true, isSmall: isNarrow) { viewModel.make(kind) }
                .accessibilityIdentifier("witly-dub-make-\(kind.rawValue)")
        }
    }
    
    private static func title(of kind: WitlyCreationKind) -> String {
        switch kind {
        case .meme: UntranslatedL10n.screenWitlyIdeasMeme
        case .image: UntranslatedL10n.screenWitlyCreateKindImage
        case .video: UntranslatedL10n.screenWitlyCreateKindVideo
        }
    }
    
    private static func icon(of kind: WitlyCreationKind) -> KeyPath<CompoundIcons, Image> {
        switch kind {
        case .meme: \.reaction
        case .image: \.image
        case .video: \.videoCall
        }
    }
}

/// What the row starts with: words only, so that all three fit. Where they don't, as with larger text, they scroll sideways, and start with
/// "Suggestions" in full sight.
struct WitlyDubFirstPills: View {
    let hasMake: Bool
    let hasPopular: Bool
    let hasSuggestions: Bool
    let isNarrow: Bool
    let focused: AccessibilityFocusState<WitlyIdeaCard.Row?>.Binding
    let onMake: () -> Void
    let onPopular: () -> Void
    let onSuggestions: () -> Void
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            pills
            ScrollView(.horizontal) { pills }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .defaultScrollAnchor(.trailing)
        }
    }
    
    private var pills: some View {
        HStack(spacing: isNarrow ? 5 : 7) {
            if hasMake {
                pill(UntranslatedL10n.screenWitlyCreateSheetMake, action: onMake)
                    .accessibilityFocused(focused, equals: .makeAndSuggestions)
                    .accessibilityIdentifier("witly-dub-make")
            }
            if hasPopular {
                pill(UntranslatedL10n.screenWitlyDubPopularShort, action: onPopular)
                    .accessibilityLabel(UntranslatedL10n.screenWitlyDubPopular)
                    .accessibilityIdentifier("witly-dub-gifs")
            }
            if hasSuggestions {
                if hasMake {
                    suggestions
                } else {
                    suggestions
                        .accessibilityFocused(focused, equals: .makeAndSuggestions)
                }
            }
        }
    }
    
    private var suggestions: some View {
        pill(UntranslatedL10n.screenWitlySuggestionsTitle, isMain: true, action: onSuggestions)
            .accessibilityIdentifier("witly-dub-suggestions")
    }
    
    private func pill(_ title: String, isMain: Bool = false, action: @escaping () -> Void) -> some View {
        WitlyDubRowButton(title: title, sides: isNarrow ? 11 : 16, height: WitlyTokens.tapSize, textSize: isNarrow ? 14 : 15.5, isMain: isMain, action: action)
    }
}

/// "Hint", beside the card while the moods are in the row.
struct WitlyDubHintKey: View {
    @Environment(\.witlyAccent) private var accent
    
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            VStack(spacing: 1) {
                CompoundIcon(\.edit, size: .custom(17), relativeTo: WitlyTokens.Fonts.smallest)
                Text(UntranslatedL10n.screenWitlyDubHint)
                    .font(WitlyTokens.Fonts.smallest.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(accent.text)
            .frame(width: 46, height: 46)
            .modifier(WitlyDubKeyBackground(shape: .rect(cornerRadius: WitlyTokens.Radius.quickButton)))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(UntranslatedL10n.screenWitlyDubHintField)
        .accessibilityShowsLargeContentViewer { Text(UntranslatedL10n.screenWitlyDubHint) }
        .accessibilityIdentifier("witly-dub-hint")
    }
}

private struct WitlyDubHint: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// Has the words, as this field goes with the card.
    @Bindable var card: WitlyIdeaCard
    let isNarrow: Bool
    /// Not while something is being made. What was written stays meanwhile.
    let canSend: Bool
    let onSend: (String) -> Void
    
    @FocusState private var isFocused: Bool
    @State private var hasAppeared = false
    
    private var isHeld: Bool {
        !canSend || card.hint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private var arrow: WitlyHintArrow {
        .init(isReady: !isHeld, isInUse: isFocused)
    }
    
    /// The words in the empty field get smaller where they don't fit on its line. Those of the field itself would be cut.
    private var fitsPrompt: Bool {
        isNarrow && dynamicTypeSize.isAccessibilitySize
    }
    
    private var outline: RoundedRectangle {
        .rect(cornerRadius: card.dubRowHeight / 2)
    }
    
    var body: some View {
        WitlyDubBackButton(label: UntranslatedL10n.screenWitlyDubBackToMoods) { card.show(.moods) }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        HStack(spacing: 5) {
            TextField(text: $card.hint) {
                Text(fitsPrompt ? "" : UntranslatedL10n.screenWitlyDubHintField).foregroundStyle(WitlyTokens.muted)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .tint(accent.text)
            .focused($isFocused)
            .submitLabel(.send)
            .onSubmit(send)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
            .overlay(alignment: .leading) {
                if fitsPrompt, card.hint.isEmpty {
                    Text(UntranslatedL10n.screenWitlyDubHintField)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(UntranslatedL10n.screenWitlyDubHintField)
            .accessibilityIdentifier("witly-dub-hint_field")
            WitlySteadyButton(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(arrow.color(in: accent))
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                    .background(arrow.fill(in: accent), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .disabled(isHeld)
            .accessibilityLabel(UntranslatedL10n.screenWitlyDubHintSend)
            .accessibilityIdentifier("witly-dub-hint_send")
        }
        .padding(.leading, 14)
        // As much as above and below the button.
        .padding(.trailing, (card.dubRowHeight - WitlyTokens.tapSize) / 2)
        .frame(minHeight: card.dubRowHeight)
        // The field itself is only as high as its text. Behind it, so that a tap on the text still puts the cursor where it was.
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
        }
        .modifier(WitlyDubKeyBackground(shape: outline))
        .witlyFieldMark(isInUse: isFocused, in: outline)
        .onAppear {
            // Not again after Back from a page over the chat, see `WitlyCoveredPage`.
            guard !hasAppeared else { return }
            hasAppeared = true
            isFocused = true
        }
        .onChange(of: isFocused) { card.isRowHintFocused = isFocused && card.row == .hint }
    }
    
    private func send() {
        guard !isHeld else { return }
        onSend(card.hint)
    }
}

/// How the arrow beside a hint looks.
enum WitlyHintArrow {
    /// Nothing to send, or not yet.
    case quiet
    /// It sends what was written, but the field isn't in use.
    case soft
    case full
    
    init(isReady: Bool, isInUse: Bool) {
        self = !isReady ? .quiet : isInUse ? .full : .soft
    }
    
    func color(in accent: WitlyAccent) -> Color {
        switch self {
        case .quiet: WitlyTokens.muted
        case .soft: accent.text
        case .full: accent.onFill
        }
    }
    
    func fill(in accent: WitlyAccent) -> Color {
        switch self {
        case .quiet: WitlyTokens.soft
        case .soft: accent.tint
        case .full: accent.fill
        }
    }
}

private struct WitlyDubBackButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let label: String
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            CompoundIcon(\.chevronLeft, size: .custom(23), relativeTo: WitlyTokens.Fonts.heading)
                .foregroundStyle(accent.text)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .modifier(WitlyDubKeyBackground(shape: .circle))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("witly-dub-back")
    }
}

private struct WitlyDubRowButton: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1
    
    let title: String
    var icon: KeyPath<CompoundIcons, Image>?
    var iconSize: CGFloat = 18
    var spacing: CGFloat = 5
    let sides: CGFloat
    var height: CGFloat = 46
    /// Nil for that of `isSmall`.
    var textSize: CGFloat?
    /// As wide as the others beside it.
    var isWide = false
    var isSmall = false
    /// The one that has a fill.
    var isMain = false
    let action: () -> Void
    
    private var font: Font {
        if let textSize {
            return .system(size: textSize * scale, weight: .semibold)
        }
        return isSmall ? WitlyTokens.Fonts.note.weight(.semibold) : WitlyTokens.Fonts.heading
    }
    
    private var colour: Color {
        guard isEnabled else { return WitlyTokens.muted }
        return isMain ? accent.onFill : accent.text
    }
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: spacing) {
                if let icon {
                    CompoundIcon(icon, size: .custom(iconSize), relativeTo: WitlyTokens.Fonts.heading)
                }
                Text(title)
                    .font(font)
                    .lineLimit(1)
                    // Three beside each other on a small iPhone with larger text.
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(colour)
            .padding(.horizontal, sides)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: height)
            .modifier(WitlyDubKeyBackground(shape: .capsule, fill: isMain ? accent.fill : WitlyTokens.input))
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer { Text(title) }
    }
}

/// What all that floats over the wallpaper here stands on.
struct WitlyDubKeyBackground<Outline: Shape>: ViewModifier {
    let shape: Outline
    var fill = WitlyTokens.input
    
    func body(content: Content) -> some View {
        content
            .background { shape.fill(fill).shadow(color: .black.opacity(0.13), radius: 2, y: 1) }
            .contentShape(shape)
    }
}

// MARK: - Previews

struct WitlyDubFirstPills_Previews: PreviewProvider {
    static var previews: some View {
        row(width: 393)
            .previewDisplayName("iPhone")
        row(width: 375)
            .previewDisplayName("iPhone SE")
        row(width: 320)
            .previewDisplayName("Smallest iPhone")
        row(width: 393)
            .dynamicTypeSize(.xxxLarge)
            .previewDisplayName("Large text, scrolls")
        row(width: 393)
            .preferredColorScheme(.dark)
            .previewDisplayName("Dark")
        row(width: 393, isAlone: true)
            .previewDisplayName("Without credits")
        row(width: 393, hasPopular: false)
            .previewDisplayName("Without GIFs and memes")
    }
    
    private static func row(width: CGFloat, hasPopular: Bool = true, isAlone: Bool = false) -> some View {
        WitlyDubFirstPills(hasMake: !isAlone, hasPopular: hasPopular, hasSuggestions: !isAlone, isNarrow: width <= 355,
                           focused: AccessibilityFocusState<WitlyIdeaCard.Row?>().projectedValue) { } onPopular: { } onSuggestions: { }
            .frame(maxWidth: .infinity, minHeight: WitlyDubRow.height, alignment: .trailing)
            .padding(.horizontal, WitlyTokens.Space.chatEdge)
            .padding(.vertical)
            .frame(width: width)
            .background(WitlyTokens.Chat.wall)
            .previewLayout(.sizeThatFits)
    }
}
