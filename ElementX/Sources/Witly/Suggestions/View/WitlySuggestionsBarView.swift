//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The compact Witly suggestion surface, mounted directly above the standard composer
/// (`RoomScreen.swift`, `// WITLY SEAM`). Purely presentational — driven by `WitlyRoomSuggestionsState`
/// and a handful of callbacks so it stays trivially previewable/testable without any networking or
/// timeline dependency (see `WitlySuggestionsBarContainer` for the live `ObservableObject` wiring).
///
/// Per product-spec §7.1 / DRIVE-C4: suggestion text is the focus. No model names, confidence scores,
/// technical metadata, or large persona/source labels are ever shown here.
struct WitlySuggestionsBarView: View {
    /// The bar keeps its height whatever it shows, so that the messages above it don't move.
    static let minHeight: CGFloat = 66
    static let cardWidth: CGFloat = 220
    static let cardHeight: CGFloat = 54
    
    let state: WitlyRoomSuggestionsState
    /// "1 January", when the user's AI credits are refilled.
    var creditsResetDate: String?
    /// A suggestion just took the place of what the user had written.
    var hasReplacedDraft = false
    /// Tapping a card inserts it into the composer as an editable draft — never sends.
    let onTapSuggestion: (WitlySuggestion) -> Void
    let onRegenerate: () -> Void
    var onUndo: () -> Void = { }
    var onOpenCredits: () -> Void = { }
    /// The ✨ button: opens the deeper Witly surface.
    let onOpenWitly: () -> Void
    
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onOpenWitly) { WitlySparklesLabel() }
                .buttonStyle(.plain)
                .accessibilityLabel("Witly")
            
            if hasReplacedDraft {
                message(UntranslatedL10n.screenWitlySuggestionsReplaced, action: UntranslatedL10n.screenWitlySuggestionsUndo, perform: onUndo)
            } else {
                content
            }
        }
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, minHeight: Self.minHeight, alignment: .leading)
        // The redesign has the wallpaper behind it.
        .background(WitlyBrand.colorScheme.redesign == nil ? Color.compound.bgCanvasDefault : .clear)
        .animation(.default, value: state)
        .animation(.default, value: hasReplacedDraft)
    }
    
    @ViewBuilder
    private var content: some View {
        switch state.phase {
        case .idle:
            WitlyPillButton(title: state.replyTo == nil ? UntranslatedL10n.screenWitlySuggestionsAction : UntranslatedL10n.screenWitlySuggestionsReplyAction,
                            action: onRegenerate)
        case .generating, .streaming, .ready:
            cards
        case .failed:
            message(UntranslatedL10n.screenWitlySuggestionsFailed, action: L10n.actionTryAgain, perform: onRegenerate)
        case .outOfCredits:
            message(creditsResetDate.map { UntranslatedL10n.screenWitlySuggestionsOutOfCredits($0) } ?? UntranslatedL10n.screenWitlyCreditsUsedUpTitle,
                    action: UntranslatedL10n.screenWitlyCreditsAction, perform: onOpenCredits)
        }
    }
    
    private var cards: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 8) {
                ForEach(state.suggestions) { suggestion in
                    WitlySuggestionCard(suggestion: suggestion) { onTapSuggestion(suggestion) }
                }
                if state.phase == .ready {
                    regenerateButton
                } else {
                    // Suggestions take the place of these one by one.
                    ForEach(state.suggestions.count..<max(2, state.suggestions.count + 1), id: \.self) { _ in
                        WitlySkeletonLines()
                            .padding(.horizontal, 12)
                            .frame(width: Self.cardWidth, height: Self.cardHeight)
                            .witlySuggestionCardBackground()
                    }
                }
            }
            .padding(.vertical, 6)
            .padding(.trailing, 12)
        }
        // Must be on the ScrollView itself: a horizontal ScrollView otherwise reports a minimal
        // height to its parent and clips taller (wrapped, multi-line) cards. This makes it adopt
        // its content's ideal height so the row grows to fit larger text sizes.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(state.suggestions.isEmpty ? L10n.commonLoading : UntranslatedL10n.screenWitlySuggestionsTitle)
    }
    
    private var regenerateButton: some View {
        Button(action: onRegenerate) {
            CompoundIcon(\.restart, size: .small, relativeTo: .compound.bodySM)
                // Larger ones don't fit in the circle.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
                .frame(width: 44, height: 44)
                .background(WitlyBrand.colorScheme.accentTint, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlySuggestionsRegenerate)
    }
    
    private func message(_ text: String, action title: String, perform action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            WitlyPillButton(title: title, action: action)
                .fixedSize()
        }
        .padding(.trailing, 12)
        .padding(.vertical, 6)
    }
}

private struct WitlySuggestionCard: View {
    let suggestion: WitlySuggestion
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            Text(suggestion.text)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textPrimary)
                .multilineTextAlignment(.leading)
                // More would make the bar taller and move the chat. The whole text is in the composer after a tap.
                .lineLimit(2)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                // Rigid width BEFORE fixedSize so the height is measured at the exact width the
                // card renders at.
                .frame(width: WitlySuggestionsBarView.cardWidth, alignment: .leading)
                .frame(minHeight: WitlySuggestionsBarView.cardHeight)
                .fixedSize(horizontal: false, vertical: true)
                // Stretch to the row's height (the tallest sibling card) so every card is the same
                // height; `.leading` centres vertically while keeping the text left-aligned.
                .frame(maxHeight: .infinity, alignment: .leading)
                .witlySuggestionCardBackground()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(suggestion.text)
        .accessibilityHint(UntranslatedL10n.screenWitlySuggestionsInsertHint)
    }
}

// MARK: - Previews

struct WitlySuggestionsBarView_Previews: PreviewProvider, TestablePreview {
    static let sampleSuggestions = [
        WitlySuggestion(id: "0", text: "Haha no way, tell me everything", tone: "casual"),
        WitlySuggestion(id: "1", text: "Bold of you to assume I wasn't already on my way", tone: "banter"),
        WitlySuggestion(id: "2", text: "Sure, let me just drop everything for this 🙄", tone: "sarcastic")
    ]
    
    static var previews: some View {
        Group {
            bar(.idle)
                .previewDisplayName("Idle")
            bar(.init(replyTo: .init(eventID: "$1", senderID: "@sam:example.com", body: "Did you find my keys?")))
                .previewDisplayName("Replying")
            bar(.init(phase: .generating))
                .previewDisplayName("Generating")
            bar(.init(phase: .streaming, suggestions: [sampleSuggestions[0]]))
                .previewDisplayName("Streaming (first card)")
            bar(.init(phase: .ready, suggestions: sampleSuggestions))
                .previewDisplayName("Ready")
            bar(.init(phase: .ready, suggestions: sampleSuggestions), hasReplacedDraft: true)
                .previewDisplayName("Draft replaced")
            bar(.init(phase: .failed))
                .previewDisplayName("Error")
            bar(.init(phase: .outOfCredits))
                .previewDisplayName("Out of credits")
        }
        .previewLayout(.sizeThatFits)
    }
    
    private static func bar(_ state: WitlyRoomSuggestionsState, hasReplacedDraft: Bool = false) -> some View {
        WitlySuggestionsBarView(state: state, creditsResetDate: "1 January", hasReplacedDraft: hasReplacedDraft,
                                onTapSuggestion: { _ in }, onRegenerate: { }, onOpenWitly: { })
    }
}
