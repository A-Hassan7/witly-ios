//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Up to two ideas as stickers that peek out from behind the suggestion bar. One tap fans them out over the chat, where all
/// of their words can be read. Lies over the whole chat, and lets every touch through that isn't on a sticker.
struct WitlyIdeaStickersView: View {
    /// Where a sticker is, and how it is turned.
    private struct Place {
        var center: CGPoint
        var scale: CGFloat
        var tilt: Double
    }
    
    /// How they peek out, so that no words of the newest message are covered.
    enum Peek: Equatable {
        /// Nothing is under them.
        case full
        /// Under the user's own newest message, where only its "sent" mark is.
        case sunk
        /// Beside someone else's message, small enough for the free strip there.
        case small
        /// Above the newest message there is no room, so the chat has moved up by `room` for them.
        case raised
        
        /// Of the front one and the one behind it.
        fileprivate var tilts: [Double] {
            self == .small ? [-4, 5] : [-7, 5]
        }
        
        fileprivate var scale: CGFloat {
            self == .small ? 0.27 : 0.86
        }
        
        /// How far the highest corner is above the edge.
        fileprivate var rises: [CGFloat] {
            switch self {
            case .full, .raised: [45, 25]
            case .sunk: [27, 11]
            case .small: [41, 47]
            }
        }
        
        /// What one takes up, from corner to corner.
        fileprivate func box(at index: Int) -> CGSize {
            WitlyIdeaStickersView.box(scale: scale, tilt: tilts[index])
        }
        
        /// From the middle of a sticker to the trailing edge of the screen.
        fileprivate func inset(at index: Int) -> CGFloat {
            // Small ones are on the same centre.
            self == .small ? 8 + box(at: 1).width / 2 : [12, 103][index] + box(at: index).width / 2
        }
        
        /// From the trailing edge of the screen to where the first `count` stickers begin.
        fileprivate func reach(of count: Int) -> CGFloat {
            (0..<count).map { inset(at: $0) + box(at: $0).width / 2 }.max() ?? 0
        }
        
        /// - Parameter freeWidth: right of someone else's newest message. Nil for the user's own, which is on their side.
        static func fitting(_ count: Int, freeWidth: CGFloat?) -> Peek {
            guard let freeWidth else { return .sunk }
            return [.full, .small].first { $0.reach(of: count) <= freeWidth } ?? .raised
        }
    }
    
    /// How far the chat moves up for them where they have no room.
    static let room: CGFloat = 48
    /// The later one comes this much after the first.
    private static let delay = 0.2
    
    let ideas: [WitlyIdea]
    /// What they peek out from behind, from the top of this view: the bar, or a line above it. Nothing is drawn below it.
    let edge: CGFloat
    var peek = Peek.full
    /// Right of someone else's newest message. All of it takes the tap when they are small.
    var freeWidth: CGFloat?
    /// While the user types, for example. They come back afterwards.
    var isHidden = false
    @Binding var isFannedOut: Bool
    
    /// The ideas that have popped up, which each does once.
    @State private var arrived: Set<WitlyIdea.ID> = []
    @AccessibilityFocusState private var focusedIdea: WitlyIdea.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    
    private var visibleIDs: [WitlyIdea.ID] {
        isHidden ? [] : ideas.map(\.id)
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                if isFannedOut {
                    // Not over the navigation bar, which leads out of the chat as always.
                    Color.compound.bgCanvasDefault.opacity(0.93)
                        .ignoresSafeArea()
                        .onTapGesture(perform: fold)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
                
                if isFannedOut, dynamicTypeSize.isAccessibilitySize {
                    stack
                        .transition(.opacity)
                } else {
                    stickers(in: geometry.size)
                        .accessibilityHidden(!isFannedOut) // The button stands for all of them.
                    if !isFannedOut, !visibleIDs.isEmpty {
                        peekButton
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .gesture(swipeDown, isEnabled: isFannedOut)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(isFannedOut ? .isModal : [])
            .accessibilityAction(.escape, fold)
        }
        .animation(.default, value: isHidden)
        .animation(.default, value: peek)
        .animation(.default, value: ideas)
        .onChange(of: visibleIDs, initial: true) { arrive() }
        .onChange(of: isFannedOut) {
            // Not together with the change, when they are still hidden from VoiceOver.
            focusedIdea = isFannedOut ? ideas.first?.id : nil
        }
        .onChange(of: visibleIDs.isEmpty) { _, isEmpty in
            if isEmpty {
                isFannedOut = false
            }
        }
    }
    
    // MARK: - Private
    
    private func stickers(in size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                let place = place(of: index, in: size)
                WitlyIdeaSticker(idea: idea, index: index, isEmojiOnly: !isFannedOut && peek == .small)
                    .environment(\.layoutDirection, layoutDirection)
                    .accessibilityFocused($focusedIdea, equals: idea.id)
                    .allowsHitTesting(isFannedOut)
                    .modifier(Wiggle(hasArrived: arrived.contains(idea.id) && !reduceMotion, delay: Self.delay * Double(index)))
                    .scaleEffect(place.scale)
                    .rotationEffect(.degrees(place.tilt))
                    .offset(x: place.center.x - WitlyIdeaSticker.size.width / 2, y: place.center.y - WitlyIdeaSticker.size.height / 2)
                    .opacity(reduceMotion && !isUp(idea) ? 0 : 1)
                    .zIndex(Double(-index))
                    .transition(reduceMotion ? .opacity : .offset(y: isFannedOut ? 0 : 75).combined(with: .opacity))
            }
        }
        // Another identity fades from one to the other, without moving.
        .id([AnyHashable(peek), AnyHashable(reduceMotion && isFannedOut)])
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mask(alignment: .top) {
            Rectangle()
                .frame(height: isFannedOut ? size.height * 2 : max(0, edge))
                .padding(.vertical, isFannedOut ? -size.height : 0)
        }
        // Places are counted from the left, and mirrored by hand.
        .environment(\.layoutDirection, .leftToRight)
    }
    
