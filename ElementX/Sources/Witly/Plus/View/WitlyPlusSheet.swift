//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// + beside the message field, in place of Element's menu.
struct WitlyPlusButton: View {
    let context: ComposerToolbarViewModel.Context
    
    @Environment(\.witlyPlusChat) private var chat
    @State private var menu = WitlyPlusMenu()
    
    var body: some View {
        Button { menu.open(in: chat?() ?? .init()) } label: {
            CompoundIcon(\.plus, size: Compound.supportsGlass ? .medium : .small, relativeTo: .compound.headingLG)
        }
        .buttonStyle(ComposerToolbarButtonStyle())
        .accessibilityLabel(UntranslatedL10n.screenWitlyChatPlusAction)
        .accessibilityIdentifier(A11yIdentifiers.roomScreen.composerToolbar.openComposeOptions)
        .sheet(isPresented: $menu.isOpen, onDismiss: act) {
            WitlyPlusSheet(chat: menu.chat,
                           choices: WitlyPlusChoice.offered(in: menu.chat, takesLocation: context.viewState.isLocationSharingEnabled,
                                                            hasStickers: context.viewState.hasStickerPacks),
                           photos: .init(library: WitlyPhotoLibrary()),
                           onPick: menu.choose)
        }
    }
    
    private func act() {
        if let pick = menu.closed() {
            context.send(viewAction: pick.viewAction)
        }
    }
}

/// Recent photos on top, then the choices as a grid.
struct WitlyPlusSheet: View {
    let chat: WitlyPlusChat
    let choices: [WitlyPlusChoice]
    let photos: WitlyRecentPhotos
    let onPick: (WitlyPlusPick) -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @State private var height: CGFloat = 400
    @ScaledMetric private var logoSize: CGFloat = 38
    
    /// Three beside each other. At the accessibility sizes two, or one if a label needs more room than that.
    private var grid: WitlyPlusGrid {
        let spacing = WitlyTokens.Space.betweenQuickButtons
        guard dynamicTypeSize.isAccessibilitySize else {
            return .init(columns: 3, spacing: spacing)
        }
        let label = WitlyPlusLabel(textSize: dynamicTypeSize, isBold: legibilityWeight == .bold)
        return .init(columns: 2, spacing: spacing, neededWidths: choices.map { label.neededTileWidth($0.title) })
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let name = chat.name, !name.isEmpty {
                    header(name)
                        .padding(.horizontal, WitlyTokens.Space.screenEdge)
                }
                WitlyRecentPhotosStrip(photos: photos) { onPick(.camera) } onPhoto: { onPick(.photo($0.provider)) }
                grid {
                    ForEach(choices) { choice in
                        WitlyPlusTile(title: choice.title, icon: choice.icon) { onPick(.choice(choice)) }
                            .accessibilityIdentifier(choice.accessibilityIdentifier)
                    }
                }
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
            }
            .padding(.top, 24 - WitlyGrabberStrip.height)
            .padding(.bottom, 16)
            // Or a slow scroll also presses the button it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
            .simultaneousGesture(TapGesture())
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
        }
        .scrollBounceBehavior(.basedOnSize)
        .witlyScrollsBelowGrabber(on: WitlyTokens.Chat.paper)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.Chat.paper)
    }
    
    private func header(_ name: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            WitlyAppLogo(platform: chat.platform, size: logoSize)
            VStack(alignment: .leading, spacing: 2) {
                Text(UntranslatedL10n.screenWitlyChatPlusTitle(name))
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .foregroundStyle(WitlyTokens.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                if let app = chat.platform.displayName {
                    Text(app)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An icon above a word or two.
struct WitlyPlusTile: View {
    let title: String
    let icon: KeyPath<CompoundIcons, Image>
    /// The one for the camera, among the photos.
    var isDark = false
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                CompoundIcon(icon, size: .medium, relativeTo: WitlyTokens.Fonts.note)
                    .foregroundStyle(isDark ? WitlyTokens.Chat.paper : accent.text)
                    .accessibilityHidden(true)
                Text(title)
                    .font(WitlyTokens.Fonts.note.weight(.semibold))
                    .foregroundStyle(isDark ? WitlyTokens.Chat.paper : WitlyTokens.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 9)
            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? WitlyPlusLabel.sideSpace : 3)
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity)
            .background(isDark ? WitlyTokens.ink : WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.quickButton))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
}

/// How much room the words of a tile need. Measured by itself, as a view doesn't tell whether it had to break a word.
struct WitlyPlusLabel {
    /// Free on each side of the words, at the accessibility sizes.
    static let sideSpace: CGFloat = 12
    
    private let font: UIFont
    
    /// - Parameter isBold: whether "Bold Text" is on in Settings.
    init(textSize: DynamicTypeSize, isBold: Bool = false) {
        // `WitlyTokens.Fonts.note`, semibold.
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(textSize))
        let pointSize = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: traits).pointSize
        font = .systemFont(ofSize: pointSize, weight: isBold ? .heavy : .semibold)
    }
    
    /// For whole words on two lines at most, with the space at the sides.
    func neededTileWidth(_ title: String) -> CGFloat {
        let words = title.split(separator: " ").map(String.init)
        // All on one line, or a second line from any of the words on.
        let widths: [CGFloat] = words.indices.map { index in
            let first: CGFloat = width(of: words[..<index].joined(separator: " "))
            let second: CGFloat = width(of: words[index...].joined(separator: " "))
            return max(first, second)
        }
        return (widths.min() ?? 0) + 2 * Self.sideSpace
    }
    
    func width(of line: String) -> CGFloat {
        (line as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
    }
}

