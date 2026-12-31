//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Keeps a finger from pulling a sheet of full height up over the status bar. On an iPhone SE with iOS 27.3 one slow pull that did stopped the
/// app for good: the sheet and the safe area of what is in it changed each other without end.
///
/// A pull reaches the sheet itself wherever nothing that scrolls takes it. `witlyTakesPulls` gives a finger something that scrolls, and that
/// can't help in two places: a navigation bar can't stand in a `ScrollView`, and a `UITextField` keeps a finger that was on it for about 0.15 s
/// before it moved. So this turns off the sheet's own pull as soon as such a finger goes up, until it lifts. Pulling down moves the sheet as
/// before. A low sheet can still be pulled up, until it has its full height.
///
/// There is a second way to the sheet: a scroll view that can't scroll hands the whole pull on to it (`handsOn`). One that can scroll, or that
/// bounces, only gives it as much as the sheet needs to its full height. So the pull of such a scroll view is turned off too.
///
/// The sheet's own pull also kept a button under the finger from being pressed. While it is off, `takesFinger` says when that has to happen
/// all the same, or a short pull at the grey handle would press it and bring the sheet down to half its height.
final class WitlySheetPull {
    /// Less than the 10 points after which iOS takes a finger for a pull.
    static let slack: CGFloat = 4
    /// From here on the sheet has surely followed the finger down.
    static let wayDown: CGFloat = 20
    /// How far below the status bar the top of a sheet of full height can be.
    static let gapAbove: CGFloat = 44
    
    private var start: CGFloat?
    private var hasPulledDown = false
    private weak var sheet: UIViewController?
    /// Where the finger went down.
    private weak var view: UIView?
    private var turnedOff: [UIGestureRecognizer] = []
    private var isSheetHeld = false
    
    /// Whether the finger has gone as far as a pull at the sheet, which is off. It is no tap any more. Never on text, where nothing gets pressed
    /// and the finger may be moving the cursor or a selection.
    private(set) var takesFinger = false
    
    func touched(_ view: UIView?, at y: CGFloat) {
        lifted()
        guard let view, let sheet = Self.sheet(around: view) else { return }
        self.sheet = sheet
        self.view = view
        start = y
    }
    
    func moved(to y: CGFloat) {
        guard let start, let sheet, let view else { return }
        if turnedOff.isEmpty {
            turnOff(at: y, from: start, view: view, sheet: sheet)
        }
        if isSheetHeld, y < start - WitlyFinger.slack, !Self.isOnText(view) {
            takesFinger = true
        }
    }
    
    private func turnOff(at y: CGFloat, from start: CGFloat, view: UIView, sheet: UIViewController) {
        if y > start + Self.wayDown {
            hasPulledDown = true
        }
        // One that comes back up would go on over the status bar.
        guard y < start - Self.slack || (hasPulledDown && y < start + WitlyFinger.slack) else { return }
        // All of it is asked anew each time. One long pull can bring a low sheet to its full height and go on, and what is in the sheet can
        // change under the finger, so that something scrolls or no longer does.
        guard Self.hasFullHeight(sheet) else { return }
        let isTaken = Self.isTakenByWhatScrolls(view)
        turnedOff = (Self.pullsHandedOn(from: view) + (isTaken ? [] : Self.pulls(at: sheet))).filter(\.isEnabled)
        turnedOff.forEach { $0.isEnabled = false }
        isSheetHeld = !isTaken && !turnedOff.isEmpty
    }
    
    /// Stops what else follows the finger, until it lifts: a SwiftUI button, whose gesture the sheet's own pull stops but another one doesn't.
    /// Not what scrolls or has text, and not what only watches from the window, such as `WitlyFingerMoveWatch`.
    func stop(_ gestures: [UIGestureRecognizer]) {
        let stopped = gestures.filter { $0.isEnabled && !($0.view is UIWindow || $0.view is UIScrollView || $0.view is UITextField) }
        stopped.forEach { $0.isEnabled = false }
        turnedOff += stopped
    }
    
    func lifted() {
        turnedOff.forEach { $0.isEnabled = true }
        turnedOff = []
        isSheetHeld = false
        takesFinger = false
        view = nil
        sheet = nil
        start = nil
        hasPulledDown = false
    }
    
    // MARK: - What the finger is on
    
    /// The page in the sheet that the view is in. Nil for a view that isn't in a sheet, also if one is over it.
    static func sheet(around view: UIView) -> UIViewController? {
        guard var page = sequence(first: view as UIResponder, next: \.next).first(where: { $0 is UIViewController }) as? UIViewController else {
            return sheet(beside: view)
        }
        while let parent = page.parent {
            page = parent
        }
        // Asked of a page that nobody presented, iOS would make a presentation for it.
        guard page.presentingViewController != nil, page.presentationController is UISheetPresentationController else { return nil }
        return page
    }
    
    /// For what iOS puts around the page and that belongs to no page, such as the grey handle.
    private static func sheet(beside view: UIView) -> UIViewController? {
        guard let root = view.window?.rootViewController else { return nil }
        return sequence(first: root, next: \.presentedViewController).first {
            guard $0 !== root, let presentation = $0.presentationController as? UISheetPresentationController else { return false }
            return presentation.containerView.map(view.isDescendant) ?? false
        }
    }
    
