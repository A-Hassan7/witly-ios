//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What stands between the chat and the message field: the idea card with its row, or what there is to say in its place. Usually nothing.
struct WitlyIdeaCardArea: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.witlyNeedsButtonRow) private var hasButtonRow
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric private var emojiSize = WitlyIdeaCardView.emojiSize
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    /// Counts what the phone answers with a light tap: using an idea and every swipe.
    @State private var touches = 0
    @State private var width: CGFloat?
    /// Any touch in the chat ends the hint that the reply can be swiped. The buttons here ask it whether the finger moved.
    @State private var finger = WitlyFinger()
    
    var body: some View {
        let isNoteAbove = card.note == .outOfCredits
        VStack(spacing: 0) {
            if saysCreditsAreLow {
                WitlyLowCreditsLine(onOpenCredits: viewModel.openCredits)
                    .offset(y: WitlyIdeaCard.spaceBelow)
                    .transition(.opacity)
            }
            if isNoteAbove {
                noteRow
                    // Its own space below isn't needed then. Its height stays the same, or whether the card fits would depend on the card.
                    .offset(y: viewModel.isCardUp ? WitlyIdeaCard.spaceBelow : 0)
            }
            
            cardAndMoods
                // Not around the line too, which would cover them.
                .modifier(WitlyIdeaPeek(viewModel: viewModel))
            
            // Also under the card, when one more idea was asked for and there is none.
            if !isNoteAbove {
                noteRow
            }
            
            // Popular memes and GIFs cost nothing and need no reply.
            if viewModel.isOnlyPopularPillUp {
                WitlyDubRow(viewModel: viewModel, card: card, row: .makeAndSuggestions, isNarrow: isNarrow, hasOnlyPopular: true)
                    .padding(.horizontal, WitlyTokens.Space.chatEdge)
                    .padding(.top, WitlyIdeaCard.spaceBelow)
                    .padding(.bottom, WitlyDubRow.spaceBelow)
                    .transition(.opacity)
            }
        }
        .background { ruler }
        .background { WitlyFingerMoveWatch(finger: finger).allowsHitTesting(false) }
        // Most buttons here cost credits or lead away, and a finger that slowly moves over one must not press it.
        .environment(\.witlyFinger, finger)
        .onAppear {
            card.appeared(area: ObjectIdentifier(finger))
            finger.onTouch = { [weak viewModel = viewModel] in viewModel?.swipeHint.cancel() }
            // The room can have come while another page was on top.
            sayIfCreditsHavePlace()
        }
        .onDisappear {
            card.disappeared(area: ObjectIdentifier(finger))
            viewModel.swipeHint.cancel()
        }
        .onChange(of: ideaToSwipe, initial: true) { offerSwipeHint() }
        .sensoryFeedback(.impact(weight: .light), trigger: touches)
        .onChange(of: leastHeight, initial: true) { card.leastHeight = leastHeight }
        .onChange(of: leastNoteHeights, initial: true) { card.leastNoteHeights = leastNoteHeights }
        .onChange(of: isOnSide, initial: true) { card.isOnSide = isOnSide }
        .onChange(of: dynamicTypeSize.isAccessibilitySize, initial: true) { card.hasLargestText = dynamicTypeSize.isAccessibilitySize }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: card.noteToSay) {
            if let note = card.noteToSay {
                AccessibilityNotification.Announcement(WitlyIdeaNote.text(note)).post()
            }
        }
        .onChange(of: saysCreditsAreLow, initial: true) {
            if saysCreditsAreLow {
                AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyIdeasCreditsLow).post()
            }
        }
        .onChange(of: viewModel.hasPlaceForLowCredits) { sayIfCreditsHavePlace() }
        .onChange(of: viewModel.isCardUp, initial: true) {
            if viewModel.isCardUp {
                viewModel.cardIsThere()
            }
        }
    }
    
    private var saysCreditsAreLow: Bool {
        viewModel.isCardUp && card.isLowCreditsLineThere
    }
    
    private var noteRow: some View {
        Group {
            if let note = card.note, card.canTakeIdea, !card.isMenuShown, !card.isPopularShown, card.hasRoomForNote, !viewModel.isOff {
                WitlyIdeaNote(note: note, maxHeight: card.maxNoteHeight,
                              onTryAgain: viewModel.tryAgain, onOpenCredits: viewModel.openCredits)
            }
        }
        .witlyRowAboveCard(.note, card)
    }
    
    private var cardAndMoods: some View {
        VStack(spacing: 0) {
            // Over the chat, which stays where it is: a line without a height, with the notice standing on it.
            Color.clear
                .frame(height: 0)
                .overlay(alignment: .bottom) {
                    if hasNotice {
                        WitlyDraftReplacedNotice(onUndo: card.undo)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, WitlyFoot.room)
                            .transition(.opacity)
                    }
                }
                // Only here, as the notice comes at the moment in which the card goes without a movement.
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: hasNotice)
            
            let hasRow = viewModel.isRowUp(isOnSide: isOnSide)
            if viewModel.isCardUp {
                let idea = viewModel.idea
                WitlyIdeaCardView(text: idea?.text ?? "",
                                  isThinking: viewModel.isCardThinking,
                                  isNarrow: isNarrow,
                                  maxHeight: hasRow ? card.maxHeightAboveMoods(isOnSide: isOnSide) : card.maxHeight(isOnSide: isOnSide),
                                  place: idea.map(place),
                                  onHint: hasRow && card.row == .moods ? { card.show(.hint) } : nil,
                                  onUse: {
                                      guard let idea else { return }
                                      touches += 1
                                      viewModel.insertSuggestion(idea)
                                  },
                                  onPutAway: {
                                      touches += 1
                                      card.putAway()
                                  },
                                  onStep: { direction in
                                      touches += 1
                                      viewModel.stepIdea(by: direction)
                                  },
                                  swipeHint: viewModel.swipeHint.phase,
                                  nextEmoji: viewModel.nextIdea?.mood?.emoji,
                                  onSwiped: viewModel.swipeHint.swiped)
                    .padding(.top, WitlyIdeaCard.spaceAbove)
                    .padding(.horizontal, WitlyTokens.Space.chatEdge)
                    .padding(.bottom, WitlyIdeaCard.spaceBelow)
                    .transition(transition(hasRow: hasRow))
            }
            
            if hasRow {
                WitlyDubRow(viewModel: viewModel, card: card, row: card.row, isNarrow: isNarrow)
                    .background { WitlyPillMark { viewModel.assistant.making.travel.add(row: $0) }.allowsHitTesting(false) }
                    .padding(.horizontal, WitlyTokens.Space.chatEdge)
                    .padding(.top, viewModel.isCardUp ? 0 : WitlyIdeaCard.spaceBelow)
                    .padding(.bottom, WitlyDubRow.spaceBelow)
                    // Hardly to be seen at first, while the card passes behind it and the messages aren't out of its place yet.
                    .transition(reduceMotion ? .identity : .asymmetric(insertion: .opacity.animation(WitlyTokens.Motion.moodsCome),
                                                                       removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        // "Hint" comes and goes with the moods, and the card makes room for it.
        .animation(WitlyTokens.Motion.dubRow(reduceMotion: reduceMotion), value: card.row)
    }
    
    /// Nil while nothing should say that it can be swiped. Each reply starts the wait anew.
    private var ideaToSwipe: WitlySuggestion.ID? {
        scenePhase == .active ? viewModel.ideaToSwipe : nil
    }
    
    private func sayIfCreditsHavePlace() {
        if viewModel.hasPlaceForLowCredits {
            viewModel.sayIfCreditsAreLow()
        }
    }
    
    private func offerSwipeHint() {
        guard let id = ideaToSwipe else { return viewModel.swipeHint.cancel() }
        viewModel.swipeHint.offer(isStill: reduceMotion) { [weak viewModel = viewModel] in
            guard let viewModel else { return false }
            return viewModel.ideaToSwipe == id && viewModel.ideaCard?.isChatAtBottom == true && !viewModel.assistant.isPanelPresented
        }
    }
    
    private func place(of idea: WitlySuggestion) -> WitlyIdeaCardView.Place {
        let round = viewModel.state
        return .init(id: idea.id, number: (round.cards.firstIndex(of: idea) ?? 0) + 1, count: round.cards.count, isAfterLast: round.deck.movesForward)
    }
    
    private var isNarrow: Bool {
        width.map { $0 <= 355 } ?? false
    }
    
    /// Always there with an idea, so that its height is known before a note comes.
    @ViewBuilder
    private var ruler: some View {
        if let idea = viewModel.idea {
            WitlyIdeaCardLayout(maxHeight: nil) { WitlyIdeaWords(text: idea.text, lineLimit: 2, isNarrow: isNarrow) }
                .padding(.horizontal, WitlyTokens.Space.chatEdge)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { card.leastHeightBesideNote = ceil($0) }
                .hidden()
            WitlyLowCreditsLine { }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { card.lowCreditsHeight = ceil($0) }
                .hidden()
        }
    }
    
    private var isOnSide: Bool {
        verticalSizeClass == .compact
    }
    
    /// The same for the whole round, so that the moods don't come and go from one idea to the next.
    private var leastHeight: CGFloat {
        viewModel.state.cards.map { WitlyIdeaCardView.leastHeight(for: $0.text, dynamicTypeSize: dynamicTypeSize, emojiSize: emojiSize) }.max()
            ?? WitlyIdeaCardView.leastHeight(for: "a", dynamicTypeSize: dynamicTypeSize, emojiSize: emojiSize)
    }
    
    private var leastNoteHeights: [WitlyIdeaCard.Note: CGFloat] {
        .init(uniqueKeysWithValues: WitlyIdeaCard.Note.allCases.map { note in
            (note, WitlyIdeaNote.leastHeight(for: note, dynamicTypeSize: dynamicTypeSize, isOnSide: isOnSide))
        })
    }
    
    /// Undo would change a field that is used for something else.
    private var hasNotice: Bool {
        card.hasReplacedDraft && card.canTakeIdea && !card.isMenuShown && !card.isPopularShown
    }
    
    private func transition(hasRow: Bool) -> AnyTransition {
        reduceMotion ? .identity : .init(WitlyIdeaCardTransition(card: card, isRightToLeft: layoutDirection == .rightToLeft,
                                                                 fieldHeight: hasButtonRow ? card.fieldHeight : nil,
                                                                 moodsHeight: hasRow ? card.dubRowHeight + WitlyDubRow.spaceBelow : 0))
    }
}

extension View {
    /// Measures the room that the idea card has together with the chat and the message field. In a chat without the card nothing changes.
    ///
    /// A chat that doesn't fit is higher than its room, and would tell its own height. It would also go under the keyboard. The frame has
    /// exactly the height that it is offered, and its lower end is the one that stays in sight.
    @ViewBuilder
    func witlyRoomForCard(_ card: WitlyIdeaCard?) -> some View {
        if let card {
            frame(minHeight: 0, maxHeight: .infinity, alignment: .bottom)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { card.roomHeight = $0 }
                // With the bars and the keyboard.
                .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { card.phoneHeight = $0 }
        } else {
            self
        }
    }
    
    /// Keeps the height of all that is below the chat for a moment after an idea was chosen, see `WitlyIdeaCard.keptRoom`. In a chat
    /// without the card nothing changes.
    @ViewBuilder
    func witlyKeepsRoom(_ card: WitlyIdeaCard?) -> some View {
        if let card {
            modifier(WitlyKeptRoom(card: card))
        } else {
            self
        }
    }
    
    /// Leaves the idea card less room by the height of this row, which may be empty. In a chat without the card nothing changes.
    @ViewBuilder
    func witlyRowAboveCard(_ row: WitlyIdeaCard.Neighbour, _ card: WitlyIdeaCard?) -> some View {
        if let card {
            // The stack is there without a row in it too, and then has no height.
            VStack(spacing: 0) { self }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { card.rowHeights[row] = $0 }
        } else {
            self
        }
    }
}

/// A view of its own, so that the chat isn't built anew for it.
private struct WitlyKeptRoom: ViewModifier {
    let card: WitlyIdeaCard
    
    func body(content: Content) -> some View {
        WitlyKeptRoomLayout(room: card.keptRoom) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { card.heightBelowChat = $0 }
        }
    }
}

