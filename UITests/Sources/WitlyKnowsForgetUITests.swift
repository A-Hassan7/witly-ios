//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The checks before Forget and Off in the new look, with the largest text. The answers are made up, and nothing real is deleted.
@MainActor
final class WitlyKnowsForgetUITests: XCTestCase {
    /// A failure that ends a test skips its `defer`, and the next tests would run on a phone on its side.
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testEverythingThatIsForgottenCanBeRead() {
        checkThatAllIsReadBeforeTheButtons(screen: "knowsForgetChat", name: "forget", count: "2 lines about you", last: "Some older Ask Witly answers")
    }
    
    func testWhatTurningOffDeletesCanBeRead() {
        checkThatAllIsReadBeforeTheButtons(screen: "knowsTurnOff", name: "off", count: "The 12 things", last: "You can turn it on again",
                                           others: ["3 saved Ask Witly answers", "Ask Witly conversations"])
    }
    
    /// With the largest text a person can stop right before the buttons, with only the edge of the red one on the screen, under the fade.
    func testAHiddenButtonOfTurnOffTakesNoTap() {
        checkThatAHiddenButtonTakesNoTap(screen: "knowsTurnOff", button: "witly-off-confirm", last: "You can turn it on again", fade: 30)
    }
    
    /// Its first line alone takes no tap, also where that is drawn in full.
    func testTheRedButtonOfTurnOffTakesATapOnceItsWordsShow() {
        continueAfterFailure = false
        let app = open("knowsTurnOff", size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons["witly-off-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let edge = app.frame.maxY
        func tap(at y: CGFloat) {
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: confirm.frame.midX, dy: y)).tap()
        }
        
        // The fade is 30 high, so the middle of the title is three quarters drawn here, and its last line not at all.
        let height = confirm.frame.height
        XCTAssertGreaterThan(height, 105, "It has to have more than one line, or this proves nothing")
        bring(confirm, to: edge - 22 - height / 2, in: app)
        XCTAssertEqual(confirm.frame.midY, edge - 22, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "knowsTurnOff-Without-Words")
        tap(at: confirm.frame.midY - height / 4)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(confirm.exists && confirm.isEnabled, "It was pressed before its last line could be read.")
        
        // The middle of the last line is about 40 above the end of the button, so about 26 above the edge.
        bring(confirm, to: edge + 14 - height, in: app)
        XCTAssertEqual(confirm.frame.maxY, edge + 14, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "knowsTurnOff-With-Words")
        tap(at: confirm.frame.midY)
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
    }
    
    func testAHiddenButtonOfForgetEverythingTakesNoTap() {
        checkThatAHiddenButtonTakesNoTap(screen: "knowsForgetChat", button: "witly-forget-confirm", last: "Some older Ask Witly answers", fade: 72)
    }
    
    /// "Forget" has one line only.
    func testAHiddenButtonOfForgetTakesNoTap() {
        checkThatAHiddenButtonTakesNoTap(screen: "knowsForget", button: "witly-forget-confirm", last: "Some older Ask Witly answers")
    }
    
    /// The fade goes when the page comes to its end, and must not change where that is.
    func testTurnOffEndsInOnePlace() {
        checkThatItEndsInOnePlace(screen: "knowsTurnOff", name: "off", padding: 8)
    }
    
    func testForgetEverythingEndsInOnePlace() {
        checkThatItEndsInOnePlace(screen: "knowsForgetChat", name: "forget", padding: 12)
    }
    
    func testForgetEndsInOnePlace() {
        checkThatItEndsInOnePlace(screen: "knowsForget", name: "forget", padding: 12)
    }
    
