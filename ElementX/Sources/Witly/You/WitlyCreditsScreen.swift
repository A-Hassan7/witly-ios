//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// How many AI credits are left, and what they go on.
struct WitlyCreditsScreen: View {
    /// Over this page, one at a time.
    private enum Sheet: Identifiable {
        case creations
        case pastQuestions
        /// A past conversation that the user opened.
        case conversation
        
        var id: Self {
            self
        }
    }
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let model: WitlyBoardModel
    let assistant: WitlyAssistant
    /// Opens the new page. Nil for today's, a sheet over this one.
    var onPastQuestions: (() -> Void)?
    
    @State private var sheet: Sheet?
    /// What was in the conversation when the past ones came up, to tell whether the user opened one. Nil at any other time.
    @State private var entriesBefore: [WitlyAskConversation.Entry.ID]?
    
    private var conversation: WitlyAskConversation {
        assistant.conversation(for: .inbox)
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                balance
                WitlyBoardGroup(title: UntranslatedL10n.screenWitlyCreditsUses, hasCard: false) {
                    WitlyBoardRow(icon: .compound(\.chat), title: UntranslatedL10n.screenWitlyCreditsUsesReplies)
                    WitlyBoardRow(icon: .compound(\.search), title: UntranslatedL10n.screenWitlyAskTitle)
                    WitlyBoardRow(icon: .compound(\.image), title: UntranslatedL10n.screenWitlyCreditsUsesCreations)
                    WitlyBoardRow(icon: .compound(\.edit), title: UntranslatedL10n.screenWitlyCreditsUsesDrafts)
                }
                WitlyBoardGroup(title: UntranslatedL10n.screenWitlyCreditsInAsk) {
                    link(.creations) { sheet = .creations }
                    link(.pastQuestions, action: onPastQuestions ?? {
                        entriesBefore = conversation.entries.map(\.id)
                        sheet = .pastQuestions
                    })
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 16)
        }
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper, space: 12)
        .navigationTitle(UntranslatedL10n.screenWitlyCreditsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refreshCredits() }
        .sheet(item: $sheet, onDismiss: showOpenedConversation) { sheet in
            switch sheet {
            case .creations:
                WitlyCreationsScreen(assistant: assistant) { self.sheet = nil }
            case .pastQuestions:
                WitlyAskHistoryView(list: .init(conversation: conversation, assistant: assistant))
            case .conversation:
                WitlyAssistantSheet(content: .conversation(.inbox), assistant: assistant, mediaProvider: model.mediaProvider) { self.sheet = nil }
            }
        }
    }
    
    // MARK: - Balance
    
    @ViewBuilder
    private var balance: some View {
        switch model.credits {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 170)
        case .unavailable:
            WitlyBoardMessage(mascot: .off, title: UntranslatedL10n.screenWitlyAccountCreditsUnavailable, actionTitle: L10n.actionTryAgain) {
                Task { await model.retryCredits() }
            }
        case .noAllocation:
            text(UntranslatedL10n.screenWitlyAccountCreditsNoAllocation)
                .padding(.vertical, 22)
        case .available(let remaining, let allocated, let resetDate):
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 20))
                : AnyLayout(HStackLayout(spacing: 20))
            layout {
                meter
                VStack(alignment: .leading, spacing: 2) {
                    text(model.credits.isExhausted
                        ? UntranslatedL10n.screenWitlyAccountCreditsExhausted
                        : UntranslatedL10n.screenWitlyAccountCreditsRemaining(remaining.formatted(), allocated.formatted()))
                    if let resetDate {
                        Text(UntranslatedL10n.screenWitlyCreditsMoreOn(WitlyCredits.text(for: resetDate)))
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 22)
            .padding(.horizontal, 8)
            .accessibilityElement(children: .combine)
        }
    }
    
    private func text(_ text: String) -> some View {
        WitlyNumberText(text: text)
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(WitlyTokens.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
    
    private var meter: some View {
        ZStack {
            Circle().stroke(WitlyTokens.field, lineWidth: 10)
            Circle()
                .trim(from: 0, to: model.credits.fraction)
                .stroke(accent.fill, lineWidth: 10)
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(verbatim: "\(model.credits.remainingPercentage ?? 0)%")
                    .font(WitlyTokens.Fonts.pageTitle)
                Text(UntranslatedL10n.screenWitlyCreditsLeft)
                    .font(WitlyTokens.Fonts.bodyStrong)
            }
            .foregroundStyle(WitlyTokens.ink)
            // The ring doesn't grow.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .padding(5)
        .frame(width: 126, height: 126)
    }
    
    // MARK: - In Ask Witly
    
    private func link(_ setting: WitlySetting, action: @escaping () -> Void) -> some View {
        WitlyBoardRow(icon: setting.icon, title: setting.title, action: action)
            .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
    
    /// The list of past questions closes itself once the one the user chose is in the conversation.
    private func showOpenedConversation() {
        guard let entriesBefore else { return }
        self.entriesBefore = nil
        if !conversation.isEmpty, conversation.entries.map(\.id) != entriesBefore {
            sheet = .conversation
        }
    }
}
