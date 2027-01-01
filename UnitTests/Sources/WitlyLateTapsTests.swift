//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Which taps are stopped, where and for how long. Each time is in milliseconds. What a finger really does is in `WitlyLateTapsUITests`.
@MainActor
struct WitlyLateTapsTests {
    private let taps = WitlyLateTaps { [] }
    private let now = ContinuousClock.now
    private let point = CGPoint(x: 100, y: 400)
    
    @Test("A tap that begins within the time is stopped",
          arguments: [(-1, true), (0, true), (500, true), (650, true), (699, true), (700, false), (5000, false)] as [(Int, Bool)])
    func time(_ time: Int, isStopped: Bool) {
        #expect(!taps.stopsTap(at: point, begunAt: now))
        taps.stop(for: WitlyRestTime.question, now: now)
        #expect(taps.stopsTap(at: point, begunAt: moment(time)) == isStopped)
    }
    
    @Test("Only at its place, and without one everywhere")
    func place() {
        taps.stop(at: .init(x: 50, y: 380, width: 200, height: 50), for: .seconds(1), now: now)
        #expect(taps.stopsTap(at: point, begunAt: now))
        #expect(!taps.stopsTap(at: .init(x: 100, y: 300), begunAt: now))
        taps.stop(for: .milliseconds(300), now: now)
        #expect(taps.stopsTap(at: .init(x: 100, y: 300), begunAt: now))
        #expect(!taps.stopsTap(at: .init(x: 100, y: 300), begunAt: moment(300)))
    }
    
    @Test("Each tap that is stopped starts the time again, from when the finger went down")
    func startsAgain() {
        taps.stop(for: WitlyRestTime.question, now: now)
        for time in [500, 1100, 1799] {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
        #expect(taps.stopsTap(at: point, begunAt: moment(2498)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(2499)))
    }
    
    @Test("After three seconds every tap counts, whatever was tapped meanwhile", arguments: [WitlyRestTime.question, WitlyRestTime.undo])
    func limit(time: Duration) {
        taps.stop(for: time, now: now)
        for time in stride(from: 600, to: 3000, by: 600) {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
        #expect(taps.stopsTap(at: point, begunAt: moment(2999)))
        // One that began before doesn't put it off either, however late it is told.
        taps.tapWasStopped(at: point, begunAt: moment(2999))
        #expect(!taps.stopsTap(at: point, begunAt: moment(3000)))
        
        // What comes next, such as another question, has a time of its own.
        taps.stop(for: time, now: moment(3000))
        #expect(taps.stopsTap(at: point, begunAt: moment(3600)))
    }
    
    @Test("Two places each keep their own time")
    func twoPlaces() {
        let other = CGPoint(x: 100, y: 100)
        taps.stop(at: .init(x: 0, y: 380, width: 200, height: 50), for: WitlyRestTime.undo, now: now)
        taps.stop(at: .init(x: 0, y: 80, width: 200, height: 50), for: WitlyRestTime.question, now: now)
        taps.tapWasStopped(at: point, begunAt: moment(900))
        #expect(taps.stopsTap(at: point, begunAt: moment(1899)))
        #expect(!taps.stopsTap(at: other, begunAt: moment(700)))
    }
    
    /// While the app is busy, the end can pass before it hears of the tap.
    @Test("A tap made in time is stopped also if the app hears of it only after the end, and a later one counts")
    func heardLate() {
        taps.stop(for: WitlyRestTime.question, now: now)
        taps.forgetOld(now: moment(900))
        #expect(taps.stopsTap(at: point, begunAt: moment(650)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(700)))
        // It starts the time again, from when it was made.
        taps.tapWasStopped(at: point, begunAt: moment(650))
        #expect(taps.stopsTap(at: point, begunAt: moment(1349)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(1350)))
        
        // However long the app was busy. Then it is forgotten.
        taps.forgetOld(now: moment(9000))
        taps.forgetOld(now: moment(9999))
        #expect(taps.stopsTap(at: point, begunAt: moment(1349)))
        taps.forgetOld(now: moment(10000))
        #expect(!taps.stopsTap(at: point, begunAt: moment(1349)))
    }
    
    @Test("The gesture takes only a finger that went down in time. Any other one it doesn't even see, also while it is still on the window")
    func onlyInTime() {
        let recognizer = WitlyLateTaps.Recognizer(taps: taps)
        let start = ProcessInfo.processInfo.systemUptime
        taps.stop(for: WitlyRestTime.question, now: ContinuousClock.now - .seconds(0.8))
        #expect(recognizer.gestureRecognizer(recognizer, shouldReceive: Finger(at: point, time: start - 0.5)))
        #expect(!recognizer.gestureRecognizer(recognizer, shouldReceive: Finger(at: point, time: start)))
    }
    
    @Test("A scroll goes on, and nothing else")
    func whatGoesOn() {
        let recognizer = WitlyLateTaps.Recognizer(taps: taps)
        for other in [UIPanGestureRecognizer(), UIScreenEdgePanGestureRecognizer(), UIScrollView().panGestureRecognizer] {
            #expect(!recognizer.canPrevent(other))
            #expect(recognizer.gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: other))
        }
        for other in [UITapGestureRecognizer(), UILongPressGestureRecognizer()] {
            #expect(recognizer.canPrevent(other))
            #expect(!recognizer.gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: other))
        }
    }
    
    @Test("It listens only for its time, and once on each window")
    func listens() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let taps = WitlyLateTaps { [window] }
        func count() -> Int {
            window.gestureRecognizers?.count { $0 is WitlyLateTaps.Recognizer } ?? 0
        }
        taps.stop(for: .milliseconds(200))
        taps.stop(for: .milliseconds(50))
        let first = count()
        #expect(first == 1)
        for _ in 0..<300 where count() > 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        let last = count()
        #expect(last == 0)
    }
    
    private final class Finger: UITouch {
        private let point: CGPoint
        private let time: TimeInterval
        
        init(at point: CGPoint, time: TimeInterval) {
            self.point = point
            self.time = time
            super.init()
        }
        
        override var timestamp: TimeInterval {
            time
        }
        
        override func location(in view: UIView?) -> CGPoint {
            point
        }
    }
    
    private func moment(_ time: Int) -> ContinuousClock.Instant {
        now + .milliseconds(time)
    }
}
