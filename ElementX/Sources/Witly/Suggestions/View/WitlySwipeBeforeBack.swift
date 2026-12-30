//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

extension View {
    /// Lets a swipe that starts here do its own thing instead of leaving the chat, which since iOS 26 a swipe from anywhere does.
    /// The one from the edge of the screen isn't touched, so nothing that uses this may reach that edge.
    /// - Parameters:
    ///   - isExclusive: Whether nothing else happens during the swipe. Else what is inside, such as something that scrolls, goes on as always.
    ///   - onTouch: A finger comes down here, and none was there before.
    ///   - onTouchEnd: The last finger is gone.
    ///   - onChange: What the swipe does.
    func witlySwipeBeforeBack(isExclusive: Bool, onTouch: (() -> Void)? = nil, onTouchEnd: (() -> Void)? = nil,
                              onChange: @escaping (UIPanGestureRecognizer) -> Void) -> some View {
        gesture(WitlySwipeBeforeBack(isExclusive: isExclusive, onTouch: onTouch, onTouchEnd: onTouchEnd, onChange: onChange))
    }
}

/// UIKit's recognizer, as a `DragGesture` can't be put before the navigation controller's.
struct WitlySwipeBeforeBack: UIGestureRecognizerRepresentable {
    let isExclusive: Bool
    let onTouch: (() -> Void)?
    let onTouchEnd: (() -> Void)?
    let onChange: (UIPanGestureRecognizer) -> Void
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        .init(isExclusive: isExclusive, onTouch: onTouch)
    }
    
    func makeUIGestureRecognizer(context: Context) -> WitlyPanGestureRecognizer {
        let recognizer = WitlyPanGestureRecognizer()
        recognizer.onTouchEnd = onTouchEnd
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = isExclusive
        return recognizer
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: WitlyPanGestureRecognizer, context: Context) {
        onChange(recognizer)
    }
    
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let isExclusive: Bool
        private let onTouch: (() -> Void)?
        /// What scrolls under the finger, as a very long idea does inside its card.
        weak var scrollView: UIScrollView?
        
        init(isExclusive: Bool, onTouch: (() -> Void)? = nil) {
            self.isExclusive = isExclusive
            self.onTouch = onTouch
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            scrollView = sequence(first: touch.view, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first
            // Not for a second finger during a swipe.
            if gestureRecognizer.numberOfTouches == 0 {
                onTouch?()
            }
            return true
        }
        
        /// Up and down belong to what scrolls, except for a pull down from its start.
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard isExclusive, let scrollView, let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = recognizer.velocity(in: nil)
            let isAtStart = scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top
            return abs(velocity.x) > abs(velocity.y) || (velocity.y > 0 && isAtStart)
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            isBackFromAnywhere(other, for: gestureRecognizer) || (isExclusive && other === scrollView?.panGestureRecognizer)
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !isExclusive && !isBackFromAnywhere(other, for: gestureRecognizer)
        }
        
        private func isBackFromAnywhere(_ other: UIGestureRecognizer, for recognizer: UIGestureRecognizer) -> Bool {
            guard #available(iOS 26, *) else { return false }
            return sequence(first: recognizer.view as UIResponder?, next: { $0?.next })
                .contains { ($0 as? UINavigationController)?.interactiveContentPopGestureRecognizer === other }
        }
    }
}

/// Also says when the finger is gone, which a pan doesn't after a tap.
final class WitlyPanGestureRecognizer: UIPanGestureRecognizer {
    var onTouchEnd: (() -> Void)?
    
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        checkTouches(event.touches(for: self))
    }
    
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        checkTouches(event.touches(for: self))
    }
    
    /// - Parameter touches: All that belong to it, with those that have just ended.
    func checkTouches(_ touches: Set<UITouch>?) {
        if (touches ?? []).allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) {
            onTouchEnd?()
        }
    }
}
