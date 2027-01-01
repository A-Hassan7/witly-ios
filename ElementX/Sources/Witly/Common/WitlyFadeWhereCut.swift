//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For a scroll view above something that stays, such as "Cancel", or in a sheet that can be lower than what is in it: it fades at its end while there is more below.
    /// Where the scroll view goes down to the edge of the screen, the fade does too, and a button that comes up there shows at once.
    /// What it hides takes no tap, as long as the buttons ask the finger (`witlySteadyButtons()`).
    /// - Parameters:
    ///   - height: of the fade. With large text too it gets no higher than `WitlyFadedEdges.maxHeight`.
    ///   - isOff: for a while without a fade, such as above a keyboard. Never change `height` for that.
    ///   - alsoAtTop: whether it fades in the same way at its start once it is scrolled, below something else that stays. Below a navigation
    ///     bar nothing of it shows behind the bar then, where a round button would cover the words.
    ///   - isInCard: for a card that ends where the scroll view does, with room around it: the fade never goes on beside the home indicator. Every
    ///     button takes its taps in all of it, and only a red one waits for its words.
    func witlyFadesWhereCut(height: CGFloat, isOff: Bool = false, alsoAtTop: Bool = false, isInCard: Bool = false) -> some View {
        modifier(WitlyFadeWhereCut(height: min(height, WitlyFadedEdges.maxHeight), isOff: isOff, alsoAtTop: alsoAtTop, isInCard: isInCard))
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
    /// Of the red button around it, from `WitlySteadyButton`.
    @Entry var witlyButtonTitle: WitlyButtonTitle?
}

/// How much of a scroll view is faded at its edges, and how clearly something in it shows at each height. What can hardly be seen can't be
/// pressed, and a button whose words can be read always can, however high the fade is. A red one only then (`WitlyButtonTitle`).
nonisolated struct WitlyFadedEdges: Equatable {
    var top: CGFloat = 0
    /// Nil where nothing is cut off at the lower edge. 0 where it is, but without a fade.
    var bottom: CGFloat?
    
    /// Under a higher one large words are pale for too long.
    static let maxHeight: CGFloat = 72
    /// What shows less than this takes no tap.
    static let leastVisibility: CGFloat = 0.2
    
    /// From 0 for nothing to 1 for all, as the fades are drawn: evenly from one end to the other. `WitlyFingerTests` compares them.
    /// - Parameters:
    ///   - y: from the top of the scroll view.
    ///   - height: from there to where it is cut off.
    func visibility(at y: CGFloat, height: CGFloat) -> CGFloat {
        // In a low scroll view a fade gets no more than its share of the stack in the mask.
        let share = height / (top > 0 && (bottom ?? 0) > 0 ? 3 : 2)
        var visibility: CGFloat = 1
        if y >= 0, y < top {
            visibility = y / min(top, share)
        }
        if let bottom {
            let left = height - y
            visibility = min(visibility, left <= 0 ? 0 : bottom > 0 ? left / min(bottom, share) : 1)
        }
        return min(1, visibility)
    }
    
    func hides(_ y: CGFloat, height: CGFloat) -> Bool {
        visibility(at: y, height: height) < Self.leastVisibility
    }
}

/// Where such a fade is on the screen. `WitlyFingerMoveWatch` asks it where the finger goes down. A view over the fade would stop a scroll
/// that starts there, and a mask lets every tap through.
final class WitlyFadePlace {
    var edges = WitlyFadedEdges()
    /// How far what shows goes on below the view, beside the home indicator.
    var inset: CGFloat = 0
    /// False where what is in the fade takes its taps all the same. A red button waits for its words there too.
    var stopsTaps = true
    /// A keyboard at the lower edge of the screen, in the coordinates of the screen. The inset counts the room that it takes, as if what scrolls
    /// showed there. Nil for any other, such as one that floats or has closed: a button that can be seen must never be dead.
    private(set) var keyboard: CGRect?
    weak var view: UIView?
    
