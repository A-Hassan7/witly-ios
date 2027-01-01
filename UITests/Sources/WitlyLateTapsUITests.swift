//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A trial of `WitlyLateTaps`, on a page that counts what came through. Every check runs on a page, in a sheet and in a cover, and for both
/// ways, and says all that is wrong instead of stopping at the first.
@MainActor
final class WitlyLateTapsUITests: XCTestCase {
    private static let places = ["page", "sheet", "cover"]
    private static let kinds = ["button-0-left", "gesture-0", "uikit-0", "toggle-0", "menu-0"]
    /// Longer than one check with the long time takes.
    private static let long = 30000
    
    override func setUp() async throws {
        continueAfterFailure = true
        executionTimeAllowance = 900
    }
    
    /// Every kind counts on this page without a stop, or the rest proves nothing.
    func testWithoutAStop() {
        let app = launch(way: "atOnce", place: "page", time: Self.long)
        for (index, kind) in Self.kinds.enumerated() {
            tap(kind, in: app)
            if app.buttons["Opened"].waitForExistence(timeout: 1) {
                app.buttons["Opened"].tap()
            }
            XCTAssertEqual(state(in: app)["through"], index + 1, kind)
        }
        XCTAssertEqual(state(in: app)["pressed"], 1, "The button looked pressed once")
        element("button-0-left", in: app).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Held"].waitForExistence(timeout: 2), "A long press opens the menu")
    }
    
    // MARK: - Takes the finger at once
    
    func testAtOnceAnswer() throws {
        try checkAnswer("atOnce")
    }
    
    func testAtOnceTaps() {
        checkTaps("atOnce")
    }
    
    func testAtOnceScroll() {
        checkScroll("atOnce")
    }
    
    func testAtOnceTwoFingers() throws {
        try checkTwoFingers("atOnce")
    }
    
    func testAtOnceEnds() throws {
        try checkEnd("atOnce")
    }
    
    func testAtOnceSheetCloses() {
        checkSheetCloses("atOnce")
    }
    
    // MARK: - Takes it when it lifts
    
    func testOnLiftAnswer() throws {
        try checkAnswer("onLift")
    }
    
    func testOnLiftTaps() {
        checkTaps("onLift")
    }
    
    func testOnLiftScroll() {
        checkScroll("onLift")
    }
    
    func testOnLiftTwoFingers() throws {
        try checkTwoFingers("onLift")
    }
    
    func testOnLiftEnds() throws {
        try checkEnd("onLift")
    }
    
    func testOnLiftSheetCloses() {
        checkSheetCloses("onLift")
    }
    
    // MARK: - Checks
    
    /// No tap and no long press gets through, no button looks pressed, and beside the place everything counts.
    private func checkTaps(_ way: String) {
        for place in Self.places {
            let name = "\(way) \(place)"
            let app = launch(way: way, place: place, time: Self.long)
            element("beside", in: app).tap()
            XCTAssertEqual(state(in: app)["through"], 1, "\(name): without a stop a tap counts")
            element("rows", in: app).tap()
            for kind in Self.kinds {
                tap(kind, in: app)
                let state = state(in: app)
                XCTAssertEqual(state["through"], 1, "\(name): a tap on \(kind) got through")
                XCTAssertFalse(app.buttons["Opened"].exists, "\(name): a tap opened the menu")
            }
            XCTAssertEqual(state(in: app)["stopped"], Self.kinds.count, "\(name): taps that it stopped")
            for kind in ["button-0-left", "gesture-0"] {
                element(kind, in: app).press(forDuration: 1.2)
                XCTAssertEqual(state(in: app)["through"], 1, "\(name): a long press on \(kind) got through")
                XCTAssertFalse(app.buttons["Held"].exists, "\(name): a long press opened the menu")
            }
            XCTAssertEqual(state(in: app)["pressed"], 0, "\(name): a button looked pressed")
            element("beside", in: app).tap()
            XCTAssertEqual(state(in: app)["through"], 2, "\(name): beside the place a tap has to count")
            attach(app, name)
        }
    }
    
