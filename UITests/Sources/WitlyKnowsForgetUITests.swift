//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The checks before Forget and Off in the new look, with the largest text. The answers are made up, and no test here confirms one.
@MainActor
final class WitlyKnowsForgetUITests: XCTestCase {
    func testEverythingThatIsForgottenCanBeRead() {
        checkThatAllCanBeRead(screen: "knowsForgetChat", button: "witly-forget-confirm", count: "2 lines about you", last: "Some older Ask Witly answers")
    }
    
    func testWhatTurningOffDeletesCanBeRead() {
        checkThatAllCanBeRead(screen: "knowsTurnOff", button: "witly-off-confirm", count: "The 12 things", last: "You can turn it on again")
    }
    
    // MARK: - Helpers
    
    /// Whether all of a sentence could be read while the page scrolled. Where it fits above the buttons it has to be seen whole. On an
    /// iPhone SE it can be too high for that: then its first line and later its last have to be seen whole.
    private struct Reading {
        /// In the largest text.
        private static let lineHeight: CGFloat = 77
        
        private(set) var fits = true
        private(set) var wasRead = false
        private var wasFirstLineSeen = false
        
        /// The text shows between `start` and `end`. Frames that touch can be off by less than half a point.
        mutating func look(at sentence: CGRect, from start: CGFloat, to end: CGFloat) {
            let (start, end) = (start - 0.5, end + 0.5)
            fits = sentence.height <= end - start
            if fits {
                wasRead = wasRead || (sentence.minY >= start && sentence.maxY <= end)
            } else {
                wasFirstLineSeen = wasFirstLineSeen || (sentence.minY >= start && sentence.minY + Self.lineHeight <= end)
                wasRead = wasRead || (wasFirstLineSeen && sentence.maxY - Self.lineHeight >= start && sentence.maxY <= end)
            }
        }
    }
    
    private func checkThatAllCanBeRead(screen: String, button: String, count: String, last: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        
        let confirm = app.buttons[button]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        func text(_ start: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        }
        let line = text(count)
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        attach(app, "\(screen)-Top")
        
        // What is scrolled away ends at the top of this.
        let page = app.scrollViews.containing(NSPredicate(format: "label BEGINSWITH %@", count)).firstMatch
        
        // Slowly and short, and never from the buttons, so that every line comes by. The sentence with the count is up to seven lines
        // high, so there are only a few points where all of it can be read: close to them it goes in small steps.
        var (counted, ending) = (Reading(), Reading())
        func look() {
            let (start, end) = (max(page.frame.minY, 0), confirm.frame.minY)
            counted.look(at: line.frame, from: start, to: end)
            ending.look(at: text(last).frame, from: start, to: end)
        }
        var way = 14 * 0.2
        while way > 0 {
            look()
            let isClose = counted.fits && !counted.wasRead && line.frame.maxY - confirm.frame.minY < app.frame.height * 0.25
            let step = isClose ? 0.05 : 0.2
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5 - step)),
                       withVelocity: isClose ? 60 : .default, thenHoldForDuration: 0)
            way -= step
        }
        attach(app, "\(screen)-End")
        look()
        XCTAssertTrue(counted.wasRead, "All of the sentence with the count can be read above the buttons.")
        XCTAssertTrue(ending.wasRead, "All of the last sentence can be read above the buttons.")
        XCTAssertGreaterThan(text(last).frame.maxY, max(page.frame.minY, 0))
        XCTAssertLessThanOrEqual(text(last).frame.maxY, confirm.frame.minY + 0.5, "The last sentence stands clear of the buttons.")
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
