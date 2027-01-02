//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import SwiftUIIntrospect

/// The top of Chats, over the list, which keeps the same room for it. While the list scrolls the title shrinks and the filters move up
/// beside it, until both are one bar. At the top of the list all of it is where the list has its place.
struct WitlyInboxBar<Top: View, PhoneLine: View, Pill: View, Small: View, Field: View, Filters: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let topPace: WitlyInboxTopPace
    let waiting: WitlyWaitingRequests?
    /// The pages without chats and a search have none.
    let hasFilters: Bool
    /// The height of the line about the phone, which stands under the title and scrolls away with the list. 0 without it.
    let phoneLine: CGFloat
    /// The height of the search field between the title and the filters, with the space below it. 0 without one.
    let gap: CGFloat
    /// During a search nothing at the top moves. Else the field scrolls away with the list.
    let isFieldPinned: Bool
    let hasNoSignal: Bool
    /// Whether "Cancel" is beside the title, or under it.
    let hasCancel: Bool
    /// Whether what is being made has its small sign at the right.
    let hasSmall: Bool
    /// Of the pill about what is being made.
    let pillSize: CGSize
    let onShowRequests: () -> Void
    /// Gets how far the title has shrunk, and what to call with its place in `WitlyInboxBarSpace`.
    @ViewBuilder let top: (_ shrunk: CGFloat, _ onTitleFrame: @escaping (CGRect) -> Void) -> Top
    @ViewBuilder let phoneWait: PhoneLine
    /// Floats over all of it, and over the list.
    @ViewBuilder let pill: Pill
    @ViewBuilder let small: Small
    @ViewBuilder let field: Field
    @ViewBuilder let filters: Filters
    
    @State private var width: CGFloat = 0
    @State private var titleFrame = CGRect.zero
    @State private var noSignalSize = CGSize.zero
    @State private var signWidth: CGFloat = 0
    @State private var barHeight: CGFloat = 0
    
    /// Beside the title, so that the filters stay free. Else below the bar.
    private var isPillBesideTitle: Bool {
        topPace.scrolled < Self.pillMovesAt && waiting == nil && !hasNoSignal && !hasCancel
            && WitlyInboxBarRoom.hasRoom(for: pillSize, beside: titleFrame, in: width)
    }
    
    var body: some View {
        let titleSize = WitlyInboxBarRoom.titleSize(at: dynamicTypeSize)
        // Without that line, which goes away with the list.
        let topHeight = topPace.height - phoneLine
        let room = WitlyInboxBarRoom(width: width, title: titleFrame, titleSize: titleSize, noSignal: hasNoSignal ? noSignalSize : nil,
                                     sign: waiting == nil ? nil : signWidth, topHeight: topHeight, hasSmall: hasSmall)
        let shape = WitlyInboxBarShape(scrolled: isFieldPinned ? 0 : topPace.scrolled, topHeight: topHeight, phoneLine: phoneLine, gap: gap,
                                       compactY: room.filtersY, titleSize: titleSize, reduceMotion: reduceMotion)
        let beside = room.isBesideTitle ? shape.beside : 0
        let sign = room.showsSign ? shape.sign : 0
        let start = room.filtersStart(shrunk: shape.title) * beside
        
        WitlyInboxBarLayout(travel: shape.travel, gap: gap, fieldTravel: shape.fieldTravel, isFieldPinned: isFieldPinned,
                            hasLineBelowTitle: dynamicTypeSize.isAccessibilitySize && (hasNoSignal || hasCancel), compactY: room.filtersY, filtersX: start,
                            filtersEnd: room.end(beside: beside, sign: sign), signEnd: room.signEnd, smallEnd: room.smallEnd(sign: sign), isSignBesideFilters: room.isBesideTitle) {
            // It goes behind the title, as the field does.
            phoneWait
                .zIndex(isFieldPinned ? 1 : 0)
                .allowsHitTesting(shape.isPhoneLineInView)
                .accessibilityHidden(!shape.isPhoneLineInView)
                .layoutValue(key: WitlyInboxBarPart.self, value: .phoneLine)
            if gap > 0 {
                // It goes behind the title and its paper, which are behind the field where that stays.
                field
                    .zIndex(isFieldPinned ? 1 : 0)
                    .allowsHitTesting(shape.isFieldInView)
                    .accessibilityHidden(!shape.isFieldInView)
                    .layoutValue(key: WitlyInboxBarPart.self, value: .field)
            }
            WitlyTokens.paper
                .layoutValue(key: WitlyInboxBarPart.self, value: .back)
            if hasFilters {
                filters
                    .introspect(.scrollView, on: .supportedVersions) { $0.scrollsToTop = false }
                    .mask {
                        HStack(spacing: 0) {
                            Color.clear.frame(width: Self.hiddenStart * beside)
                            Rectangle()
                            LinearGradient(colors: [.black, .black.opacity(1 - shape.filters)], startPoint: .leading, endPoint: .trailing)
                                .frame(width: Self.fadeWidth)
                        }
                    }
                    .padding(.bottom, WitlyInboxBarLayout.belowFilters)
                    .background { WitlyTokens.paper.padding(.leading, Self.hiddenStart * beside) }
                    .layoutValue(key: WitlyInboxBarPart.self, value: .filters)
            }
            top(shape.title) { titleFrame = $0 }
                .layoutValue(key: WitlyInboxBarPart.self, value: .top)
            if let waiting, sign > 0 {
                WitlyRequestsSign(waiting: waiting, action: onShowRequests)
                    .opacity(sign)
                    .allowsHitTesting(sign > 0.5)
                    .layoutValue(key: WitlyInboxBarPart.self, value: .sign)
            }
            if hasSmall {
                small
                    .layoutValue(key: WitlyInboxBarPart.self, value: .small)
            }
            WitlyTokens.edge
                .opacity(hasFilters ? 1 : isFieldPinned ? min(1, topPace.scrolled / 8) : shape.title)
                .layoutValue(key: WitlyInboxBarPart.self, value: .line)
        }
        .coordinateSpace(.named(WitlyInboxBarSpace.name))
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
        .overlay(alignment: .top) {
            pill
                .offset(y: isPillBesideTitle ? WitlyInboxBarRoom.lineTop : barHeight + Self.pillBelowBar)
                .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: topPace.scrolled < Self.pillMovesAt)
        }
        .background { WitlyNoSignalLabel().witlyKeepsPlace().onGeometryChange(for: CGSize.self) { $0.size } action: { noSignalSize = $0 } }
        .background {
            // Whether the sign has room is known before it shows.
            if let waiting {
                WitlyRequestsSign(waiting: waiting) { }
                    .witlyKeepsPlace()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { signWidth = $0 }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .contain)
        // VoiceOver reads it before the list. But what is read first is also what lies furthest back for a finger of VoiceOver: while chats
        // can be under it, they would be found in its place. So it is read after them then, below 0, as 0 wasn't enough on iOS 27.0.
        .accessibilitySortPriority(topPace.isScrolled ? -1 : 1)
    }
    
    /// The filters keep their margin of 16, but start 10 behind the title. What is scrolled past that is hidden.
    private static var hiddenStart: CGFloat {
        WitlyTokens.Space.screenEdge - WitlyInboxBarRoom.behindTitle
    }
    
    /// So much is scrolled when the filters come up to the title.
    private static var pillMovesAt: CGFloat {
        12
    }
    
    private static var pillBelowBar: CGFloat {
        6
    }
    
    private static var fadeWidth: CGFloat {
        13
    }
}

