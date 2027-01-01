//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a scroll view above something that stays, such as "Cancel", or in a sheet that can be lower than what is in it: it fades at its end while there is more below.
    /// Where the scroll view goes down to the edge of the screen, the fade does too, and a button that comes up there shows at once.
    /// What it hides takes no tap, as long as the buttons ask the finger (`witlySteadyButtons()`).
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

extension EnvironmentValues {
    /// The fades over the edges of what scrolls, for the finger on what is in it.
    @Entry var witlyFades: [WitlyFadePlace] = []
}

/// How much of a scroll view is faded at its edges. The outer half of a fade shows too little of a button to press it.
nonisolated struct WitlyFadedEdges: Equatable {
    var top: CGFloat = 0
    /// Nil where nothing is cut off at the lower edge. 0 where it is, but without a fade.
    var bottom: CGFloat?
    
    /// - Parameters:
    ///   - y: from the top of the scroll view.
    ///   - height: from there to where it is cut off.
    func hides(_ y: CGFloat, height: CGFloat) -> Bool {
        if y >= 0, y < top / 2 {
            return true
        }
        return bottom.map { y > height - $0 / 2 } ?? false
    }
}

/// Where such a fade is on the screen. `WitlyFingerMoveWatch` asks it where the finger goes down. A view over the fade would stop a scroll
/// that starts there, and a mask lets every tap through.
final class WitlyFadePlace {
    var edges = WitlyFadedEdges()
    weak var view: UIView?
    
    func hides(_ touch: UITouch) -> Bool {
        guard let view, view.window != nil else { return false }
        // Not for a sheet over it, which has the same surroundings.
        if let touched = touch.view, WitlyHoldArea.AreaView.page(of: touched) !== WitlyHoldArea.AreaView.page(of: view) {
            return false
        }
        let point = touch.location(in: view)
        return point.x >= 0 && point.x <= view.bounds.width && edges.hides(point.y, height: view.bounds.height)
    }
}

private extension View {
    /// On a scroll view with a fade.
    /// - Parameter inset: how far what shows goes on below it, beside the home indicator.
    func witlyHidesFromFinger(_ edges: WitlyFadedEdges, below inset: CGFloat = 0) -> some View {
        modifier(WitlyHidesFromFinger(edges: edges, inset: inset))
    }
}

private struct WitlyHidesFromFinger: ViewModifier {
    let edges: WitlyFadedEdges
    let inset: CGFloat
    
    @State private var place = WitlyFadePlace()
    
    func body(content: Content) -> some View {
        content
            .transformEnvironment(\.witlyFades) { [place] in $0.append(place) }
            .background {
                WitlyFadePlaceView(place: place, edges: edges)
                    .padding(.bottom, -inset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// As large as what shows of the scroll view. Nothing is drawn.
private struct WitlyFadePlaceView: UIViewRepresentable {
    let place: WitlyFadePlace
    let edges: WitlyFadedEdges
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ view: UIView, context: Context) {
        place.view = view
        place.edges = edges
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
    
    private var isFaded: Bool {
        isScrolled && !reduceTransparency && contrast != .increased
    }
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { isScrolled = $1 }
            .witlyHidesFromFinger(.init(top: isFaded ? Self.fadeHeight : 0))
            .overlay(alignment: .top) {
                if isFaded {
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
    /// The room for the home indicator, if the scroll view is beside it: what scrolls goes on there.
    @State private var inset: CGFloat = 0
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.witlyHasMoreBelow } action: { _, isMoreBelow in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
            }
            .onScrollGeometryChange(for: Bool.self) { alsoAtTop && $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, isMoreAbove in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreAbove = isMoreAbove }
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset = $0 }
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
                .padding(.bottom, -inset)
            }
            .witlyHidesFromFinger(.init(top: hasMoreAbove ? height : 0, bottom: hasMoreBelow ? height : 0), below: inset)
    }
}
