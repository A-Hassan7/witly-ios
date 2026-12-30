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
        }
        .scrollDismissesKeyboard(.interactively)
        .background { WitlyTokens.paper.ignoresSafeArea() }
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

/// A row with a switch. A tap anywhere on it counts.
struct WitlyToggleRow: View {
    let icon: WitlyBoardIcon
    let title: String
    var note: String?
    @Binding var isOn: Bool
    
    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
            if let note {
                Text(note)
            }
        }
        .toggleStyle(WitlyToggleRowStyle(icon: icon, title: title, note: note))
    }
}

private struct WitlyToggleRowStyle: ToggleStyle {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    
    let icon: WitlyBoardIcon
    let title: String
    let note: String?
    
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: title, note: note)
            } icon: {
                WitlyBoardIconView(icon: icon)
            } end: {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .padding(2)
                    .frame(width: 48, height: 29, alignment: configuration.isOn ? .trailing : .leading)
                    .background(configuration.isOn ? accent.text : WitlyTokens.switchOff, in: .capsule)
                    .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: configuration.isOn)
                    .opacity(isEnabled ? 1 : 0.4)
                    .padding(.leading, 4)
            }
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// One of several to choose from. In a group without icons.
struct WitlyChoiceRow: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    let emoji: String?
    let isSelected: Bool
    let action: () -> Void
    
    /// - Parameter emoji: where other rows have their icon.
    init(title: String, emoji: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.emoji = emoji
        self.isSelected = isSelected
        self.action = action
    }
    
    var body: some View {
        Button(action: action) {
            Group {
                if let emoji {
                    WitlyBoardRowLayout {
                        text
                    } icon: {
                        Text(emoji)
                            .font(WitlyTokens.Fonts.body)
                            .fixedSize()
                            .accessibilityHidden(true)
                    } end: {
                        check
                    }
                } else {
                    HStack(spacing: WitlyBoardRow.iconSpacing) {
                        text
                        check
                    }
                    .modifier(WitlyRowFrame())
                }
            }
            .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    private var text: some View {
        Text(title)
            .font(WitlyTokens.Fonts.body)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    @ViewBuilder
    private var check: some View {
        if isSelected {
            CompoundIcon(\.check, size: .medium, relativeTo: WitlyTokens.Fonts.body)
                // The row says itself that it is selected.
                .accessibilityHidden(true)
        }
    }
}

/// A box to type in. The hint is a text of its own, as a field's own stays on one line and is cut there.
struct WitlyPageField: View {
    let hint: String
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
    }
    
    /// What was there if only Return was tapped, also with some of it selected. New lines in a pasted text become spaces.
    static func oneLine(_ text: String, replacing old: String) -> String {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let isReturn = lines.count == 2 && !old.contains(where: \.isNewline)
            && old.hasPrefix(lines[0]) && old.hasSuffix(lines[1]) && lines[0].count + lines[1].count <= old.count
        return isReturn ? old : lines.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
