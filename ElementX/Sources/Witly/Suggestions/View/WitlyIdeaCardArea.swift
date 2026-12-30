//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What stands between the chat and the message field: the idea card, or what there is to say in its place. Usually nothing.
struct WitlyIdeaCardArea: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.witlyNeedsButtonRow) private var hasButtonRow
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    /// Counts what the phone answers with a light tap: using an idea and every swipe.
    @State private var touches = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // Over the chat, which stays where it is: a line without a height, with the notice standing on it.
            Color.clear
                .frame(height: 0)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 0) {
                        if card.saysUsesCredits {
                            WitlyUsesCreditsNotice()
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 8)
                                .transition(.opacity)
                        }
                        if hasNotice {
                            WitlyDraftReplacedNotice(onUndo: card.undo)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 8)
                                .transition(.opacity)
                        }
                    }
                }
            
            if viewModel.isIdeaShowing, let idea = viewModel.idea {
                let round = viewModel.state
                let cards = round.cards
                let hasMoods = round.moods.count > 1 && card.hasRoomForMoods
                WitlyIdeaCardView(text: idea.text, maxHeight: hasMoods ? card.maxHeightAboveMoods : card.maxHeight,
                                  place: .init(id: idea.id, number: (cards.firstIndex(of: idea) ?? 0) + 1, count: cards.count,
                                               isAfterLast: round.deck.movesForward)) {
                    touches += 1
                    viewModel.insertSuggestion(idea)
                } onPutAway: {
                    touches += 1
                    card.putAway()
                } onStep: { direction in
                    touches += 1
                    viewModel.stepIdea(by: direction)
                }
                .padding(.top, 8)
                .padding(.horizontal, WitlyTokens.Space.chatEdge)
                .padding(.bottom, 13)
                .transition(transition(hasMoods: hasMoods))
                
                if hasMoods {
                    WitlyMoodRow(moods: round.moods, chosen: idea.mood?.id, endedMoods: round.deck.endedMoods,
                                 moodInProgress: viewModel.moodInProgress, onTap: viewModel.moodTapped)
                        .padding(.horizontal, WitlyTokens.Space.chatEdge)
                        .padding(.bottom, WitlyMoodRow.spaceBelow)
                        .transition(reduceMotion ? .identity : .opacity)
                }
            }
            
            // Also under the card, when one more idea was asked for and there is none.
            if let note = card.note, card.canTakeIdea, !viewModel.isOff {
                WitlyIdeaNote(note: note, onTryAgain: viewModel.tryAgain, onOpenCredits: viewModel.openCredits)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: hasNotice)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: card.saysUsesCredits)
        .sensoryFeedback(.impact(weight: .light), trigger: touches)
    }
    
    /// Undo would change a field that is used for something else.
    private var hasNotice: Bool {
        card.hasReplacedDraft && card.canTakeIdea
    }
    
    private func transition(hasMoods: Bool) -> AnyTransition {
        reduceMotion ? .identity : .init(WitlyIdeaCardTransition(isRightToLeft: layoutDirection == .rightToLeft,
                                                                 fieldHeight: hasButtonRow ? card.fieldHeight : nil,
                                                                 moodsHeight: hasMoods ? WitlyMoodRow.height + WitlyMoodRow.spaceBelow : 0))
    }
}

/// One quiet line for somebody who asked for an idea and gets none.
struct WitlyIdeaNote: View {
    let note: WitlyIdeaCard.Note
    let onTryAgain: () -> Void
    let onOpenCredits: () -> Void
    
    private var text: String {
        switch note {
        case .nothing: UntranslatedL10n.screenWitlyIdeasNothing
        case .failed: UntranslatedL10n.screenWitlyIdeasFailed
        case .outOfCredits: UntranslatedL10n.screenWitlyCreateSheetNoCreditsTitle
        case .moodGone: UntranslatedL10n.screenWitlyIdeasMoodGone
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            Text(text)
                .foregroundStyle(note == .outOfCredits ? WitlyTokens.ink : WitlyTokens.muted)
            switch note {
            case .nothing, .moodGone:
                EmptyView()
            case .failed:
                WitlyTextButton(title: L10n.actionTryAgain, isSmall: true, action: onTryAgain)
            case .outOfCredits:
                Text(UntranslatedL10n.screenWitlyCreateSheetNoCreditsMessage)
                    .foregroundStyle(WitlyTokens.muted)
                WitlyTextButton(title: UntranslatedL10n.screenWitlyCreditsAction, isSmall: true, action: onOpenCredits)
            }
        }
        .font(WitlyTokens.Fonts.note)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .padding(.top, 8)
        .padding(.bottom, note == .nothing || note == .moodGone ? 8 : 0)
        // Part of the message field, and not of the chat as the card is.
        .background(WitlyTokens.Chat.paper)
        .onAppear { AccessibilityNotification.Announcement(text).post() }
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

/// After every tap that costs credits.
struct WitlyUsesCreditsNotice: View {
    var body: some View {
        Text(UntranslatedL10n.screenWitlyIdeasNew)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.paper)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(WitlyTokens.ink, in: .rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            // It stands over the chat, which can still be scrolled there.
            .allowsHitTesting(false)
            .onAppear { AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyIdeasNew).post() }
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
        WitlyUsesCreditsNotice()
            .padding()
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Uses credits")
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