    static func hasFullHeight(_ sheet: UIViewController) -> Bool {
        guard let view = sheet.presentationController?.presentedView ?? sheet.view, let window = view.window else { return false }
        return view.convert(view.bounds, to: window).minY <= window.safeAreaInsets.top + gapAbove
    }
    
    /// Whether something around the view scrolls with a finger that goes up from it, also if all of it fits.
    static func isTakenByWhatScrolls(_ view: UIView) -> Bool {
        var inside: [UIView] = []
        for around in sequence(first: view, next: \.superview) {
            // A text field or a UIKit button keeps the finger once it has it.
            if let scrollView = around as? UIScrollView, scrolls(scrollView), inside.allSatisfy(scrollView.touchesShouldCancel) {
                return true
            }
            inside.append(around)
        }
        return false
    }
    
    /// Not on a button in a text field, such as the one that clears it.
    static func isOnText(_ view: UIView) -> Bool {
        let touched = sequence(first: view, next: \.superview).first { $0 is UIControl || $0 is UITextView }
        return touched is UITextField || touched is UITextView
    }
    
    /// iOS has them on the view around the page. What scrolls has one of its own, which stays.
    static func pulls(at sheet: UIViewController) -> [UIGestureRecognizer] {
        sequence(first: sheet.view as UIView, next: \.superview)
            .filter { !($0 is UIScrollView) && !($0 is UIWindow) }
            .flatMap { $0.gestureRecognizers ?? [] }
            .filter { $0 is UIPanGestureRecognizer }
    }
    
    /// Of the scroll views around the view that hand their pull on to the sheet.
    static func pullsHandedOn(from view: UIView) -> [UIGestureRecognizer] {
        sequence(first: view, next: \.superview)
            // While somebody types, a text field has a scroll view inside whose pull is on the field itself.
            .flatMap { $0 is UITextField ? scrollViews(in: $0) : [$0 as? UIScrollView].compactMap(\.self) }
            .filter(handsOn)
            .map(\.panGestureRecognizer)
    }
    
    /// iOS goes by the same. What scrolls sideways it leaves out, so that never moves the sheet.
    private static func handsOn(_ scrollView: UIScrollView) -> Bool {
        let insets = scrollView.adjustedContentInset
        let isHigher = scrollView.contentSize.height + insets.top + insets.bottom > scrollView.bounds.height
        let isWider = scrollView.contentSize.width + insets.left + insets.right > scrollView.bounds.width
        return scrollView.isScrollEnabled && !isHigher && !isWider && !scrollView.alwaysBounceHorizontal
            && !(scrollView.alwaysBounceVertical && scrollView.bouncesVertically)
    }
    
    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { [$0 as? UIScrollView].compactMap(\.self) + scrollViews(in: $0) }
    }
    
    private static func scrolls(_ scrollView: UIScrollView) -> Bool {
        let insets = scrollView.adjustedContentInset
        let room = scrollView.bounds.height - insets.top - insets.bottom
        return scrollView.isScrollEnabled && scrollView.canCancelContentTouches && scrollView.bouncesVertically
            && (scrollView.alwaysBounceVertical || scrollView.contentSize.height > room + 0.5)
    }
}

/// In the background of the whole app, for every sheet in its window, also Element's and iOS's own. Only on an iPhone as small as the SE, as
/// no larger one was seen to stop.
struct WitlySheetPullWatch: UIViewRepresentable {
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
            guard WitlyDialogButtons.isOnSmallPhone else { return }
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            window?.addGestureRecognizer(recognizer)
        }
    }
    
    /// Sees every touch, like the one of `WitlyFingerMoveWatch`. It recognizes only what the sheet's own pull would have, so that this cancels
    /// the touch for a UIKit button in the same way, such as the grey handle.
    final class Recognizer: UIGestureRecognizer {
        private let pull = WitlySheetPull()
        /// The first one. Others don't count while it is down.
        private var touch: UITouch?
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard touch == nil, let first = touches.first else { return }
            touch = first
            pull.touched(first.view, at: first.location(in: nil).y)
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            pull.moved(to: touch.location(in: nil).y)
            if state == .possible, pull.takesFinger {
                pull.stop(touch.gestureRecognizers ?? [])
                cancelsTouchesInView = true
                state = .began
            } else if state == .began || state == .changed {
                state = .changed
            }
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            end(touches, as: .ended)
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            end(touches, as: .cancelled)
        }
        
        override func reset() {
            super.reset()
            cancelsTouchesInView = false
            lift()
        }
        
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        /// Asked once it has recognized. What scrolls goes on, such as a form that got the finger before the text field in it did.
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            !(preventedGestureRecognizer.view is UIScrollView)
        }
        
        private func end(_ touches: Set<UITouch>, as end: State) {
            guard let touch, touches.contains(touch) else { return }
            lift()
            state = state == .possible ? .failed : end
        }
        
        private func lift() {
            touch = nil
            pull.lifted()
        }
    }
}
