//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Says for a moment what was done, with a way to take it back. For what silences or removes a chat, or replaces a draft.
/// Without `onUndo` it has no button and only says something, such as that it didn't work.
struct WitlyUndoNotice: View {
    let text: String
    var onUndo: (() -> Void)?
    
    var body: some View {
        // Large words go below each other instead of off the screen.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content }
            VStack(spacing: 0) { content }
        }
        .foregroundStyle(WitlyTokens.paper)
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .background(WitlyTokens.ink, in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .onAppear { AccessibilityNotification.Announcement(text).post() }
    }
    
    @ViewBuilder
    private var content: some View {
        Text(text)
            .font(WitlyTokens.Fonts.heading)
            .multilineTextAlignment(.center)
            // As high as with the button.
            .frame(minHeight: onUndo == nil ? WitlyTokens.tapSize : nil)
        if let onUndo {
            Button(action: onUndo) {
                Text(UntranslatedL10n.screenWitlySuggestionsUndo)
                    .font(WitlyTokens.Fonts.mood)
                    .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("witly-undo")
        }
    }
}