    /// As far as without the stop, so from its first move.
    private func checkScroll(_ way: String) {
        for place in Self.places {
            let name = "\(way) \(place)"
            var offsets: [[Int]] = []
            for stops in [false, true] {
                let app = launch(way: way, place: place, time: Self.long)
                if stops {
                    element("rows", in: app).tap()
                }
                var found: [Int] = []
                // Slowly and quickly, up and back.
                for (distance, velocity) in [(-200, .slow), (100, .slow), (-150, .fast)] as [(CGFloat, XCUIGestureVelocity)] {
                    let start = element("gesture-1", in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                    start.press(forDuration: 0.01, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: velocity, thenHoldForDuration: 0.3)
                    found.append(state(in: app)["offset"] ?? -1)
                }
                let state = state(in: app)
                XCTAssertEqual(state["through"], 0, "\(name), \(stops ? "with" : "without") a stop: a scroll pressed something")
                if stops {
                    XCTAssertEqual(state["scrolls"], 3, "\(name): scrolls it let through")
                    XCTAssertEqual(state["stopped"], 0, "\(name): a scroll counted as a tap")
                }
                offsets.append(found)
            }
            note("\(name): offsets without \(offsets[0]), with \(offsets[1])")
            XCTAssertGreaterThan(offsets[0][0], 100, "\(name): it scrolls at all")
            for (without, with) in zip(offsets[0], offsets[1]) {
                XCTAssertEqual(without, with, accuracy: 4, "\(name): scrolled as far as without a stop")
            }
        }
    }
    
    private func checkTwoFingers(_ way: String) throws {
        for place in Self.places {
            let name = "\(way) \(place)"
            let app = launch(way: way, place: place, time: Self.long)
            let row = element("button-0-left", in: app).frame.union(element("button-0-right", in: app).frame)
            let (left, right) = (CGPoint(x: row.minX + 30, y: row.midY), CGPoint(x: row.maxX - 30, y: row.midY))
            try Fingers.play([.init(down: 0, at: left, up: 0.08), .init(down: 0, at: right, up: 0.08)])
            let first = state(in: app)
            let through = first["through"] ?? 0
            XCTAssertGreaterThan(through, 0, "\(name): without a stop two fingers press")
            element("rows", in: app).tap()
            // Both at once, then one that taps while the other one rests.
            try Fingers.play([.init(down: 0, at: left, up: 0.08), .init(down: 0, at: right, up: 0.08)])
            XCTAssertEqual(state(in: app)["through"], through, "\(name): two fingers at once got through")
            try Fingers.play([.init(down: 0, at: left, up: 1), .init(down: 0.3, at: right, up: 0.4), .init(down: 0.6, at: right, up: 0.7)])
            XCTAssertEqual(state(in: app)["through"], through, "\(name): a tap beside a resting finger got through")
            XCTAssertEqual(state(in: app)["pressed"], first["pressed"], "\(name): a button looked pressed")
            
            // One scrolls, and the other one taps meanwhile.
            let before = state(in: app)["offset"] ?? 0
            let list = app.frame
            let start = CGPoint(x: left.x, y: list.maxY - 250)
            try Fingers.play([.init(down: 0, at: start, to: .init(x: start.x, y: start.y - 150), up: 1),
                              .init(down: 0.4, at: .init(x: right.x, y: list.maxY - 200), up: 0.5)])
            let after = state(in: app)
            note("\(name): two fingers \(after), offset before \(before)")
            XCTAssertEqual(after["through"], through, "\(name): a tap beside a scroll got through")
            XCTAssertGreaterThan((after["offset"] ?? 0) - before, 80, "\(name): one of two fingers scrolls")
            
            // The first finger is beside the place, the second one in it.
            let beside = element("beside", in: app).frame
            try Fingers.play([.init(down: 0, at: .init(x: beside.midX, y: beside.midY), up: 0.6), .init(down: 0.2, at: right, up: 0.3)])
            XCTAssertLessThanOrEqual(state(in: app)["through"] ?? 99, through + 1, "\(name): a second finger in the place got through")
            note("\(name): first finger beside it \(state(in: app))")
        }
    }
    
    /// By the real time of 0.7 s. The taps are at exact times, as iOS plays all of them by itself.
    private func checkEnd(_ way: String) throws {
        for place in Self.places {
            let name = "\(way) \(place)"
            let app = launch(way: way, place: place, time: 700)
            let stop = middle(of: element("rows", in: app))
            let row = middle(of: element("gesture-0", in: app))
            func tap(_ point: CGPoint, at time: Double) -> Finger {
                .init(down: time, at: point, up: time + 0.05)
            }
            func through() -> Int? {
                state(in: app)["through"]
            }
            
            for gap in [0.5, 0.65] {
                try Fingers.play([tap(stop, at: 0), tap(row, at: gap)])
                XCTAssertEqual(through(), 0, "\(name): a tap \(gap) s after the first")
                Thread.sleep(forTimeInterval: 1)
            }
            // Each of them starts the time again, and then the next one counts.
            try Fingers.play([tap(stop, at: 0), tap(row, at: 0.5), tap(row, at: 1), tap(row, at: 1.5)])
            XCTAssertEqual(through(), 0, "\(name): taps that come again and again")
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(state(in: app)["windows"], 0, "\(name): it still listens")
            try Fingers.play([tap(stop, at: 0), tap(row, at: 0.95)])
            XCTAssertEqual(through(), 1, "\(name): a tap after the time has to count")
            
            // A finger that stays down for longer than the time.
            Thread.sleep(forTimeInterval: 1)
            try Fingers.play([tap(stop, at: 0), .init(down: 0.3, at: row, up: 3)])
            XCTAssertEqual(through(), 1, "\(name): held over the end")
            Thread.sleep(forTimeInterval: 1)
            element("gesture-0", in: app).tap()
            XCTAssertEqual(through(), 2, "\(name): after a long hold a tap has to count")
            
            // The app goes away meanwhile.
            element("rows", in: app).tap()
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 1)
            app.activate()
            Thread.sleep(forTimeInterval: 1.5)
            element("gesture-0", in: app).tap()
            XCTAssertEqual(through(), 3, "\(name): after the app was away a tap has to count")
            XCTAssertEqual(state(in: app)["windows"], 0, "\(name): it still listens in the end")
        }
    }
    
