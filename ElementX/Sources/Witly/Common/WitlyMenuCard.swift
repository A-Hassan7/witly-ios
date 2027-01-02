//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A row of a menu.
struct WitlyMenuItem<ID: Hashable>: Identifiable {
    enum Icon {
        case compound(KeyPath<CompoundIcons, Image>)
        case mascot
        /// A small print, in its own colours.
        case art(ImageAsset)
        case avatar(RoomAvatar, MediaProviderProtocol?)
    }
    
    let id: ID
    let icon: Icon
    let title: String
    /// What VoiceOver says instead of the title.
    var spokenTitle: String?
    /// It takes something away.
    var isDanger = false
    /// What VoiceOver says after the title.
    var hint: String?
}

/// The corner that points to what a menu belongs to. With its middle in the coordinates of the window, or nil for the usual place.
enum WitlyMenuTip {
    case up(x: CGFloat?)
    case down(x: CGFloat?)
}

/// The sizes of a menu, which are smaller on a small iPhone and on one on its side.
nonisolated struct WitlyMenuMetrics: Equatable {
    static let maxWidth: CGFloat = 328
    static let padding: CGFloat = 7
    /// Between the menu and the side of the screen.
    static let edge: CGFloat = 12
    
    let isShort: Bool
    let isNarrow: Bool
    
    init(screen: CGSize) {
        isShort = screen.height <= 620
        isNarrow = screen.width <= 355
    }
    
    /// Of the window that the menu is in.
    @MainActor static var current: Self {
        let window = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return .init(screen: window?.bounds.size ?? .init(width: 390, height: 844))
    }
    
    var firstHeight: CGFloat {
        isShort ? 48 : 58
    }
    
    var rowHeight: CGFloat {
        isShort ? 44 : 49
    }
    
    var rowPadding: CGFloat {
        isShort ? 3 : 6
    }
    
    var side: CGFloat {
        isNarrow ? 9 : 13
    }
    
    var iconGap: CGFloat {
        isNarrow ? 9 : 12
    }
    
    var firstTextSize: CGFloat {
        isNarrow ? 17 : 18
    }
    
    var textSize: CGFloat {
        isNarrow ? 16 : 17
    }
    
    /// Of all rows at the usual text size, until they are measured.
    func height(rows: Int) -> CGFloat {
        rows == 0 ? 0 : firstHeight + CGFloat(rows - 1) * rowHeight
    }
}