/// At least as high as the room that is kept, with the message field at its end. A longer idea in the field takes from that room.
struct WitlyKeptRoomLayout: Layout {
    /// Nil for no more than what is in it.
    let room: WitlyIdeaCard.KeptRoom?
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let size = subviews.first?.sizeThatFits(proposal) else { return .zero }
        // What is proposed is the room between the top bar and the keyboard, or the height that this gave before.
        return .init(width: size.width, height: max(size.height, room?.height(in: proposal.height) ?? 0))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: .init(x: bounds.midX, y: bounds.maxY), anchor: .bottom, proposal: proposal)
    }
}

/// One quiet line for somebody who asked for an idea and gets none. That the credits are used up looks like the row under the card instead.
struct WitlyIdeaNote: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    let note: WitlyIdeaCard.Note
    /// The text scrolls when it is higher, and the button stays under it. Nil for as high as it needs.
    var maxHeight: CGFloat?
    let onTryAgain: () -> Void
    let onOpenCredits: () -> Void
    
    /// The first line, which VoiceOver says.
    static func text(_ note: WitlyIdeaCard.Note) -> String {
        switch note {
        case .nothing: UntranslatedL10n.screenWitlyIdeasNothing
        case .failed: UntranslatedL10n.screenWitlyIdeasFailed
        case .outOfCredits: UntranslatedL10n.screenWitlyCreateSheetNoCreditsTitle
        case .moodGone: UntranslatedL10n.screenWitlyIdeasMoodGone
        }
    }
    
    var body: some View {
        Group {
            if note == .outOfCredits {
                WitlyCreditsLine(title: Self.text(note), message: UntranslatedL10n.screenWitlyCreateSheetNoCreditsMessage,
                                 maxHeight: maxHeight, onOpenCredits: onOpenCredits)
            } else {
                quietLine
            }
        }
        .dynamicTypeSize(textSize)
        .onAppear { AccessibilityNotification.Announcement(Self.text(note)).post() }
    }
    
    private var quietLine: some View {
        WitlyAtMostHigh(maxHeight: maxHeight) {
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    words
                    button
                }
                VStack(spacing: 0) {
                    WitlyWholeLinesHigh(line: Self.lineHeight(textSize)) {
                        WitlyWholeLinesScrollView(line: Self.lineHeight(textSize)) { words }
                    }
                    button
                }
            }
            .padding(.top, Self.spaceAbove)
            .padding(.bottom, Self.hasButton(note) ? 0 : Self.spaceBelow)
        }
        // Part of the message field, and not of the chat as the card is.
        .background(WitlyTokens.Chat.paper)
    }
    
    private var words: some View {
        Text(Self.text(note))
            .foregroundStyle(WitlyTokens.muted)
            .fixedSize(horizontal: false, vertical: true)
            .font(WitlyTokens.Fonts.note)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
    }
    
    private var button: some View {
        Group {
            switch note {
            // The credits have a button of their own.
            case .nothing, .moodGone, .outOfCredits:
                EmptyView()
            case .failed:
                WitlyTextButton(title: L10n.actionTryAgain, isSmall: true, action: onTryAgain)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
    }
    
    private var textSize: DynamicTypeSize {
        Self.textSize(dynamicTypeSize, isOnSide: verticalSizeClass == .compact)
    }
    
    // MARK: - Heights
    
    private static let spaceAbove: CGFloat = 8
    private static let spaceBelow: CGFloat = 8
    
    /// With one whole line of the text, and the button.
    static func leastHeight(for note: WitlyIdeaCard.Note, dynamicTypeSize: DynamicTypeSize, isOnSide: Bool) -> CGFloat {
        let line = ceil(lineHeight(textSize(dynamicTypeSize, isOnSide: isOnSide)))
        if note == .outOfCredits {
            return WitlyCreditsLine.spaceAround + 2 * WitlyCreditsLine.padding + line + max(WitlyTokens.tapSize, line)
        }
        return spaceAbove + line + (hasButton(note) ? max(WitlyTokens.tapSize, line) : spaceBelow)
    }
    
    /// On an iPhone on its side the text about the credits and its button have no room at the two largest sizes.
    private static func textSize(_ size: DynamicTypeSize, isOnSide: Bool) -> DynamicTypeSize {
        isOnSide ? min(size, .accessibility3) : size
    }
    
    private static func hasButton(_ note: WitlyIdeaCard.Note) -> Bool {
        note == .failed
    }
    
    /// From one line of `WitlyTokens.Fonts.note` to the next.
    static func lineHeight(_ size: DynamicTypeSize) -> CGFloat {
        UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: .init(preferredContentSizeCategory: .init(size))).witlyTextLine
    }
}

