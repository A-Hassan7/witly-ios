//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Whether the finger scrolls or pulls instead of pressing. For a button in a sheet, which SwiftUI also presses when a scroll ends
/// over it (Apple's FB18927179). `witlySteadyButtons()` and `WitlySteadyButton` do all of this. By hand: give the button `pressing` as its
/// action, and the action itself as its `accessibilityAction`, for VoiceOver and others that need no finger. `WitlyFingerMoveWatch` has to
/// be in the background of the page.
final class WitlyFinger {
    /// About where a list starts to scroll.
    static let slack: CGFloat = 10
    /// How long a press can come after the finger has lifted. Later ones have nothing to do with it, such as one from a keyboard.
    static let time: Duration = .milliseconds(300)
    
    /// At the start of every touch on the screen.
    var onTouch: (() -> Void)?
    
    private var start: CGPoint?
    private var place = CGPoint.zero
    private var hasMoved = false
    private var hasHeld = false
    private var isBeside = false
    private var liftedAt: ContinuousClock.Instant?
    /// When the finger went down that a press would come from now: the last one that lifted or went down. Another one can rest on the screen
    /// all the while.
    fileprivate(set) var touchedAt: ContinuousClock.Instant?
    /// Whether that same finger went down where a fade hides what is there (`WitlyFadePlace`).
    private var isOnHidden = false
    /// When that same finger lifted. Nil while it is down.
    private var pressLiftedAt: ContinuousClock.Instant?
    private let areas = NSHashTable<WitlyHoldArea.AreaView>.weakObjects()
    private var touchedArea: WitlyHoldArea.AreaView?
    /// The menu that opened under the finger.
    private weak var slide: WitlyMenuSlide?
    
    /// For a page that has to know at once that the finger pulls down. It gets where the finger went down, and is called again while it moves.
    var onPull: ((_ start: CGFloat) -> Void)?
    var onLift: (() -> Void)?
    /// For a page in a sheet, with a finger that went down beside the page and lifted where it was. It comes before `onLift`.
    var onTapBeside: (() -> Void)?
    
    var isDown: Bool {
        start != nil
    }
    
    /// Whether what happens now can come from a finger, also from one that has just lifted.
    func isDownOrJustLifted(at now: ContinuousClock.Instant = .now) -> Bool {
        isDown || [liftedAt, pressLiftedAt].contains { $0.map { now - $0 < Self.time } ?? false }
    }
    
    /// In any direction, also if it came back. Sideways too, or a finger that is drawn across a button would press it.
    func isScrolling(at now: ContinuousClock.Instant = .now) -> Bool {
        hasMoved && isRecent(at: now)
    }
    
    /// Whether it held a button. The button takes the lifting for a tap.
    func isHolding(at now: ContinuousClock.Instant = .now) -> Bool {
        hasHeld && isRecent(at: now)
    }
    
    /// Asked once a button was pressed for long enough.
    /// - Returns: whether the finger holds it. Not if it moved, and only once until it lifts.
    func holds() -> Bool {
        guard start != nil, !hasMoved, !hasHeld, !isOnHidden else { return false }
        hasHeld = true
        return true
    }
    
    /// Whether the finger that a press would come from now went down where a fade hides what is there. It can scroll from there, but presses
    /// and holds nothing. Another finger counts by its own place.
    func isPressingWhatIsHidden(at now: ContinuousClock.Instant = .now) -> Bool {
        isOnHidden && (pressLiftedAt.map { now - $0 < Self.time } ?? isDownOrJustLifted(at: now))
    }
    
    /// For a menu that opened because of this finger: until it lifts, it can slide to a row and choose it.
    func follow(_ slide: WitlyMenuSlide) {
        guard start != nil, hasHeld else { return }
        self.slide = slide
        slide.began(at: place)
    }
    
