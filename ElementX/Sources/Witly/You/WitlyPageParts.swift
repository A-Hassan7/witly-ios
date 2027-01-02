//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

/// The frame of a page behind the Board: its title in the bar, and its groups below each other.
struct WitlyPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                content
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 6)
            .padding(.bottom, 24)
            // The page can be in a sheet, as the connected apps from Ask Witly.
            .witlySteadyButtons()
        }
        .scrollDismissesKeyboard(.interactively)
        .background { WitlyTokens.paper.ignoresSafeArea() }
        // 12 below it, 6 of them the page's own.
        .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper, space: 6)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// For a page that asks before it is left. Its own back button then looks like the one of the system, which it replaces once
/// there is something to lose.
struct WitlyPageBackIcon: View {
    var body: some View {
        Image(systemSymbol: .chevronBackward)
            .fontWeight(.semibold)
    }
}

/// In the middle at the top of a page: a picture, what it says, and what to do about it.
struct WitlyPageHero<Art: View, Action: View>: View {
    let title: String
    var message: String?
    /// Smaller, under the message.
    var note: String?
    /// Only keeps the room of the title, so that nothing moves once it can be shown.
    var hidesTitle = false
    @ViewBuilder let art: Art
    @ViewBuilder let action: Action
    
    var body: some View {
        VStack(spacing: 10) {
            art
            VStack(spacing: 6) {
                Text(title)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                    .opacity(hidesTitle ? 0 : 1)
                    .accessibilityHidden(hidesTitle)
                if let message {
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                }
                if let note {
                    Text(note)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            action
                .padding(.top, 6)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }
}

extension WitlyPageHero where Action == EmptyView {
    init(title: String, message: String? = nil, @ViewBuilder art: () -> Art) {
        self.init(title: title, message: message, art: art) { EmptyView() }
    }
}

/// The picture of a hero that has no mascot or logo.
struct WitlyPageHeroIcon: View {
    @Environment(\.witlyAccent) private var accent
    
    let icon: KeyPath<CompoundIcons, Image>
    
    var body: some View {
        CompoundIcon(icon, size: .custom(50), relativeTo: WitlyTokens.Fonts.message)
            .foregroundStyle(accent.text)
            .accessibilityHidden(true)
    }
}

/// A box to type in, which stays above the keyboard in a `WitlyFormScrollView`. The hint is a text of its own, as a field's own stays on one line and is cut there.
///
/// VoiceOver may not say the title of a field with an empty prompt, so the field gets a name here.
struct WitlyPageField: View {
    let hint: String
    /// What VoiceOver calls it: the heading above it, where there is one, else the hint.
    var name: String?
    @Binding var text: String
    var minHeight: CGFloat = 50
    var isMultiline = false
    /// Whether a text of one line, such as a name, takes more of them at the accessibility text sizes instead of being cut.
    var wrapsLargeText = false
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isFocused: Bool
    
    private var wraps: Bool {
        isMultiline || (wrapsLargeText && dynamicTypeSize.isAccessibilitySize)
    }
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(hint)
                    .foregroundStyle(WitlyTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            TextField(hint, text: $text, prompt: Text(verbatim: ""), axis: wraps ? .vertical : .horizontal)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityLabel(name ?? hint)
                .focused($isFocused)
                .onChange(of: text) { old, new in
                    // In a field that wraps, Return writes a new line instead of closing the keyboard.
                    guard wraps, !isMultiline, new.contains(where: \.isNewline) else { return }
                    let line = Self.oneLine(new, replacing: old)
                    text = line
                    if line == old {
                        isFocused = false
                    }
                }
        }
        .font(WitlyTokens.Fonts.body)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .background(WitlyTokens.field, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
        .witlyKeepsAboveKeyboard(text: text, isFocused: isFocused)
    }
    
    /// What was there if only Return was tapped, also with some of it selected. New lines in a pasted text become spaces.
    static func oneLine(_ text: String, replacing old: String) -> String {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let isReturn = lines.count == 2 && !old.contains(where: \.isNewline)
            && old.hasPrefix(lines[0]) && old.hasSuffix(lines[1]) && lines[0].count + lines[1].count <= old.count
        return isReturn ? old : lines.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