    func hides(_ touch: UITouch) -> Bool {
        guard stopsTaps, let view, view.window != nil else { return false }
        // Not for a sheet over it, which has the same surroundings.
        if let touched = touch.view, WitlyHoldArea.AreaView.page(of: touched) !== WitlyHoldArea.AreaView.page(of: view) {
            return false
        }
        let point = touch.location(in: view)
        guard point.x >= 0, point.x <= view.bounds.width else { return false }
        return isBehindKeyboard(point.y, in: view) || edges.hides(point.y, height: view.bounds.height + inset)
    }
    
    /// How clearly the middle of something in the scroll view shows. Not at all once it is scrolled out at the top, or behind the keyboard.
    func visibility(ofMiddleOf other: UIView) -> CGFloat {
        guard let view, view.window != nil, WitlyHoldArea.AreaView.page(of: other) === WitlyHoldArea.AreaView.page(of: view) else { return 1 }
        let y = other.convert(CGPoint(x: other.bounds.midX, y: other.bounds.midY), to: view).y
        return y < 0 || isBehindKeyboard(y, in: view) ? 0 : edges.visibility(at: y, height: view.bounds.height + inset)
    }
    
    /// - Parameter note: of a keyboard that changes its frame. Its object is the screen.
    func keyboardChanged(_ note: Notification) {
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, let screen = note.object as? UIScreen else {
            keyboard = nil
            return
        }
        keyboardChanged(to: frame, on: screen.bounds)
    }
    
    func keyboardChanged(to frame: CGRect, on screen: CGRect) {
        keyboard = Self.isAtLowerEdge(frame, of: screen) ? frame : nil
    }
    
    /// Once a keyboard has closed, its frame begins at the lower edge.
    private static func isAtLowerEdge(_ keyboard: CGRect, of screen: CGRect) -> Bool {
        !keyboard.isEmpty && keyboard.minY < screen.maxY - 1 && keyboard.maxY >= screen.maxY - 1
    }
    
    private func isBehindKeyboard(_ y: CGFloat, in view: UIView) -> Bool {
        // The iPhone can have been turned since.
        guard let keyboard, let screen = view.window?.windowScene?.screen, Self.isAtLowerEdge(keyboard, of: screen.bounds) else { return false }
        return y >= view.convert(keyboard.origin, from: screen.coordinateSpace).y
    }
}

/// Where the title of a red button is. Such a button deletes something or turns it off, so no part of it takes a tap before its words can be
/// read: its upper edge can show in a fade while they are still below it.
final class WitlyButtonTitle {
    /// How much of the middle of the last line has to be drawn. With the first line alone "Turn off" could be read, and not "and delete".
    static let leastVisibility: CGFloat = 0.5
    
    var fades: [WitlyFadePlace] = []
    /// The middle of each is that of the last line: of all that is on the button, and of its title where something else is above or below that.
    weak var label: UIView?
    weak var words: UIView?
    
    var canBeRead: Bool {
        guard let view = words ?? label, view.window != nil else { return true }
        return fades.allSatisfy { $0.visibility(ofMiddleOf: view) >= Self.leastVisibility }
    }
}

extension View {
    /// For the title in a button that can be red, where something else is above or below it, such as an icon or a note.
    func witlyTitleOfButton() -> some View {
        witlyPlacesButtonTitle(isWords: true)
    }
    
    func witlyPlacesButtonTitle(isWords: Bool = false) -> some View {
        alignmentGuide(.witlyLastLine) { place in
            // All lines are as high as each other, so the last one is as far below the middle as the first one is above it.
            guard let first = place[explicit: .firstTextBaseline], let last = place[explicit: .lastTextBaseline] else { return place[VerticalAlignment.center] }
            return place[VerticalAlignment.center] + (last - first) / 2
        }
        .background(alignment: .init(horizontal: .center, vertical: .witlyLastLine)) { WitlyButtonTitlePlace(isWords: isWords).frame(width: 1, height: 1) }
    }
}

private nonisolated enum WitlyLastLine: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat {
        context[VerticalAlignment.center]
    }
}

private nonisolated extension VerticalAlignment {
    /// The middle of the last line of a text.
    static let witlyLastLine = VerticalAlignment(WitlyLastLine.self)
}

