//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Keeps the second of two quick taps on a button of an alert from the page. While an alert goes, iOS lets a finger through to what lies
/// below it: two taps on "Block" blocked the person and opened "Pinned messages".
final class WitlyTapsAfterAlert {
    /// After the finger lifts. As long as the alert takes to go, and a little more.
    static let stay: Duration = .milliseconds(500)
    
    private var stop: WitlyTapStopView?
    private var time: Task<Void, Never>?
    
    /// Right below the alert, so its own buttons still work, and so does an alert or a sheet that comes next.
    func touched(_ view: UIView?) {
        guard let view, let window = view.window, Self.isInAlert(view),
              let alert = sequence(first: view, next: \.superview).first(where: { $0.superview === window }),
              window.rootViewController?.viewIfLoaded?.isDescendant(of: alert) != true else { return }
        remove()
        let stop = WitlyTapStopView(frame: window.bounds)
        stop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        stop.accessibilityElementsHidden = true
        window.insertSubview(stop, belowSubview: alert)
        self.stop = stop
    }
    
    func lifted() {
        guard stop != nil else { return }
        time?.cancel()
        time = Task { [weak self] in
            try? await Task.sleep(for: Self.stay)
            if !Task.isCancelled {
                self?.remove()
            }
        }
    }
    
    private func remove() {
        time?.cancel()
        time = nil
        stop?.removeFromSuperview()
        stop = nil
    }
    
    private static func isInAlert(_ view: UIView) -> Bool {
        sequence(first: view as UIResponder, next: \.next).contains { $0 is UIAlertController }
    }
}

/// In the background of the whole app, for every alert in its window, also Element's.
struct WitlyTapsAfterAlertWatch: UIViewRepresentable {
    func makeUIView(context: Context) -> WindowView {
        WindowView()
    }
    
    func updateUIView(_ view: WindowView, context: Context) { }
    
    final class WindowView: UIView {
        private let recognizer = Recognizer(target: nil, action: nil)
        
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
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            window?.addGestureRecognizer(recognizer)
        }
    }
    
    /// Sees every touch, like the one of `WitlyFingerMoveWatch`, and takes none from anything else.
    final class Recognizer: UIGestureRecognizer {
        private let taps = WitlyTapsAfterAlert()
        /// The first one. Others don't count while it is down.
        private var touch: UITouch?
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard touch == nil, let first = touches.first else { return }
            touch = first
            taps.touched(first.view)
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
            taps.lifted()
        }
    }
}
