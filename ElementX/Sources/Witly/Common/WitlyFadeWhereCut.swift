//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a scroll view above something that stays, such as "Cancel", or in a sheet that can be lower than what is in it: it fades at its end while there is more below.
    func witlyFadesWhereCut(height: CGFloat) -> some View {
        modifier(WitlyFadeWhereCut(height: height))
    }
}

nonisolated extension ScrollGeometry {
    /// Whether something of the content is below what is shown. The room for the home indicator doesn't count: it is in the insets, but
    /// not in the size of the container. The offset starts below zero where there is an inset at the top.
    var witlyHasMoreBelow: Bool {
        contentOffset.y + contentInsets.top + containerSize.height < contentSize.height - 1
    }
}

private struct WitlyFadeWhereCut: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let height: CGFloat
    
    @State private var hasMoreBelow = false
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.witlyHasMoreBelow } action: { _, isMoreBelow in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
            }
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(maxHeight: hasMoreBelow ? height : 0)
                }
            }
    }
}