    /// What a button does when a finger presses it: nothing if it scrolled, or held a `WitlyHoldButton` or `WitlyHoldArea`, if a fade hides the
    /// button there, if it is a red one whose words can't be read yet, or if the button has only just taken the place of another one.
    /// - Parameter title: of a red button.
    func pressing(after rest: WitlyTapRest? = nil, title: WitlyButtonTitle? = nil, _ action: @escaping () -> Void) -> () -> Void {
        {
            guard !self.isScrolling(), !self.isHolding(), !self.isPressingWhatIsHidden(),
                  // A keyboard presses it anyway.
                  title?.canBeRead != false || !self.isDownOrJustLifted(),
                  rest?.takesPress(of: self) != false else { return }
            action()
        }
    }
    
    func touched(at y: CGFloat, x: CGFloat = 0, isBeside: Bool = false, time: ContinuousClock.Instant = .now) {
        touchedAt = time
        start = .init(x: x, y: y)
        place = .init(x: x, y: y)
        self.isBeside = isBeside
        hasMoved = false
        hasHeld = false
        liftedAt = nil
    }
    
    func moved(to y: CGFloat, x: CGFloat = 0) {
        guard let start else { return }
        place = .init(x: x, y: y)
        slide?.moved(to: place)
        guard max(abs(y - start.y), abs(x - start.x)) > Self.slack else { return }
        hasMoved = true
        if y - start.y > Self.slack {
            onPull?(start.y)
        }
    }
    
    /// - Parameter isCancelled: something else took the finger, so it didn't mean the row that it is over.
    func lifted(at now: ContinuousClock.Instant = .now, isCancelled: Bool = false) {
        start = nil
        if isCancelled {
            slide?.cancelled()
        } else {
            slide?.ended()
        }
        slide = nil
        liftedAt = now
        touchedArea?.lifted()
        touchedArea = nil
        if isBeside, !hasMoved {
            onTapBeside?()
        }
        isBeside = false
        onLift?()
    }
    
    fileprivate func add(_ area: WitlyHoldArea.AreaView) {
        areas.add(area)
    }
    
    /// Where and when one of the fingers went down.
    fileprivate struct Press {
        let time: ContinuousClock.Instant
        let isOnHidden: Bool
    }
    
    /// A press would come from this finger now: it has just gone down, or lifted.
    fileprivate func presses(with press: Press, liftedAt: ContinuousClock.Instant? = nil) {
        touchedAt = press.time
        isOnHidden = press.isOnHidden
        pressLiftedAt = liftedAt
    }
    
    fileprivate func touched(_ touch: UITouch, press: Press, isBeside: Bool) {
        onTouch?()
        let point = touch.location(in: nil)
        touched(at: point.y, x: point.x, isBeside: isBeside, time: press.time)
        guard !press.isOnHidden else { return }
        touchedArea = areas.allObjects.first { $0.contains(touch) }
        touchedArea?.touched(by: self)
    }
    
    /// The app can hear of it late, while it is busy drawing.
    static func start(of touch: UITouch) -> ContinuousClock.Instant {
        let delay = max(0, ProcessInfo.processInfo.systemUptime - touch.timestamp)
        return ContinuousClock.now - .seconds(delay)
    }
    
    private func isRecent(at now: ContinuousClock.Instant) -> Bool {
        liftedAt.map { now - $0 < Self.time } != false
    }
}

/// Buttons that come up where another one was take no tap for a second, as it may have been meant for that one. They look as always.
/// It is for what can't be taken back, such as Send. Set it as `witlyTapRest` on these buttons, which have to be a `WitlySteadyButton` inside
/// `witlySteadyButtons()`. Each press that isn't taken starts the second again, or the last of many quick taps would count. But three seconds
/// after they came up every press counts, or somebody who can't help tapping again within a second would never get to send. VoiceOver finds
/// and reads the buttons as always, but waits as well, unless `stopsVoiceOver` is off: its focus can go from the old button to the new one by
/// itself. A keyboard presses at once. A press that isn't taken doesn't show either, if the button's style uses `witlyPressed(_:opacity:)`.
final class WitlyTapRest {
    nonisolated static let time = WitlyRestTime.send
    /// How many times as long it can get, whatever is tapped meanwhile.
    nonisolated static let most = 3
    
