//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Tells of every touch on the screen whether it is on the system's search field, before it has done anything. The field only says
/// that it got the cursor, and not who gave it.
struct WitlySearchFieldTouches: UIViewRepresentable {
    let onTouch: (_ isOnField: Bool) -> Void
    
    func makeUIView(context: Context) -> WindowView {
        WindowView()
    }
    
    func updateUIView(_ view: WindowView, context: Context) {
        view.recognizer.onTouch = onTouch
    }
    
    /// The field is outside of the page, so only the window sees it. Behind a chat the page isn't in the window.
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
        var onTouch: ((_ isOnField: Bool) -> Void)?
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if let touch = touches.first, let view {
                onTouch?(view.witlyHasSearchField(at: touch.location(in: view)))
            }
            // So that it never takes a touch from anything else.
            state = .failed
        }
    }
}

extension UIView {
    /// By its place, as the field may not take touches yet while a page slides away.
    func witlyHasSearchField(at point: CGPoint) -> Bool {
        guard !isHidden, alpha > 0 else { return false }
        if self is UISearchTextField {
            return bounds.contains(point)
        }
        return subviews.contains { $0.witlyHasSearchField(at: $0.convert(point, from: self)) }
    }
}
