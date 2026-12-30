//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Decides when the top of the list may change. A line that comes or goes under the title moves the chats, and a finger could then
/// open the wrong one. So it waits until no finger is on the screen and the list rests.
///
/// If the list is scrolled down, the chats in view stay where they are. At the top they slide.
@Observable final class WitlyInboxTopPace {
    struct Content: Equatable {
        var waiting: WitlyWaitingRequests?
        /// "No signal" needs a place too.
        var isOffline = false
    }
    
    private(set) var content = Content()
    
    @ObservationIgnored weak var scrollView: UIScrollView?
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored var titleHeight: CGFloat = 0
    /// Of the top, with what is around it.
    @ObservationIgnored private(set) var height: CGFloat = 0
    @ObservationIgnored var isTouched = false {
        didSet {
            if isTouched != oldValue {
                wait()
            }
        }
    }
    
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var wanted: Content?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    /// Where the list was before a change that must not move the chats.
    @ObservationIgnored private var kept: (offset: CGFloat, height: CGFloat, time: ContinuousClock.Instant)?
    
    /// - Parameter pause: how long nothing may have moved.
    init(pause: Duration = .milliseconds(200)) {
        self.pause = pause
    }
    
    deinit {
        waiting?.cancel()
    }
    
    func want(_ new: Content) {
        let isFirst = wanted == nil
        wanted = new
        if isFirst {
            content = new
        } else {
            wait()
        }
    }
    
    /// The list moved, by a finger or by itself.
    func listMoved() {
        if waiting != nil {
            wait()
        }
    }
    
    /// SwiftUI has laid out the top again.
    func heightChanged(to new: CGFloat) {
        height = new
        guard let kept, let scrollView, new != kept.height else { return }
        self.kept = nil
        // Not for what changes later, such as the text size.
        guard kept.time.duration(to: .now) < .milliseconds(500) else { return }
        // From where it was, in case that SwiftUI has moved the list too.
        scrollView.setContentOffset(.init(x: scrollView.contentOffset.x, y: kept.offset + new - kept.height), animated: false)
    }
    
    // MARK: - Private
    
    private var isResting: Bool {
        guard !isTouched else { return false }
        return scrollView.map { !$0.isTracking && !$0.isDragging && !$0.isDecelerating } ?? true
    }
    
    private func wait() {
        waiting?.cancel()
        waiting = nil
        guard wanted != content else { return }
        waiting = Task { [weak self, pause] in
            while !Task.isCancelled {
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled, let self else { return }
                if isResting {
                    waiting = nil
                    show()
                    return
                }
            }
        }
    }
    
    private func show() {
        guard let wanted else { return }
        if let scrollView, staysInView(offset: scrollView.contentOffset.y + scrollView.adjustedContentInset.top) {
            kept = (scrollView.contentOffset.y, height, .now)
            content = wanted
        } else {
            kept = nil
            withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { content = wanted }
        }
    }
    
    /// Not at the top. If a line goes and less than that is scrolled, the chats have to follow it: a list can't end below its top.
    private func staysInView(offset: CGFloat) -> Bool {
        let line = height - titleHeight - WitlyInboxTop.paddingTop - WitlyInboxTop.paddingBottom
        return offset > 0.5 && offset >= line
    }
}

/// Tells the pace what to show, and what it has to wait for.
struct WitlyInboxTopPacing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let pace: WitlyInboxTopPace
    let wanted: WitlyInboxTopPace.Content
    
    func body(content: Content) -> some View {
        content
            .background { WitlyFingerWatch { pace.isTouched = $0 } }
            .onChange(of: wanted, initial: true) { pace.want(wanted) }
            .onChange(of: reduceMotion, initial: true) { pace.reduceMotion = reduceMotion }
    }
}

/// Tells whether a finger is anywhere on the screen, and takes no touch from anything.
struct WitlyFingerWatch: UIViewRepresentable {
    let onChange: (_ isTouched: Bool) -> Void
    
    func makeUIView(context: Context) -> WindowView {
        let view = WindowView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ view: WindowView, context: Context) {
        view.recognizer.onChange = onChange
    }
    
    static func dismantleUIView(_ view: WindowView, coordinator: ()) {
        view.recognizer.view?.removeGestureRecognizer(view.recognizer)
    }
    
    final class WindowView: UIView {
        let recognizer = Recognizer(target: nil, action: nil)
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            // What was on the old window doesn't end here.
            recognizer.forget()
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            window?.addGestureRecognizer(recognizer)
        }
    }
    
    /// Never recognizes anything, so it only watches until the last finger is gone.
    final class Recognizer: UIGestureRecognizer {
        var onChange: ((_ isTouched: Bool) -> Void)?
        private var fingers: Set<ObjectIdentifier> = [] {
            didSet {
                if fingers.isEmpty != oldValue.isEmpty {
                    onChange?(!fingers.isEmpty)
                }
            }
        }
        
        func forget() {
            fingers = []
        }
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            fingers.formUnion(touches.map { ObjectIdentifier($0) })
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            lifted(touches)
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            lifted(touches)
        }
        
        override func reset() {
            super.reset()
            forget()
        }
        
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
        
        private func lifted(_ touches: Set<UITouch>) {
            fingers.subtract(touches.map { ObjectIdentifier($0) })
            if fingers.isEmpty {
                state = .failed
            }
        }
    }
}
