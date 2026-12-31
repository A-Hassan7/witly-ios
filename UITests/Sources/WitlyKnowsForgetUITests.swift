//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The checks before Forget and Off in the new look, with the largest text. The answers are made up, and no test here confirms one.
@MainActor
final class WitlyKnowsForgetUITests: XCTestCase {
    /// Of the sentence with the count, in the largest text.
    private static let lineHeight: CGFloat = 77
    
    func testEverythingThatIsForgottenCanBeRead() {
        checkThatAllCanBeRead(screen: "knowsForgetChat", button: "witly-forget-confirm", count: "2 lines about you", last: "Some older Ask Witly answers")
    }
    
    func testWhatTurningOffDeletesCanBeRead() {
        checkThatAllCanBeRead(screen: "knowsTurnOff", button: "witly-off-confirm", count: "The 12 things", last: "You can turn it on again")
    }
    
    // MARK: - Helpers
    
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
        // high. Where all of it fits above the buttons it must be seen whole, and there are only a few points where that is so: close
        // to them it goes in small steps. On an iPhone SE it doesn't fit. Then its first line and later its last must be seen whole.
        var wasReadable = false
        var wasFirstLineSeen = false
        var way = 14 * 0.2
        while way > 0 {
            let (sentence, start, end) = (line.frame, max(page.frame.minY, 0), confirm.frame.minY)
            let fits = sentence.height <= end - start
            if fits {
                wasReadable = wasReadable || (sentence.minY >= start && sentence.maxY <= end)
            } else {
                wasFirstLineSeen = wasFirstLineSeen || (sentence.minY >= start && sentence.minY + Self.lineHeight <= end)
                wasReadable = wasReadable || (wasFirstLineSeen && sentence.maxY - Self.lineHeight >= start && sentence.maxY <= end)
            }
            let isClose = fits && !wasReadable && sentence.maxY - end < app.frame.height * 0.25
            let step = isClose ? 0.05 : 0.2
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5 - step)),
                       withVelocity: isClose ? 60 : .default, thenHoldForDuration: 0)
            way -= step
        }
        attach(app, "\(screen)-End")
        XCTAssertTrue(wasReadable, "All of the sentence with the count can be read above the buttons.")
        XCTAssertGreaterThan(text(last).frame.minY, 0)
        XCTAssertLessThanOrEqual(text(last).frame.maxY, confirm.frame.minY + 0.5, "The last sentence stands clear of the buttons.")
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
