//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The checks before Forget and Off in the new look, with the largest text. The answers are made up, and no test here confirms one.
@MainActor
final class WitlyKnowsForgetUITests: XCTestCase {
    func testEverythingThatIsForgottenCanBeRead() {
        checkThatAllIsReadBeforeTheButtons(screen: "knowsForgetChat", name: "forget", count: "2 lines about you", last: "Some older Ask Witly answers")
    }
    
    func testWhatTurningOffDeletesCanBeRead() {
        checkThatAllIsReadBeforeTheButtons(screen: "knowsTurnOff", name: "off", count: "The 12 things", last: "You can turn it on again")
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
