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
        .onAppear(perform: announce)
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
    
    /// Not cut off by what VoiceOver reads when a page closes, as for a toast.
    private func announce() {
        var announcement = AttributedString(text)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}

/// The same above every page, in place of a toast.
struct WitlyUndoIndicator: Equatable {
    let text: String
    /// Above what lies at the bottom of the page.
    let bottomPadding: CGFloat
    let onUndo: () -> Void
    
    static func == (lhs: WitlyUndoIndicator, rhs: WitlyUndoIndicator) -> Bool {
        lhs.text == rhs.text && lhs.bottomPadding == rhs.bottomPadding
    }
}

struct WitlyUndoIndicatorView: View {
    let indicator: WitlyUndoIndicator
    /// An indicator stays for a moment after it was taken back, and Undo works once.
    @State private var isUndone = false
    
    var body: some View {
        ZStack {
            if !isUndone {
                WitlyUndoNotice(text: indicator.text) {
                    isUndone = true
                    indicator.onUndo()
                }
            }
        }
        .padding(.bottom, indicator.bottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .transition(.opacity)
    }
}
