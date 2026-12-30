//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

/// At the start of a row or a tile. Compound's where it has one that fits.
enum WitlyBoardIcon {
    case compound(KeyPath<CompoundIcons, Image>)
    case system(SFSymbol)
    case app(WitlyPlatformIdentity)
}

/// The space for an icon, which grows with the text, so that the titles of all rows begin at the same place.
private struct WitlyBoardIconWidth: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = 24
    
    var value: CGFloat {
        max(26, scaled)
    }
}

struct WitlyBoardIconView: View {
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .body) private var systemSize: CGFloat = 20
    private var width = WitlyBoardIconWidth()
    
    let icon: WitlyBoardIcon
    
    init(icon: WitlyBoardIcon) {
        self.icon = icon
    }
    
    var body: some View {
        Group {
            switch icon {
            case .compound(let icon): CompoundIcon(icon)
            case .system(let symbol): Image(systemSymbol: symbol).font(.system(size: systemSize))
            case .app(let platform): WitlyAppLogo(platform: platform, size: width.value + 1)
            }
        }
        .foregroundStyle(accent.text)
        .accessibilityHidden(true)
    }
}

/// Rows on one card, with lines between them that begin where the text does.
struct WitlyBoardGroup<Content: View>: View {
    private var iconWidth = WitlyBoardIconWidth()
    
    private let title: String?
    private let content: Content
    
    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                WitlyBoardHeading(title: title)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.overlay(alignment: .top) {
                            if row.id != rows.first?.id {
                                WitlyTokens.edge
                                    .frame(height: 1)
                                    .padding(.leading, WitlyTokens.Space.insideRowHorizontal + iconWidth.value + WitlyBoardRow.iconSpacing)
                                    .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
                            }
                        }
                    }
                }
            }
            .background(WitlyTokens.soft, in: RoundedRectangle(cornerRadius: WitlyTokens.Radius.group))
            .clipShape(RoundedRectangle(cornerRadius: WitlyTokens.Radius.group))
        }
    }
}

/// Above a group or the chips.
struct WitlyBoardHeading: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .padding(.horizontal, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

/// An icon, a title, and what is set at the end. With the largest text sizes that goes under the title.
struct WitlyBoardRow: View {
    static let iconSpacing: CGFloat = 10
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var iconWidth = WitlyBoardIconWidth()
    
    let icon: WitlyBoardIcon
    let title: String
    var note: String?
    var value: String?
    /// Nil for a row that only tells something.
    var action: (() -> Void)?
    
    init(icon: WitlyBoardIcon, title: String, note: String? = nil, value: String? = nil, action: (() -> Void)? = nil) {
        self.icon = icon
        self.title = title
        self.note = note
        self.value = value
        self.action = action
    }
    
    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(WitlyBoardPressedStyle())
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
    
    private var content: some View {
        HStack(spacing: Self.iconSpacing) {
            WitlyBoardIconView(icon: icon)
                .frame(width: iconWidth.value)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.ink)
                    if let note {
                        Text(note)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    Text(value)
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.leading)
            if action != nil {
                WitlyBoardChevron()
            }
        }
        .padding(.vertical, WitlyTokens.Space.insideRowVertical)
        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
        .frame(minHeight: WitlyTokens.rowHeight)
        .contentShape(.rect)
    }
}

struct WitlyBoardChevron: View {
    var color = WitlyTokens.muted
    
    var body: some View {
        CompoundIcon(\.chevronRight, size: .small, relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

/// For what has a fill of its own, which a plain button wouldn't change while it is held.
struct WitlyBoardPressedStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// The main button of a page, and the quiet one under it.
struct WitlyBoardButton: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    
    let title: String
    var isQuiet = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(isQuiet ? accent.text : accent.onFill)
                .multilineTextAlignment(.center)
                .padding(.vertical, 9)
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background {
                    if !isQuiet {
                        Capsule().fill(accent.fill)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .opacity(isEnabled ? 1 : 0.4)
    }
}

/// The mascot in the middle of a page with nothing else to show.
struct WitlyBoardMessage: View {
    let mascot: WitlyMascotState
    var size: CGFloat = 84
    let title: String
    var message: String?
    let actionTitle: String
    let action: () -> Void
    
    var body: some View {
        VStack(spacing: 10) {
            WitlyMascotView(mascot, size: size)
            VStack(spacing: 10) {
                Text(title)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                if let message {
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            WitlyBoardButton(title: actionTitle, isQuiet: true, action: action)
        }
        .padding(.horizontal, 14)
        .padding(.top, 20)
        .frame(maxWidth: .infinity)
    }
}