enum WitlyInboxBarSpace {
    nonisolated static let name = "witly-inbox-bar"
}

/// The sign for people and how many wait, for the slim bar.
private struct WitlyRequestsSign: View {
    @Environment(\.witlyAccent) private var accent
    
    let waiting: WitlyWaitingRequests
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "person.2")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                Text(waiting.count.formatted())
                    .font(WitlyTokens.Fonts.heading)
                    .lineLimit(1)
            }
            .foregroundStyle(accent.text)
            .padding(.horizontal, 9)
            .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
            .background(accent.tint, in: .rect(cornerRadius: 24))
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .fixedSize()
        // As the filters beside it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(waiting.title)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.requestsSign)
    }
}

/// How far the bar has come for where the list is. All of it is from 0 to 1.
nonisolated struct WitlyInboxBarShape: Equatable {
    /// So much of scrolling makes the bar slim.
    static let distance: CGFloat = 58
    /// With Reduce Motion it changes here, at once.
    static let reducedMotionAt: CGFloat = 32
    
    /// How far the title has shrunk.
    let title: CGFloat
    /// How far the filters have come to the line of the title.
    let filters: CGFloat
    /// How far up the filters have moved, before they stay.
    let travel: CGFloat
    /// How far up the search field has moved, with the list.
    let fieldTravel: CGFloat
    /// Whether more than half of it is still below the title.
    let isFieldInView: Bool
    /// The same for the line about the phone.
    let isPhoneLineInView: Bool
    private let titleSize: CGFloat
    
    init(scrolled: CGFloat, topHeight: CGFloat, phoneLine: CGFloat = 0, gap: CGFloat, compactY: CGFloat, titleSize: CGFloat, reduceMotion: Bool) {
        self.titleSize = titleSize
        fieldTravel = max(0, scrolled)
        isPhoneLineInView = topHeight - fieldTravel + phoneLine / 2 > WitlyInboxBarLayout.slimEnd
        isFieldInView = topHeight + phoneLine - fieldTravel + max(0, gap - WitlyInboxBarLayout.belowField) / 2 > WitlyInboxBarLayout.slimEnd
        let way = max(1, topHeight + phoneLine + gap - compactY)
        if reduceMotion {
            let isSlim = scrolled >= Self.reducedMotionAt + phoneLine + gap
            title = isSlim ? 1 : 0
            filters = title
            // The filters follow that line and the search field, and then wait.
            travel = isSlim ? way : min(phoneLine + gap, max(0, scrolled))
        } else {
            let span = min(Self.distance, way)
            title = min(1, max(0, scrolled / Self.distance))
            filters = min(1, max(0, (scrolled - way + span) / span))
            travel = min(way, max(0, scrolled))
        }
    }
    
    /// They are beside the title before they are as high, so that they never lie over it.
    var beside: CGFloat {
        // So much is scrolled when they reach the title, whose words are 1.2 times its size high and shrink meanwhile.
        let row = WitlyInboxBarRoom.lineHeight + WitlyInboxTop.paddingBottom
        let shrinking = (titleSize - WitlyInboxBarRoom.slimTitleSize) * 0.6 / Self.distance
        let meets = max(4, (row - WitlyInboxBarRoom.lineHeight / 2 - titleSize * 0.6) / (1 - shrinking))
        return min(1, filters * row / meets)
    }
    
    /// Whether the sign for what waits shows.
    var sign: CGFloat {
        min(1, max(0, (filters - 0.25) * 4))
    }
}