    /// As our question card: the answer closes its cover at once, and the page below rests from taps and scrolls.
    private func checkAnswer(_ way: String) throws {
        for place in ["page", "sheet"] {
            let name = "\(way) \(place)"
            let app = launch(way: way, place: place, time: 700)
            let row = middle(of: element("gesture-1", in: app))
            func ask() -> CGPoint {
                element("ask", in: app).tap()
                let answer = element("answer", in: app)
                XCTAssertTrue(answer.waitForExistence(timeout: 5), name)
                Thread.sleep(forTimeInterval: 0.5)
                return middle(of: answer)
            }
            for gap in [0.15, 0.3, 0.5, 0.65] {
                let answer = ask()
                try Fingers.play([.init(down: 0, at: answer, up: 0.05), .init(down: gap, at: row, up: gap + 0.05)])
                XCTAssertEqual(state(in: app)["through"], 0, "\(name): a tap \(gap) s after the answer")
                XCTAssertFalse(element("answer", in: app).exists, "\(name): the answer has to count")
                Thread.sleep(forTimeInterval: 1)
            }
            // How soon the page scrolls. At 0.3 s it has to.
            for gap in [0.1, 0.2, 0.3] {
                let answer = ask()
                let before = state(in: app)["offset"] ?? 0
                try Fingers.play([.init(down: 0, at: answer, up: 0.05),
                                  .init(down: gap, at: row, to: .init(x: row.x, y: row.y - 100), up: gap + 0.6)])
                let way = (state(in: app)["offset"] ?? 0) - before
                note("\(name): a scroll of 100 that starts \(gap) s after the answer moved the page by \(way)")
                if gap == 0.3 {
                    XCTAssertGreaterThan(way, 70, "\(name): the first scroll after the answer")
                }
                XCTAssertEqual(state(in: app)["through"], 0, "\(name): a scroll \(gap) s after the answer pressed something")
                Thread.sleep(forTimeInterval: 1)
            }
        }
    }
    
