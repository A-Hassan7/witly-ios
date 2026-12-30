//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The frame of a page: its title in the bar, and its groups below each other.
struct WitlyInChatPage<Content: View>: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    @ViewBuilder let content: Content
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                content
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, WitlyTokens.Space.screenEdge)
        }
        .background(WitlyTokens.paper)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .tint(accent.text)
    }
}

/// Rows in one box, with lines between them.
struct WitlyRowGroup<Content: View>: View {
    var heading: String?
    var footer: String?
    /// Where the line between two rows starts. With an icon, where the title does.
    var lineInset: CGFloat = 50
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let heading {
                Text(heading)
                    .font(WitlyTokens.Fonts.heading)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, 12)
                    .accessibilityAddTraits(.isHeader)
            }
            // Lazy, as there can be a row for every chat.
            LazyVStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.overlay(alignment: .top) {
                            if row.id != rows.first?.id {
                                WitlyTokens.edge
                                    .frame(height: 1)
                                    .padding(.leading, lineInset)
                                    .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
                            }
                        }
                    }
                }
            }
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
            if let footer {
                Text(footer)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WitlyRowText: View {
    let title: String
    var subtitle: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(WitlyTokens.Fonts.body)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A row to tap, with an icon.
struct WitlyRow: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let icon: CompoundIcon
    let title: String
    var value: String?
    /// Shows the dot that says there is something new.
    var isNew = false
    /// It opens another page.
    var leads = false
    var isDanger = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                icon
                    .foregroundStyle(isDanger ? WitlyTokens.danger : accent.text)
                    .accessibilityHidden(true)
                // With large text the value goes below the title.
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    WitlyRowText(title: title)
                        .foregroundStyle(isDanger ? WitlyTokens.danger : WitlyTokens.ink)
                    if let value {
                        Text(value)
                            .font(WitlyTokens.Fonts.preview)
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                if isNew {
                    Circle()
                        .fill(WitlyTokens.ink)
                        .frame(width: 8, height: 8)
                        .accessibilityLabel(UntranslatedL10n.screenWitlyKnowsNew)
                }
                if leads {
                    WitlyRowChevron(color: accent.text)
                }
            }
            .modifier(WitlyRowFrame())
        }
        .buttonStyle(.plain)
    }
}

struct WitlyRowChevron: View {
    let color: Color
    
    var body: some View {
        CompoundIcon(\.chevronRight, size: .small, relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

/// The space in a row, all of which can be tapped.
struct WitlyRowFrame: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            .padding(.vertical, WitlyTokens.Space.insideRowVertical)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.rowHeight, alignment: .leading)
            .contentShape(.rect)
    }
}

/// A row with a switch in Witly's colours. A tap anywhere on it counts.
struct WitlySwitchStyle: ToggleStyle {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 11) {
                configuration.label
                    .foregroundStyle(WitlyTokens.ink)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .padding(2)
                    .frame(width: 48, height: 29, alignment: configuration.isOn ? .trailing : .leading)
                    .background(configuration.isOn ? accent.text : WitlyTokens.switchOff, in: .capsule)
                    .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: configuration.isOn)
            }
            .modifier(WitlyRowFrame())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// The one button that a page or a dialog is for.
struct WitlyBigButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    /// It deletes something.
    var isDestructive = false
    var isBusy = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .opacity(isBusy ? 0 : 1)
                .overlay {
                    if isBusy {
                        ProgressView().tint(isDestructive ? .white : accent.onFill)
                    }
                }
                .foregroundStyle(isDestructive ? .white : accent.onFill)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(isDestructive ? WitlyTokens.destroy : accent.fill, in: .capsule)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }
}

/// The quiet button under it.
struct WitlyTextButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.text)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