    /// Only at the accessibility sizes do they scroll.
    func testTheButtonsStayInViewWithLargeText() {
        for (screen, name, isNewLook) in [("knowsForgetChat", "forget", true), ("knowsTurnOff", "off", true),
                                          ("knowsForgetChat", "forget", false), ("knowsTurnOff", "off", false)] {
            let app = open(screen, size: "UICTContentSizeCategoryXXXL", isNewLook: isNewLook)
            let confirm = app.buttons["witly-\(name)-confirm"]
            let keep = app.buttons["witly-\(name)-keep"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 10))
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            // In both looks the text fades above the buttons while there is more.
            attach(app, "\(screen)-XXXL\(isNewLook ? "" : "-Today")")
            XCTAssertTrue(confirm.isHittable, screen)
            XCTAssertTrue(keep.isHittable, screen)
            XCTAssertLessThanOrEqual(keep.frame.maxY, app.frame.maxY + 0.5, screen)
            let place = confirm.frame
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(confirm.frame.minY, place.minY, accuracy: 1, screen)
        }
    }
    
    /// The buttons go into the text when the phone is turned, and out of it again. The page stays where it was, and doesn't go back to its top.
    func testThePageKeepsItsPlaceWhenThePhoneIsTurned() {
        continueAfterFailure = false
        for isNewLook in [true, false] {
            XCUIDevice.shared.orientation = .portrait
            let app = open("knowsForgetChat", size: "UICTContentSizeCategoryXXXL", isNewLook: isNewLook)
            let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Forget everything from your chat'")).firstMatch
            XCTAssertTrue(app.buttons["witly-forget-confirm"].waitForExistence(timeout: 10))
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            let top = title.frame.minY
            app.swipe(.up)
            app.swipe(.up)
            Thread.sleep(forTimeInterval: 1)
            // On an iPhone 17 there are only 87 points to scroll.
            XCTAssertLessThan(title.frame.minY, top - 60, "It has to scroll, or this proves nothing")
            
            XCUIDevice.shared.orientation = .landscapeLeft
            Thread.sleep(forTimeInterval: 2)
            XCTAssertLessThan(title.frame.minY, 0, "On its side it is back at its top")
            XCUIDevice.shared.orientation = .portrait
            Thread.sleep(forTimeInterval: 2)
            XCTAssertLessThan(title.frame.minY, top - 50, "Upright it is back at its top")
        }
    }
    
    // MARK: - Helpers
    
    /// Whether all of a sentence could be read while the page scrolled. Where it fits on the page with room to spare it has to be seen whole. On an
    /// iPhone SE it can be too high for that: then its first line and later its last have to be seen whole.
    private struct Reading {
        /// In the largest text.
        private static let lineHeight: CGFloat = 77
        /// More than the page moves in a small step, so that no step can skip where the whole sentence shows.
        private static let spare: CGFloat = 50
        
        private(set) var fits = true
        private(set) var wasRead = false
        private var wasFirstLineSeen = false
        
        /// The text shows between `start` and `end`. Frames that touch can be off by less than half a point.
        mutating func look(at sentence: CGRect, from start: CGFloat, to end: CGFloat) {
            let (start, end) = (start - 0.5, end + 0.5)
            fits = sentence.height + Self.spare <= end - start
            if fits {
                wasRead = wasRead || (sentence.minY >= start && sentence.maxY <= end)
            } else {
                wasFirstLineSeen = wasFirstLineSeen || (sentence.minY >= start && sentence.minY + Self.lineHeight <= end)
                wasRead = wasRead || (wasFirstLineSeen && sentence.maxY - Self.lineHeight >= start && sentence.maxY <= end)
            }
        }
    }
    
    /// The fade at the lower edge, and the room for the home indicator below it.
    private static let lowerEdge: CGFloat = 72 + 34
    
    /// - Parameters:
    ///   - name: What the identifiers of the buttons have in them.
    ///   - others: How more sentences begin that have to be read, from the top to the bottom.
    private func checkThatAllIsReadBeforeTheButtons(screen: String, name: String, count: String, last: String, others: [String] = []) {
        continueAfterFailure = false
        let app = open(screen, size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons["witly-\(name)-confirm"]
        let keep = app.buttons["witly-\(name)-keep"]
        func text(_ start: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        }
        let line = text(count)
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "\(screen)-Top")
        XCTAssertGreaterThanOrEqual(confirm.frame.minY, app.frame.maxY - 0.5, "Nothing can be deleted before the text above has come by.")
        
        // What is scrolled away ends at the top of this.
        let page = app.scrollViews.containing(NSPredicate(format: "label BEGINSWITH %@", count)).firstMatch
        
        // Slowly and short, so that every line comes by. The sentence with the count is up to seven lines high, so on a small iPhone
        // there are only a few points where all of it can be read: close to them it goes in small steps.
        var (counted, ending) = (Reading(), Reading())
        var othersRead = others.map { _ in Reading() }
        func look() -> CGFloat {
            let (start, end) = (max(page.frame.minY, 0), min(page.frame.maxY, app.frame.maxY) - Self.lowerEdge)
            counted.look(at: line.frame, from: start, to: end)
            ending.look(at: text(last).frame, from: start, to: end)
            for (index, other) in others.enumerated() {
                othersRead[index].look(at: text(other).frame, from: start, to: end)
            }
            return end
        }
        var way = 45 * 0.2
        while way > 0 {
            let end = look()
            guard keep.frame.maxY > app.frame.maxY else { break }
            let isClose = ([(counted, line), (ending, text(last))] + zip(othersRead, others.map(text))).contains { reading, sentence in
                reading.fits && !reading.wasRead && sentence.frame.maxY - end < app.frame.height * 0.25
            }
            let step = isClose ? 0.05 : 0.2
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5 - step)),
                       withVelocity: isClose ? 60 : 200, thenHoldForDuration: 0)
            way -= step
        }
        attach(app, "\(screen)-End")
        XCTAssertTrue(counted.wasRead, "All of the sentence with the count can be read on the way to the buttons.")
        for (other, reading) in zip(others, othersRead) {
            XCTAssertTrue(reading.wasRead, "All of “\(other)” can be read on the way to the buttons.")
        }
        XCTAssertTrue(ending.wasRead, "All of the last sentence can be read on the way to the buttons.")
        XCTAssertLessThanOrEqual(text(last).frame.maxY, confirm.frame.minY + 0.5, "The buttons come after the last sentence.")
        XCTAssertTrue(confirm.isHittable)
        XCTAssertTrue(keep.isHittable)
    }
    
    /// - Parameters:
    ///   - fade: how high it is, for a title of several lines: then the button is also brought to where only the last one can't be read.
    ///   - places: How far the button and the tap are above the lower edge of the screen.
    private func checkThatAHiddenButtonTakesNoTap(screen: String, button: String, last: String, fade: CGFloat? = nil,
                                                  at places: [(CGFloat, CGFloat)] = [(29, 12), (24, 18), (12, 6)]) {
        continueAfterFailure = false
        let app = open(screen, size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons[button]
        let ending = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", last)).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(ending.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let edge = app.frame.maxY
        
        if let fade {
            // The middle of the title is more than half drawn here, and that of its last line, at least 28 lower, is not.
            let middle = edge - fade / 2 - 8
            let height = confirm.frame.height
            XCTAssertGreaterThan(height, 105, "It has to have more than one line, or this proves nothing")
            bring(confirm, to: middle - height / 2, in: app)
            XCTAssertEqual(confirm.frame.midY, middle, accuracy: 4, "The button has to stand there, or this proves nothing")
            attach(app, "\(screen)-Hidden-Last-Line")
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: confirm.frame.midX, dy: confirm.frame.midY - height / 4)).tap()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(confirm.exists && confirm.isEnabled, "It was pressed before its last line could be read.")
        }
        
        for (top, tap) in places {
            bring(confirm, to: edge - top, in: app)
            XCTAssertEqual(confirm.frame.minY, edge - top, accuracy: 4, "The button has to stand there, or this proves nothing")
            let place = ending.frame
            attach(app, "\(screen)-Hidden-\(Int(top))")
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: confirm.frame.midX, dy: edge - tap)).tap()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(confirm.exists, "A tap on a button whose words can't be read pressed it.")
            XCTAssertTrue(confirm.isEnabled)
            XCTAssertEqual(ending.frame.minY, place.minY, accuracy: 1, "The page has to be as it was.")
        }
        
        // From the strip, but above where iOS takes a finger for the way to the Home Screen.
        let hasHomeIndicator = app.frame.height > app.frame.width * 2
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: confirm.frame.midX, dy: edge - (hasHomeIndicator ? 30 : 12)))
        let before = confirm.frame.minY
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -200)))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "\(screen)-Hidden-Pulled")
        XCTAssertTrue(confirm.exists)
        XCTAssertLessThan(confirm.frame.minY, before - 50, "A pull from the strip has to scroll.")
    }
    
    /// However the finger brings it there. A slow fling that only just gets there, as a fast one runs over the end and comes back, which hides it
    /// when the page can go further a moment after the fade has gone.
    /// - Parameter padding: below the last button.
    private func checkThatItEndsInOnePlace(screen: String, name: String, padding: CGFloat) {
        continueAfterFailure = false
        let app = open(screen, size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons["witly-\(name)-confirm"]
        let keep = app.buttons["witly-\(name)-keep"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        
        /// Moves the finger, and waits until the page stands again and the fade has gone.
        func place(after distance: CGFloat, velocity: XCUIGestureVelocity, rest: TimeInterval, _ name: String) -> CGFloat {
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -distance)), withVelocity: velocity, thenHoldForDuration: rest)
            Thread.sleep(forTimeInterval: 2.5)
            attach(app, "\(screen)-End-\(name)")
            return confirm.frame.minY
        }
        
        // Where the last button ends right above the room for the home indicator.
        let room: CGFloat = app.frame.height > app.frame.width * 2 ? 34 : 0
        let end = app.frame.maxY - room - padding - (keep.frame.maxY - confirm.frame.minY)
        bring(confirm, to: end + 190, in: app)
        XCTAssertEqual(confirm.frame.minY, end + 190, accuracy: 4, "The button has to stand there, or this proves nothing")
        let flung = place(after: 76, velocity: 380, rest: 0, "Flung")
        let pulled = place(after: 50, velocity: 300, rest: 0.3, "Pulled")
        let pulledAgain = place(after: 150, velocity: 300, rest: 0.3, "Pulled-Again")
        let places = "\(screen): flung \(flung), pulled \(pulled), again \(pulledAgain), by its height \(end)"
        // Not only with each other: with the room for the home indicator counted twice from the start, all three are at the same wrong end.
        for place in [flung, pulled, pulledAgain] {
            XCTAssertEqual(place, end, accuracy: 1, places)
        }
    }
    
    /// Scrolls until the upper edge of the button is there. Slowly, and the finger rests at the end, so that nothing goes on by itself.
    private func bring(_ button: XCUIElement, to y: CGFloat, in app: XCUIApplication) {
        for _ in 0..<40 {
            let way = button.frame.minY - y
            guard abs(way) > 3 else { return }
            // The first points of a drag don't scroll.
            let step = min(max(way, -250), 250) + (way > 0 ? 10 : -10)
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).withOffset(.init(dx: 0, dy: step / 2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -step)), withVelocity: abs(way) < 50 ? 60 : 300, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.3)
        }
    }
    
    private func open(_ screen: String, size: String, isNewLook: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_KNOWS": isNewLook ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
        app.launch()
        return app
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
