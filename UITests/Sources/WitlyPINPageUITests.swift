//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The page that asks for the PIN. **Run it on an iPhone SE (3rd generation) with iOS 27.3**: only there "Forgot PIN?" lay over the row with the 0.
/// On a larger iPhone it passes without the fix too, and proves nothing.
@MainActor
final class WitlyPINPageUITests: XCTestCase {
    func testTheWholeKeypadShows() {
        // The app lock, and the page before What Witly knows, which has an X.
        for screen in ["enterPIN", "enterPINToKnow"] {
            let app = XCUIApplication()
            app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
            app.launch()
            let zero = app.buttons[A11yIdentifiers.appLockScreen.numpad(0)].firstMatch
            let forgot = app.buttons["Forgot PIN?"].firstMatch
            XCTAssertTrue(zero.waitForExistence(timeout: 20))
            XCTAssertTrue(forgot.exists)
            
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = screen
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertLessThanOrEqual(zero.frame.maxY, forgot.frame.minY + 0.5, screen)
            XCTAssertEqual(app.buttons[A11yIdentifiers.appLockScreen.cancel].exists, screen == "enterPINToKnow")
        }
    }
}
