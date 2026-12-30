//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// Lets a swipe that starts here do its own thing instead of leaving the chat, which since iOS 26 a swipe from anywhere does.
    /// The one from the edge of the screen isn't touched, so nothing that uses this may reach that edge.
    /// - Parameter onChange: What the swipe does. Without it what is inside, such as something that scrolls, goes on as always.
    func witlySwipeBeforeBack(onChange: ((UIPanGestureRecognizer) -> Void)? = nil) -> some View {
        gesture(WitlySwipeBeforeBack(onChange: onChange))
    }
}

/// UIKit's recognizer, as a `DragGesture` can't be put before the navigation controller's.
struct WitlySwipeBeforeBack: UIGestureRecognizerRepresentable {
    let onChange: ((UIPanGestureRecognizer) -> Void)?
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        .init(isExclusive: onChange != nil)
    }
    
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = context.coordinator.isExclusive
        return recognizer
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange?(recognizer)
    }
    
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Whether nothing else happens during the swipe.
        let isExclusive: Bool
        /// What scrolls under the finger, as a very long idea does inside its card.
        weak var scrollView: UIScrollView?
        
        init(isExclusive: Bool) {
            self.isExclusive = isExclusive
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            scrollView = sequence(first: touch.view, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first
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