/// One point in the middle of the last line of a button's title, or of all of its label. Were it larger, the button would count as taller than it is drawn. Nothing is drawn, and nothing is there for a button that isn't red.
private struct WitlyButtonTitlePlace: View {
    @Environment(\.witlyButtonTitle) private var title
    @Environment(\.witlyFades) private var fades
    
    var isWords = false
    
    var body: some View {
        if let title {
            Place(title: title, fades: fades, isWords: isWords)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
    
    private struct Place: UIViewRepresentable {
        let title: WitlyButtonTitle
        let fades: [WitlyFadePlace]
        let isWords: Bool
        
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.accessibilityElementsHidden = true
            return view
        }
        
        func updateUIView(_ view: UIView, context: Context) {
            title.fades = fades
            if isWords {
                title.words = view
            } else {
                title.label = view
            }
        }
    }
}

/// Tells what is in the scroll view of its fade. It has nothing that changes when the fade comes or goes, so SwiftUI doesn't update every
/// button of the page then, in the middle of a scroll.
private struct WitlyTellsOfFade: ViewModifier {
    let place: WitlyFadePlace
    
    func body(content: Content) -> some View {
        content.transformEnvironment(\.witlyFades) { [place] in $0.append(place) }
    }
}

/// As large as the scroll view, in its background. Nothing is drawn.
private struct WitlyFadePlaceView: UIViewRepresentable {
    let place: WitlyFadePlace
    let edges: WitlyFadedEdges
    var inset: CGFloat = 0
    var stopsTaps = true
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        return view
    }
    
    func updateUIView(_ view: UIView, context: Context) {
        place.view = view
        place.edges = edges
        place.inset = inset
        place.stopsTaps = stopsTaps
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
    @State private var place = WitlyFadePlace()
    
    private var isFaded: Bool {
        isScrolled && !reduceTransparency && contrast != .increased
    }
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { isScrolled = $1 }
            .modifier(WitlyTellsOfFade(place: place))
            .background { WitlyFadePlaceView(place: place, edges: .init(top: isFaded ? Self.fadeHeight : 0)) }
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
    let isOff: Bool
    let alsoAtTop: Bool
    let isInCard: Bool
    
    @State private var hasMoreBelow = false
    @State private var hasMoreAbove = false
    /// The room for the home indicator, if the scroll view is beside it: what scrolls goes on there.
    @State private var inset: CGFloat = 0
    @State private var place = WitlyFadePlace()
    
    private var fadesBelow: Bool {
        hasMoreBelow && !isOff
    }
    
    private var fadesAbove: Bool {
        hasMoreAbove && !isOff
    }
    
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.witlyHasMoreBelow } action: { _, isMoreBelow in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
            }
            .onScrollGeometryChange(for: Bool.self) { alsoAtTop && $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, isMoreAbove in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreAbove = isMoreAbove }
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset = isInCard ? 0 : $0 }
            // Only the finger is told of it, so nothing is updated. A keyboard that begins to float may tell only the second.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { [place] in place.keyboardChanged($0) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { [place] in place.keyboardChanged($0) }
            .mask {
                // Nothing in here may change its height when a fade comes or goes. The gradients shrank to 0 once, and with the negative padding
                // below, the scroll view then counted the room for the home indicator twice: its bottom inset went from 34 to 68, and the
                // page ended in two places (measured on an iPhone 17 with iOS 27.0). So a plain layer covers a gradient that isn't wanted.
                VStack(spacing: 0) {
                    if alsoAtTop {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                            .overlay { Rectangle().opacity(fadesAbove ? 0 : 1) }
                            .frame(maxHeight: height)
                    }
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .overlay { Rectangle().opacity(fadesBelow ? 0 : 1) }
                        .frame(maxHeight: height)
                }
                .padding(.bottom, -inset)
            }
            .modifier(WitlyTellsOfFade(place: place))
            .background {
                WitlyFadePlaceView(place: place, edges: .init(top: fadesAbove ? height : 0, bottom: fadesBelow ? height : 0), inset: inset,
                                   stopsTaps: !isInCard)
            }
    }
}
