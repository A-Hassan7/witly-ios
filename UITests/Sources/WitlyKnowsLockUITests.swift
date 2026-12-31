//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The cover over What Witly knows once Face ID was cancelled, on made-up data.
@MainActor
final class WitlyKnowsLockUITests: XCTestCase {
    func testUnlockAsksAgain() {
        checkUnlock(isDark: false)
    }
    
    func testUnlockAsksAgainInDark() {
        checkUnlock(isDark: true)
    }
    
    /// There is no "Unlock" while the iPhone's own question may be in front.
    func testWhileItAsksThereIsOnlyTheWayOut() {
        let app = launch("knowsLocked", isDark: false)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Unlock"].exists)
        XCTAssertFalse(app.navigationBars.staticTexts["What Witly knows"].exists)
    }
    
    // MARK: - Helpers
    
    private func checkUnlock(isDark: Bool) {
        continueAfterFailure = false
        let app = launch("knowsUnlock", isDark: isDark)
        let unlock = app.buttons["Unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 20))
        attach(app, isDark ? "Unlock-Dark" : "Unlock-Light")
        XCTAssertTrue(app.buttons["Close"].isHittable)
        XCTAssertGreaterThan(unlock.frame.minY, app.frame.height * 0.7, "It stands at the bottom.")
        // Nothing of the page behind it.
        XCTAssertFalse(app.navigationBars.staticTexts["What Witly knows"].exists)
        XCTAssertFalse(app.staticTexts["Priya"].exists)
        
        unlock.tap()
        XCTAssertTrue(app.navigationBars.staticTexts["What Witly knows"].waitForExistence(timeout: 10))
        XCTAssertFalse(unlock.exists)
    }
    
    private func launch(_ screen: String, isDark: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": isDark ? "1" : "0"]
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