    /// For the accessibility text sizes: straight, one under the other, as large as their words.
    private var stack: some View {
        ScrollView {
            VStack(spacing: 24) {
                ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                    WitlyIdeaSticker(idea: idea, index: index, isFlexible: true)
                        .accessibilityFocused($focusedIdea, equals: idea.id)
                }
            }
            .padding(24)
            .background {
                // Around the stickers a tap goes back, as elsewhere.
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: fold)
            }
        }
        .defaultScrollAnchor(.center, for: .alignment)
    }
    
    /// One for all of them, over what can be seen of them.
    private var peekButton: some View {
        // To the edge of the screen, and as high as there is no message under it.
        let size = CGSize(width: peek == .small ? freeWidth ?? 61 : peek.reach(of: ideas.count), height: peek == .sunk ? 28 : 47)
        return Button(action: fanOut) {
            Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: size.width, height: size.height)
        .padding(.top, max(0, edge - size.height))
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel(ideas.count == 1 ? UntranslatedL10n.screenWitlyIdeasOne : UntranslatedL10n.screenWitlyIdeasTwo)
        .accessibilityIdentifier("witly-ideas-peek")
    }
    
    private var swipeDown: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                if value.translation.height > 40, value.translation.height > abs(value.translation.width) {
                    fold()
                }
            }
    }
    
    private func fanOut() {
        withAnimation(reduceMotion ? .default : .spring(duration: 0.45, bounce: 0.25)) { isFannedOut = true }
    }
    
    private func fold() {
        withAnimation(reduceMotion ? .default : .spring(duration: 0.4, bounce: 0.1)) { isFannedOut = false }
    }
    
    /// One that comes while they are hidden pops up once they aren't.
    private func arrive() {
        for (index, id) in visibleIDs.enumerated() where !arrived.contains(id) {
            withAnimation((reduceMotion ? Animation.default : .spring(duration: 0.45, bounce: 0.4)).delay(Self.delay * Double(index))) {
                _ = arrived.insert(id)
            }
        }
    }
    
    private func isUp(_ idea: WitlyIdea) -> Bool {
        arrived.contains(idea.id) && visibleIDs.contains(idea.id)
    }
    
    // MARK: Places
    
    private func place(of index: Int, in size: CGSize) -> Place {
        var place = isFannedOut ? fannedPlace(of: index, in: size) : peekingPlace(of: index, in: size)
        if layoutDirection == .rightToLeft {
            place.center.x = size.width - place.center.x
            place.tilt *= -1
        }
        return place
    }
    
    private func peekingPlace(of index: Int, in size: CGSize) -> Place {
        // Without motion it is where it will be all the time, and only fades. 30 leaves room for the shadow.
        let top = isUp(ideas[index]) || reduceMotion ? edge - peek.rises[index] : edge + 30
        return .init(center: .init(x: size.width - peek.inset(at: index), y: top + peek.box(at: index).height / 2),
                     scale: peek.scale, tilt: peek.tilts[index])
    }
    
    private func fannedPlace(of index: Int, in size: CGSize) -> Place {
        guard ideas.count > 1 else {
            return .init(center: .init(x: size.width / 2, y: fannedCenter(scale: 1.12, tilt: -3, above: 45)), scale: 1.12, tilt: -3)
        }
        let isLeft = index == 0
        let distance = WitlyIdeaSticker.size.width + 11
        // Smaller only on a phone that is too narrow for two.
        let scale = min(1, size.width / (distance + Self.box(scale: 1, tilt: 4).width))
        return .init(center: .init(x: size.width / 2 + (isLeft ? -1 : 1) * distance / 2 * scale, y: fannedCenter(scale: scale, tilt: 4, above: 38)),
                     scale: scale, tilt: isLeft ? -4 : 4)
    }
    
    /// Near the thumb. In landscape there is less room above the bar, so they start at the top and cover it.
    private func fannedCenter(scale: CGFloat, tilt: Double, above distance: CGFloat) -> CGFloat {
        let height = Self.box(scale: scale, tilt: tilt).height
        return max(8 + height / 2, edge - distance - height / 2)
    }
    
    /// What a sticker takes up when it is tilted.
    private static func box(scale: CGFloat, tilt: Double) -> CGSize {
        let size = WitlyIdeaSticker.size
        let angle = abs(tilt) * .pi / 180
        return .init(width: (size.width * cos(angle) + size.height * sin(angle)) * scale,
                     height: (size.height * cos(angle) + size.width * sin(angle)) * scale)
    }
}

/// Once, when a sticker has arrived. With the pop it takes 0.9 seconds.
private struct Wiggle: ViewModifier {
    let hasArrived: Bool
    let delay: TimeInterval
    
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: hasArrived) { view, degrees in
            view.rotationEffect(.degrees(degrees))
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(0, duration: delay + 0.3)
                CubicKeyframe(hasArrived ? 5 : 0, duration: 0.15)
                CubicKeyframe(hasArrived ? -4 : 0, duration: 0.15)
                CubicKeyframe(hasArrived ? 2 : 0, duration: 0.15)
                CubicKeyframe(0, duration: 0.15)
            }
        }
    }
}