/// The menu of whatever was held or tapped: one solid card with plain rows, the first of them in the accent colour. The mascot in the message
/// field, ⋯ in a chat and a held chat in the inbox have it.
///
/// Whoever shows it says where, and closes it for a tap beside it. The rows scroll where they don't fit, and what is under them stays.
struct WitlyMenuCard<ID: Hashable, Footer: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let items: [WitlyMenuItem<ID>]
    let slide: WitlyMenuSlide
    let tip: WitlyMenuTip?
    /// Nil for as high as it needs.
    let maxHeight: CGFloat?
    let metrics: WitlyMenuMetrics
    /// For tests.
    let identifier: String
    let onChoose: (ID) -> Void
    let onClose: () -> Void
    private let footer: Footer
    
    @State private var rowsHeight: CGFloat
    @AccessibilityFocusState private var focusedRow: ID?
    
    init(items: [WitlyMenuItem<ID>], slide: WitlyMenuSlide, tip: WitlyMenuTip? = nil, maxHeight: CGFloat? = nil, metrics: WitlyMenuMetrics = .current,
         identifier: String, onChoose: @escaping (ID) -> Void, onClose: @escaping () -> Void, @ViewBuilder footer: () -> Footer) {
        self.items = items
        self.slide = slide
        self.tip = tip
        self.maxHeight = maxHeight
        self.metrics = metrics
        self.identifier = identifier
        self.onChoose = onChoose
        self.onClose = onClose
        self.footer = footer()
        _rowsHeight = State(initialValue: metrics.height(rows: items.count))
    }
    
    var body: some View {
        WitlyAtMostHigh(maxHeight: maxHeight) {
            VStack(spacing: 0) {
                ScrollView {
                    rows
                        .witlySteadyButtons()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: rowsHeight)
                .witlyFadesWhereCut(height: WitlyTokens.tapSize)
                footer
            }
            .padding(WitlyMenuMetrics.padding)
        }
        // Large words need more than the card has, or they would break within a word.
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 420 : WitlyMenuMetrics.maxWidth)
        .background { WitlyMenuSurface(tip: tip) }
        .background { escape }
        .sensoryFeedback(.selection, trigger: slide.highlighted) { _, row in row != nil }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .accessibilityAction(.escape, onClose)
        .onAppear {
            slide.onChoose = { row in
                if let row = row.base as? ID {
                    onChoose(row)
                }
            }
        }
        .onDisappear(perform: slide.cancelled)
        .task {
            // Until the menu stands, or VoiceOver stays where it was.
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled {
                focusedRow = items.first?.id
            }
        }
    }
    
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                WitlyMenuRow(item: item, isFirst: item.id == items.first?.id, isHighlighted: slide.highlighted == AnyHashable(item.id),
                             metrics: metrics, places: slide.places) { onChoose(item.id) }
                    .accessibilityFocused($focusedRow, equals: item.id)
            }
        }
    }
    
    /// For a keyboard with that key.
    private var escape: some View {
        Button(action: onClose) { Color.clear }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension WitlyMenuCard where Footer == EmptyView {
    init(items: [WitlyMenuItem<ID>], slide: WitlyMenuSlide, tip: WitlyMenuTip? = nil, maxHeight: CGFloat? = nil, metrics: WitlyMenuMetrics = .current,
         identifier: String, onChoose: @escaping (ID) -> Void, onClose: @escaping () -> Void) {
        self.init(items: items, slide: slide, tip: tip, maxHeight: maxHeight, metrics: metrics, identifier: identifier,
                  onChoose: onChoose, onClose: onClose) { EmptyView() }
    }
}

extension AnyTransition {
    /// A menu unfolds from what opened it, and goes at once. With Reduce Motion it is just there.
    static func witlyMenu(from anchor: UnitPoint, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(insertion: .modifier(active: WitlyMenuUnfolding(isOpen: false, anchor: anchor),
                                                identity: WitlyMenuUnfolding(isOpen: true, anchor: anchor)),
                           removal: .identity)
    }
}

struct WitlyMenuUnfolding: ViewModifier {
    let isOpen: Bool
    let anchor: UnitPoint
    
    func body(content: Content) -> some View {
        content
            .scaleEffect(isOpen ? 1 : 0.87, anchor: anchor)
            .opacity(isOpen ? 1 : 0.2)
    }
}

private struct WitlyMenuRow<ID: Hashable>: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// How much larger the text is than usual.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    
    let item: WitlyMenuItem<ID>
    let isFirst: Bool
    let isHighlighted: Bool
    let metrics: WitlyMenuMetrics
    let places: WitlyMenuPlaces
    let action: () -> Void
    
    /// Large words need the whole width.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: metrics.iconGap))
    }
    
    private var font: Font {
        isFirst ? .system(size: metrics.firstTextSize * textScale, weight: .semibold) : .system(size: metrics.textSize * textScale, weight: .medium)
    }
    
    var body: some View {
        // precheck:ignore red-button-rest: the red rows, which the menu of a held chat has, ask first.
        WitlySteadyButton(role: item.isDanger ? .destructive : nil, action: action) {
            layout {
                icon
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(font)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .witlyTitleOfButton()
            }
            .padding(.vertical, metrics.rowPadding)
            .padding(.horizontal, metrics.side)
            .frame(maxWidth: .infinity, minHeight: isFirst ? metrics.firstHeight : metrics.rowHeight, alignment: .leading)
            // In the button, where it knows of the title.
            .background {
                WitlyMenuPlace(id: item.id, places: places)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(WitlyMenuRowStyle(accent: accent, isFirst: isFirst, isDanger: item.isDanger, isHighlighted: isHighlighted))
        .accessibilityLabel(item.spokenTitle ?? item.title)
        .accessibilityHint(item.hint ?? "")
    }
    
    @ViewBuilder
    private var icon: some View {
        switch item.icon {
        case .compound(let icon):
            CompoundIcon(icon, size: .medium, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(isFirst ? accent.onFill : item.isDanger ? WitlyTokens.danger : accent.text)
        case .mascot:
            // In its own colour it couldn't be seen on the accent.
            WitlyMascotView(.idea, size: 28, isOnAccent: isFirst)
        case .art(let art):
            Image(asset: art)
                .resizable()
                .scaledToFill()
                .frame(width: 32, height: 32)
                .clipShape(.rect(cornerRadius: 11))
        case .avatar(let avatar, let mediaProvider):
            RoomAvatarImage(avatar: avatar, avatarSize: .custom(32), mediaProvider: mediaProvider)
                .dynamicTypeSize(.large)
        }
    }
}

private struct WitlyMenuRowStyle: ButtonStyle {
    let accent: WitlyAccent
    let isFirst: Bool
    let isDanger: Bool
    let isHighlighted: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        let isOn = isHighlighted || configuration.isPressed
        configuration.label
            .foregroundStyle(isFirst ? accent.onFill : isDanger ? WitlyTokens.danger : isOn ? accent.text : WitlyTokens.ink)
            .background(background(isOn: isOn), in: .rect(cornerRadius: 16))
            .opacity(isFirst && isOn ? 0.75 : 1)
            .contentShape(.rect)
    }
    
    private func background(isOn: Bool) -> Color {
        if isFirst {
            accent.fill
        } else if isOn {
            isDanger ? WitlyTokens.soft : accent.tint
        } else {
            .clear
        }
    }
}

/// The card itself, with its tip.
struct WitlyMenuSurface: View {
    var tip: WitlyMenuTip?
    var radius: CGFloat = 22
    /// Not where something see-through lies over it, such as a message that fades out.
    var hasShadow = true
    
    var body: some View {
        ZStack {
            if let tip {
                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(WitlyTokens.input)
                        .frame(width: 13, height: 13)
                        .rotationEffect(.degrees(45))
                        .position(position(of: tip, in: geometry.frame(in: .global)))
                }
            }
            RoundedRectangle(cornerRadius: radius)
                .fill(WitlyTokens.input)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(hasShadow ? 0.07 : 0), radius: 6, y: 3)
        .shadow(color: .black.opacity(hasShadow ? 0.09 : 0), radius: 15, y: 12)
        .overlay {
            RoundedRectangle(cornerRadius: radius)
                .strokeBorder(WitlyTokens.menuEdge, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
    
    /// Its middle is half a point inside the card, and never at the round corners.
    private func position(of tip: WitlyMenuTip, in frame: CGRect) -> CGPoint {
        switch tip {
        case .up(let x):
            .init(x: inside(x.map { $0 - frame.minX } ?? frame.width - 18.5, width: frame.width), y: 0.5)
        case .down(let x):
            .init(x: inside(x.map { $0 - frame.minX } ?? frame.width - 67.5, width: frame.width), y: frame.height - 0.5)
        }
    }
    
    private func inside(_ x: CGFloat, width: CGFloat) -> CGFloat {
        max(radius + 7, min(x, width - 18.5))
    }
}
