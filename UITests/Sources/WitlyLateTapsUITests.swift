//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// `WitlyLateTaps` on a page that counts what came through, on a page, in a sheet and in a cover. What uses it has tests of its own, such as
/// `WitlyBlockUITests`. The questions of iOS are here too. They say all that is wrong instead of stopping at the first.
///
/// What they don't prove: a tap that comes sooner than 0.3 seconds after another one at an exact time, as XCTest can't play that.
/// `testQuickTapsAfterAnAnswer` taps as quickly as a test can, without saying how quickly that is.
@MainActor
final class WitlyLateTapsUITests: XCTestCase {
    private static let places = ["page", "sheet", "cover"]
    private static let kinds = ["button-0-left", "gesture-0", "uikit-0", "toggle-0"]
    /// Longer than one check takes, as each tap starts it again.
    private static let long = 30000
    
    override func setUp() async throws {
        continueAfterFailure = true
        executionTimeAllowance = 600
    }
    
    /// Everything counts on this page without a stop, or the rest proves nothing.
    func testEverythingCountsWithoutAStop() {
        let app = launch(place: "page")
        for (index, kind) in (Self.kinds + ["bar"]).enumerated() {
            tap(kind, in: app)
            XCTAssertEqual(state(in: app)["through"], index + 1, kind)
        }
        var count = Self.kinds.count + 1
        for menu in ["menu-0", "bar-menu"] {
            tap(menu, in: app)
            XCTAssertTrue(entry(in: app).waitForExistence(timeout: 5), menu)
            entry(in: app).tap()
            count += 1
            XCTAssertEqual(state(in: app)["through"], count, menu)
        }
        XCTAssertEqual(state(in: app)["pressed"], 1, "The button looked pressed once")
        element("button-0-left", in: app).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Held"].waitForExistence(timeout: 2), "A long press opens the menu")
    }
    
    /// `WitlyFingers` must not go on as if nothing was wrong. XCTest hasn't played a second finger that comes so soon yet. If it does one day, both
    /// have to count.
    func testFingersThatWereNotPlayedAreTold() throws {
        let app = launch(place: "page")
        let fingers: [WitlyTestFinger] = [.tap(middle(of: element("button-0-left", in: app)), at: 0),
                                          .tap(middle(of: element("button-0-right", in: app)), at: 0.1)]
        do {
            try WitlyFingers.play(fingers, waitsForAnswers: false)
            XCTAssertEqual(state(in: app)["through"], 2, "They count as played, so both have to come through")
        } catch let error as WitlyFingers.NotPlayed {
            note(error.description)
        }
    }
    