/// Columns of the same width. The last tile takes what is left of its row, and all tiles of a row are as high as the highest.
struct WitlyPlusGrid: Layout {
    let columns: Int
    let spacing: CGFloat
    /// Of each tile. If one of them would get less, every tile has a row of its own.
    var neededWidths = [CGFloat]()
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: .init(width: 320, height: 0)).width
        let frames = frames(subviews, width: width)
        return .init(width: width, height: frames.last?.maxY ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            let origin = CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY)
            subview.place(at: origin, proposal: ProposedViewSize(frame.size))
        }
    }
    
    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        let used: Int = columns(for: width)
        let widths = Self.widths(count: subviews.count, columns: used, spacing: spacing, width: width)
        var frames = [CGRect]()
        var y: CGFloat = 0
        for start in stride(from: 0, to: subviews.count, by: used) {
            let row = start..<min(start + used, subviews.count)
            let height = row.map { subviews[$0].sizeThatFits(.init(width: widths[$0], height: nil)).height }.max() ?? 0
            var x: CGFloat = 0
            for index in row {
                frames.append(.init(x: x, y: y, width: widths[index], height: height))
                x += widths[index] + spacing
            }
            y += height + spacing
        }
        return frames
    }
    
    func columns(for width: CGFloat) -> Int {
        let widths = Self.widths(count: neededWidths.count, columns: columns, spacing: spacing, width: width)
        let isEnough = zip(widths, neededWidths).allSatisfy { $0 >= $1 }
        return isEnough ? columns : 1
    }
    
    static func widths(count: Int, columns: Int, spacing: CGFloat, width: CGFloat) -> [CGFloat] {
        let gaps: CGFloat = spacing * CGFloat(columns - 1)
        let column: CGFloat = max(0, (width - gaps) / CGFloat(columns))
        return (0..<count).map { (index: Int) -> CGFloat in
            let isLast = index == count - 1
            let free: Int = isLast ? columns - index % columns : 1
            let inside: CGFloat = spacing * CGFloat(free - 1)
            return column * CGFloat(free) + inside
        }
    }
}

@MainActor extension WitlyPlusChoice {
    var title: String {
        switch self {
        case .photos: UntranslatedL10n.screenWitlyChatMediaPhotos
        case .file: UntranslatedL10n.screenWitlyChatPlusFile
        case .location: UntranslatedL10n.screenWitlyChatPlusLocation
        case .poll: UntranslatedL10n.screenWitlyChatPlusPoll
        case .sticker: L10n.commonSticker
        case .formatting: UntranslatedL10n.screenWitlyChatPlusFormatting
        }
    }
    
    var icon: KeyPath<CompoundIcons, Image> {
        switch self {
        case .photos: \.image
        case .file: \.attachment
        case .location: \.locationPin
        case .poll: \.polls
        case .sticker: \.sticker
        case .formatting: \.textFormatting
        }
    }
    
    var accessibilityIdentifier: String {
        switch self {
        case .photos: A11yIdentifiers.roomScreen.attachmentPickerPhotoLibrary
        case .file: A11yIdentifiers.roomScreen.attachmentPickerDocuments
        case .location: A11yIdentifiers.roomScreen.attachmentPickerLocation
        case .poll: A11yIdentifiers.roomScreen.attachmentPickerPoll
        case .sticker: A11yIdentifiers.roomScreen.attachmentPickerSticker
        case .formatting: A11yIdentifiers.roomScreen.attachmentPickerTextFormatting
        }
    }
}
