//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The pill that floats under the title of a page, only as wide as what it says. See `WitlyMakingStatus`.
struct WitlyMakingPill: View {
    static let height = WitlyTokens.tapSize
    /// So far up a finger has to go to put it away.
    static let enough: CGFloat = 32
    
    private static let radius: CGFloat = 22
    private static let pictureSize: CGFloat = 32
    /// With this width or less there is less space between its parts.
    private static let narrowScreen: CGFloat = 355
    
    let content: WitlyMakingStatus.Content
    let status: WitlyMakingStatus
    let store: WitlyCreationStore
    /// It has just come, and has the full accent so that it is seen.
    var isFull = false
    /// Not while a new one is on its way to it: that one would be put away too, before anybody has seen it here.
    var canPutAway = true
    /// It was swiped away. Its words are gone at once, and the rest goes into the title line.
    var isLeaving = false
    /// It goes into the title line.
    let onPutAway: () -> Void
    let onOpen: (WitlyCreation) -> Void
    /// Opens "Your creations", where all are that wait.
    let onOpenAll: () -> Void
    let onTryAgain: (WitlyCreation) -> Void
    
    /// How far the finger has pulled it up.
    @State private var lift: CGFloat = 0
    /// The finger came down while it could be put away.
    @State private var isPulled = false
    @Environment(\.witlyAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var gap: CGFloat {
        UIScreen.main.bounds.width <= Self.narrowScreen ? 5 : 7
    }
    
    private var isPictures: Bool {
        if case .pictures = content {
            true
        } else {
            false
        }
    }
    
    var body: some View {
        HStack(spacing: 0) {
            switch content {
            case .failed(let creation):
                failed(creation)
            case .words(let creations, let title, let creation):
                // One that is being made has its sign in the words.
                if creations.count > 1 || creations.allSatisfy(status.isReady) {
                    pictures(creations, isHidden: creations.count == 1)
                }
                words(title, of: creation, isAlone: creations.count == 1)
                    .transition(.opacity)
            case .pictures(let creations):
                pictures(creations)
            }
        }
        // A finger can go sideways or a little down and still be on it.
        .witlySteadyButtons()
        .background {
            RoundedRectangle(cornerRadius: Self.radius)
                .fill(fill)
                .shadow(color: shadow.color, radius: shadow.radius, y: shadow.y)
                .opacity(isPictures ? 0 : 1)
        }
        // It moves as one. Otherwise the words can come loose from it.
        .geometryGroup()
        .offset(y: reduceMotion ? 0 : -lift)
        .gesture(WitlyPullUp { recognizer in
            let distance = -recognizer.translation(in: nil).y
            switch recognizer.state {
            case .began:
                isPulled = canPutAway
                lift = isPulled ? max(0, distance) : 0
            case .changed where isPulled && canPutAway:
                lift = max(0, distance)
            case .ended where isPulled && canPutAway && distance > Self.enough:
                onPutAway()
                // It goes from where the finger left it.
                withAnimation(.easeInOut(duration: WitlyTokens.Pill.shrinks * WitlyPillTravel.slowness)) { lift = 0 }
            default:
                withAnimation(WitlyTokens.Motion.toggle) { lift = 0 }
            }
        })
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .timingCurve(0.2, 0.75, 0.25, 1, duration: 0.24), value: content)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("witly-making")
    }
    
    // MARK: - Private
    
    /// What VoiceOver has in place of the swipe.
    private func putAway() {
        if canPutAway {
            onPutAway()
        }
    }
    
    private var shadow: (color: Color, radius: CGFloat, y: CGFloat) {
        isFull ? WitlyTokens.Pill.shadow : WitlyTokens.Pill.floating
    }
    
    private var fill: Color {
        if case .failed = content {
            WitlyTokens.input
        } else {
            isFull ? accent.fill : accent.tint
        }
    }
    
    /// On `fill`. The pictures alone have none behind them.
    private var ink: Color {
        isFull && !isPictures ? accent.onFill : accent.text
    }
    
    /// - Parameter creation: what they open, nil for "Your creations".
    private func words(_ title: String, of creation: WitlyCreation?, isAlone: Bool) -> some View {
        let isBeingMade = isAlone && creation.map(status.isReady) == false
        return WitlySteadyButton {
            if let creation {
                onOpen(creation)
            } else {
                onOpenAll()
            }
        } label: {
            HStack(spacing: gap) {
                if isBeingMade {
                    WitlyMakingSign(size: WitlyMakingSign.inPill, ink: ink, isOnAccent: isFull)
                }
                Text(title)
                    .multilineTextAlignment(.leading)
                    .modifier(WitlyGoneAtOnce(isGone: isLeaving))
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 16)
                    .modifier(WitlyGoneAtOnce(isGone: isLeaving))
            }
            .font(WitlyTokens.Fonts.note.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.leading, isBeingMade ? 7 : 1)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .frame(minHeight: Self.height)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(creation == nil ? UntranslatedL10n.screenWitlyMakingOpenAll(title) : UntranslatedL10n.screenWitlyMakingOpen(title))
        .accessibilityAction(named: UntranslatedL10n.screenWitlyIdeasPutAway, putAway)
        .accessibilityIdentifier("witly-making-open")
    }
    