    private var isWaiting = false
    private var end: ContinuousClock.Instant?
    /// It is over then at the latest.
    private var limit: ContinuousClock.Instant?
    private var time = WitlyTapRest.time
    private let stopsVoiceOver: Bool
    
    /// - Parameter stopsVoiceOver: not where its focus can't go to the button by itself.
    init(stopsVoiceOver: Bool = true) {
        self.stopsVoiceOver = stopsVoiceOver
    }
    
    /// The buttons have changed. They take nothing until `shown`.
    func began() {
        isWaiting = true
    }
    
    /// They are really on the screen now.
    func shown(for time: Duration = WitlyTapRest.time, at now: ContinuousClock.Instant = .now) {
        guard isWaiting else { return }
        isWaiting = false
        self.time = time
        end = now + time
        limit = now + time * Self.most
    }
    
    /// Counted from when the finger went down, so one that was already down on the old button never counts.
    func takesTap(begunAt start: ContinuousClock.Instant) -> Bool {
        guard !isWaiting else { return false }
        return end.map { start >= $0 } ?? true
    }
    
    /// Asked once for each press. If it isn't taken the second starts again, from when the press began: so a finger that was held for long
    /// doesn't add to it, and after a pause of a second the next press always counts. It never starts again beyond `limit`.
    func takesPress(begunAt start: ContinuousClock.Instant = .now) -> Bool {
        guard !takesTap(begunAt: start) else { return true }
        if let end, let limit {
            self.end = min(max(end, start + time), limit)
        }
        return false
    }
    
    /// As `takesPress(begunAt:)`, for VoiceOver and others that need no finger.
    func takesPressWithoutFinger() -> Bool {
        !stopsVoiceOver || takesPress()
    }
    
    /// Whether the button may look pressed: not if the press of this finger won't be taken. It can be asked at any time, and starts nothing again.
    func showsPress(of finger: WitlyFinger?, at now: ContinuousClock.Instant = .now) -> Bool {
        guard let finger, finger.isDownOrJustLifted(at: now), let start = finger.touchedAt else { return true }
        return takesTap(begunAt: start)
    }
    
    func takesPress(of finger: WitlyFinger, at now: ContinuousClock.Instant = .now) -> Bool {
        guard finger.isDownOrJustLifted(at: now), let start = finger.touchedAt else { return true }
        return takesPress(begunAt: start)
    }
}

/// Tells `WitlyFinger` of every touch on the screen, and takes none from anything else.
struct WitlyFingerMoveWatch: UIViewRepresentable {
    let finger: WitlyFinger
    
    func makeUIView(context: Context) -> WindowView {
        WindowView()
    }
    
    func updateUIView(_ view: WindowView, context: Context) {
        view.recognizer.finger = finger
        view.recognizer.fades = context.environment.witlyFades
    }
    
    /// On the window, which stays where it is while the finger pulls at the sheet. There it also has no part in what SwiftUI does with
    /// a touch, as a gesture of the page would.
    final class WindowView: UIView {
        let recognizer = Recognizer(target: nil, action: nil)
        
