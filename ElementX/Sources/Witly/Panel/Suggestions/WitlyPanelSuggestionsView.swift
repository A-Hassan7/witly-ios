//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The panel's Suggestions tab (product-spec §7.3): the full current suggestion set, regenerate,
/// and a custom-intent field so the user can steer generation ("tell them I'm running late") instead
/// of only reacting to whatever the carousel produced automatically. Tapping a suggestion here does
/// the same thing as tapping a carousel card — inserts it as an editable composer draft, never sends
/// — and additionally dismisses the sheet so the user lands back in the composer to finish it.
struct WitlyPanelSuggestionsView: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    @State private var intentText = ""
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isIntentFieldFocused: Bool
    
    private var credits: WitlyCredits {
        viewModel.assistant.credits
    }
    
    private var isOutOfCredits: Bool {
        viewModel.state.phase == .outOfCredits || credits.isUsedUp
    }
    
    private var fieldDisabledReason: String? {
        guard isOutOfCredits else { return nil }
        return credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsField($0) } ?? UntranslatedL10n.screenWitlyAskFieldUnavailable
    }
    
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let replyTo = viewModel.state.replyTo {
                        labelledText(UntranslatedL10n.screenWitlySuggestionsReplyingTo, replyTo.body)
                            .padding(.bottom, 4)
                    }
                    if let request = viewModel.state.request {
                        requestRow(request)
                    }
                    suggestionsSection
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            
            WitlyMessageField(text: $intentText, placeholder: UntranslatedL10n.screenWitlySuggestionsPlaceholder,
                              disabledReason: fieldDisabledReason, sendLabel: UntranslatedL10n.screenWitlySuggestionsAction,
                              isFocused: $isIntentFieldFocused, onSend: submitIntent)
                .padding(.top, 8)
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .padding(.bottom, 10)
        }
        .task { await credits.refresh() }
    }
    
    private func requestRow(_ request: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            labelledText(UntranslatedL10n.screenWitlySuggestionsRequest, request)
            Spacer(minLength: 0)
            Button(action: viewModel.clearRequest) {
                CompoundIcon(\.close, size: .xSmall, relativeTo: .compound.bodySM)
                    .foregroundStyle(.compound.iconSecondary)
                    .contentShape(Rectangle().inset(by: -14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(UntranslatedL10n.screenWitlySuggestionsClearRequest)
        }
        .padding(.bottom, 4)
    }
    
    private func labelledText(_ label: String, _ text: String) -> some View {
        Text("\(Text(label).foregroundStyle(.compound.textSecondary)) \(Text(text).fontWeight(.semibold))")
            .font(.compound.bodySM)
            .foregroundStyle(.compound.textPrimary)
            .lineLimit(2)
    }
    
    @ViewBuilder
    private var suggestionsSection: some View {
        switch viewModel.state.phase {
        case .idle where credits.isUsedUp, .outOfCredits:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyCreditsUsedUpTitle,
                            message: credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsUsedUpMessage($0) },
                            actionTitle: UntranslatedL10n.screenWitlyCreditsAction, action: viewModel.openCredits)
        case .idle where viewModel.state.replyTo != nil:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlySuggestionsEmptyTitle, message: UntranslatedL10n.screenWitlySuggestionsReplyEmptyMessage,
                            actionTitle: UntranslatedL10n.screenWitlySuggestionsReplyAction, action: viewModel.regenerate)
        case .idle:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlySuggestionsEmptyTitle, message: UntranslatedL10n.screenWitlySuggestionsEmptyMessage,
                            actionTitle: UntranslatedL10n.screenWitlySuggestionsAction, action: viewModel.regenerate)
        case .failed:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlySuggestionsFailedTitle, message: UntranslatedL10n.screenWitlySuggestionsFailedMessage,
                            actionTitle: L10n.actionTryAgain, action: viewModel.regenerate)
        case .generating, .streaming, .ready:
            ForEach(viewModel.state.suggestions) { suggestion in
                suggestionRow(suggestion)
            }
            if viewModel.state.phase == .ready {
                HStack {
                    WitlyPillButton(title: UntranslatedL10n.screenWitlySuggestionsRegenerate, icon: \.restart, action: viewModel.regenerate)
                    Spacer()
                    WitlyKnowsInfoButton {
                        viewModel.assistant.openKnows(.trace(.replies(roomID: viewModel.roomID)))
                    }
                }
                .padding(.top, 4)
            } else {
                ForEach(viewModel.state.suggestions.count..<max(3, viewModel.state.suggestions.count + 1), id: \.self) { _ in
                    WitlySkeletonLines()
                        .padding(.vertical, 12)
                        .padding(.horizontal, 14)
                        .witlySuggestionCardBackground()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.commonLoading)
            }
        }
    }
    
    private func suggestionRow(_ suggestion: WitlySuggestion) -> some View {
        Button {
            viewModel.insertSuggestion(suggestion)
            dismiss()
        } label: {
            Text(suggestion.text)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .witlySuggestionCardBackground()
        }
        .buttonStyle(.plain)
        .accessibilityHint(UntranslatedL10n.screenWitlySuggestionsInsertHint)
    }
    
    private func submitIntent() {
        let intent = intentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !intent.isEmpty else { return }
        viewModel.generate(customIntent: intent)
        intentText = ""
        isIntentFieldFocused = false
    }
}