/// As high as its view, up to a limit. A frame with a limit would take all of it.
struct WitlyAtMostHigh: Layout {
    /// Nil for no limit.
    let maxHeight: CGFloat?
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(.init(width: proposal.width, height: maxHeight)) ?? .zero
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: maxHeight))
    }
}

/// An idea took the place of what the user had written.
struct WitlyDraftReplacedNotice: View {
    let onUndo: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Text(UntranslatedL10n.screenWitlyIdeasReplaced)
            Button(action: onUndo) {
                Text(UntranslatedL10n.screenWitlySuggestionsUndo)
                    .bold()
                    .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .font(WitlyTokens.Fonts.heading)
        .foregroundStyle(WitlyTokens.paper)
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 2)
        .background(WitlyTokens.ink, in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .onAppear { AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyIdeasReplaced).post() }
    }
}

/// That the AI credits run low, right above the idea card, or that they are used up: there as well, or in the place of the card without one.
struct WitlyCreditsLine: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let title: String
    var message: String?
    /// Of all of it. The text scrolls when it is higher, and the button stays under it. Nil for as high as it needs.
    var maxHeight: CGFloat?
    let onOpenCredits: () -> Void
    
    /// Around it, also beside a card, so that its height never depends on that.
    static let spaceAround = WitlyIdeaCard.spaceAbove + WitlyIdeaCard.spaceBelow
    /// Above and below what is in it.
    static let padding: CGFloat = 2
    
    var body: some View {
        WitlyAtMostHigh(maxHeight: maxHeight) {
            ViewThatFits(in: .vertical) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        words
                        button
                    }
                } else {
                    HStack(spacing: 12) {
                        words.padding(.vertical, 6)
                        button
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    WitlyWholeLinesHigh(line: WitlyIdeaNote.lineHeight(dynamicTypeSize)) {
                        WitlyWholeLinesScrollView(line: WitlyIdeaNote.lineHeight(dynamicTypeSize)) { words }
                    }
                    button
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, Self.padding)
            .modifier(WitlyDubKeyBackground(shape: .rect(cornerRadius: 25)))
            .padding(.horizontal, WitlyTokens.Space.chatEdge)
            .padding(.top, WitlyIdeaCard.spaceAbove)
            .padding(.bottom, WitlyIdeaCard.spaceBelow)
        }
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(dynamicTypeSize.isAccessibilitySize ? WitlyTokens.Fonts.note.weight(.semibold) : WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityShowsLargeContentViewer { Text(title) }
    }
    
    private var button: some View {
        WitlyTextButton(title: UntranslatedL10n.screenWitlyCreditsAction, isSmall: true, action: onOpenCredits)
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }
}

