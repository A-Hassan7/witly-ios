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

private struct WitlyFadeWhereCut: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let height: CGFloat
    
    @State private var hasMoreBelow = false
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height + geometry.contentInsets.bottom - 1
            } action: { _, isMoreBelow in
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
