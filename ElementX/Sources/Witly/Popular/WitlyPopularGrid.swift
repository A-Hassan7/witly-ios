//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Columns of the same width, in which every result has the shape of its picture. The next one goes into the column that ends first, so they stay
/// level, the order is also the order from the top down, and results that are added at the end move none of the others.
nonisolated struct WitlyPopularColumns: Layout {
    /// The place of a view among the results.
    nonisolated struct Index: LayoutValueKey {
        static let defaultValue = 0
    }
    
    let count: Int
    /// Width by height of every result, also of those that aren't drawn now.
    let ratios: [CGFloat]
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 375
        return .init(width: width, height: places(inWidth: width).map(\.maxY).max() ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let places = places(inWidth: bounds.width)
        for subview in subviews {
            let index = subview[Index.self]
            guard places.indices.contains(index) else { continue }
            let place = places[index]
            subview.place(at: .init(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: .init(place.size))
        }
    }
    
    func places(inWidth width: CGFloat) -> [CGRect] {
        let gap = WitlyPopularLayout.tileGap
        let columnWidth = max(0, (width - CGFloat(count - 1) * gap) / CGFloat(count))
        var ends = [CGFloat](repeating: 0, count: count)
        return ratios.map { ratio in
            // The first of those that end at the same height.
            let column = ends.indices.min { ends[$0] < ends[$1] } ?? 0
            let place = CGRect(x: CGFloat(column) * (columnWidth + gap), y: ends[column],
                               width: columnWidth, height: WitlyPopularLayout.tileHeight(of: ratio, inWidth: columnWidth))
            ends[column] = place.maxY + gap
            return place
        }
    }
}

/// The results beside and below each other, on the page and on the card. Only those in and near the part that can be seen are drawn, as a
/// `LazyVGrid` can't have columns like these. Coming near the end asks for more.
struct WitlyPopularGrid: View {
    /// The part that can be seen, in steps, so that not every point of a scroll draws the results again.
    nonisolated struct Seen: Equatable {
        private static let step: CGFloat = 150
        /// Above and below it, for pictures to load before they come into view.
        private static let margin: CGFloat = 300
        
        var width: CGFloat = 359
        private var first = 0
        private var last = 2
        
        init() { }
        
        /// - Parameter part: of the results, in their own coordinates. Nil outside of a `ScrollView`.
        init(width: CGFloat, part: CGRect?) {
            self.width = width
            guard let part, part.height > 0 else { return }
            first = Int((part.minY / Self.step).rounded(.down))
            last = Int((part.maxY / Self.step).rounded(.up))
        }
        
        func isNear(_ place: CGRect) -> Bool {
            place.maxY >= CGFloat(first) * Self.step - Self.margin && reaches(place.minY)
        }
        
        /// Whether something at this height is drawn, or is further up.
        func reaches(_ height: CGFloat) -> Bool {
            height <= CGFloat(last) * Self.step + Self.margin
        }
    }
    
    /// Which results are at their end, for asking once for what comes after them.
    private struct End: Equatable {
        let kind: WitlyKlipyKind
        let count: Int
    }
    
    let popular: WitlyPopular
    let search: WitlyPopularSearch
    let columns: Int
    let canMove: Bool
    let finger: WitlyFinger
    let focusedIndex: AccessibilityFocusState<Int?>.Binding
    /// With its place among the results.
    let onOpen: (WitlyKlipyItem, Int) -> Void
    let onReport: (WitlyKlipyItem, Int) -> Void
    
    @State private var seen = Seen()
    
    var body: some View {
        let items = search.feed.items
        let layout = WitlyPopularColumns(count: columns, ratios: items.map { $0.fileForList?.ratio ?? WitlyKlipyItem.File.usualRatio })
        let places = layout.places(inWidth: seen.width)
        layout {
            // By their place: KLIPY can send the same one twice, and none is taken out.
            ForEach(places.indices.filter { seen.isNear(places[$0]) }, id: \.self) { index in
                let item = items[index]
                WitlyPopularTile(popular: popular, item: item, canMove: canMove, finger: finger,
                                 onOpen: { onOpen(item, index) }, onReport: { onReport(item, index) })
                    .accessibilityFocused(focusedIndex, equals: index)
                    .accessibilitySortPriority(-Double(index))
                    .layoutValue(key: WitlyPopularColumns.Index.self, value: index)
            }
        }
        .onGeometryChange(for: Seen.self) { geometry in
            Seen(width: geometry.size.width, part: geometry.bounds(of: .scrollView(axis: .vertical)))
        } action: { seen = $0 }
        .onChange(of: end(of: places), initial: true) { _, end in
            if end != nil {
                search.showMore()
            }
        }
    }
    
    /// Nil while there is still enough below, or nothing more can be asked for now. Goes by the last one, which starts where the shortest column ended.
    private func end(of places: [CGRect]) -> End? {
        guard search.feed.phase == .ready, let last = places.last, seen.reaches(last.minY) else { return nil }
        return .init(kind: search.kind, count: places.count)
    }
}

private struct WitlyPopularTile: View {
    private static let holdTime: Duration = .milliseconds(450)
    
    let popular: WitlyPopular
    let item: WitlyKlipyItem
    let canMove: Bool
    let finger: WitlyFinger
    let onOpen: () -> Void
    let onReport: () -> Void
    
    @State private var isVisible = false
    @State private var hold: Task<Void, Never>?
    
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: WitlyPopularLayout.tileRadius)
        Button(action: finger.pressing(onOpen)) {
            WitlyPopularPicture(popular: popular, file: item.fileForList, isMoving: item.kind == .gif && canMove && isVisible,
                                ground: .init(WitlyTokens.soft), triesAgainAfter: .seconds(2))
                .id(item.id)
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(WitlyPopularTileStyle(onPress: pressed))
        // One that is scrolled away can still be drawn, and would go on moving there.
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
        .onDisappear { hold?.cancel() }
        .accessibilityLabel(UntranslatedL10n.screenWitlyPopularPreview(item.shownTitle))
        .accessibilityIdentifier("witly-popular-item")
        // Without a finger there is none that could scroll or hold.
        .accessibilityAction(.default, onOpen)
        .accessibilityAction(named: UntranslatedL10n.screenWitlyPopularReport, onReport)
    }
    
    /// Not a gesture: the button would keep a long press on it from ever being noticed. In a sheet it can stay pressed during a slow scroll.
    private func pressed(_ isPressed: Bool) {
        hold?.cancel()
        guard isPressed else { return }
        hold = Task {
            try? await Task.sleep(for: Self.holdTime)
            guard !Task.isCancelled, !finger.isScrolling() else { return }
            onReport()
        }
    }
}

private struct WitlyPopularTileStyle: ButtonStyle {
    let onPress: (Bool) -> Void
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
    }
}
