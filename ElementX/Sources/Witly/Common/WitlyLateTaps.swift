//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Stops taps at a place for a time, and lets every scroll through. For a tap that was meant for what stood there a moment ago. A tap that is
/// stopped starts the time again. Only a finger is stopped: VoiceOver, Voice Control, Switch Control and a keyboard press what they want.
///
/// It listens on the windows and lies over nothing. By the clock, so that it lets everything through after its time whatever happens.
final class WitlyLateTaps {
    /// How the trial stops a tap. Only one of them stays.
    enum Way: String {
        /// Takes the finger as soon as it goes down, as a scroll does when it starts.
        case atOnce
        /// Takes the finger when it lifts without having moved. All the others but a scroll wait for that.
        case onLift
    }
    
    static let shared = WitlyLateTaps()
    /// As for `WitlyFinger`.
    static let slack: CGFloat = 10
    
    var way = Way.atOnce
    /// For the trial: how many taps were stopped, and how many scrolls went through.
    private(set) var counts = (taps: 0, scrolls: 0)
    
    private struct Stop {
        let id = UUID()
        /// In the window. Nil for all of it.
        let place: CGRect?
        let time: Duration
        var end: ContinuousClock.Instant
    }
    
    private var stops: [Stop] = []
    private var recognizers: [Recognizer] = []
    private var cleaning: Task<Void, Never>?
    
    /// How many windows it still listens on.
    var windowCount: Int {
        recognizers.filter { $0.view != nil }.count
    }
    
    func stop(at place: CGRect? = nil, for time: Duration, in scene: UIWindowScene?, now: ContinuousClock.Instant = .now) {
        stops.append(.init(place: place, time: time, end: now + time))
        listen(in: scene)
        clean()
    }
    
    /// - Parameter start: when the finger went down.
    /// - Returns: what stops it. Empty if nothing does.
    private func findStops(at point: CGPoint, begunAt start: ContinuousClock.Instant) -> Set<UUID> {
        Set(stops.filter { start < $0.end && $0.place?.contains(point) != false }.map(\.id))
    }
    
    private func stoppedTap(by ids: Set<UUID>, begunAt start: ContinuousClock.Instant) {
        counts.taps += 1
        for index in stops.indices where ids.contains(stops[index].id) {
            stops[index].end = max(stops[index].end, start + stops[index].time)
        }
    }
    
    private func letScrollThrough() {
        counts.scrolls += 1
    }
    
    private func listen(in scene: UIWindowScene?) {
        for window in scene?.windows ?? [] where !recognizers.contains(where: { $0.view === window }) {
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
                let now = ContinuousClock.now
                if !recognizers.contains(where: \.hasFinger) {
                    stops.removeAll { $0.end <= now }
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
    
    final class Recognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
        private struct Press {
            let start: ContinuousClock.Instant
            let point: CGPoint
            let stops: Set<UUID>
            var hasMoved = false
        }
        
        private weak var taps: WitlyLateTaps?
        private var presses: [ObjectIdentifier: Press] = [:]
        private var hasStopped = false
        
        var hasFinger: Bool {
            !presses.isEmpty
        }
        
        init(taps: WitlyLateTaps) {
            self.taps = taps
            super.init(target: nil, action: nil)
            delegate = self
            // What is pressed hears that it isn't.
            cancelsTouchesInView = true
            delaysTouchesBegan = false
        }
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                let start = WitlyFinger.start(of: touch)
                let point = touch.location(in: nil)
                let stops = taps?.findStops(at: point, begunAt: start) ?? []
                guard !stops.isEmpty, !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning else {
                    ignore(touch, for: event)
                    continue
                }
                presses[ObjectIdentifier(touch)] = .init(start: start, point: point, stops: stops)
            }
            if taps?.way == .atOnce, hasFinger, state == .possible {
                state = .began
            }
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                move(touch)
            }
            if taps?.way == .onLift, presses.values.contains(where: \.hasMoved) {
                state = .failed
            }
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                move(touch)
                guard let press = presses.removeValue(forKey: ObjectIdentifier(touch)), !press.hasMoved else { continue }
                taps?.stoppedTap(by: press.stops, begunAt: press.start)
                hasStopped = true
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
            hasStopped = false
        }
        
        /// A scroll, a pull at a sheet and the swipe back go on. Nothing else starts while it has the finger.
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool {
            !isScroll(other)
        }
        
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
            false
        }
        
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            isScroll(other)
        }
        
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            taps?.way == .onLift && !isScroll(other)
        }
        
        private func isScroll(_ other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
        
        private func move(_ touch: UITouch) {
            guard let press = presses[ObjectIdentifier(touch)], !press.hasMoved else { return }
            let point = touch.location(in: nil)
            guard max(abs(point.x - press.point.x), abs(point.y - press.point.y)) > WitlyLateTaps.slack else { return }
            presses[ObjectIdentifier(touch)]?.hasMoved = true
            taps?.letScrollThrough()
        }
        
        private func finish() {
            guard presses.isEmpty else { return }
            switch state {
            case .began, .changed: state = .ended
            case .possible: state = hasStopped ? .ended : .failed
            default: break
            }
        }
    }
}
