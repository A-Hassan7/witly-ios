//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Log out on the page Account in You, when the look for unsent messages takes 8 seconds. Run it on an iPhone.
@MainActor
final class WitlyLogOutUITests: XCTestCase {
    func testADoubleTapShowsThatItLooksAndAsksOnce() {
        let app = launch()
        let account = app.buttons["witly-board-account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 20))
        // Away from the bar at the bottom.
        app.swipeUp()
        account.tap()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 10))
        XCTAssertTrue(logOut.isEnabled)
        let height = logOut.frame.height
        attach(app, "Before")
        
        logOut.doubleTap()
        
        XCTAssertTrue(logOut.wait(for: \.isEnabled, toEqual: false, timeout: 3))
        XCTAssertEqual(logOut.value as? String, "Loading…")
        XCTAssertEqual(logOut.frame.height, height, accuracy: 1, "The row keeps its height")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        attach(app, "Looking")
        
        let question = app.alerts["Log out of Witly?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 20))
        attach(app, "Question")
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(logOut.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertNotEqual(logOut.value as? String, "Loading…")
        
        // A second check would ask within 8 seconds.
        XCTAssertFalse(question.waitForExistence(timeout: 10))
        attach(app, "After-Cancel")
    }
    
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "logOut"]
        for name in ["LOOK", "BAR", "BOARD"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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