    /// No tap and no long press comes through, no button looks pressed, and beside the place everything counts. A long press may open a context
    /// menu, but chooses nothing in it.
    func testNoTapComesThrough() {
        for place in Self.places {
            let app = launch(place: place, time: Self.long)
            let beside = middle(of: element("beside", in: app))
            element("rows", in: app).tap()
            for kind in Self.kinds {
                tap(kind, in: app)
                XCTAssertEqual(state(in: app)["through"], 0, "\(place): a tap on \(kind)")
            }
            for kind in ["button-0-left", "gesture-0"] {
                element(kind, in: app).press(forDuration: 1.2)
                XCTAssertEqual(state(in: app)["through"], 0, "\(place): a long press on \(kind)")
                let held = app.buttons["Held"].firstMatch
                let isOpen = held.exists
                note("\(place): a late long press on \(kind) \(isOpen ? "opens" : "doesn't open") a context menu")
                if isOpen {
                    // Beside the rows, where no tap is stopped. It only closes the menu.
                    app.coordinate(at: beside).tap()
                    XCTAssertTrue(held.waitForNonExistence(timeout: 5), "\(place): a tap beside it closes the menu")
                    XCTAssertEqual(state(in: app)["through"], 0, "\(place): closing the menu of \(kind)")
                }
            }
            XCTAssertEqual(state(in: app)["pressed"], 0, "\(place): a button looked pressed")
            element("beside", in: app).tap()
            tap("bar", in: app)
            XCTAssertEqual(state(in: app)["through"], 2, "\(place): beside the place a tap has to count")
            
            element("all", in: app).tap()
            tap("bar", in: app)
            element("beside", in: app).tap()
            XCTAssertEqual(state(in: app)["through"], 2, "\(place): a tap in the bar or beside the rows")
            attach(app, place)
        }
    }
    
    /// A menu of iOS can open from a late tap. What the next tap hits in it must not be chosen.
    func testAMenuThatOpensChoosesNothing() {
        for (menu, stop) in [("menu-0", "rows"), ("menu-0", "all"), ("bar-menu", "all")] {
            let app = launch(place: "page", time: 8000)
            element(stop, in: app).tap()
            tap(menu, in: app)
            let isOpen = entry(in: app).waitForExistence(timeout: 2)
            note("\(menu), \(stop): a late tap \(isOpen ? "opens" : "doesn't open") the menu")
            guard isOpen else { continue }
            entry(in: app).tap()
            // Longer than it rests after that tap.
            Thread.sleep(forTimeInterval: 9)
            if entry(in: app).exists {
                // Then nothing was chosen, and now it can be.
                entry(in: app).tap()
                XCTAssertEqual(state(in: app)["through"], 1, "\(menu), \(stop): an entry counts afterwards")
            } else {
                XCTAssertEqual(state(in: app)["through"], 0, "\(menu), \(stop): the second tap chose the entry")
            }
        }
    }
    
    /// A stop takes nothing away from a scroll, so not its start either.
    ///
    /// Every scroll stays behind its finger: iOS moves the page only once the finger has moved about 10 points, and that is where the next step of
    /// the finger ends. So the same scroll ends up to 9 points apart by itself, with and without a stop, and one of each proves nothing. This
    /// compares the middle of several. If a stop took the first 20 points, that would be 20 more.
    func testAScrollGoesThrough() throws {
        executionTimeAllowance = 900
        for place in Self.places {
            var typical: [Int] = []
            for stops in [false, true] {
                let name = "\(place), \(stops ? "with" : "without") a stop"
                let app = launch(place: place, time: Self.long)
                func scroll(by distance: CGFloat, _ velocity: XCUIGestureVelocity) throws -> Int {
                    if stops {
                        // Each time, so that it can't be over on a busy Mac.
                        element("rows", in: app).tap()
                    }
                    let before = try XCTUnwrap(state(in: app)["offset"], name)
                    drag(by: distance, velocity, in: app)
                    return try abs(XCTUnwrap(state(in: app)["offset"], name) - before)
                }
                
                // The first one leaves the top, and none of the others gets back there, where it would end sooner.
                let behind = try ([-200, 100, -100, 100, -100, 100, -100] as [CGFloat]).map { distance in
                    try Int(abs(distance)) - scroll(by: distance, .slow)
                }
                note("\(name): points behind the finger \(behind)")
                typical.append(behind.sorted()[behind.count / 2])
                // A quick one goes on by itself, and not always as far.
                XCTAssertGreaterThan(try scroll(by: -150, .fast), 120, "\(name): a quick scroll")
                XCTAssertEqual(state(in: app)["through"], 0, "\(name): a scroll pressed something")
            }
            XCTAssertLessThan(typical[0], 40, "\(place): it scrolls at all")
            XCTAssertLessThan(typical[1] - typical[0], 10, "\(place): a stop takes something away from a scroll")
        }
    }
    
    /// A pull at the sheet goes through too.
    func testAPullClosesTheSheet() {
        let app = launch(place: "sheet", time: Self.long)
        element("all", in: app).tap()
        let start = element("state", in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.01, thenDragTo: start.withOffset(.init(dx: 0, dy: 500)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(element("state", in: app).waitForNonExistence(timeout: 5))
    }
    
    func testTwoFingers() throws {
        for place in Self.places {
            let app = launch(place: place, time: Self.long)
            let row = element("button-0-left", in: app).frame.union(element("button-0-right", in: app).frame)
            let (left, right) = (CGPoint(x: row.minX + 30, y: row.midY), CGPoint(x: row.maxX - 30, y: row.midY))
            try WitlyFingers.play([.tap(left, at: 0), .tap(right, at: 0)])
            let first = state(in: app)
            let through = first["through"] ?? 0
            XCTAssertGreaterThan(through, 0, "\(place): without a stop two fingers press")
            
            element("rows", in: app).tap()
            try WitlyFingers.play([.tap(left, at: 0), .tap(right, at: 0)])
            XCTAssertEqual(state(in: app)["through"], through, "\(place): two at once")
            try WitlyFingers.play([.init(down: 0, at: left, up: 1), .tap(right, at: 0.3), .tap(right, at: 0.6)])
            XCTAssertEqual(state(in: app)["through"], through, "\(place): taps beside a finger that rests")
            XCTAssertEqual(state(in: app)["pressed"], first["pressed"], "\(place): a button looked pressed")
            
            let before = state(in: app)["offset"] ?? 0
            let start = CGPoint(x: left.x, y: app.frame.maxY - 250)
            try WitlyFingers.play([.init(down: 0, at: start, to: .init(x: start.x, y: start.y - 150), up: 1),
                                   .tap(.init(x: right.x, y: app.frame.maxY - 200), at: 0.4)])
            let after = state(in: app)
            XCTAssertEqual(after["through"], through, "\(place): a tap beside a finger that scrolls")
            XCTAssertGreaterThan((after["offset"] ?? 0) - before, 80, "\(place): one of two fingers scrolls")
        }
    }
    
    /// By the time of our questions.
    func testItEnds() throws {
        for place in Self.places {
            let app = launch(place: place)
            let (stop, row) = (middle(of: element("rows", in: app)), middle(of: element("gesture-0", in: app)))
            func through() -> Int? {
                state(in: app)["through"]
            }
            
            for gap in [0.65, 0.5, 0.3] {
                try checkStopped([stop, row], every: gap, in: app, "\(place): a tap \(gap) s after the first")
            }
            // Each of them starts the time again.
            try checkStopped([stop, row, row, row], every: 0.5, in: app, "\(place): taps that come again and again")
            var count = through() ?? 0
            // The time starts once the app has heard of the first tap, which can take a moment.
            try WitlyFingers.play([.tap(stop, at: 0), .tap(row, at: 1.5)])
            count += 1
            XCTAssertEqual(through(), count, "\(place): a tap after the time has to count")
            
            Thread.sleep(forTimeInterval: 1)
            try WitlyFingers.play([.tap(stop, at: 0), .init(down: 0.3, at: row, up: 3)])
            XCTAssertEqual(through(), count, "\(place): held over the end")
            Thread.sleep(forTimeInterval: 1)
            element("gesture-0", in: app).tap()
            XCTAssertEqual(through(), count + 1, "\(place): after a long hold a tap has to count")
            
            element("rows", in: app).tap()
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 1)
            app.activate()
            Thread.sleep(forTimeInterval: 1.5)
            element("gesture-0", in: app).tap()
            XCTAssertEqual(through(), count + 2, "\(place): after the app was away a tap has to count")
        }
    }
    
    /// None of the taps after the first one may count. A busy Mac can play them later than it was asked to, and one that comes 0.7 seconds after the
    /// one before it counts rightly. So this goes by when each finger went down in the app, and only then tries again. Whatever counts although
    /// all of them came in time is a fault, at the first try.
    private func checkStopped(_ points: [CGPoint], every gap: Double, in app: XCUIApplication, _ message: String) throws {
        for _ in 0..<4 {
            let before = state(in: app)["through"]
            try WitlyFingers.play(points.enumerated().map { .tap($1, at: Double($0) * gap) })
            // Until it is over, and for a tap that counts late.
            Thread.sleep(forTimeInterval: 1)
            let after = state(in: app)["through"]
            let downs = element("downs", in: app).label.split(separator: " ").compactMap { Int($0) }.suffix(points.count)
            XCTAssertEqual(downs.count, points.count, "\(message): the app has to say when each finger went down")
            let gaps = zip(downs.dropFirst(), downs).map { $0 - $1 }
            guard let longest = gaps.max(), longest >= 700 else {
                XCTAssertEqual(after, before, "\(message), \(gaps) ms apart")
                return
            }
            note("\(message): played \(gaps) ms apart, so this try proves nothing")
        }
        XCTFail("\(message): this Mac never played the taps in time")
    }
    
    // MARK: - At the end of the message field
    
    func testASecondTapOnSendRecordsNothing() throws {
        try checkSend(hasNewLook: true)
    }
    
    func testASecondTapOnSendInTodaysLook() throws {
        try checkSend(hasNewLook: false)
    }
    
    /// Send of our bar comes to the place of the microphone, and sends while it records.
    func testASecondTapOnTheMicrophoneSendsNothing() throws {
        let app = launchSend(hasNewLook: true)
        // A recording of about 1.5 seconds goes out with one tap.
        try checkSecondTap("microphone-new", in: app, counts: "voices", rest: 1, calm: 1.6) { microphone(in: app) }
    }
    
    func testASecondTapOnTheMicrophoneInTodaysLookStopsNothing() throws {
        let app = launchSend(hasNewLook: false)
        try checkSecondTap("microphone-today", in: app, counts: "stopped", rest: 1, calm: 1.6) { microphone(in: app) }
    }
    
    /// In our bar "Stop" has a place of its own.
    func testASecondTapOnStopInTodaysLookSendsNothing() throws {
        let app = launchSend(hasNewLook: false)
        try checkSecondTap("stop-today", in: app, counts: "voices") {
            let point = microphone(in: app)
            app.coordinate(at: point).tap()
            XCTAssertTrue(discard(in: app).waitForExistence(timeout: 5), "It records")
            // Until Stop takes a tap.
            Thread.sleep(forTimeInterval: 1.5)
            return point
        }
    }
    
    /// One of them starts a recording, once the microphone has rested. The next ones must not stop or send it.
    func testTapsThatGoOnSendNoRecording() throws {
        for hasNewLook in [true, false] {
            let app = launchSend(hasNewLook: hasNewLook)
            let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            for count in [3, 4, 5] {
                let name = "\(count)-taps-\(hasNewLook ? "new" : "today")"
                var isProved = false
                for _ in 0..<4 where !isProved {
                    let before = state(in: app)
                    let point = writeText(in: app)
                    try WitlyFingers.play((0..<count).map { .tap(point, at: Double($0) * 0.8) })
                    Thread.sleep(forTimeInterval: 1)
                    let after = state(in: app)
                    attach(app, name)
                    XCTAssertEqual(after["sent"], before["sent"].map { $0 + 1 }, "\(name): the text goes out once")
                    let fingers = Array(downs(in: app).suffix(count))
                    XCTAssertEqual(fingers.count, count, "\(name): the app has to say when each finger went down")
                    let gaps = zip(fingers.dropFirst(), fingers).map { $0 - $1 }
                    // A calmer tap counts rightly, and so does one three seconds after the recording shows, which the second finger starts at the soonest.
                    isProved = gaps.allSatisfy { $0 < 1000 } && gaps.dropFirst().reduce(0, +) < 3000
                    if isProved {
                        XCTAssertEqual(after["voices"], before["voices"], "\(name), \(gaps) ms apart: a recording goes out")
                        XCTAssertEqual(after["stopped"], before["stopped"], "\(name), \(gaps) ms apart: a recording is stopped")
                    } else {
                        note("\(name): played \(gaps) ms apart, so this try proves nothing")
                    }
                    discardIfShown(in: app, name)
                }
                XCTAssertTrue(isProved, "\(name): this Mac never played the taps in time")
            }
        }
    }
    
    /// The recorder needs half a second here. The second finger goes down on the microphone before that, and lifts once the recording shows.
    func testAFingerThatIsDownWhenTheRecordingShowsDoesNothing() throws {
        for hasNewLook in [true, false] {
            let name = "held-\(hasNewLook ? "new" : "today")"
            let app = launchSend(hasNewLook: hasNewLook, recorderTime: 500)
            var isProved = false
            for _ in 0..<4 where !isProved {
                let point = microphone(in: app)
                let before = state(in: app)
                try WitlyFingers.play([.tap(point, at: 0), .init(down: 0.35, at: point, up: 0.9)])
                Thread.sleep(forTimeInterval: 1)
                let after = state(in: app)
                attach(app, name)
                let fingers = downs(in: app).suffix(2)
                let time = try XCTUnwrap(fingers.last) - XCTUnwrap(fingers.first)
                XCTAssertEqual(after["stopped"], before["stopped"], "\(name): a finger that went down after \(time) ms stops the recording")
                XCTAssertEqual(after["voices"], before["voices"], "\(name): a finger that went down after \(time) ms sends the recording")
                // The recording can't show sooner than half a second after the first finger.
                isProved = time < 500
                if !isProved {
                    note("\(name): the second finger came after \(time) ms, so this try proves nothing")
                }
                XCTAssertTrue(discard(in: app).waitForExistence(timeout: 5), "\(name): it still records")
                if !hasNewLook {
                    // A tap that is meant.
                    app.coordinate(at: point).tap()
                    XCTAssertEqual(state(in: app)["stopped"], before["stopped"].map { $0 + 1 }, name)
                }
                discard(in: app).tap()
                XCTAssertTrue(discard(in: app).waitForNonExistence(timeout: 5), name)
                Thread.sleep(forTimeInterval: 1)
            }
            XCTAssertTrue(isProved, "\(name): this Mac never played the second finger in time")
        }
    }
    
    private func checkSend(hasNewLook: Bool) throws {
        let app = launchSend(hasNewLook: hasNewLook)
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        var written = 0
        try checkSecondTap("send-\(hasNewLook ? "new" : "today")", in: app, counts: "recorded") {
            XCTAssertEqual(state(in: app)["sent"], written, "Each message goes out once")
            written += 1
            return writeText(in: app)
        }
        XCTAssertEqual(state(in: app)["sent"], written, "Each message goes out once")
    }
    
    /// - Returns: where Send is. The field has to have the cursor.
    private func writeText(in app: XCUIApplication) -> CGPoint {
        app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch.typeText("on my way")
        let send = app.buttons[A11yIdentifiers.roomScreen.sendButton].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        // Until the last letter is there, and with it the place of the button.
        Thread.sleep(forTimeInterval: 1)
        return middle(of: send)
    }
    
    /// Back to the message field, until nothing rests any more.
    private func discardIfShown(in app: XCUIApplication, _ name: String) {
        if discard(in: app).exists {
            discard(in: app).tap()
            XCTAssertTrue(discard(in: app).waitForNonExistence(timeout: 5), name)
        }
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// Taps twice at the same point. The second tap counts nothing until the rest is over, and a calm one counts. This too goes by when the
    /// fingers went down in the app: a second one that comes sooner after the first than the rest is long is always within it, as that begins
    /// only with what the first one does.
    /// - Parameters:
    ///   - key: what the second tap would count if it came through.
    ///   - rest: how long it is, in seconds.
    ///   - calm: how long after the first one a tap counts.
    ///   - ready: makes what is tapped first, and says where it is.
    private func checkSecondTap(_ name: String, in app: XCUIApplication, counts key: String, rest: Double = 0.7, calm: Double = 1,
                                ready: () -> CGPoint) throws {
        /// - Returns: how long after the first finger the second one came, in milliseconds, and whether it counted.
        func tapTwice(every gap: Double) throws -> (time: Int, hasCounted: Bool) {
            let point = ready()
            let before = try XCTUnwrap(state(in: app)[key], name)
            try WitlyFingers.play([.tap(point, at: 0), .tap(point, at: gap)])
            Thread.sleep(forTimeInterval: 1)
            let count = try XCTUnwrap(state(in: app)[key], name) - before
            XCTAssertLessThanOrEqual(count, 1, name)
            let fingers = downs(in: app).suffix(2)
            let time = try XCTUnwrap(fingers.last) - XCTUnwrap(fingers.first)
            attach(app, "\(name)-\(time)")
            discardIfShown(in: app, name)
            return (time, count > 0)
        }
        
        for gap in [0.35, 0.5, 0.65, 0.8] where gap < rest {
            var isProved = false
            for _ in 0..<4 where !isProved {
                let (time, hasCounted) = try tapTwice(every: gap)
                if Double(time) < rest * 1000 {
                    XCTAssertFalse(hasCounted, "\(name): a second tap after \(time) ms counts as \(key)")
                    isProved = true
                } else {
                    note("\(name): played after \(time) ms and not \(gap) s, so this try proves nothing")
                }
            }
            XCTAssertTrue(isProved, "\(name): this Mac never played a tap \(gap) s after the first")
        }
        
        // One that is meant. On a busy Mac the first one can do its work so late that the rest isn't over yet.
        for _ in 0..<4 {
            let (time, hasCounted) = try tapTwice(every: calm)
            if hasCounted {
                return
            }
            note("\(name): a tap after \(time) ms didn't count")
        }
        XCTFail("\(name): no tap \(calm) s after the first has counted")
    }
    
    /// - Parameter recorderTime: how long the recorder needs to start, in milliseconds.
    private func launchSend(hasNewLook: Bool, recorderTime: Int? = nil) -> XCUIApplication {
        let isOn = hasNewLook ? "1" : "0"
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-send", "WITLY_DOWNS": "1",
                                 "WITLY_LOOK": isOn, "WITLY_IDEA_CARD": isOn, "WITLY_PLUS": isOn]
            .merging(recorderTime.map { ["WITLY_RECORDER": String($0)] } ?? [:]) { $1 }
        app.launch()
        XCTAssertTrue(app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch.waitForExistence(timeout: 20))
        // Until the chat stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func microphone(in app: XCUIApplication) -> CGPoint {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Record voice message'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        return middle(of: button)
    }
    
    /// The bin of a voice message, in both looks.
    private func discard(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'witly-voice-discard' OR label == 'Delete'")).firstMatch
    }
    
    // MARK: - Our question card
    
    /// The answer counts at once, the page below takes no tap, and it scrolls at once.
    func testAfterAnAnswer() throws {
        for place in ["page", "sheet"] {
            let app = launch(place: place)
            let row = middle(of: element("gesture-1", in: app))
            var count = 0
            for gap in [0.65, 0.5, 0.3] {
                try WitlyFingers.play([.tap(ask("Count", in: app), at: 0), .tap(row, at: gap)])
                count += 1
                XCTAssertEqual(state(in: app)["through"], count, "\(place): only the answer, with a tap \(gap) s after it")
                XCTAssertFalse(question(in: app).exists, place)
                Thread.sleep(forTimeInterval: 1)
            }
            
            let before = state(in: app)["offset"] ?? 0
            try WitlyFingers.play([.tap(ask("Count", in: app), at: 0),
                                   .init(down: 0.3, at: row, to: .init(x: row.x, y: row.y - 100), up: 0.9)])
            count += 1
            let after = state(in: app)
            XCTAssertGreaterThan((after["offset"] ?? 0) - before, 70, "\(place): the first scroll after the answer")
            XCTAssertEqual(after["through"], count, "\(place): a scroll after the answer pressed something")
        }
    }
    
    /// While somebody keeps tapping, the taps rest for 0.7 seconds more each time. What was chosen doesn't wait for that.
    func testMoreTapsDoNotPutOffTheAnswer() throws {
        let app = launch(place: "page")
        let row = middle(of: element("gesture-1", in: app))
        try WitlyFingers.play([.tap(ask("Count", in: app), at: 0), .tap(row, at: 0.5), .tap(row, at: 1), .tap(row, at: 1.5)])
        // At once: 0.7 seconds after the last tap it would have counted in any case.
        let label = element("state", in: app).label
        XCTAssertTrue(label.hasPrefix("through 1 "), label)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(state(in: app)["through"], 1, "Only once")
    }
    
    /// The card fades for 0.15 seconds before the answer is carried out. Here its page goes in that time.
    func testAnAnswerCountsIfThePageGoes() {
        let app = launch(place: "leaving", waitsFor: "ask")
        app.coordinate(at: ask("Count", in: app)).tap()
        XCTAssertTrue(element("state", in: app).waitForExistence(timeout: 5), "The page goes")
        // It is done within a second.
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(state(in: app)["through"], 1)
        XCTAssertFalse(question(in: app).exists)
        // A card that stayed without being seen would take this tap.
        element("beside", in: app).tap()
        XCTAssertEqual(state(in: app)["through"], 2, "A tap on the page that is left has to count")
    }
    
    /// It is shown once the first card has closed, and both answers count.
    func testAQuestionThatComesDuringTheFadeIsShown() {
        let app = launch(place: "asking")
        app.coordinate(at: ask("Count", in: app)).tap()
        XCTAssertTrue(question(in: app).staticTexts["Count ten more?"].waitForExistence(timeout: 5), "The second question is shown")
        // Until it takes an answer.
        Thread.sleep(forTimeInterval: 1)
        question(in: app).buttons["Count ten"].firstMatch.tap()
        XCTAssertTrue(question(in: app).waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(state(in: app)["through"], 11, "Each answer counts once")
        element("beside", in: app).tap()
        XCTAssertEqual(state(in: app)["through"], 12, "Nothing is left over the page")
    }
    
    /// As quickly as a test can tap. Nothing says how quickly that is, often about 0.4 seconds.
    func testQuickTapsAfterAnAnswer() {
        let app = launch(place: "page")
        for _ in 0..<3 {
            let answer = app.coordinate(at: ask("Cancel", in: app))
            let row = app.coordinate(at: middle(of: element("gesture-1", in: app)))
            let start = ProcessInfo.processInfo.systemUptime
            answer.tap()
            let end = ProcessInfo.processInfo.systemUptime
            row.tap()
            let gap = max(end - start, ProcessInfo.processInfo.systemUptime - end)
            note("The second tap came after about \(gap) s")
            // A slower one may count.
            if gap < 0.65 {
                XCTAssertEqual(state(in: app)["through"], 0, "A tap after about \(gap) s")
                return
            }
            _ = app.wait(for: .runningForeground, timeout: 1)
            app.terminate()
            app.launch()
            XCTAssertTrue(element("state", in: app).waitForExistence(timeout: 20))
        }
        note("This Mac taps too slowly, so this proved nothing")
    }
    
    // MARK: - The questions of iOS
    
    /// The page before the backup is deleted, where "Delete" comes up over the button that asks. Run it on an iPhone SE, with the largest text.
    /// Nothing is deleted here, but the page closes.
    func testALateTapDoesNotAnswerAQuestionOfIOS() throws {
        for size in ["UICTContentSizeCategoryAccessibilityXXXL", "UICTContentSizeCategoryL"] {
            let app = launchDeletion(size: size)
            let opener = bringUp(deleteButton(in: app), in: app)
            let places = answers(in: app, openedAt: opener)
            attach(app, "question-\(size)")
            XCTAssertNotNil(places["Delete"], size)
            for (name, answer) in places.sorted(by: { $0.key < $1.key }) {
                for gap in [0.3, 0.45, 0.6, 0.7, 0.8, 0.9] {
                    try WitlyFingers.play([.tap(opener, at: 0), .tap(answer, at: gap)])
                    XCTAssertTrue(systemQuestion(in: app).waitUntilItTakesAnswers(), "\(size): \(name) after \(gap) s answered")
                    guard systemQuestion(in: app).exists else { return }
                    systemQuestion(in: app).buttons["Cancel"].firstMatch.tap()
                    XCTAssertTrue(systemQuestion(in: app).waitForNonExistence(timeout: 5), "\(size): after its time Cancel has to count")
                    XCTAssertTrue(deleteButton(in: app).exists, "\(size): Cancel changes nothing")
                }
            }
            app.coordinate(at: opener).tap()
            XCTAssertTrue(systemQuestion(in: app).waitUntilItTakesAnswers())
            systemQuestion(in: app).buttons["Delete"].firstMatch.tap()
            XCTAssertTrue(deleteButton(in: app).waitForNonExistence(timeout: 5), "\(size): after its time Delete has to count")
        }
    }
    
    /// Or the test above proves nothing.
    func testWithoutTheRestALateTapAnswersAQuestionOfIOS() throws {
        let app = launchDeletion(size: "UICTContentSizeCategoryAccessibilityXXXL", settings: ["WITLY_LATE_ANSWERS": "1"])
        let opener = bringUp(deleteButton(in: app), in: app)
        let answer = try XCTUnwrap(answers(in: app, openedAt: opener)["Delete"])
        for gap in [0.6, 0.7, 0.8] {
            try WitlyFingers.play([.tap(opener, at: 0), .tap(answer, at: gap)])
            if deleteButton(in: app).waitForNonExistence(timeout: 2) {
                note("Without it a tap after \(gap) s answers")
                return
            }
            systemQuestion(in: app).buttons["Cancel"].firstMatch.tap()
            XCTAssertTrue(systemQuestion(in: app).waitForNonExistence(timeout: 5))
        }
        XCTFail("No late tap has answered")
    }
    
    /// Somebody who can't help tapping again and again isn't locked out: after three seconds at most a tap counts.
    func testAQuestionOfIOSNeverStaysDead() throws {
        let app = launchDeletion(size: "UICTContentSizeCategoryAccessibilityXXXL")
        let opener = bringUp(deleteButton(in: app), in: app)
        let answer = try XCTUnwrap(answers(in: app, openedAt: opener)["Delete"])
        try WitlyFingers.play([.tap(opener, at: 0)] + stride(from: 0.6, through: 3.6, by: 0.5).map { .tap(answer, at: $0) })
        XCTAssertTrue(deleteButton(in: app).waitForNonExistence(timeout: 3))
    }
    
    // MARK: - The red button of our sheet
    
    /// Before a device is signed out. The page is scrolled until what opens the sheet lies where "Sign out" comes up. Run it on an iPhone SE.
    func testTheRedButtonOfOurSheetWaitsUnderTheFirstTap() throws {
        for gap in [0.7, 1, 1.3] {
            try checkSecondTap(after: gap, counts: false)
        }
        try checkSecondTap(after: 1.7, counts: true)
    }
    
    /// Or the test above proves nothing.
    func testWithoutTheRestALateTapAnswersOurSheet() throws {
        try checkSecondTap(after: 1.3, counts: true, settings: ["WITLY_LATE_ANSWERS": "1"])
    }
    
    /// This goes by when each finger went down in the app, as `checkStopped` does. A tap that was stopped has to have come in time, or the try
    /// proves nothing. One that came in time and counts is a fault at the first try. One that should count gets more tries, as a busy app can open
    /// the sheet late, and then the time starts late too.
    private func checkSecondTap(after gap: Double, counts: Bool, settings: [String: String] = [:]) throws {
        for _ in 0..<4 {
            let app = launchDevices(settings: settings)
            let opener = try openerUnderTheRedButton(in: app)
            let count = downs(in: app).count
            try WitlyFingers.play([.tap(opener, at: 0), .tap(opener, at: gap)])
            let hasCounted = goneNote(in: app).waitForExistence(timeout: 4)
            if hasCounted {
                XCTAssertTrue(confirm(in: app).waitForNonExistence(timeout: 5), "The answer closes the sheet")
            } else {
                // A busy Mac can bring it up late. While it signs out the button says something else.
                XCTAssertTrue(signOutButton(in: app).waitForExistence(timeout: 5), "Without an answer the sheet has to be open and ask")
                closeDevices(in: app)
            }
            let fingers = downs(in: app).dropFirst(count).prefix(2)
            XCTAssertEqual(fingers.count, 2, "The app has to say when each finger went down")
            guard let first = fingers.first, let second = fingers.last else { return }
            let time = second - first
            app.terminate()
            
            if counts {
                if hasCounted {
                    return
                }
                note("A tap after \(time) ms didn't count")
            } else if time < 1500 {
                XCTAssertFalse(hasCounted, "A tap after \(time) ms answered")
                return
            } else {
                note("Played after \(time) ms and not \(gap) s, so this try proves nothing")
            }
        }
        XCTFail(counts ? "No tap after \(gap) s has counted" : "This Mac never played a tap \(gap) s after the first")
    }
    
    // MARK: - Helpers
    
    private func launchDeletion(size: String, settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "deleteBackup"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
        app.launch()
        XCTAssertTrue(deleteButton(in: app).waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func launchDevices(settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "devices",
                                 "WITLY_DOWNS": "1"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(signOutRow(in: app).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func signOutRow(in app: XCUIApplication) -> XCUIElement {
        app.buttons["witly-devices-sign_out_others"].firstMatch
    }
    
    private func confirm(in app: XCUIApplication) -> XCUIElement {
        app.buttons["witly-devices-confirm"].firstMatch
    }
    
    /// A point that is on the row, and on "Sign out" once the sheet is open.
    private func openerUnderTheRedButton(in app: XCUIApplication) throws -> CGPoint {
        let row = signOutRow(in: app)
        app.coordinate(at: bringUp(row, in: app)).tap()
        XCTAssertTrue(confirm(in: app).waitForExistence(timeout: 5))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "red-button")
        let red = confirm(in: app).frame.intersection(app.frame)
        closeDevices(in: app)
        for _ in 0..<4 {
            let both = row.frame.intersection(red)
            if !both.isNull, both.height > 24 {
                return .init(x: both.midX, y: both.midY)
            }
            let way = max(-200, min(200, red.midY - row.frame.midY))
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(.init(dx: 0, dy: way)), withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("The row can't be brought to where \"Sign out\" comes up: \(row.frame), \(red)")
        throw XCTSkip("So this proves nothing")
    }
    
    private func closeDevices(in app: XCUIApplication) {
        let cancel = app.buttons["Cancel"].firstMatch
        for _ in 0..<4 where !cancel.isHittable {
            app.swipeUp()
        }
        cancel.tap()
        XCTAssertTrue(confirm(in: app).waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
    }
    
    /// While it asks.
    private func signOutButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "witly-devices-confirm", "Sign out")).firstMatch
    }
    
    /// The proof of an answer: the page says it only then, as the made-up server knows of no such device.
    private func goneNote(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts["That device is no longer signed in."].firstMatch
    }
    
    /// When each finger went down, in milliseconds after the first one that the page knows of. Only while no sheet lies over the page.
    private func downs(in app: XCUIApplication) -> [Int] {
        let label = element("downs", in: app)
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        return label.label.split(separator: " ").compactMap { Int($0) }
    }
    
    private func deleteButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons[A11yIdentifiers.secureBackupKeyBackupScreen.deleteKeyStorage].firstMatch
    }
    
    private func systemQuestion(in app: XCUIApplication) -> XCUIElement {
        app.alerts.firstMatch
    }
    
    /// With large text it stands below what fits on the screen.
    /// - Returns: its middle.
    private func bringUp(_ button: XCUIElement, in app: XCUIApplication) -> CGPoint {
        for _ in 0..<6 where !button.isHittable || button.frame.maxY > app.frame.maxY + 0.5 {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertLessThanOrEqual(button.frame.maxY, app.frame.maxY + 0.5, "The whole button has to be there, or this proves nothing")
        return middle(of: button)
    }
    
    /// Opens the question, looks where its answers are, and closes it.
    /// - Returns: only those that a finger reaches. With the largest text the last one can stand below what fits.
    private func answers(in app: XCUIApplication, openedAt opener: CGPoint) -> [String: CGPoint] {
        app.coordinate(at: opener).tap()
        let question = systemQuestion(in: app)
        XCTAssertTrue(question.waitUntilItTakesAnswers())
        let places = ["Delete", "Cancel"].reduce(into: [String: CGPoint]()) { places, name in
            let button = question.buttons[name].firstMatch
            if button.isHittable {
                places[name] = middle(of: button)
            }
        }
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        return places
    }
    
    private func launch(place: String, time: Int? = nil, waitsFor name: String = "state") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "lateTaps",
                                 "WITLY_PLACE": place].merging(time.map { ["WITLY_TIME": String($0)] } ?? [:]) { $1 }
        app.launch()
        XCTAssertTrue(element(name, in: app).waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    /// Opens the question and waits until it takes an answer.
    /// - Returns: where this answer is.
    private func ask(_ answer: String, in app: XCUIApplication) -> CGPoint {
        element("ask", in: app).tap()
        XCTAssertTrue(question(in: app).waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        return middle(of: question(in: app).buttons[answer].firstMatch)
    }
    
    private func question(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-question"].firstMatch
    }
    
    /// Of a menu that is open.
    private func entry(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Opened"].firstMatch
    }
    
    private func element(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["late-\(name)"].firstMatch
    }
    
    /// A switch only reacts at its end.
    private func tap(_ kind: String, in app: XCUIApplication) {
        element(kind, in: app).coordinate(withNormalizedOffset: .init(dx: kind.hasPrefix("toggle") ? 0.94 : 0.5, dy: 0.5)).tap()
    }
    
    private func drag(by distance: CGFloat, _ velocity: XCUIGestureVelocity, in app: XCUIApplication) {
        let start = element("gesture-1", in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.01, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: velocity, thenHoldForDuration: 0.3)
    }
    
    private func middle(of element: XCUIElement) -> CGPoint {
        .init(x: element.frame.midX, y: element.frame.midY)
    }
    
    /// "through 1 pressed 2" and so on, once it has been drawn.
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

private extension XCUIApplication {
    func coordinate(at point: CGPoint) -> XCUICoordinate {
        coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: point.x, dy: point.y))
    }
}
