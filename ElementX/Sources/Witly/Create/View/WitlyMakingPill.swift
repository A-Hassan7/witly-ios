//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The pill under the title of a page, only as wide as what it says. See `WitlyMakingStatus`.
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
                // One that is being made has its kind and its wheel in the words.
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
                .shadow(color: isFull ? WitlyTokens.Pill.shadow.color : .black.opacity(0.13), radius: isFull ? WitlyTokens.Pill.shadow.radius : 2,
                        y: isFull ? WitlyTokens.Pill.shadow.y : 1)
                .opacity(isPictures ? 0 : 1)
        }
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
                status.putAway()
                // What waited behind one that wasn't made takes its place. Without another it goes from where the finger left it.
                if status.content != nil {
                    lift = 0
                }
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
            status.putAway()
        }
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
        let lone = isAlone ? creation.flatMap { status.isReady($0) ? nil : $0 } : nil
        return WitlySteadyButton {
            if let creation {
                onOpen(creation)
            } else {
                onOpenAll()
            }
        } label: {
            HStack(spacing: gap) {
                if let lone {
                    symbol(of: lone.kind)
                        .frame(width: 20, height: 20)
                        .frame(width: 30, height: 30)
                        .background(ink.opacity(0.1), in: .circle)
                    WitlyMakingWheel()
                }
                Text(title)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 16)
            }
            .font(WitlyTokens.Fonts.note.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.leading, lone == nil ? 1 : 7)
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
    
    /// The server's, as in the Make sheet.
    private func symbol(of kind: WitlyCreationKind) -> some View {
        let usual = switch kind {
        case .meme: Image(systemName: "face.smiling")
        case .image: Image(systemName: "photo")
        case .video: Image(systemName: "video")
        }
        let image = store.makeKinds?.first { $0.id == kind }?.image ?? usual
        return WitlyMakeSymbol(image: image).font(.system(size: 15, weight: .medium))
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
        WitlyMakingPill(content: content, status: assistant.making, store: assistant.creations) { _ in } onOpenAll: { } onTryAgain: { _ in }
    }
}
#endif
