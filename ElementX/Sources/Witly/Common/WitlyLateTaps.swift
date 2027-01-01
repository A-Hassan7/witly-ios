//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// How long a place takes no tap once something has come there, or has gone from it. All of these times are here.
enum WitlyRestTime {
    /// One of our small questions: once it opens, and once it was answered.
    nonisolated static let question: Duration = .milliseconds(700)
    /// The Make sheet, once it opens: a tap above it would close it again.
    nonisolated static let makeSheet: Duration = .milliseconds(700)
    /// Where a notice with "Undo" stood.
    nonisolated static let undo: Duration = .seconds(1)
    /// Send and the buttons beside it, where "Stop making" was. They wait by themselves (`WitlyTapRest`), as VoiceOver has to wait there too.
    nonisolated static let send: Duration = .seconds(1)
    /// As long as a place can rest in all, whatever is tapped meanwhile. Send has the same.
    nonisolated static let most: Duration = .seconds(3)
    /// Not a rest: how long a stop is kept once it is over. The app can hear only then of a tap that was made in time, if it was busy. Nothing is
    /// stopped for longer, as what counts is when the finger went down.
    nonisolated static let delivery: Duration = .seconds(1)
}

/// Stops late taps at a place: those that were meant for what stood there a moment ago, or that come before anybody can have read what is there
/// now. Each one starts the time again, but after three seconds every tap counts, or somebody who can't help tapping again too soon would be
/// locked out. A scroll goes through from its first move, and so does a pull at a sheet.
///
/// Only a finger is stopped. VoiceOver, Switch Control and a keyboard press what they want, and Voice Control too where it needs no finger.
/// Nothing looks different meanwhile. A menu of iOS can still open from a late tap, and a context menu from a late
/// long press, but neither chooses anything in it.
///
/// It listens on the windows and lies over nothing. It goes by the clock, so after its time everything counts, whatever happens.
final class WitlyLateTaps {
    static let shared = WitlyLateTaps()
    
    private struct Stop {
        let id = UUID()
        /// In the window. Nil for all of it.
        let place: CGRect?
        let time: Duration
        /// It is over then at the latest.
        let limit: ContinuousClock.Instant
        var end: ContinuousClock.Instant
        /// When the app first saw that it is over. While the app is busy it sees nothing, and hears of no tap either.
        var isOverSince: ContinuousClock.Instant?
    }
    
    private let windows: () -> [UIWindow]
    private var stops: [Stop] = []
    private var recognizers: [Recognizer] = []
    private var cleaning: Task<Void, Never>?
    
