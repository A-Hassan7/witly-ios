//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Whether the finger scrolls or pulls instead of pressing. For a button in a sheet, which SwiftUI also presses when a scroll ends
/// over it (Apple's FB18927179): give it `pressing` as its action, and the action itself as its `accessibilityAction`, for VoiceOver and
/// others that need no finger. `WitlyFingerMoveWatch` has to be in the background of the page.
final class WitlyFinger {
    /// About where a list starts to scroll.
    static let slack: CGFloat = 10
    /// How long a press can come after the finger has lifted. Later ones have nothing to do with it, such as one from a keyboard.
    static let time: Duration = .milliseconds(300)
    
    private var start: CGFloat?
    private var hasMoved = false
    private var hasHeld = false
    private var liftedAt: ContinuousClock.Instant?
    
    /// Up or down, also if it came back.
    func isScrolling(at now: ContinuousClock.Instant = .now) -> Bool {
        hasMoved && isRecent(at: now)
    }
    
    /// Whether it held a button. The button takes the lifting for a tap.
    func isHolding(at now: ContinuousClock.Instant = .now) -> Bool {
        hasHeld && isRecent(at: now)
    }
    
    /// Asked once a button was pressed for long enough.
    /// - Returns: whether the finger holds it. Not if it scrolled, and only once until it lifts.
    func holds() -> Bool {
        guard start != nil, !hasMoved, !hasHeld else { return false }
        hasHeld = true
        return true
    }
    
    /// What a button does when a finger presses it: nothing if it scrolled, or held a `WitlyHoldButton`.
    func pressing(_ action: @escaping () -> Void) -> () -> Void {
        {
            guard !self.isScrolling(), !self.isHolding() else { return }
            action()
        }
    }
    
    func touched(at y: CGFloat) {
        start = y
        hasMoved = false
        hasHeld = false
        liftedAt = nil
    }
    
    func moved(to y: CGFloat) {
        guard let start, abs(y - start) > Self.slack else { return }
        hasMoved = true
    }
    
    func lifted(at now: ContinuousClock.Instant = .now) {
        start = nil
        liftedAt = now
    }
    
    private func isRecent(at now: ContinuousClock.Instant) -> Bool {
        liftedAt.map { now - $0 < Self.time } != false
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
    }
    
    /// On the window, which stays where it is while the finger pulls at the sheet. There it also has no part in what SwiftUI does with
    /// a touch, as a gesture of the page would.
    final class WindowView: UIView {
        let recognizer = Recognizer(target: nil, action: nil)
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            window?.addGestureRecognizer(recognizer)
        }
    }
    
    final class Recognizer: UIGestureRecognizer {
        var finger: WitlyFinger?
        
        /// The first one. Others don't count while it is down.
        private var touch: UITouch?
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard touch == nil, let first = touches.first else { return }
            touch = first
            finger?.touched(at: first.location(in: nil).y)
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            finger?.moved(to: touch.location(in: nil).y)
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            end(touches)
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            end(touches)
        }
        
        override func reset() {
            super.reset()
            lift()
        }
        
        /// A scroll or a pull at the sheet doesn't end it, and it ends neither.
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        private func end(_ touches: Set<UITouch>) {
            guard let touch, touches.contains(touch) else { return }
            lift()
            // It never recognizes anything.
            state = .failed
        }
        
        private func lift() {
            guard touch != nil else { return }
            touch = nil
            finger?.lifted()
        }
    }
}
