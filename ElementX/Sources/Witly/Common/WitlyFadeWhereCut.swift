//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a scroll view above something that stays, such as "Cancel", or in a sheet that can be lower than what is in it: it fades at its end while there is more below.
    /// - Parameter alsoAtTop: whether it fades in the same way at its start once it is scrolled, below something else that stays.
    func witlyFadesWhereCut(height: CGFloat, alsoAtTop: Bool = false) -> some View {
        modifier(WitlyFadeWhereCut(height: height, alsoAtTop: alsoAtTop))
    }
    
    /// For a scroll view that fills a low sheet with a grabber: nothing scrolls under the grabber, and what is scrolled fades out below it.
    /// The strip takes `WitlyGrabberStrip.height` above the scroll view, which the height of the sheet has to count.
    /// - Parameter background: the colour of the sheet.
    func witlyScrollsBelowGrabber(on background: Color = WitlyTokens.paper) -> some View {
        modifier(WitlyGrabberStrip(background: background))
    }
}

/// A plain strip behind the grabber of a sheet.
struct WitlyGrabberStrip: ViewModifier {
    static let height: CGFloat = 16
    private static let fadeHeight: CGFloat = 16
    
    let background: Color
    
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    
    @State private var isScrolled = false
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { isScrolled = $1 }
            .overlay(alignment: .top) {
                if isScrolled, !reduceTransparency, contrast != .increased {
                    LinearGradient(colors: [background, background.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.fadeHeight)
                        .allowsHitTesting(false)
                }
            }
            .padding(.top, Self.height)
    }
}

nonisolated extension ScrollGeometry {
    /// Whether something of the content is below what is shown. The room for the home indicator doesn't count: it is in the insets, but
    /// not in the size of the container. The offset starts below zero where there is an inset at the top. Pulled down further than its
    /// start, a list that fits has no more than before.
    var witlyHasMoreBelow: Bool {
        max(0, contentOffset.y + contentInsets.top) + containerSize.height < contentSize.height - 1
    }
}

private struct WitlyFadeWhereCut: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let height: CGFloat
    let alsoAtTop: Bool
    
    @State private var hasMoreBelow = false
    @State private var hasMoreAbove = false
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.witlyHasMoreBelow } action: { _, isMoreBelow in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
            }
            .onScrollGeometryChange(for: Bool.self) { alsoAtTop && $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, isMoreAbove in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreAbove = isMoreAbove }
            }
            .mask {
                VStack(spacing: 0) {
                    if alsoAtTop {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .frame(maxHeight: hasMoreAbove ? height : 0)
                    }
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(maxHeight: hasMoreBelow ? height : 0)
                }
            }
    }
}