        override init(frame: CGRect) {
            super.init(frame: frame)
            // Nothing for VoiceOver, whatever SwiftUI makes of it.
            isAccessibilityElement = false
            accessibilityElementsHidden = true
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("Not from a storyboard")
        }
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            recognizer.page = self
            window?.addGestureRecognizer(recognizer)
        }
    }
    
    final class Recognizer: UIGestureRecognizer {
        var finger: WitlyFinger?
        /// As large as the page that it is in the background of.
        weak var page: UIView?
        /// Those around the page.
        var fades: [WitlyFadePlace] = []
        
        /// The first one. Only this one scrolls and holds.
        private var touch: UITouch?
        /// Each one that is down. They all can press, each by its own place and time.
        private var presses: [ObjectIdentifier: WitlyFinger.Press] = [:]
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                let press = WitlyFinger.Press(time: WitlyFinger.start(of: touch), isOnHidden: fades.contains { $0.hides(touch) })
                presses[ObjectIdentifier(touch)] = press
                finger?.presses(with: press)
            }
            guard touch == nil, let first = touches.first, let press = presses[ObjectIdentifier(first)] else { return }
            touch = first
            finger?.touched(first, press: press, isBeside: page.map { !$0.bounds.contains(first.location(in: $0)) } ?? false)
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            move(to: touch)
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            end(touches, isCancelled: false)
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            end(touches, isCancelled: true)
        }
        
        override func reset() {
            super.reset()
            presses = [:]
            lift(isCancelled: true)
        }
        
        /// A scroll or a pull at the sheet doesn't end it, and it ends neither.
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        private func end(_ touches: Set<UITouch>, isCancelled: Bool) {
            for touch in touches {
                if let press = presses.removeValue(forKey: ObjectIdentifier(touch)) {
                    finger?.presses(with: press, liftedAt: .now)
                }
            }
            if let touch, touches.contains(touch) {
                // While the app is busy, the last part of its way can come only now.
                if !isCancelled {
                    move(to: touch)
                }
                lift(isCancelled: isCancelled)
            }
            // It never recognizes anything. Not before the last one has lifted, or it would hear no more of the others.
            if presses.isEmpty {
                state = .failed
            }
        }
        
        private func move(to touch: UITouch) {
            let point = touch.location(in: nil)
            finger?.moved(to: point.y, x: point.x)
        }
        
        private func lift(isCancelled: Bool) {
            guard touch != nil else { return }
            touch = nil
            finger?.lifted(isCancelled: isCancelled)
        }
    }
}

/// In the background of something with buttons inside that are Element's: a finger that rests anywhere on it holds it, also on these.
/// Give each of them `pressing` of the same finger as its action, or it is also pressed when the finger lifts. For a single button
/// there is `WitlyHoldButton`.
struct WitlyHoldArea: UIViewRepresentable {
    let finger: WitlyFinger
    /// False where the view has a feedback of its own.
    var hasFeedback = true
    let onHold: () -> Void
    
    func makeUIView(context: Context) -> AreaView {
        AreaView()
    }
    
    func updateUIView(_ view: AreaView, context: Context) {
        view.onHold = onHold
        view.hasFeedback = hasFeedback
        view.watch(finger)
    }
    
    final class AreaView: UIView {
        var onHold: () -> Void = { }
        var hasFeedback = true
        private(set) var hold: Task<Void, Never>?
        
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("Not from a storyboard")
        }
        
        func watch(_ finger: WitlyFinger) {
            finger.add(self)
        }
        
        /// Not what lies over the list, such as a bar or another page, and not a finger that stops the list. Outside of a list not what lies
        /// over the page, such as a sheet. Something small, such as a sign in a bar, is as large as its button.
        func contains(_ touch: UITouch) -> Bool {
            let area = bounds.insetBy(dx: min(0, (bounds.width - WitlyTokens.tapSize) / 2), dy: min(0, (bounds.height - WitlyTokens.tapSize) / 2))
            guard window != nil, area.contains(touch.location(in: self)) else { return false }
            guard let list = sequence(first: self as UIView, next: \.superview).first(where: { $0 is UIScrollView }) as? UIScrollView else {
                return touch.view.map { Self.page(of: $0) === Self.page(of: self) } ?? false
            }
            return !list.isDecelerating && touch.view?.isDescendant(of: list) == true
        }
        
        /// What the window has the view in. A sheet has one of its own.
        static func page(of view: UIView) -> UIView? {
            sequence(first: view, next: \.superview).first { $0.superview is UIWindow }
        }
        
        func touched(by finger: WitlyFinger) {
            hold?.cancel()
            hold = Task { [weak self] in
                try? await Task.sleep(for: WitlyChatSwipe.holdTime)
                guard !Task.isCancelled, let self, window != nil, finger.holds() else { return }
                if hasFeedback {
                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                }
                onHold()
            }
        }
        
        func lifted() {
            hold?.cancel()
        }
    }
}