/// Who gets which part of the slim bar.
nonisolated struct WitlyInboxBarRoom: Equatable {
    static let slimTitleSize: CGFloat = 18
    static let behindTitle: CGFloat = 10
    static let beforeSign: CGFloat = 6
    /// Less than that isn't one filter.
    static let leastFilters: CGFloat = 80
    static let edge: CGFloat = 16
    /// Of the title, which stays in its line.
    static let lineTop: CGFloat = 6
    static let lineHeight: CGFloat = 44
    /// The small sign has 5 of space in its 44, so it goes this near to the edge.
    static let smallEdge: CGFloat = 6
    /// What it takes at the right end beyond `edge`.
    static let smallOutside = smallEdge + WitlyMakingSmall.size - edge
    /// Between the title and the pill, and after that.
    static let pillSpace: CGFloat = 8
    static let pillEdge: CGFloat = 12
    
    /// Of the title at the top of the list: 34, and more or less with the text size, as on You. It ends at the largest normal size.
    @MainActor static func titleSize(at textSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(textSize, .xxxLarge)))
        return UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: traits).pointSize
    }
    
    /// Whether the pill about what is being made can stand in the line of the title at the top of the list, and not over anything there.
    static func hasRoom(for pill: CGSize, beside title: CGRect, in width: CGFloat) -> Bool {
        title.maxX + pillSpace + pill.width + pillEdge <= width && pill.height <= lineHeight + 1
    }
    
    /// Nothing else fits beside the title: then the filters have a line of their own.
    let isBesideTitle: Bool
    let showsSign: Bool
    /// Where the filters stay.
    let filtersY: CGFloat
    /// Where the title starts, and its width at the top of the list.
    private let titleX: CGFloat
    private let titleWidth: CGFloat
    private let titleSize: CGFloat
    /// What stands behind them: "No signal", the sign, and the small one for what is being made.
    private let noSignalWidth: CGFloat
    private let signWidth: CGFloat
    private let smallWidth: CGFloat
    /// Whether the small one is left of the sign. Else it is at the very right, also of "No signal".
    private let isSmallBeforeSign: Bool
    
    /// - Parameters:
    ///   - title: its frame at the top of the list.
    ///   - titleSize: of its text there.
    ///   - noSignal: the size of "No signal", if it shows.
    ///   - sign: the width of the sign for requests, if any wait.
    ///   - topHeight: of the title and what is under it, with the space around it.
    ///   - hasSmall: whether what is being made has its small sign here.
    init(width: CGFloat, title: CGRect, titleSize: CGFloat, noSignal: CGSize?, sign: CGFloat?, topHeight: CGFloat, hasSmall: Bool = false) {
        titleX = title.minX
        titleWidth = title.width
        self.titleSize = titleSize
        let titleEnd = title.minX + title.width * Self.slimTitleSize / titleSize
        // With the accessibility text sizes it is under the title, and stays there.
        let isNoSignalBelow = noSignal != nil && topHeight > Self.lineTop + Self.lineHeight + 10 + 20
        noSignalWidth = isNoSignalBelow ? 0 : noSignal.map { $0.width + Self.beforeSign } ?? 0
        let free = width - titleEnd - Self.behindTitle - Self.edge - noSignalWidth - (hasSmall ? Self.smallOutside : 0)
        isBesideTitle = !isNoSignalBelow && free >= Self.leastFilters
        let canBeBeforeSign = hasSmall && noSignalWidth == 0
        // Left of the sign it takes all of its width.
        let wanted = sign.map { $0 + Self.beforeSign + (canBeBeforeSign ? WitlyMakingSmall.size - Self.smallOutside : 0) } ?? 0
        // On a line of their own the filters leave the one of the title to the sign.
        showsSign = sign != nil && free - wanted >= (isBesideTitle ? Self.leastFilters : 0)
        signWidth = showsSign ? sign.map { $0 + Self.beforeSign } ?? 0 : 0
        isSmallBeforeSign = canBeBeforeSign && showsSign
        smallWidth = hasSmall ? (isSmallBeforeSign ? WitlyMakingSmall.size : Self.smallOutside) : 0
        filtersY = if isNoSignalBelow {
            topHeight - 6
        } else {
            isBesideTitle ? Self.lineTop : Self.lineTop + Self.lineHeight + 4
        }
    }
    
    /// Where the filters start beside the title, which may still be on its way. Their first 16 are margin.
    func filtersStart(shrunk: CGFloat) -> CGFloat {
        let size = titleSize - shrunk * (titleSize - Self.slimTitleSize)
        return titleX + titleWidth * size / titleSize + Self.behindTitle - Self.edge
    }
    
    /// How much of the bar's width is left free after the filters.
    func end(beside: CGFloat, sign: CGFloat) -> CGFloat {
        guard isBesideTitle, noSignalWidth + signWidth + smallWidth > 0 else { return 0 }
        return noSignalWidth * beside + signWidth * sign + smallWidth * beside
            + Self.edge * max(noSignalWidth + smallWidth > 0 ? beside : 0, signWidth > 0 ? sign : 0)
    }
    
    /// How far from the right the sign ends.
    var signEnd: CGFloat {
        Self.edge + noSignalWidth + (isSmallBeforeSign ? 0 : smallWidth)
    }
    
    /// The same for the small one. It makes way while the sign comes.
    func smallEnd(sign: CGFloat) -> CGFloat {
        Self.smallEdge + (isSmallBeforeSign ? sign * (Self.edge + signWidth - Self.smallEdge) : 0)
    }
}