/// The user's credits run low. It is there for a moment, so its text grows no further than leaves the card and the row their place.
private struct WitlyLowCreditsLine: View {
    let onOpenCredits: () -> Void
    
    var body: some View {
        WitlyCreditsLine(title: UntranslatedL10n.screenWitlyIdeasCreditsLow, onOpenCredits: onOpenCredits)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: - Previews

struct WitlyIdeaCardArea_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        card("six minutes. someone warn the neighbours")
            .previewDisplayName("Idea")
        card("💀")
            .previewDisplayName("Emoji")
        card(String(repeating: "we let him do it on one condition: he wears the cape. ", count: 5))
            .previewDisplayName("Long idea")
        WitlyIdeaCardView(text: "let him have it", place: .init(id: "2", number: 2, count: 5)) { } onPutAway: { } onStep: { _ in }
            .padding()
            .previewLayout(.sizeThatFits)
            .previewDisplayName("One of several")
        WitlyLowCreditsLine { }
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Credits are low")
        note(.nothing)
            .previewDisplayName("Nothing")
        note(.moodGone)
            .previewDisplayName("Mood gone")
        note(.failed)
            .previewDisplayName("Failed")
        note(.outOfCredits)
            .previewDisplayName("Out of credits")
        WitlyDraftReplacedNotice { }
            .padding(.vertical)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Draft replaced")
    }
    
    private static func card(_ text: String) -> some View {
        WitlyIdeaCardView(text: text) { } onPutAway: { }
            .padding()
            .previewLayout(.sizeThatFits)
    }
    
    private static func note(_ note: WitlyIdeaCard.Note) -> some View {
        WitlyIdeaNote(note: note) { } onOpenCredits: { }
            .previewLayout(.sizeThatFits)
    }
}
