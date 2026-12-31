//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing
import UIKit

/// Whether a press counts, or the finger scrolled.
struct WitlyFingerTests {
    private let finger = WitlyFinger()
    private let now = ContinuousClock.now
    
    @Test("A finger that moved up or down more than 10 points scrolls",
          arguments: [(0, false), (10, false), (-10, false), (11, true), (-11, true), (150, true)] as [(CGFloat, Bool)])
    func moved(by distance: CGFloat, isScrolling: Bool) {
        finger.touched(at: 400)
        finger.moved(to: 400 + distance)
        #expect(finger.isScrolling(at: now) == isScrolling)
        finger.lifted(at: now)
        #expect(finger.isScrolling(at: now) == isScrolling)
    }
    
    @Test("Many small steps count together")
    func movedSlowly() {
        finger.touched(at: 400)
        for y in stride(from: 399, through: 380, by: -1) {
            finger.moved(to: CGFloat(y))
        }
        #expect(finger.isScrolling(at: now))
    }
    
    @Test("A finger that came back has still scrolled")
    func cameBack() {
        finger.touched(at: 400)
        finger.moved(to: 370)
        finger.moved(to: 400)
        finger.lifted(at: now)
        #expect(finger.isScrolling(at: now))
    }
    
    @Test("However long the finger is down, and until 0.3 seconds after it has lifted")
    func timeAfterLifting() {
        finger.touched(at: 400)
        finger.moved(to: 340)
        #expect(finger.isScrolling(at: now + .seconds(60)))
        finger.lifted(at: now)
        #expect(finger.isScrolling(at: now + .milliseconds(299)))
        #expect(!finger.isScrolling(at: now + .milliseconds(300)))
    }
    
    @Test("A new touch starts again, also right after a scroll")
    func newTouch() {
        finger.touched(at: 400)
        finger.moved(to: 340)
        finger.lifted(at: now)
        finger.touched(at: 340)
        #expect(!finger.isScrolling(at: now))
        finger.moved(to: 345)
        finger.lifted(at: now + .milliseconds(50))
        #expect(!finger.isScrolling(at: now + .milliseconds(50)))
    }
    
    @Test("A button does nothing when a finger has scrolled, and presses again with the next touch")
    func pressing() {
        var count = 0
        let press = finger.pressing { count += 1 }
        press()
        #expect(count == 1)
        finger.touched(at: 400)
        finger.moved(to: 340)
        press()
        finger.lifted()
        press()
        #expect(count == 1)
        finger.touched(at: 340)
        finger.lifted()
        press()
        #expect(count == 2)
    }
    
    @Test("A finger that rests holds a button once, and the press when it lifts does nothing")
    func holding() {
        var count = 0
        let press = finger.pressing { count += 1 }
        finger.touched(at: 400)
        finger.moved(to: 405)
        #expect(!finger.isHolding())
        #expect(finger.holds())
        #expect(!finger.holds())
        finger.lifted()
        press()
        #expect(count == 0)
        finger.touched(at: 400)
        finger.lifted()
        press()
        #expect(count == 1)
    }
    
    @Test("A finger that scrolls holds nothing, and neither does a press without a finger")
    func holdingNothing() {
        #expect(!finger.holds())
        finger.touched(at: 400)
        finger.moved(to: 380)
        #expect(!finger.holds())
        finger.lifted()
        #expect(!finger.holds())
        #expect(!finger.isHolding())
    }
    
    @Test("A press counts again 0.3 seconds after the finger that held has lifted")
    func timeAfterHolding() {
        finger.touched(at: 400)
        #expect(finger.holds())
        #expect(finger.isHolding(at: now + .seconds(60)))
        finger.lifted(at: now)
        #expect(finger.isHolding(at: now + .milliseconds(299)))
        #expect(!finger.isHolding(at: now + .milliseconds(300)))
    }
    
    @Test("A press without a touch counts before the first one, and later than 0.3 seconds after a scroll")
    func withoutTouch() {
        #expect(!finger.isScrolling(at: now))
        finger.touched(at: 400)
        finger.moved(to: 340)
        finger.lifted(at: now)
        #expect(!finger.isScrolling(at: now + .seconds(5)))
    }
    
    // MARK: - The touches
    
    @Test("The first finger counts, and a second one neither starts again nor lifts it")
    func touches() {
        let recognizer = WitlyFingerMoveWatch.Recognizer(target: nil, action: nil)
        recognizer.finger = finger
        let first = Touch(y: 400)
        let second = Touch(y: 100)
        
        recognizer.touchesBegan([first], with: .init())
        first.y = 385
        recognizer.touchesMoved([first], with: .init())
        #expect(finger.isScrolling())
        
        recognizer.touchesBegan([second], with: .init())
        recognizer.touchesEnded([second], with: .init())
        #expect(finger.isScrolling(at: now + .seconds(60)), "It is still down")
        
        recognizer.touchesEnded([first], with: .init())
        #expect(finger.isScrolling())
        #expect(!finger.isScrolling(at: .now + .seconds(1)))
    }
    
    @Test("A touch that the system takes away has lifted too")
    func cancelledTouch() {
        let recognizer = WitlyFingerMoveWatch.Recognizer(target: nil, action: nil)
        recognizer.finger = finger
        let touch = Touch(y: 400)
        recognizer.touchesBegan([touch], with: .init())
        touch.y = 300
        recognizer.touchesMoved([touch], with: .init())
        recognizer.touchesCancelled([touch], with: .init())
        #expect(!finger.isScrolling(at: .now + .seconds(1)))
    }
    
    @Test("It only watches, and only while the page is there")
    func window() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let view = WitlyFingerMoveWatch.WindowView()
        window.addSubview(view)
        #expect(window.gestureRecognizers?.contains(view.recognizer) == true)
        #expect(!view.recognizer.cancelsTouchesInView)
        #expect(!view.recognizer.delaysTouchesBegan)
        #expect(!view.recognizer.delaysTouchesEnded)
        let scroll = UIPanGestureRecognizer()
        #expect(!view.recognizer.canPrevent(scroll))
        #expect(!view.recognizer.canBePrevented(by: scroll))
        view.removeFromSuperview()
        #expect(window.gestureRecognizers?.contains(view.recognizer) != true)
    }
    
    private final class Touch: UITouch {
        var y: CGFloat
        
        init(y: CGFloat) {
            self.y = y
            super.init()
        }
        
        override func location(in view: UIView?) -> CGPoint {
            .init(x: 0, y: y)
        }
    }
}