nonisolated enum WitlyInboxBarPart: LayoutValueKey {
    case back, top, phoneLine, small, field, filters, sign, line
    
    static let defaultValue = Self.top
}

/// Puts the filters below the title and the gap, less what they have travelled. It takes the height of the title as it is right now, so
/// that they slide together with the list when a line comes or goes under the title.
nonisolated struct WitlyInboxBarLayout: Layout {
    static let filtersHeight: CGFloat = 44
    /// With the line at its end, the slim bar is 53 high.
    static let belowFilters: CGFloat = 2
    static let line: CGFloat = 1
    /// Of the search field, before the filters.
    static let belowField: CGFloat = 16
    static let slimEnd = WitlyInboxBarRoom.lineTop + filtersHeight + belowFilters
    /// Of the filters in the list.
    static let rowHeight = filtersHeight + 10
    
    let travel: CGFloat
    let gap: CGFloat
    let fieldTravel: CGFloat
    let isFieldPinned: Bool
    /// "No signal" or "Cancel" stays under the title while the list scrolls, as with the accessibility text sizes.
    let hasLineBelowTitle: Bool
    let compactY: CGFloat
    let filtersX: CGFloat
    let filtersEnd: CGFloat
    let signEnd: CGFloat
    var smallEnd: CGFloat = 0
    let isSignBesideFilters: Bool
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return .init(width: width, height: arrange(subviews, width: width).end)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(subviews, width: bounds.width).frames
        for subview in subviews {
            guard let frame = frames[subview[WitlyInboxBarPart.self]] else { continue }
            subview.place(at: .init(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .init(frame.size))
        }
    }
    
    /// - Parameters:
    ///   - topHeight: of the title and what is under it.
    ///   - phoneLine: the height of the line about the phone.
    ///   - field: the height of the search field, with the space below it.
    ///   - sign: the size of the sign for what waits.
    ///   - hasSmall: whether what is being made has its small sign here.
    func frames(width: CGFloat, topHeight: CGFloat, phoneLine: CGFloat = 0, field: CGFloat? = nil, hasFilters: Bool,
                sign: CGSize?, hasSmall: Bool = false) -> (frames: [WitlyInboxBarPart: CGRect], end: CGFloat) {
        let filtersY = max(compactY, topHeight + phoneLine + gap - travel)
        let isThere = filtersY <= compactY
        // Behind all that stays: the field, or the line under the title.
        let backEnd = isFieldPinned ? topHeight + phoneLine + gap : hasLineBelowTitle ? max(topHeight, Self.slimEnd) : Self.slimEnd
        let end = hasFilters ? filtersY + Self.filtersHeight + Self.belowFilters : backEnd
        var frames: [WitlyInboxBarPart: CGRect] = [
            .top: .init(x: 0, y: 0, width: width, height: topHeight),
            .back: .init(x: 0, y: 0, width: width, height: hasFilters && isThere ? end : backEnd),
            .line: .init(x: 0, y: end, width: width, height: Self.line)
        ]
        if phoneLine > 0 {
            frames[.phoneLine] = .init(x: 0, y: topHeight - fieldTravel, width: width, height: phoneLine)
        }
        if let field {
            frames[.field] = .init(x: 0, y: topHeight + phoneLine - fieldTravel, width: width, height: field)
        }
        if hasFilters {
            frames[.filters] = .init(x: filtersX, y: filtersY, width: max(0, width - filtersX - filtersEnd), height: Self.filtersHeight + Self.belowFilters)
        }
        if let sign {
            frames[.sign] = .init(x: width - signEnd - sign.width, y: isSignBesideFilters ? filtersY : WitlyInboxBarRoom.lineTop,
                                  width: sign.width, height: sign.height)
        }
        if hasSmall {
            frames[.small] = .init(x: width - smallEnd - WitlyMakingSmall.size, y: WitlyInboxBarRoom.lineTop,
                                   width: WitlyMakingSmall.size, height: WitlyMakingSmall.size)
        }
        return (frames, max(end + Self.line, topHeight, frames[.phoneLine]?.maxY ?? 0, frames[.field]?.maxY ?? 0))
    }
    
    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [WitlyInboxBarPart: CGRect], end: CGFloat) {
        func part(_ part: WitlyInboxBarPart) -> LayoutSubview? {
            subviews.first { $0[WitlyInboxBarPart.self] == part }
        }
        return frames(width: width, topHeight: part(.top)?.sizeThatFits(.init(width: width, height: nil)).height ?? 0,
                      phoneLine: part(.phoneLine)?.sizeThatFits(.init(width: width, height: nil)).height ?? 0,
                      field: part(.field)?.sizeThatFits(.init(width: width, height: nil)).height, hasFilters: part(.filters) != nil,
                      sign: part(.sign)?.sizeThatFits(.unspecified), hasSmall: part(.small) != nil)
    }
}