    /// - Parameter windows: where a tap can come from. All of the app's, as a notice and the page below it are in two.
    init(windows: @escaping () -> [UIWindow] = { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows) }) {
        self.windows = windows
    }
    
    /// From now on. A finger that is already down isn't stopped.
    func stop(at place: CGRect? = nil, for time: Duration, now: ContinuousClock.Instant = .now) {
        // Three times as long where a UI test needs a long time.
        stops.append(.init(place: place, time: time, limit: now + max(WitlyRestTime.most, time * 3), end: now + time))
        listen()
        clean()
    }
    
    /// - Parameter start: when the finger went down.
    func stopsTap(at point: CGPoint, begunAt start: ContinuousClock.Instant = .now) -> Bool {
        !idsOfStops(at: point, begunAt: start).isEmpty
    }
    
    /// It was one, and not a scroll. So what has stopped it starts again, from when the finger went down: one that was held for long adds nothing.
    /// It never goes on beyond its limit.
    func tapWasStopped(at point: CGPoint, begunAt start: ContinuousClock.Instant) {
        let ids = idsOfStops(at: point, begunAt: start)
        for index in stops.indices where ids.contains(stops[index].id) {
            stops[index].end = min(max(stops[index].end, start + stops[index].time), stops[index].limit)
            stops[index].isOverSince = nil
        }
    }
    
    /// Forgets the stops that are over, each a second after this was first asked about it.
    func forgetOld(now: ContinuousClock.Instant = .now) {
        for index in stops.indices {
            stops[index].isOverSince = now < stops[index].end ? nil : stops[index].isOverSince ?? now
        }
        stops.removeAll { $0.isOverSince.map { now - $0 >= WitlyRestTime.delivery } == true }
    }
    
    // MARK: - Private
    
    private func idsOfStops(at point: CGPoint, begunAt start: ContinuousClock.Instant) -> Set<UUID> {
        Set(stops.filter { start < $0.end && $0.place?.contains(point) != false }.map(\.id))
    }
    
    private func listen() {
        for window in windows() where !recognizers.contains(where: { $0.view === window }) {
            let recognizer = Recognizer(taps: self)
            window.addGestureRecognizer(recognizer)
            recognizers.append(recognizer)
        }
    }
    
    /// Takes itself off the windows. If that is late, it stops nothing all the same.
    private func clean() {
        cleaning?.cancel()
        cleaning = Task { [weak self] in
            while let self, !Task.isCancelled {
                // What a finger began goes on until it lifts, and can start the time again.
                if !recognizers.contains(where: \.hasFinger) {
                    forgetOld()
                }
                guard !stops.isEmpty else {
                    for recognizer in recognizers {
                        recognizer.view?.removeGestureRecognizer(recognizer)
                    }
                    recognizers = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    
    /// Takes the finger as soon as it goes down, as a scroll does when it starts: whatever else could come of it is over then. Only a scroll isn't.
    final class Recognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
        private struct Press {
            let start: ContinuousClock.Instant
            let point: CGPoint
            var hasMoved = false
        }
        
        private weak var taps: WitlyLateTaps?
        private var presses: [ObjectIdentifier: Press] = [:]
        
        var hasFinger: Bool {
            !presses.isEmpty
        }
        
        init(taps: WitlyLateTaps) {
            self.taps = taps
            super.init(target: nil, action: nil)
            delegate = self
            // A button of UIKit's hears that it isn't pressed.
            cancelsTouchesInView = true
        }
        
        /// It doesn't even see any other finger, so it can't hold one up while it is on the window for longer than it stops taps.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            taps?.stopsTap(at: touch.location(in: nil), begunAt: WitlyFinger.start(of: touch)) == true
        }
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                let press = Press(start: WitlyFinger.start(of: touch), point: touch.location(in: nil))
                // These two can tap with a made-up finger.
                guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning,
                      taps?.stopsTap(at: press.point, begunAt: press.start) == true else {
                    ignore(touch, for: event)
                    continue
                }
                presses[ObjectIdentifier(touch)] = press
            }
            if hasFinger, state == .possible {
                state = .began
            }
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            touches.forEach(move)
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                // While the app is busy, the last part of its way can come only now.
                move(touch)
                if let press = presses.removeValue(forKey: ObjectIdentifier(touch)), !press.hasMoved {
                    taps?.tapWasStopped(at: press.point, begunAt: press.start)
                }
            }
            finish()
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                presses[ObjectIdentifier(touch)] = nil
            }
            finish()
        }
        
        override func reset() {
            super.reset()
            presses = [:]
        }
        
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool {
            !isScroll(other)
        }
        
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
            false
        }
        
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            isScroll(other)
        }
        
        /// Or a pull at a sheet, or the swipe back.
        private func isScroll(_ other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
        
        private func move(_ touch: UITouch) {
            guard let press = presses[ObjectIdentifier(touch)] else { return }
            let point = touch.location(in: nil)
            if max(abs(point.x - press.point.x), abs(point.y - press.point.y)) > WitlyFinger.slack {
                presses[ObjectIdentifier(touch)]?.hasMoved = true
            }
        }
        
        private func finish() {
            // Another finger can still be down.
            guard presses.isEmpty, state == .began || state == .changed else { return }
            state = .ended
        }
    }
}

extension View {
    /// For a list whose rows can be answered. Once one goes, those below move up under the finger, and the second of two taps would be for the
    /// next one. So for a moment the list takes no tap (`WitlyLateTaps`). It goes around the list, not on what scrolls.
    /// - Parameter isPaused: while something lies over the list that was opened on purpose.
    func witlyRestsWhenRowsGo(_ ids: [String], isPaused: Bool = false) -> some View {
        modifier(WitlyRestWhenRowsGo(ids: ids, isPaused: isPaused))
    }
}

extension View {
    /// For a page with an alert whose answer changes the rows below it. They can go later than the alert, and until then the second of two taps
    /// would open the one that lies under its button.
    func witlyRestsOnceClosed(_ isPresented: Bool) -> some View {
        onChange(of: isPresented) { _, isPresented in
            if !isPresented {
                WitlyLateTaps.shared.stop(for: WitlyRestTime.question)
            }
        }
    }
}

private struct WitlyRestWhenRowsGo: ViewModifier {
    let ids: [String]
    let isPaused: Bool
    
    /// In the window.
    @State private var frame = CGRect.zero
    /// Not below another page.
    @State private var isInFront = false
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .onChange(of: ids) { old, new in
                if isInFront, !isPaused, !Set(old).isSubset(of: new) {
                    WitlyLateTaps.shared.stop(at: frame, for: WitlyRestTime.question)
                }
            }
            .onAppear { isInFront = true }
            .onDisappear { isInFront = false }
    }
}
