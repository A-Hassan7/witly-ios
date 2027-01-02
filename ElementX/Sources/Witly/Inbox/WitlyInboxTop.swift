//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The title of Chats, beside it what waits for an answer, and "No signal" at the right.
struct WitlyInboxTop: View {
    enum NoSignal {
        case none
        case shown
        /// Only its place, in the list, while the one over the list shows it.
        case place
    }
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyWindowButtons) private var windowButtons
    
    let title: String
    let waiting: WitlyWaitingRequests?
    var noSignal = NoSignal.none
    /// Whether the right end belongs to the small sign for what is being made, which `WitlyInboxBar` draws.
    var hasSmall = false
    let mediaProvider: MediaProviderProtocol?
    /// From 0 to 1, how far the title has shrunk while the list scrolls.
    var shrunk: CGFloat = 0
    var onTitleFrame: (CGRect) -> Void = { _ in }
    /// A tap on the title.
    var onTapTitle: () -> Void = { }
    var onTitleHeight: (CGFloat) -> Void = { _ in }
    /// Closes the search. There only while the field at the top is in use.
    var onCancelSearch: (() -> Void)?
    let onShowRequests: () -> Void
    
    /// The sign in the slim bar takes its place.
    private var fadesWithTitle: WitlyFadesWithTitle {
        .init(opacity: max(0, 1 - shrunk * 4))
    }
    
    var body: some View {
        WitlyInboxTopLayout(isStacked: dynamicTypeSize.isAccessibilitySize,
                            titleOffset: WitlyWindowButtons.titleOffset(buttons: windowButtons, margin: Self.marginLeading)) {
            Text(title)
                .font(WitlyTokens.Fonts.pageTitle)
                // As `WitlyInboxBarRoom.titleSize(at:)`.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // With large text the line is a little higher than that, but the row stays as high.
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: WitlyTokens.tapSize, alignment: .leading)
                // An element of its own, as large as the title. Else it grew over the button once that came.
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onTitleHeight($0) }
                .contentShape(.rect)
                .onTapGesture(perform: onTapTitle)
                .scaleEffect(1 - shrunk * (1 - WitlyInboxBarRoom.slimTitleSize / WitlyInboxBarRoom.titleSize(at: dynamicTypeSize)), anchor: .leading)
                // After the scale, so that it is always the frame at the top of the list. Inside, some versions of iOS report the shrunk one.
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyInboxBarSpace.name)) } action: { onTitleFrame($0) }
            if let waiting {
                WitlyWaitingRequestsButton(waiting: waiting, isBesideTitle: true, mediaProvider: mediaProvider, action: onShowRequests)
                    .modifier(fadesWithTitle)
                    .layoutValue(key: WitlyInboxTopPart.self, value: .beside)
                    .transition(.opacity)
                WitlyWaitingRequestsButton(waiting: waiting, isBesideTitle: false, mediaProvider: mediaProvider, action: onShowRequests)
                    .modifier(fadesWithTitle)
                    .layoutValue(key: WitlyInboxTopPart.self, value: .line)
                    .transition(.opacity)
            }
            if noSignal != .none || onCancelSearch != nil {
                HStack(spacing: WitlyInboxTopLayout.beforeNoSignal) {
                    switch noSignal {
                    case .none: EmptyView()
                    case .shown: WitlyNoSignalLabel()
                    case .place: WitlyNoSignalLabel().witlyKeepsPlace()
                    }
                    if let onCancelSearch {
                        WitlyTextButton(title: L10n.actionCancel, action: onCancelSearch)
                            .fixedSize()
                            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.cancelSearch)
                    }
                }
                .layoutValue(key: WitlyInboxTopPart.self, value: .noSignal)
            }
        }
        // Keeps the title and the button apart for VoiceOver.
        .accessibilityElement(children: .contain)
        .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: waiting == nil)
        .padding(.leading, Self.marginLeading)
        .padding(.trailing, WitlyTokens.Space.screenEdge + (hasSmall ? WitlyInboxBarRoom.smallOutside : 0))
        .padding(.top, Self.paddingTop)
        .padding(.bottom, Self.paddingBottom)
    }
    
    static let marginLeading = WitlyTokens.Space.screenEdge + 2
    static let paddingTop: CGFloat = 6
    nonisolated static let paddingBottom: CGFloat = 10
}

extension View {
    /// Takes its room and nothing else: it can't be seen or tapped, and neither VoiceOver nor a test finds it. With `opacity(0)` and
    /// `accessibilityHidden(true)` alone, tests on iOS 27.0 still found it.
    func witlyKeepsPlace() -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityHidden(true)
            .hidden()
    }
    
    /// The view itself, or only its place. It is a new one each time it comes back, so what it remembers is lost, and a field loses the keyboard.
    @ViewBuilder
    func witlyKeepsPlace(when isHidden: Bool) -> some View {
        if isHidden {
            witlyKeepsPlace()
        } else {
            self
        }
    }
}

/// Once it can't be seen it still keeps its room, as the height of the top must not change while the list scrolls.
private struct WitlyFadesWithTitle: ViewModifier {
    let opacity: CGFloat
    
    func body(content: Content) -> some View {
        if opacity > 0 {
            content
                .opacity(opacity)
                .allowsHitTesting(opacity > 0.5)
        } else {
            content.witlyKeepsPlace()
        }
    }
}

