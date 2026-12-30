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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    /// Counts what the phone answers with a light tap: using an idea and swiping it away.
    @State private var touches = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // Over the chat, which stays where it is: a line without a height, with the notice standing on it.
            Color.clear
                .frame(height: 0)
                .overlay(alignment: .bottom) {
                    if hasNotice {
                        WitlyDraftReplacedNotice(onUndo: card.undo)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 8)
                            .transition(.opacity)
                    }
                }
            
            if viewModel.isIdeaShowing, let idea = viewModel.idea {
                WitlyIdeaCardView(text: idea.text, maxHeight: card.maxHeight(isOnSide: verticalSizeClass == .compact)) {
                    touches += 1
                    viewModel.insertSuggestion(idea)
                } onPutAway: {
                    touches += 1
                    card.putAway()
                }
                .padding(.top, WitlyIdeaCard.spaceAbove)
                .padding(.horizontal, WitlyTokens.Space.chatEdge)
                .padding(.bottom, WitlyIdeaCard.spaceBelow)
                .transition(transition)
            } else if let note = card.note, card.canTakeIdea, !viewModel.isOff {
                WitlyIdeaNote(note: note, onTryAgain: viewModel.regenerate, onOpenCredits: viewModel.openCredits)
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(WitlyIdeaPeek(viewModel: viewModel))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: hasNotice)
        .sensoryFeedback(.impact(weight: .light), trigger: touches)
    }
    
    /// Undo would change a field that is used for something else.
    private var hasNotice: Bool {
        card.hasReplacedDraft && card.canTakeIdea
    }
    
    private var transition: AnyTransition {
        reduceMotion ? .identity : .init(WitlyIdeaCardTransition(isRightToLeft: layoutDirection == .rightToLeft,
                                                                 fieldHeight: hasButtonRow ? card.fieldHeight : nil))
    }
}

extension View {
    /// Leaves the card less room by the height of this row, which may be empty. Without the card nothing changes.
    @ViewBuilder
    func witlyRowAboveCard(_ row: WitlyIdeaCard.Row, _ card: WitlyIdeaCard?) -> some View {
        if let card {
            // The stack is there without a row in it too, and then has no height.
            VStack(spacing: 0) { self }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { card.rowHeights[row] = $0 }
        } else {
            self
        }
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
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            Text(text)
                .foregroundStyle(note == .outOfCredits ? WitlyTokens.ink : WitlyTokens.muted)
            switch note {
            case .nothing:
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
        .padding(.bottom, note == .nothing ? 8 : 0)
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

// MARK: - Previews

struct WitlyIdeaCardArea_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        card("six minutes. someone warn the neighbours")
            .previewDisplayName("Idea")
        card("💀")
            .previewDisplayName("Emoji")
        card(String(repeating: "we let him do it on one condition: he wears the cape. ", count: 5))
            .previewDisplayName("Long idea")
        note(.nothing)
            .previewDisplayName("Nothing")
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