    /// A pull at the sheet goes on, too.
    private func checkSheetCloses(_ way: String) {
        let app = launch(way: way, place: "sheet", time: Self.long)
        element("all", in: app).tap()
        let start = element("state", in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.01, thenDragTo: start.withOffset(.init(dx: 0, dy: 500)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(element("state", in: app).waitForNonExistence(timeout: 5), "\(way): a pull has to close the sheet")
    }
    
    // MARK: - Helpers
    
    private func launch(way: String, place: String, time: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "lateTaps",
                                 "WITLY_WAY": way, "WITLY_PLACE": place, "WITLY_TIME": String(time)]
        app.launch()
        XCTAssertTrue(element("state", in: app).waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func element(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["late-\(name)"].firstMatch
    }
    
    /// A switch only reacts at its end.
    private func tap(_ kind: String, in app: XCUIApplication) {
        element(kind, in: app).coordinate(withNormalizedOffset: .init(dx: kind.hasPrefix("toggle") ? 0.94 : 0.5, dy: 0.5)).tap()
    }
    
    private func middle(of element: XCUIElement) -> CGPoint {
        .init(x: element.frame.midX, y: element.frame.midY)
    }
    
    /// "through 1 stopped 2" and so on, once it has been drawn.
    private func state(in app: XCUIApplication) -> [String: Int] {
        Thread.sleep(forTimeInterval: 0.3)
        let words = element("state", in: app).label.split(separator: " ")
        return stride(from: 0, to: words.count - 1, by: 2).reduce(into: [:]) { $0[String(words[$1])] = Int(words[$1 + 1]) }
    }
    
    /// What can't be right or wrong, as text in the result.
    private func note(_ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = "late-note"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "late-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// From when to when it is on the screen, in seconds, and where.
private struct Finger {
    let down: Double
    let at: CGPoint
    var to: CGPoint?
    let up: Double
}

/// Plays fingers at exact times, which XCTest only does inside. Without it the test is skipped and proves nothing.
@MainActor
private enum Fingers {
    static func play(_ fingers: [Finger]) throws {
        guard let recordClass = NSClassFromString("XCSynthesizedEventRecord") as? NSObject.Type,
              let pathClass = NSClassFromString("XCPointerEventPath") as? NSObject.Type,
              let record = make(recordClass, "initWithName:interfaceOrientation:", as: NewRecord.self, { $0($1, $2, "late taps", 1) }),
              XCUIDevice.shared.responds(to: NSSelectorFromString("eventSynthesizer")),
              let synthesizer = XCUIDevice.shared.value(forKey: "eventSynthesizer") as? NSObject,
              let synthesize = method("synthesizeEvent:completion:", of: synthesizer, as: Synthesize.self) else { throw missing }
        for finger in fingers {
            guard let path = make(pathClass, "initForTouchAtPoint:offset:", as: NewPath.self, { $0($1, $2, finger.at, finger.down) }),
                  let move = method("moveToPoint:atOffset:", of: path, as: Move.self),
                  let lift = method("liftUpAtOffset:", of: path, as: Lift.self) else { throw missing }
            if let end = finger.to {
                for step in 1...20 {
                    let part = Double(step) / 20
                    let point = CGPoint(x: finger.at.x + (end.x - finger.at.x) * part, y: finger.at.y + (end.y - finger.at.y) * part)
                    move.call(path, move.selector, point, finger.down + (finger.up - finger.down - 0.1) * part)
                }
            }
            lift.call(path, lift.selector, finger.up)
            record.perform(NSSelectorFromString("addPointerEventPath:"), with: path)
        }
        let done = XCTestExpectation(description: "The fingers are done")
        let completion: @convention(block) @Sendable (Bool, NSError?) -> Void = { isPlayed, _ in
            if isPlayed {
                done.fulfill()
            }
        }
        _ = synthesize.call(synthesizer, synthesize.selector, record, completion)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 20), .completed, "The fingers weren't played")
    }
    
    private typealias NewRecord = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<NSObject>?
    private typealias NewPath = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<NSObject>?
    private typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
    private typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
    private typealias Synthesize = @convention(c) (AnyObject, Selector, NSObject, @convention(block) @Sendable (Bool, NSError?) -> Void) -> Unmanaged<AnyObject>?
    
    private static let missing = XCTSkip("This XCTest can't play fingers at exact times")
    
    private static func method<Function>(_ name: String, of object: NSObject, as type: Function.Type) -> (call: Function, selector: Selector)? {
        let selector = NSSelectorFromString(name)
        guard object.responds(to: selector), let method = object.method(for: selector) else { return nil }
        return (unsafeBitCast(method, to: type), selector)
    }
    
    /// `alloc` and the `init` with this name, which takes over what `alloc` has made.
    private static func make<Function>(_ kind: NSObject.Type, _ name: String, as type: Function.Type,
                                       _ call: (Function, AnyObject, Selector) -> Unmanaged<NSObject>?) -> NSObject? {
        guard kind.instancesRespond(to: NSSelectorFromString(name)),
              let empty = (kind as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() as? NSObject,
              let function = method(name, of: empty, as: type) else { return nil }
        return call(function.call, empty, function.selector)?.takeRetainedValue()
    }
}