/// "2 requests", with their pictures if there is room beside the title. In a place without any width it is nothing.
private struct WitlyWaitingRequestsButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let waiting: WitlyWaitingRequests
    let isBesideTitle: Bool
    let mediaProvider: MediaProviderProtocol?
    let action: () -> Void
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            if isBesideTitle {
                button {
                    pictures
                    words.fixedSize()
                }
                button { words.fixedSize() }
            } else {
                button { words.fixedSize() }
                // Under each other rather than cut, such as three digits with the largest text on a narrow screen.
                button { words.multilineTextAlignment(.leading) }
                    .frame(idealWidth: 120, alignment: .leading)
            }
            Color.clear
                .frame(width: 0, height: 0)
        }
    }
    
    private var words: some View {
        Text(waiting.title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(accent.text)
    }
    
    private var pictures: some View {
        HStack(spacing: -9) {
            ForEach(waiting.faces) { face in
                WitlyPersonPicture(name: face.name ?? UntranslatedL10n.screenWitlySettingsBlockedUnknown, userID: face.colorID,
                                   avatarURL: face.avatarURL, size: 26, mediaProvider: mediaProvider)
                    .background { Circle().fill(WitlyTokens.paper).padding(-2) }
            }
        }
        // The words need the room when they are large.
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
    
    private func button(@ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            HStack(spacing: 7, content: label)
                .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(waiting.accessibilityLabel)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.requestsWaiting)
    }
}

/// What the top is made of, for its layout.
nonisolated enum WitlyInboxTopPart: LayoutValueKey {
    case title, beside, line, noSignal
    
    static let defaultValue = Self.title
}

/// The title keeps its size and place. What waits stands beside it if it fits, else on a line of its own. "No signal" goes first:
/// what waits then only shows where there is room beside the title.
nonisolated struct WitlyInboxTopLayout: Layout {
    static let besideTitle: CGFloat = 10
    static let beforeNoSignal: CGFloat = 12
    static let betweenLines: CGFloat = 6
    
    /// At the accessibility sizes nothing stands beside the title.
    let isStacked: Bool
    /// The title, and what stands beside it, start this much further right. Lines below it don't.
    var titleOffset: CGFloat = 0
    
    private struct Item {
        let part: WitlyInboxTopPart
        var x: CGFloat = 0
        let size: CGSize
        let proposal: ProposedViewSize
    }
    
    private struct Place {
        var origin = CGPoint.zero
        /// Without any width, what waits is nothing.
        var proposal = ProposedViewSize.zero
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, in: proposal.width).size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let places = arrange(subviews, in: bounds.width).places
        for subview in subviews {
            let place = places[subview[WitlyInboxTopPart.self]] ?? .init()
            subview.place(at: .init(x: bounds.minX + place.origin.x, y: bounds.minY + place.origin.y), proposal: place.proposal)
        }
    }
    
    private func arrange(_ subviews: Subviews, in proposedWidth: CGFloat?) -> (size: CGSize, places: [WitlyInboxTopPart: Place]) {
        func part(_ part: WitlyInboxTopPart) -> LayoutSubview? {
            subviews.first { $0[WitlyInboxTopPart.self] == part }
        }
        guard let title = part(.title) else { return (.zero, [:]) }
        
        let width = proposedWidth ?? .infinity
        let line = part(.line)
        let noSignal = part(.noSignal)
        let noSignalSize = noSignal?.sizeThatFits(.unspecified)
        let isNoSignalBeside = !isStacked && noSignalSize != nil
        let titleWidth = max(0, width - titleOffset - (isNoSignalBeside ? Self.beforeNoSignal + (noSignalSize?.width ?? 0) : 0))
        let idealTitleWidth = title.sizeThatFits(.unspecified).width
        
        // The first line, from left to right.
        let titleProposal = ProposedViewSize(width: min(idealTitleWidth, titleWidth), height: nil)
        var row = [Item(part: .title, x: titleOffset, size: title.sizeThatFits(titleProposal), proposal: titleProposal)]
        
        let besideX = idealTitleWidth + Self.besideTitle
        if !isStacked, let beside = part(.beside), titleWidth > besideX {
            let proposal = ProposedViewSize(width: titleWidth - besideX, height: nil)
            let size = beside.sizeThatFits(proposal)
            if size.width > 0 {
                row.append(.init(part: .beside, x: titleOffset + besideX, size: size, proposal: proposal))
            }
        }
        if isNoSignalBeside, let noSignalSize {
            let x = width.isFinite ? width - noSignalSize.width : (row.last.map { $0.x + $0.size.width } ?? 0) + Self.beforeNoSignal
            row.append(.init(part: .noSignal, x: x, size: noSignalSize, proposal: .unspecified))
        }
        
        let rowHeight = row.map(\.size.height).max() ?? 0
        var places: [WitlyInboxTopPart: Place] = [:]
        for item in row {
            places[item.part] = .init(origin: .init(x: item.x, y: (rowHeight - item.size.height) / 2), proposal: item.proposal)
        }
        var size = CGSize(width: row.map { $0.x + $0.size.width }.max() ?? 0, height: rowHeight)
        
        // The line below it.
        var below: Item?
        if isStacked, let noSignalSize {
            below = .init(part: .noSignal, size: noSignalSize, proposal: .unspecified)
        } else if noSignal == nil, places[.beside] == nil, let line {
            let proposal = ProposedViewSize(width: width, height: nil)
            below = .init(part: .line, size: line.sizeThatFits(proposal), proposal: proposal)
        }
        if let below, below.size.height > 0 {
            places[below.part] = .init(origin: .init(x: 0, y: rowHeight + Self.betweenLines), proposal: below.proposal)
            size.width = max(size.width, below.size.width)
            size.height += Self.betweenLines + below.size.height
        }
        if width.isFinite {
            size.width = width
        }
        return (size, places)
    }
}
