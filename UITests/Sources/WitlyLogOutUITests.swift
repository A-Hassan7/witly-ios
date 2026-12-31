//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Log out on the page Account in You. Run it on an iPhone.
@MainActor
final class WitlyLogOutUITests: XCTestCase {
    /// The look for unsent messages takes 8 seconds there.
    func testADoubleTapShowsThatItLooksAndAsksOnce() {
        let app = launch("logOut")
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
    
    func testWithoutARecoveryCodeTheWarningOffersOne() {
        for isDark in [false, true] {
            let appearance = isDark ? "dark" : "light"
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "noCode"])
            let account = app.buttons["witly-board-account"].firstMatch
            XCTAssertTrue(account.waitForExistence(timeout: 20))
            if account.frame.midY > app.frame.midY {
                // Away from the bar at the bottom.
                app.swipeUp()
            }
            account.tap()
            let logOut = app.buttons["witly-account-logout"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 10))
            logOut.tap()
            
            let warning = app.alerts.firstMatch
            XCTAssertTrue(warning.waitForExistence(timeout: 20))
            XCTAssertTrue(warning.buttons["Log out"].exists)
            XCTAssertTrue(warning.buttons["Cancel"].exists)
            XCTAssertFalse(warning.buttons["Settings"].exists)
            attach(app, "Warning-no-code-\(appearance)")
            
            warning.buttons["Get a recovery code"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Save your recovery code"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["Get my code"].firstMatch.exists)
            attach(app, "Save-your-recovery-code-\(appearance)")
        }
    }
    
    private func launch(_ screen: String, isDark: Bool = false, settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": isDark ? "1" : "0"].merging(settings) { $1 }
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
