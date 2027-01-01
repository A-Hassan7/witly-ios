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
        /// The pill about what is being made.
        var hasMaking = false
        /// The line that WhatsApp waits for the phone.
        var isWaitingForPhone = false
        /// The line that chats are being brought in, in the same place. Never both.
        var isImporting = false
    }
    
    private(set) var content = Content()
    /// How far the list is scrolled, for `WitlyInboxBar`. Only as far as its shape can change, so that nothing is drawn again further down.
    private(set) var scrolled: CGFloat = 0
    /// Whether chats can be under the bar. The list can come to rest a fraction of a point below its top.
    var isScrolled: Bool {
        Self.isScrolled(scrolled)
    }
    
    static func isScrolled(_ distance: CGFloat) -> Bool {
        distance > 0.5
    }
    
    @ObservationIgnored weak var scrollView: UIScrollView?
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored var titleHeight: CGFloat = 0
    /// Of the top, with what is around it. `WitlyInboxBar` follows it too.
    private(set) var height: CGFloat = 0
    @ObservationIgnored var isTouched = false {
        didSet {
            if isTouched != oldValue {
                wait()
            }
        }
    }
    
    /// Whether the list is on the screen, and not behind an open chat.
    @ObservationIgnored var isShown = true {
        didSet {
            if isShown != oldValue {
                wait()
            }
        }
    }
    
    /// Where the list was before a change that must not move the chats.
    private struct Kept {
        let offset: CGFloat
        let height: CGFloat
        let time = ContinuousClock.now
    }
    
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var wanted: Content?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var kept: Kept?
    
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
        let new = min(Self.furthestScrolled, max(0, offset ?? 0))
        if new != scrolled {
            scrolled = new
        }
        if waiting != nil {
            wait()
        }
    }
    
    /// SwiftUI has laid out the top again.
    func heightChanged(to new: CGFloat) {
        if new != height {
            height = new
        }
        guard let kept, let scrollView, new != kept.height else { return }
        self.kept = nil
        // Not for what changes later, such as the text size.
        guard kept.time.duration(to: .now) < .milliseconds(500) else { return }
        // From where it was, in case that SwiftUI has moved the list too.
        scrollView.setContentOffset(.init(x: scrollView.contentOffset.x, y: kept.offset + new - kept.height), animated: false)
    }
    
    /// Back to the big title.
    func goToTop(isAnimated: Bool) {
        guard let scrollView else { return }
        scrollView.setContentOffset(.init(x: scrollView.contentOffset.x, y: -scrollView.adjustedContentInset.top), animated: isAnimated && !reduceMotion)
    }
    
    // MARK: - Private
    
    private static let furthestScrolled: CGFloat = 600
    
    private var offset: CGFloat? {
        scrollView.map { $0.contentOffset.y + $0.adjustedContentInset.top }
    }
    
    private var isResting: Bool {
        guard !isTouched else { return false }
        return scrollView.map { !$0.isTracking && !$0.isDragging && !$0.isDecelerating } ?? true
    }
    
    private func wait() {
        waiting?.cancel()
        waiting = nil
        guard let wanted, wanted != content else { return }
        guard isShown else {
            // At the top it is there when the user comes back. Further down it waits for them: only a list on the screen is laid
            // out at once, and the chats can't be kept in their place before that.
            if !keepsChatsInView {
                kept = nil
                content = wanted
            }
            return
        }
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
        if let scrollView, keepsChatsInView {
            kept = .init(offset: scrollView.contentOffset.y, height: height)
            content = wanted
        } else {
            kept = nil
            withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { content = wanted }
        }
    }
    
    /// Not at the top. If a line goes and less than that is scrolled, the chats have to follow it: a list can't end below its top.
    private var keepsChatsInView: Bool {
        guard let offset else { return false }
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
            .background { WitlyFingerWatch(onShown: { pace.isShown = $0 }, onChange: { pace.isTouched = $0 }) }
            .onChange(of: wanted, initial: true) { pace.want(wanted) }
            .onChange(of: reduceMotion, initial: true) { pace.reduceMotion = reduceMotion }
    }
}

/// Tells whether a finger is anywhere on the screen, and takes no touch from anything. Also whether the view is on the screen itself.
struct WitlyFingerWatch: UIViewRepresentable {
    let onShown: (_ isShown: Bool) -> Void
    let onChange: (_ isTouched: Bool) -> Void
    
    func makeUIView(context: Context) -> WindowView {
        let view = WindowView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ view: WindowView, context: Context) {
        view.onShown = onShown
        view.recognizer.onChange = onChange
    }
    
    static func dismantleUIView(_ view: WindowView, coordinator: ()) {
        view.recognizer.view?.removeGestureRecognizer(view.recognizer)
    }
    
    final class WindowView: UIView {
        let recognizer = Recognizer(target: nil, action: nil)
        var onShown: ((_ isShown: Bool) -> Void)?
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            recognizer.view?.removeGestureRecognizer(recognizer)
            // What was on the old window doesn't end here.
            recognizer.forget()
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            window?.addGestureRecognizer(recognizer)
            onShown?(window != nil)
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