    /// - Parameter isHidden: the words beside it say the same to VoiceOver.
    private func pictures(_ creations: [WitlyCreation], isHidden: Bool = false) -> some View {
        ForEach(creations) { creation in
            WitlySteadyButton { onOpen(creation) } label: {
                Group {
                    if status.isReady(creation) {
                        WitlyCreationThumbnail(creation: creation, store: store, cornerRadius: 11)
                            .frame(width: Self.pictureSize, height: Self.pictureSize)
                            // Alone it has no pill around it.
                            .shadow(color: isPictures ? shadow.color : .clear, radius: shadow.radius, y: shadow.y)
                    } else {
                        WitlyMakingWheel().foregroundStyle(ink)
                    }
                }
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .overlay(alignment: .topTrailing) {
                    if isPictures {
                        Circle()
                            .fill(accent.text)
                            .frame(width: 8, height: 8)
                            .padding(2)
                            .background(WitlyTokens.paper, in: .circle)
                            .padding(3)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(UntranslatedL10n.screenWitlyMakingOpen(status.title(of: creation)))
            .accessibilityAction(named: UntranslatedL10n.screenWitlyIdeasPutAway, putAway)
            .accessibilityHidden(isHidden)
            .accessibilityIdentifier("witly-making-picture")
        }
    }
    
    private func failed(_ creation: WitlyCreation) -> some View {
        WitlySteadyButton { onTryAgain(creation) } label: {
            HStack(spacing: 5) {
                Text("\(UntranslatedL10n.screenWitlyCreateSheetFailedTitle) ·")
                    .foregroundStyle(WitlyTokens.muted)
                Text(L10n.actionTryAgain)
                    .bold()
                    .foregroundStyle(WitlyTokens.ink)
            }
            .modifier(WitlyGoneAtOnce(isGone: isLeaving))
            .font(WitlyTokens.Fonts.note)
            .padding(.horizontal, 15)
            .padding(.vertical, 6)
            .frame(minHeight: Self.height)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyMakingFailedLabel)
        .accessibilityAction(named: UntranslatedL10n.screenWitlyIdeasPutAway, putAway)
        .accessibilityIdentifier("witly-making-try-again")
    }
}

/// Keeps its room, and doesn't fade: what moves at the same time would leave it behind.
private struct WitlyGoneAtOnce: ViewModifier {
    let isGone: Bool
    
    func body(content: Content) -> some View {
        content
            .opacity(isGone ? 0 : 1)
            .animation(nil, value: isGone)
    }
}

/// The user's own mascot in a ring that turns around it: something is being made. At the left of the pill, and alone in the title line.
/// Only the ring moves, and slowly with Reduce Motion.
struct WitlyMakingSign: View {
    static let inPill: CGFloat = 32
    static let inTitleLine: CGFloat = 34
    private static let line: CGFloat = 2.4
    
    let size: CGFloat
    let ink: Color
    /// While the pill has its full colour.
    var isOnAccent = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        SwiftUI.TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            let turn = reduceMotion ? 4 : 1.1
            let part = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: turn) / turn
            Circle()
                .inset(by: Self.line / 2)
                .trim(from: 0, to: 0.64)
                .stroke(ink, style: .init(lineWidth: Self.line, lineCap: .round))
                .rotationEffect(.degrees(part * 360))
        }
        .background { Circle().strokeBorder(ink.opacity(0.16), lineWidth: Self.line) }
        .overlay { WitlyMascotView(.rest, size: 22, isOnAccent: isOnAccent) }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Turns once a second. With Reduce Motion it stands still.
struct WitlyMakingWheel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        Group {
            if reduceMotion {
                ring
            } else {
                SwiftUI.TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                    ring.rotationEffect(.degrees(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360))
                }
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
    
    private var ring: some View {
        Circle()
            .inset(by: 1.25)
            .trim(from: 0, to: 0.75)
            .stroke(style: .init(lineWidth: 2.5, lineCap: .round))
    }
}

/// A finger that goes up on the pill. One of UIKit's, as a `DragGesture` keeps a list from scrolling from iOS 18. In Chats the list
/// would scroll up with it, so that one waits. Any other direction is the list's.
private struct WitlyPullUp: UIGestureRecognizerRepresentable {
    let onChange: (UIPanGestureRecognizer) -> Void
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        .init()
    }
    
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer)
    }
    
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = recognizer.velocity(in: nil)
            return velocity.y < 0 && abs(velocity.y) > abs(velocity.x)
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other === (other.view as? UIScrollView)?.panGestureRecognizer
        }
    }
}

// MARK: - Previews

#if DEBUG
/// Not a `TestablePreview`, as made-up data isn't in a release build. The app shows them with the `making-…` made-up screens.
struct WitlyMakingPill_Previews: PreviewProvider {
    static let assistant = WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)
    
    static var previews: some View {
        VStack(spacing: 20) {
            pill(.words([WitlyMadeUp.runningPicture], title: "Making your picture", opens: WitlyMadeUp.runningPicture))
            pill(.words([WitlyMadeUp.runningPicture, WitlyMadeUp.runningVideo], title: "Making 2", opens: WitlyMadeUp.runningPicture))
            pill(.words([WitlyMadeUp.readyMeme, WitlyMadeUp.runningVideo], title: "1 ready · 1 making", opens: WitlyMadeUp.runningVideo))
            pill(.words([WitlyMadeUp.readyMeme], title: "Meme ready", opens: WitlyMadeUp.readyMeme))
            pill(.words([WitlyMadeUp.readyPicture, WitlyMadeUp.readyMeme], title: "3 ready", opens: nil))
            pill(.pictures([WitlyMadeUp.readyMeme]))
            pill(.failed(WitlyMadeUp.failedPicture))
        }
        .padding()
        .background(WitlyTokens.Chat.wall)
    }
    
    private static func pill(_ content: WitlyMakingStatus.Content) -> some View {
        WitlyMakingPill(content: content, status: assistant.making, store: assistant.creations, onPutAway: { }) { _ in } onOpenAll: { } onTryAgain: { _ in }
    }
}
#endif
