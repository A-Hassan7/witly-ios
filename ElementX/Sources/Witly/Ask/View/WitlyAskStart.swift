//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Ask Witly before the first question: the mascot, the latest past questions, and questions to start with.
struct WitlyAskStart: View {
    /// More of them are behind the clock.
    static let maxRecent = 2
    
    /// Questions to start with. A tap only fills the field in, so it costs nothing.
    let chips: [String]
    let onChoose: (String) -> Void
    
    @State private var list: WitlyAskHistoryList
    @State private var hasOpeningFailed = false
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 25
    
    init(conversation: WitlyAskConversation, assistant: WitlyAssistant, chips: [String], onChoose: @escaping (String) -> Void) {
        self.chips = chips
        self.onChoose = onChoose
        _list = State(initialValue: .init(conversation: conversation, assistant: assistant))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 8)
            hello
            Spacer(minLength: 12)
            // Twice as much between the parts as above and below them.
            Spacer(minLength: 12)
            if !list.conversations.isEmpty {
                recent
                Spacer(minLength: 12)
                Spacer(minLength: 12)
            }
            if !chips.isEmpty {
                questions
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Also when the user comes back from the past questions, where one may have been deleted.
        .task { await list.loadLatest() }
    }
    
    private var hello: some View {
        let isShort = WitlyAskScreenSize.isShort
        return HStack(spacing: 13) {
            WitlyMascotView(.idea, size: isShort ? 42 : 52, isAnimated: true)
            Text(UntranslatedL10n.screenWitlyAskHello)
                .font(isShort ? WitlyTokens.Fonts.message : .system(size: titleSize, weight: .bold))
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
    }
    
    private var recent: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(UntranslatedL10n.screenWitlyAskRecentQuestions)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            if hasOpeningFailed {
                WitlyAskNote(title: UntranslatedL10n.screenWitlyAskHistoryFailedTitle, message: UntranslatedL10n.screenWitlyAskHistoryFailedMessage)
            }
            ForEach(list.conversations.prefix(Self.maxRecent)) { conversation in
                WitlyAskPastRow(conversation: conversation, roomName: list.roomName(for: conversation), isOpening: list.openingID == conversation.id) {
                    Task {
                        let isOpen = await list.open(conversation)
                        hasOpeningFailed = !isOpen && list.hasFailed
                    }
                }
            }
        }
        .disabled(list.openingID != nil)
    }
    
    private var questions: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(chips, id: \.self) { question in
                WitlySteadyButton { onChoose(question) } label: {
                    Text(question)
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.muted)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .frame(minHeight: WitlyTokens.tapSize)
                        .overlay {
                            RoundedRectangle(cornerRadius: 23).strokeBorder(WitlyTokens.edge, lineWidth: 1)
                        }
                        .contentShape(.rect(cornerRadius: 23))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A past question with its chat and day. A tap opens its conversation.
struct WitlyAskPastRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let conversation: WitlyAskPastConversation
    /// Nil where all of them are from one chat, or when it was asked in none.
    let roomName: String?
    let isOpening: Bool
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(conversation.title.isEmpty ? L10n.commonImage : conversation.title)
                        .font(WitlyTokens.Fonts.body.weight(.medium))
                        .foregroundStyle(WitlyTokens.ink)
                    details
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isOpening {
                    ProgressView()
                } else {
                    CompoundIcon(\.chevronRight, size: .xSmall, relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 13)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(WitlyTokens.soft, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, shape)
    }
    
    /// Its chat and day, which is how people find an old question. Large words get lines of their own, so that none ends in a dot.
    @ViewBuilder
    private var details: some View {
        let parts = [roomName, WitlyAskDate.day(of: conversation.updatedAt)].compactMap(\.self)
        if dynamicTypeSize.isAccessibilitySize {
            ForEach(parts, id: \.self) { Text($0) }
        } else {
            Text(parts.joined(separator: " · "))
        }
    }
    
    /// Like something the user said.
    private var shape: UnevenRoundedRectangle {
        .init(topLeadingRadius: WitlyTokens.Radius.bubble, bottomLeadingRadius: WitlyTokens.Radius.bubble,
              bottomTrailingRadius: WitlyTokens.Radius.bubbleTail, topTrailingRadius: WitlyTokens.Radius.bubble)
    }
}

enum WitlyAskScreenSize {
    /// Of the phone, and not of what the keyboard leaves: nothing may change its size when that comes.
    static var isShort: Bool {
        let window = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return window.map { $0.bounds.height <= 650 } ?? false
    }
}
