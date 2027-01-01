//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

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
    
    @Test("Only a finger that goes down pulls, and a page hears where it started",
          arguments: [(10, false), (11, true), (-60, false), (150, true)] as [(CGFloat, Bool)])
    func pulls(by distance: CGFloat, isPull: Bool) {
        var starts = [CGFloat]()
        finger.onPull = { starts.append($0) }
        finger.touched(at: 400)
        finger.moved(to: 400 + distance, x: 60)
        #expect(starts == (isPull ? [400] : []))
    }
    
    @Test("A page hears when the finger has lifted")
    func lifts() {
        var isDownAtLift: Bool?
        finger.onLift = { [finger] in isDownAtLift = finger.isDown }
        #expect(!finger.isDown)
        finger.touched(at: 400)
        #expect(finger.isDown)
        #expect(isDownAtLift == nil)
        finger.lifted(at: now)
        #expect(isDownAtLift == false)
    }
    
    @Test("A button that took the place of another takes no tap that began before its second was over",
          arguments: [(-5000, false), (-1, false), (0, false), (999, false), (1000, true), (5000, true)] as [(Int, Bool)])
    func rest(milliseconds: Int, isTaken: Bool) {
        let rest = WitlyTapRest()
        rest.began()
        rest.shown(at: now)
        let start = now + .milliseconds(milliseconds)
        // However late it lifts.
        let end = max(start, now) + .seconds(3)
        finger.touched(at: 400, time: start)
        finger.lifted(at: end)
        #expect(rest.takesPress(of: finger, at: end) == isTaken)
    }
    
    @Test("It takes none at all until it is on the screen, and then the second starts")
    func restUntilShown() {
        let rest = WitlyTapRest()
        #expect(rest.takesTap(begunAt: now), "Without a change there is no rest.")
        rest.began()
        #expect(!rest.takesTap(begunAt: now + .seconds(60)))
        rest.shown(at: now + .seconds(60))
        #expect(!rest.takesTap(begunAt: now + .milliseconds(60999)))
        #expect(rest.takesTap(begunAt: now + .seconds(61)))
        // Only a change starts it again.
        rest.shown(at: now + .seconds(70))
        #expect(rest.takesTap(begunAt: now + .seconds(70)))
    }
    
    @Test("Every tap that isn't taken starts the second again, and a pause of a second always ends it")
    func tappingAcrossTheRest() {
        let rest = WitlyTapRest()
        rest.began()
        rest.shown(at: now)
        for start in stride(from: 100, through: 900, by: 200) {
            #expect(!tap(rest, at: start), "\(start)")
        }
        #expect(!tap(rest, at: 1899))
        #expect(tap(rest, at: 2899))
        // It is over then, however quick the next ones are.
        #expect(tap(rest, at: 2950))
    }
    
    @Test("Somebody who taps again and again gets to send three seconds after the button came up", arguments: [300, 500, 800, 950])
    func tappingSlowlyForLong(pause: Int) {
        let rest = WitlyTapRest()
        rest.began()
        rest.shown(at: now)
        let taken = stride(from: 200, through: 8000, by: pause).filter { tap(rest, at: $0) }
        let first = stride(from: 200, through: 8000, by: pause).first { $0 >= 3000 }
        #expect(taken.first == first)
        #expect(taken.allSatisfy { $0 >= 3000 })
        #expect(taken.count > 1, "It stays open.")
    }
    
    @Test("Neither the limit nor a held finger lets through a tap that began before it", arguments: [(2999, false), (3000, true)])
    func limitOfTheRest(start: Int, isTaken: Bool) {
        let rest = WitlyTapRest()
        rest.began()
        rest.shown(at: now)
        for start in stride(from: 100, through: 2900, by: 400) {
            #expect(!tap(rest, at: start), "\(start)")
        }
        #expect(tap(rest, at: start, for: 500) == isTaken)
    }
    
    @Test("Quick taps that go on from Stop making over to Send never send", arguments: [80, 120, 150, 200, 250, 300], [0, 30, 60, 90])
    func quickTapsAcrossTheChange(pause: Int, offset: Int) {
        let rest = WitlyTapRest()
        rest.began()
        // Before it is on the screen.
        #expect(!tap(rest, at: offset - 100, for: 40))
        rest.shown(at: now)
        for start in stride(from: offset, to: 3000, by: pause) {
            #expect(!tap(rest, at: start, for: 40), "\(start)")
        }
    }
    
    @Test("A button looks pressed only if the press will be taken, and to ask for that starts nothing again")
    func showsOnlyWhatItTakes() {
        let rest = WitlyTapRest()
        #expect(rest.showsPress(of: finger, at: now))
        rest.began()
        finger.touched(at: 400, time: now)
        #expect(!rest.showsPress(of: finger, at: now))
        rest.shown(at: now)
        finger.touched(at: 400, time: now + .milliseconds(900))
        #expect(!rest.showsPress(of: finger, at: now + .milliseconds(900)))
        #expect(!rest.showsPress(of: finger, at: now + .seconds(2)), "Also while it is held for long.")
        finger.lifted(at: now + .seconds(2))
        #expect(rest.showsPress(of: finger, at: now + .seconds(3)), "A keyboard needs no finger, and presses at once.")
        finger.touched(at: 400, time: now + .seconds(1))
        #expect(rest.showsPress(of: finger, at: now + .seconds(1)))
        #expect(rest.showsPress(of: nil))
    }
    
    @Test("A finger that was held for long doesn't start it again")
    func holdingAcrossTheRest() {
        let rest = WitlyTapRest()
        rest.began()
        rest.shown(at: now)
        #expect(!tap(rest, at: 500, for: 5000))
        #expect(tap(rest, at: 5600))
    }
    
    @Test("A finger that rests elsewhere since before doesn't keep the button from a tap of another one")
    func anotherFingerRests() {
        let rest = WitlyTapRest()
        rest.began()
        rest.shown(at: now - .seconds(5))
        let recognizer = WitlyFingerMoveWatch.Recognizer(target: nil, action: nil)
        recognizer.finger = finger
        let (resting, tapping) = (Touch(y: 100), Touch(y: 400))
        resting.startedAt = ProcessInfo.processInfo.systemUptime - 10
        tapping.startedAt = ProcessInfo.processInfo.systemUptime
        recognizer.touchesBegan([resting], with: .init())
        #expect(!rest.takesPress(of: finger))
        recognizer.touchesBegan([tapping], with: .init())
        #expect(rest.takesPress(of: finger))
        recognizer.touchesEnded([tapping], with: .init())
        #expect(rest.takesPress(of: finger))
        recognizer.touchesEnded([resting], with: .init())
        #expect(!rest.takesPress(of: finger), "It went down on what was there before.")
    }
    
    /// In milliseconds since the button came up.
    private func tap(_ rest: WitlyTapRest, at start: Int, for length: Int = 80) -> Bool {
        let end = now + .milliseconds(start + length)
        finger.touched(at: 400, time: now + .milliseconds(start))
        finger.lifted(at: end)
        return rest.takesPress(of: finger, at: end)
    }
    
    @Test("A resting button isn't pressed by a finger, but by a keyboard, which needs none")
    func restingButton() {
        let rest = WitlyTapRest()
        rest.began()
        var presses = 0
        let press = finger.pressing(after: rest) { presses += 1 }
        press()
        #expect(presses == 1)
        finger.touched(at: 400)
        press()
        finger.lifted()
        press()
        #expect(presses == 1)
        finger.pressing { presses += 1 }()
        #expect(presses == 2, "Other buttons are as always.")
    }
    
    @Test("A page in a sheet hears of a tap beside it, and of nothing else",
          arguments: [(true, 0, true), (true, 40, false), (false, 0, false)] as [(Bool, CGFloat, Bool)])
    func tapsBeside(isBeside: Bool, distance: CGFloat, isHeard: Bool) {
        var taps = 0
        finger.onTapBeside = { taps += 1 }
        finger.touched(at: 400, isBeside: isBeside)
        finger.moved(to: 400 + distance)
        #expect(taps == 0)
        finger.lifted(at: now)
        #expect(taps == (isHeard ? 1 : 0))
        
        // The next one is on the page.
        finger.touched(at: 400)
        finger.lifted(at: now)
        #expect(taps == (isHeard ? 1 : 0))
    }
    
    @Test("A finger counts for 0.3 seconds after it has lifted, and not before the first touch")
    func isDownOrJustLifted() {
        #expect(!finger.isDownOrJustLifted(at: now))
        finger.touched(at: 400)
        #expect(finger.isDownOrJustLifted(at: now + .seconds(60)))
        finger.lifted(at: now)
        #expect(finger.isDownOrJustLifted(at: now + .milliseconds(299)))
        #expect(!finger.isDownOrJustLifted(at: now + .milliseconds(300)))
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
    
    @Test("A finger that went sideways more than 10 points neither holds a button nor presses it", arguments: [-11, 11, 140] as [CGFloat])
    func movedSideways(by distance: CGFloat) {
        var count = 0
        let press = finger.pressing { count += 1 }
        finger.touched(at: 400, x: 200)
        finger.moved(to: 400, x: 200 + distance)
        #expect(!finger.holds())
        finger.lifted()
        press()
        #expect(count == 0)
    }
    
    @Test("A finger that went sideways 10 points or less still presses a button, or holds it", arguments: [-10, 0, 10] as [CGFloat])
    func movedSidewaysALittle(by distance: CGFloat) {
        var count = 0
        let press = finger.pressing { count += 1 }
        finger.touched(at: 400, x: 200)
        finger.moved(to: 400, x: 200 + distance)
        finger.lifted()
        press()
        #expect(count == 1)
        finger.touched(at: 400, x: 200)
        finger.moved(to: 400, x: 200 + distance)
        #expect(finger.holds())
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
    
    @Test("The way that the app hears of only when the finger lifts counts too", arguments: [(20, 0), (-20, 0), (5, 1)] as [(CGFloat, Int)])
    func movedUntilLifted(by distance: CGFloat, presses: Int) {
        let recognizer = WitlyFingerMoveWatch.Recognizer(target: nil, action: nil)
        recognizer.finger = finger
        var count = 0
        let press = finger.pressing { count += 1 }
        let touch = Touch(y: 400)
        recognizer.touchesBegan([touch], with: .init())
        touch.y = 400 + distance
        recognizer.touchesEnded([touch], with: .init())
        press()
        #expect(count == presses)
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
    
    // MARK: - An area
    
    @Test("A finger that rests on an area holds it once, and a button in it isn't pressed when it lifts")
    func restingOnAnArea() async throws {
        let list = try List(finger: finger)
        var presses = 0
        let press = finger.pressing { presses += 1 }
        list.touch(y: 120)
        #expect(list.holds == 0)
        await list.area.hold?.value
        #expect(list.holds == 1)
        list.lift()
        press()
        #expect(list.holds == 1)
        #expect(presses == 0)
    }
    
    @Test("A finger that lifts before doesn't hold the area, and presses the button in it")
    func tappingAnArea() async throws {
        let list = try List(finger: finger)
        var presses = 0
        let press = finger.pressing { presses += 1 }
        list.touch(y: 120)
        list.lift()
        press()
        await list.area.hold?.value
        #expect(list.holds == 0)
        #expect(presses == 1)
    }
    
    @Test("A finger that scrolls or goes sideways doesn't hold the area", arguments: [CGPoint(x: 50, y: 100), CGPoint(x: 80, y: 120)])
    func movingOnAnArea(to end: CGPoint) async throws {
        let list = try List(finger: finger)
        list.touch(y: 120)
        list.move(to: end)
        await list.area.hold?.value
        #expect(list.holds == 0)
    }
    
    @Test("A finger beside the area, or on something that lies over the list, never holds it")
    func touchingElsewhere() throws {
        let list = try List(finger: finger)
        list.touch(y: 300)
        #expect(list.area.hold == nil)
        list.lift()
        list.touch(y: 120, on: list.bar)
        #expect(list.area.hold == nil)
        list.lift()
        list.touch(y: 120)
        #expect(list.area.hold != nil)
        list.lift()
    }
    
    /// An area from 100 to 160 in a list, and a bar over it.
    private final class List {
        let area = WitlyHoldArea.AreaView(frame: .init(x: 0, y: 100, width: 300, height: 60))
        let bar = UIView(frame: .init(x: 0, y: 0, width: 300, height: 200))
        private(set) var holds = 0
        
        private let window: UIWindow
        private let scrollView = UIScrollView(frame: .init(x: 0, y: 0, width: 300, height: 600))
        private let recognizer = WitlyFingerMoveWatch.Recognizer(target: nil, action: nil)
        private var current = Touch(y: 0)
        
        init(finger: WitlyFinger) throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            // Or it could move by the safe area.
            scrollView.contentInsetAdjustmentBehavior = .never
            scrollView.addSubview(area)
            window.addSubview(scrollView)
            window.addSubview(bar)
            recognizer.finger = finger
            area.watch(finger)
            area.onHold = { [weak self] in self?.holds += 1 }
        }
        
        func touch(y: CGFloat, on view: UIView? = nil) {
            current = Touch(x: 50, y: y, view: view ?? scrollView)
            recognizer.touchesBegan([current], with: .init())
        }
        
        func move(to point: CGPoint) {
            current.x = point.x
            current.y = point.y
            recognizer.touchesMoved([current], with: .init())
        }
        
        func lift() {
            recognizer.touchesEnded([current], with: .init())
        }
    }
    
    fileprivate final class Touch: UITouch {
        var x: CGFloat
        var y: CGFloat
        /// As `systemUptime`.
        var startedAt: TimeInterval = 0
        private let touchedView: UIView?
        
        init(x: CGFloat = 0, y: CGFloat, view: UIView? = nil) {
            self.x = x
            self.y = y
            touchedView = view
            super.init()
        }
        
        override var view: UIView? {
            touchedView
        }
        
        override var timestamp: TimeInterval {
            startedAt
        }
        
        override func location(in view: UIView?) -> CGPoint {
            let point = CGPoint(x: x, y: y)
            return view?.convert(point, from: nil) ?? point
        }
    }
}

// MARK: - A fade

extension WitlyFingerTests {
    @Test("A fade hides what shows less than a fifth, and no more", arguments: [30, 72, 127] as [CGFloat])
    func whatAFadeHides(fade: CGFloat) {
        let faded = WitlyFadedEdges(bottom: fade)
        #expect(!faded.hides(0, height: 840))
        #expect(!faded.hides(840 - fade / 2, height: 840), "Words can be read there")
        #expect(!faded.hides(840 - fade * 0.21, height: 840))
        #expect(faded.hides(840 - fade * 0.19, height: 840))
        #expect(faded.hides(850, height: 840))
        
        // Scrolled to its end.
        #expect(!WitlyFadedEdges(bottom: 0).hides(839, height: 840))
        #expect(WitlyFadedEdges(bottom: 0).hides(862, height: 840))
        // Where only the upper edge fades, nothing is cut off below.
        let top = WitlyFadedEdges(top: 16)
        #expect(top.hides(3, height: 840))
        #expect(!top.hides(4, height: 840))
        #expect(!top.hides(-5, height: 840))
        #expect(!top.hides(862, height: 840))
    }
    
    @Test("A finger that goes down on what a fade hides presses and holds nothing, and the next one does")
    func touchingAFade() throws {
        let page = try FadedPage(finger: finger)
        page.tap(y: 690)
        page.tap(y: 730)
        #expect(page.presses == 0)
        page.tap(y: 670)
        #expect(page.presses == 1)
        page.tap(y: 690, on: page.sheetAbove)
        #expect(page.presses == 2, "A sheet over the page has no fade")
        
        let resting = page.touch(y: 690)
        #expect(!finger.holds())
        page.lift(resting)
    }
    
    @Test("While one finger rests on the text, another one presses nothing that a fade hides, but what can be seen")
    func touchingAFadeWithASecondFinger() throws {
        let page = try FadedPage(finger: finger)
        let resting = page.touch(y: 300)
        page.tap(y: 690)
        #expect(page.presses == 0)
        page.tap(y: 670)
        #expect(page.presses == 1)
        page.lift(resting)
        
        let onTheFade = page.touch(y: 690)
        page.tap(y: 300)
        #expect(page.presses == 2, "The one on the fade keeps no other from pressing")
        page.lift(onTheFade)
        page.press()
        #expect(page.presses == 2)
    }
    
    @Test("The second finger still counts by its own place once the first one has lifted")
    func liftingAfterTheFirstFinger() async throws {
        let page = try FadedPage(finger: finger)
        let first = page.touch(y: 300)
        let second = page.touch(y: 690)
        page.lift(first)
        #expect(page.recognizer.state == .possible, "Or it wouldn't hear of the second one any more")
        // Until the first one doesn't count any more.
        try await Task.sleep(for: WitlyFinger.time + .milliseconds(50))
        page.lift(second)
        page.press()
        #expect(page.presses == 0)
        // A keyboard needs no finger.
        try await Task.sleep(for: WitlyFinger.time + .milliseconds(50))
        page.press()
        #expect(page.presses == 1)
    }
    
    @Test("A finger that was down before the button came presses nothing either, also when another one has lifted long before it")
    func restAfterTheFirstFinger() async throws {
        let page = try FadedPage(finger: finger)
        let rest = WitlyTapRest()
        let first = page.touch(y: 300)
        let second = page.touch(y: 400)
        rest.began()
        rest.shown(for: .zero)
        page.lift(first)
        try await Task.sleep(for: WitlyFinger.time + .milliseconds(50))
        page.lift(second)
        #expect(!rest.takesPress(of: finger))
    }
    
    @Test("A red button takes no tap anywhere until the middle of its title is half drawn",
          arguments: [(690, false), (655, false), (645, true), (400, true), (105, true), (95, false)] as [(CGFloat, Bool)])
    func redButton(middle: CGFloat, isPressed: Bool) throws {
        let page = try FadedPage(finger: finger)
        let title = title(in: page, middle: middle)
        #expect(title.canBeRead == isPressed)
        // Where all is drawn, such as on the upper edge of the button.
        page.lift(page.touch(y: 590))
        page.press(title: title)
        #expect(page.presses == (isPressed ? 1 : 0))
        page.press()
        #expect(page.presses == (isPressed ? 2 : 1), "Another button is as always")
    }
    
    @Test("In a card the fade stops no tap, but a red button still waits for its words")
    func fadeInACard() throws {
        let finger = WitlyFinger()
        let page = try FadedPage(finger: finger)
        page.place.stopsTaps = false
        page.tap(y: 695)
        #expect(page.presses == 1)
        
        page.lift(page.touch(y: 655))
        page.press(title: title(in: page, middle: 690))
        #expect(page.presses == 1)
        page.press(title: title(in: page, middle: 620))
        #expect(page.presses == 2)
    }
    
    @Test("At the end of the page a red button always takes a tap, and a keyboard needs no words")
    func redButtonAtTheEnd() throws {
        let page = try FadedPage(finger: finger)
        let title = title(in: page, middle: 690)
        page.press(title: title)
        #expect(page.presses == 1, "No finger was there")
        page.lift(page.touch(y: 590))
        page.press(title: title)
        #expect(page.presses == 1)
        page.place.edges = .init(bottom: 0)
        page.press(title: title)
        #expect(page.presses == 2)
    }
    
    @Test("The words count and not the whole label, and a sheet over the page has no fade")
    func wordsOfARedButton() throws {
        let page = try FadedPage(finger: finger)
        let title = title(in: page, middle: 640)
        let words = UIView(frame: .init(x: 0, y: 660, width: 300, height: 20))
        page.page.addSubview(words)
        #expect(title.canBeRead)
        title.words = words
        #expect(!title.canBeRead)
        page.sheetAbove.addSubview(words)
        #expect(title.canBeRead)
    }
    
    /// As in "Delete file?" while somebody types a reason.
    @Test("What the keyboard covers is hidden, also without a fade, and a red button waits until its words are above it")
    func redButtonAboveTheKeyboard() throws {
        let page = try FadedPage(finger: finger)
        page.place.edges = .init(bottom: 0)
        let (covered, shown) = (title(in: page, middle: 650), title(in: page, middle: 630))
        #expect(covered.canBeRead)
        
        let screen = page.screen
        page.place.keyboardChanged(to: .init(x: 0, y: 640, width: screen.width, height: screen.maxY - 640), on: screen)
        #expect(!covered.canBeRead)
        #expect(shown.canBeRead)
        page.lift(page.touch(y: 610))
        page.press(title: covered)
        #expect(page.presses == 0, "Only its upper edge shows there")
        page.press(title: shown)
        #expect(page.presses == 1)
        page.tap(y: 645)
        #expect(page.presses == 1)
        
        // Left from before the iPhone was turned.
        page.place.keyboardChanged(to: .init(x: 0, y: 300, width: 800, height: 93), on: .init(x: 0, y: 0, width: 852, height: 393))
        #expect(page.place.keyboard != nil)
        #expect(covered.canBeRead)
    }
    
    /// Or what can be seen would be dead once the iPhone is turned, as no new frame comes then.
    @Test("A page keeps the frame of a keyboard only while that is at the lower edge of the screen",
          arguments: [UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidChangeFrameNotification])
    func frameOfAClosedKeyboard(name: Notification.Name) async throws {
        let counter = Counter()
        let list = ScrollView {
            Color.black
                .frame(height: 600)
                .background { Probe(counter: counter) }
        }
        .witlyFadesWhereCut(height: 44, isOff: true)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: list)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        let place = try #require(counter.place)
        
        let screen = scene.screen.bounds
        func post(_ frame: CGRect) {
            NotificationCenter.default.post(name: name, object: scene.screen, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: frame])
        }
        let open = CGRect(x: 0, y: screen.maxY - 300, width: screen.width, height: 300)
        let floating = CGRect(x: 20, y: screen.maxY - 400, width: 300, height: 250)
        let closed = CGRect(x: 0, y: screen.maxY, width: screen.width, height: 300)
        // The closed one last, for whatever else listens.
        for other in [floating, .zero, closed] {
            post(open)
            try #require(place.keyboard == open, "It has to hear of the keyboard, or this proves nothing")
            post(other)
            #expect(place.keyboard == nil, "\(other)")
        }
    }
    
    private func title(in page: FadedPage, middle: CGFloat) -> WitlyButtonTitle {
        let label = UIView(frame: .init(x: 0, y: middle - 50, width: 300, height: 100))
        page.page.addSubview(label)
        let title = WitlyButtonTitle()
        title.label = label
        title.fades = [page.place]
        return title
    }
    
    @Test("A red steady button knows its title and the fade around it, and one that isn't red has no title")
    func titleOfASteadyButton() async throws {
        let (red, other) = (TitleProbe.Found(), TitleProbe.Found())
        let list = ScrollView {
            VStack(spacing: 0) {
                WitlySteadyButton { } label: { Text("Keep").background { TitleProbe(found: other) } }
                    .frame(height: 380)
                WitlySteadyButton(role: .destructive) { } label: { Text("Delete").background { TitleProbe(found: red) } }
                    .frame(height: 40)
                Color.clear.frame(height: 200)
            }
            .witlySteadyButtons()
        }
        .witlyFadesWhereCut(height: 72)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = .init(x: 0, y: 0, width: 300, height: 400)
        let controller = UIHostingController(rootView: list)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        // The red one starts right at the end of what shows.
        window.frame.size.height = 400 + controller.view.safeAreaInsets.top
        // Until the fade is there.
        try await Task.sleep(for: .milliseconds(700))
        #expect(other.title == nil)
        let title = try #require(red.title)
        #expect(title.label?.window === window)
        #expect(!title.canBeRead)
        
        let scrollView = try #require(Self.scrollView(in: window))
        scrollView.contentOffset.y += 150
        try await Task.sleep(for: .milliseconds(300))
        #expect(title.canBeRead)
    }
    
    @Test("VoiceOver presses a red button that lies under the fade, where a finger can't")
    func voiceOverUnderTheFade() async throws {
        let found = TitleProbe.Found()
        var presses = 0
        let list = ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 355)
                WitlySteadyButton(role: .destructive) { presses += 1 } label: { Text("Delete").background { TitleProbe(found: found) } }
                    .frame(height: 40)
                Color.clear.frame(height: 200)
            }
            .witlySteadyButtons()
        }
        .witlyFadesWhereCut(height: 72)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = .init(x: 0, y: 0, width: 300, height: 400)
        let controller = UIHostingController(rootView: list)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        // SwiftUI tells of its buttons only if something asks for them.
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        window.layoutIfNeeded()
        // The middle of the title is 25 above the end of what shows.
        window.frame.size.height = 400 + controller.view.safeAreaInsets.top
        // Until the fade is there.
        try await Task.sleep(for: .milliseconds(700))
        let title = try #require(found.title)
        try #require(!title.canBeRead, "It has to lie under the fade, or this proves nothing")
        let button = try #require(window.accessibleButton("Delete"))
        let watched = try #require(window.watchedFinger)
        
        // Right after a finger, as VoiceOver must not count as one.
        watched.touched(at: 300)
        watched.lifted()
        watched.pressing(title: title) { presses += 1 }()
        try #require(presses == 0, "A finger doesn't press it there")
        #expect(button.accessibilityActivate())
        // Once, and not also as a tap.
        try await Task.sleep(for: .milliseconds(300))
        #expect(presses == 1)
    }
    
    /// With "Turn off" above the fade and "and delete" under it, a red button took a tap.
    @Test("The last line of a title says whether it can be read",
          arguments: [("Delete", .large, 150), ("Turn off and delete", .large, 150),
                      ("Delete", .accessibility5, 335), ("Turn off and delete", .accessibility5, 335)] as [(String, DynamicTypeSize, CGFloat)])
    func middleOfTheLastLine(text: String, size: DynamicTypeSize, width: CGFloat) async throws {
        let found = TitleProbe.Found()
        let button = WitlySteadyButton(role: .destructive) { } label: {
            WitlyMainButtonLabel(title: text).background { TitleProbe(found: found) }
        }
        .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
        .witlySteadyButtons()
        .frame(width: width)
        .dynamicTypeSize(size)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: button)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        
        let words = try #require(found.view)
        let place = try #require(found.title?.label)
        let height = words.bounds.height
        let line = UIHostingController(rootView: Text("Delete").font(WitlyTokens.Fonts.mainButton).dynamicTypeSize(size))
            .sizeThatFits(in: .init(width: 1000, height: 1000)).height
        if text.contains(" ") {
            try #require(height > line * 1.8, "It has to wrap, or this proves nothing")
        } else {
            try #require(abs(height - line) < 1)
        }
        let middle = place.convert(CGPoint(x: 0, y: place.bounds.midY), to: words).y
        #expect(abs(middle - (height - line / 2)) < 2, "\(middle) of \(height), and a line has \(line)")
    }
    
    /// What the label of a button knows of its title.
    private struct TitleProbe: UIViewRepresentable {
        final class Found {
            var title: WitlyButtonTitle?
            weak var view: UIView?
        }
        
        let found: Found
        
        func makeUIView(context: Context) -> UIView {
            UIView()
        }
        
        func updateUIView(_ view: UIView, context: Context) {
            found.title = context.environment.witlyButtonTitle
            found.view = view
        }
    }
    
    /// What scrolls is from 100 to 700, and its last 100 are a fade.
    private final class FadedPage {
        let sheetAbove = UIView(frame: .init(x: 0, y: 0, width: 300, height: 800))
        let recognizer = WitlyFingerMoveWatch.Recognizer(target: nil, action: nil)
        private(set) var presses = 0
        
        private let finger: WitlyFinger
        private let window: UIWindow
        let page = UIView(frame: .init(x: 0, y: 0, width: 300, height: 800))
        let place = WitlyFadePlace()
        let screen: CGRect
        
        init(finger: WitlyFinger) throws {
            self.finger = finger
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            screen = scene.screen.bounds
            let scrollView = UIView(frame: .init(x: 0, y: 100, width: 300, height: 600))
            page.addSubview(scrollView)
            window.addSubview(page)
            window.addSubview(sheetAbove)
            place.view = scrollView
            place.edges = .init(bottom: 100)
            recognizer.finger = finger
            recognizer.fades = [place]
        }
        
        func touch(y: CGFloat, on view: UIView? = nil) -> Touch {
            let touch = Touch(x: 50, y: y, view: view ?? page)
            touch.startedAt = ProcessInfo.processInfo.systemUptime
            recognizer.touchesBegan([touch], with: .init())
            return touch
        }
        
        func lift(_ touch: Touch) {
            recognizer.touchesEnded([touch], with: .init())
        }
        
        /// - Parameter title: of a red button.
        func press(title: WitlyButtonTitle? = nil) {
            finger.pressing(title: title) { self.presses += 1 }()
        }
        
        func tap(y: CGFloat, on view: UIView? = nil) {
            lift(touch(y: y, on: view))
            press()
        }
    }
    
    /// Above the home indicator, and once in a scroll view that is too low for all of the fade. 127 is what the menu of a message asks for with
    /// the largest text.
    @Test("A fade is at most 72 high, and what the finger is told of it is what is drawn",
          arguments: [(30, 400), (72, 400), (127, 400), (127, 130)] as [(CGFloat, CGFloat)])
    func fadeAsDrawn(fade: CGFloat, windowHeight: CGFloat) async throws {
        let counter = Counter()
        let list = ScrollView {
            Color.black
                .frame(height: 1000)
                .background { Probe(counter: counter) }
        }
        .witlyFadesWhereCut(height: fade)
        .background(.white)
        let controller = UIHostingController(rootView: list)
        controller.additionalSafeAreaInsets.bottom = 34
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.frame = .init(x: 0, y: 0, width: 100, height: windowHeight)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        // Until the fade is there.
        try await Task.sleep(for: .milliseconds(700))
        
        let place = try #require(counter.place)
        let view = try #require(place.view)
        try #require(place.edges.bottom == min(fade, 72))
        let height = view.bounds.height + place.inset
        #expect(abs(view.convert(CGPoint(x: 0, y: height), to: nil).y - windowHeight) < 1, "It goes down to the edge")
        let rows = try Self.darkness(of: window)
        for y in stride(from: 2, to: height - 1, by: 3) {
            let row = Int(view.convert(CGPoint(x: 0, y: y), to: nil).y)
            let middle = view.convert(CGPoint(x: 0, y: CGFloat(row) + 0.5), from: nil).y
            #expect(abs(rows[row] - place.edges.visibility(at: middle, height: height)) < 0.05, "\(y) of \(height)")
        }
    }
    
    @Test("Below a navigation bar a scrolled page fades out, and nothing of it shows behind the bar")
    func fadeBelowTheBar() async throws {
        let counter = Counter()
        let page = NavigationStack {
            ScrollView {
                Color.black
                    .frame(height: 2000)
                    .background { Probe(counter: counter) }
            }
            .witlyDialogFades(true)
            .background(.white)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: page)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        
        let place = try #require(counter.place)
        let view = try #require(place.view)
        #expect(place.edges.top == 0, "Not before it is scrolled")
        let scrollView = try #require(Self.scrollView(in: window))
        scrollView.setContentOffset(.init(x: 0, y: 500), animated: false)
        // Until the fade is there.
        try await Task.sleep(for: .milliseconds(700))
        #expect(place.edges.top == 40)
        let bar = Int(view.convert(CGPoint.zero, to: nil).y)
        try #require(bar > 40)
        let rows = try Self.darkness(of: window)
        for row in (bar - 40)..<(bar - 1) {
            #expect(rows[row] < 0.05, "\(bar - row) above the lower edge of the bar")
        }
        #expect(abs(rows[bar + 20] - 0.5) < 0.1)
        #expect(rows[bar + 50] > 0.95)
    }
    
    private static func scrollView(in view: UIView) -> UIScrollView? {
        (view as? UIScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }
    
    /// Of each row of points, in its middle: 1 for black and 0 for white.
    private static func darkness(of window: UIWindow) throws -> [CGFloat] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let picture = try #require(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: picture.width * picture.height)
        pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
                .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        }
        return (0..<picture.height).map { 1 - CGFloat(pixels[$0 * picture.width + picture.width / 2]) / 255 }
    }
    
    /// Or each button of the page would be updated in the middle of a scroll.
    @Test("A fade that goes at the end of a page doesn't update what is in the page")
    func fadeUpdatesNothingAsItGoes() async throws {
        let counter = Counter()
        let list = ScrollView {
            Color.black
                .frame(height: 600)
                .background { Probe(counter: counter) }
        }
        .witlyFadesWhereCut(height: 44)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = .init(x: 0, y: 0, width: 400, height: 400)
        window.rootViewController = UIHostingController(rootView: list)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        // Until the fade is there.
        try await Task.sleep(for: .milliseconds(700))
        let scrollView = try #require(Self.scrollView(in: window))
        let place = try #require(counter.place)
        try #require(place.edges.bottom == 44)
        let updates = counter.count
        
        let end = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
        scrollView.setContentOffset(.init(x: 0, y: end), animated: false)
        // Until the fade has gone.
        try await Task.sleep(for: .seconds(1))
        try #require(place.edges.bottom == 0, "The fade has to go, or this proves nothing")
        #expect(counter.count == updates)
    }
    
    private static func scrollView(in view: UIView) -> UIScrollView? {
        (view as? UIScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }
    
    fileprivate final class Counter {
        var count = 0
        var place: WitlyFadePlace?
    }
    
    /// Counts how often SwiftUI updates what is in the page and knows of the fade, as each steady button does.
    private struct Probe: UIViewRepresentable {
        let counter: Counter
        
        func makeUIView(context: Context) -> UIView {
            UIView()
        }
        
        func updateUIView(_ view: UIView, context: Context) {
            counter.count += 1
            counter.place = context.environment.witlyFades.last
        }
    }
}
