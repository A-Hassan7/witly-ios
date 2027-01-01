//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The checks before Forget and Off in the new look, with the largest text. The answers are made up, and nothing real is deleted.
@MainActor
final class WitlyKnowsForgetUITests: XCTestCase {
    func testEverythingThatIsForgottenCanBeRead() {
        checkThatAllIsReadBeforeTheButtons(screen: "knowsForgetChat", name: "forget", count: "2 lines about you", last: "Some older Ask Witly answers")
    }
    
    func testWhatTurningOffDeletesCanBeRead() {
        checkThatAllIsReadBeforeTheButtons(screen: "knowsTurnOff", name: "off", count: "The 12 things", last: "You can turn it on again")
    }
    
    /// With the largest text a person can stop right before the buttons, with only the edge of the red one on the screen, under the fade.
    func testAHiddenButtonOfTurnOffTakesNoTap() {
        // This fade is lower. Further up more than a fifth of the red shows.
        checkThatAHiddenButtonTakesNoTap(screen: "knowsTurnOff", button: "witly-off-confirm", last: "You can turn it on again", at: [(29, 4), (12, 4)])
    }
    
    /// In the same place as above, but where enough of it shows.
    func testAPaleButtonOfTurnOffTakesATap() {
        continueAfterFailure = false
        let app = open("knowsTurnOff", size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons["witly-off-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let edge = app.frame.maxY
        bring(confirm, to: edge - 29, in: app)
        XCTAssertEqual(confirm.frame.minY, edge - 29, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "knowsTurnOff-Pale")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: confirm.frame.midX, dy: edge - 12)).tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
    }
    
    func testAHiddenButtonOfForgetEverythingTakesNoTap() {
        checkThatAHiddenButtonTakesNoTap(screen: "knowsForgetChat", button: "witly-forget-confirm", last: "Some older Ask Witly answers")
    }
    
    func testAHiddenButtonOfForgetTakesNoTap() {
        checkThatAHiddenButtonTakesNoTap(screen: "knowsForget", button: "witly-forget-confirm", last: "Some older Ask Witly answers")
    }
    
    /// The fade goes when the page comes to its end, and must not change where that is.
    func testTurnOffEndsInOnePlace() {
        checkThatItEndsInOnePlace(screen: "knowsTurnOff", button: "witly-off-confirm")
    }
    
    func testForgetEverythingEndsInOnePlace() {
        checkThatItEndsInOnePlace(screen: "knowsForgetChat", button: "witly-forget-confirm")
    }
    
    func testForgetEndsInOnePlace() {
        checkThatItEndsInOnePlace(screen: "knowsForget", button: "witly-forget-confirm")
    }
    
    /// Only at the accessibility sizes do they scroll.
    func testTheButtonsStayInViewWithLargeText() {
        for (screen, name) in [("knowsForgetChat", "forget"), ("knowsTurnOff", "off")] {
            let app = open(screen, size: "UICTContentSizeCategoryXXXL")
            let confirm = app.buttons["witly-\(name)-confirm"]
            let keep = app.buttons["witly-\(name)-keep"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 10))
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "\(screen)-XXXL")
            XCTAssertTrue(confirm.isHittable, screen)
            XCTAssertTrue(keep.isHittable, screen)
            XCTAssertLessThanOrEqual(keep.frame.maxY, app.frame.maxY + 0.5, screen)
            let place = confirm.frame
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(confirm.frame.minY, place.minY, accuracy: 1, screen)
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
    
    /// - Parameter name: What the identifiers of the buttons have in them.
    private func checkThatAllIsReadBeforeTheButtons(screen: String, name: String, count: String, last: String) {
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
        func look() -> CGFloat {
            let (start, end) = (max(page.frame.minY, 0), min(page.frame.maxY, app.frame.maxY) - Self.lowerEdge)
            counted.look(at: line.frame, from: start, to: end)
            ending.look(at: text(last).frame, from: start, to: end)
            return end
        }
        var way = 30 * 0.2
        while way > 0 {
            let end = look()
            guard keep.frame.maxY > app.frame.maxY else { break }
            let isClose = counted.fits && !counted.wasRead && line.frame.maxY - end < app.frame.height * 0.25
            let step = isClose ? 0.05 : 0.2
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5 - step)),
                       withVelocity: isClose ? 60 : .default, thenHoldForDuration: 0)
            way -= step
        }
        attach(app, "\(screen)-End")
        XCTAssertTrue(counted.wasRead, "All of the sentence with the count can be read on the way to the buttons.")
        XCTAssertTrue(ending.wasRead, "All of the last sentence can be read on the way to the buttons.")
        XCTAssertLessThanOrEqual(text(last).frame.maxY, confirm.frame.minY + 0.5, "The buttons come after the last sentence.")
        XCTAssertTrue(confirm.isHittable)
        XCTAssertTrue(keep.isHittable)
    }
    
    /// - Parameter places: How far the button and the tap are above the lower edge of the screen.
    private func checkThatAHiddenButtonTakesNoTap(screen: String, button: String, last: String, at places: [(CGFloat, CGFloat)] = [(29, 12), (12, 6)]) {
        continueAfterFailure = false
        let app = open(screen, size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons[button]
        let ending = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", last)).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(ending.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let edge = app.frame.maxY
        
        for (top, tap) in places {
            bring(confirm, to: edge - top, in: app)
            XCTAssertEqual(confirm.frame.minY, edge - top, accuracy: 4, "The button has to stand there, or this proves nothing")
            let place = ending.frame
            attach(app, "\(screen)-Hidden-\(Int(top))")
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: confirm.frame.midX, dy: edge - tap)).tap()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(confirm.exists, "A tap on a button that can't be seen pressed it.")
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
    
    /// However the finger brings it there, and it stays there.
    private func checkThatItEndsInOnePlace(screen: String, button: String) {
        let app = open(screen, size: "UICTContentSizeCategoryAccessibilityXXXL")
        let confirm = app.buttons[button]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        
        /// Where it stands, and a while later.
        func places(_ name: String) -> [CGFloat] {
            Thread.sleep(forTimeInterval: 1.5)
            let first = confirm.frame.minY
            Thread.sleep(forTimeInterval: 2)
            attach(app, "\(screen)-End-\(name)")
            return [first, confirm.frame.minY]
        }
        /// The finger rests at the end, so nothing goes on by itself.
        func pull(by distance: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).withOffset(.init(dx: 0, dy: -distance / 2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: 300, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.5)
        }
        
        // To its end and on, whatever the length of the page.
        for _ in 0..<8 {
            let before = confirm.frame.minY
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1.5)
            if abs(confirm.frame.minY - before) < 1 { break }
        }
        let swiped = places("Swiped")
        let end = swiped[1]
        // Back to where the fade is, and to the end again.
        pull(by: 200)
        XCTAssertGreaterThan(confirm.frame.minY, end + 50, "The page has to be away from its end, or this proves nothing")
        app.swipeUp(velocity: .fast)
        let flung = places("Flung")
        pull(by: 200)
        pull(by: -300)
        let pulled = places("Pulled")
        for place in swiped + flung + pulled {
            XCTAssertEqual(place, end, accuracy: 1, "\(screen): swiped \(swiped), flung \(flung), pulled \(pulled)")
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
    
    private func open(_ screen: String, size: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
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
