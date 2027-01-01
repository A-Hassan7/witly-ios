//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Says for a moment what was done, with a way to take it back. For what silences or removes a chat, or replaces a draft.
/// Where one with a button comes and goes needs `witlyTakesTapsAfterNotice`, so that a second tap presses nothing below it.
/// `button` is for one that says what it takes back, or that tries again. Without `onUndo` it has no button and only says something, such as that it didn't work.
struct WitlyUndoNotice: View {
    @Environment(\.witlyNoticePlace) private var place
    
    let text: String
    var button = UntranslatedL10n.screenWitlySuggestionsUndo
    var onUndo: (() -> Void)?
    
    var body: some View {
        // Large words go below each other instead of off the screen.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content(hasOneLine: true) }
                .padding(.vertical, 4)
            VStack(spacing: 8) { content(hasOneLine: false) }
                .padding(.vertical, 14)
        }
        .foregroundStyle(WitlyTokens.paper)
        .padding(.horizontal, 18)
        .background(WitlyTokens.ink, in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .witlyKeepsTapsOfNotice()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            if onUndo != nil {
                place?.frame = frame
            }
        }
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .onAppear(perform: announce)
    }
    
    @ViewBuilder
    private func content(hasOneLine: Bool) -> some View {
        Text(text)
            .font(WitlyTokens.Fonts.heading)
            .multilineTextAlignment(.center)
            // As high as with the button.
            .frame(minHeight: hasOneLine && onUndo == nil ? WitlyTokens.tapSize : nil)
        if let onUndo {
            Button {
                place?.takeTaps()
                onUndo()
            } label: {
                Text(button)
                    .font(WitlyTokens.Fonts.mood)
                    .frame(minWidth: WitlyTokens.tapSize, minHeight: hasOneLine ? WitlyTokens.tapSize : nil)
                    // Below the text it is only as high as its word, and a tap around it counts too.
                    .contentShape([.interaction, .accessibility], Rectangle().inset(by: hasOneLine ? 0 : -12))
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
    let id = UUID()
    let text: String
    var button = UntranslatedL10n.screenWitlySuggestionsUndo
    /// Nil for one that only says something.
    var onUndo: (() -> Void)?
    
    /// Nil without a button.
    var buttonID: UUID? {
        onUndo == nil ? nil : id
    }
    
    static func == (lhs: WitlyUndoIndicator, rhs: WitlyUndoIndicator) -> Bool {
        lhs.id == rhs.id
    }
}

struct WitlyUndoIndicatorView: View {
    let indicator: WitlyUndoIndicator
    var foot = WitlyFoot.shared
    var window: () -> UIWindow? = { WitlyFoot.window }
    /// An indicator stays for a moment after it was taken back, and Undo works once.
    @State private var undoneID: UUID?
    /// Where notices can be, in the window.
    @State private var area = CGRect.zero
    @State private var height: CGFloat = 0
    /// Where the notice ends, in the window.
    @State private var end: CGFloat?
    
    private var currentEnd: CGFloat? {
        window().map { foot.endOfNotice(in: $0) }
    }
    
    private var bottomPadding: CGFloat {
        guard let end else { return WitlyFoot.roomWithoutFoot }
        // Never out at the top, however high the message field is.
        return min(area.maxY - end, area.height - height)
    }
    
    var body: some View {
        ZStack {
            if undoneID != indicator.id {
                WitlyUndoNotice(text: indicator.text, button: indicator.button, onUndo: indicator.onUndo == nil ? nil : { undo() })
                    // One that follows another is new, and says its text too.
                    .id(indicator.id)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .padding(.bottom, bottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { new in
            area = new
            end = currentEnd
        }
        // Nothing tells when another page opens or closes, or its foot moves.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                let new = currentEnd
                guard !Task.isCancelled, new != end else { continue }
                withAnimation(.elementDefault) { end = new }
            }
        }
        .transition(.opacity)
    }
    
    private func undo() {
        undoneID = indicator.id
        indicator.onUndo?()
    }
}
