//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

@MainActor
final class WitlyOnboardingAuthUITests: XCTestCase {
    func testBlankCardSpaceRoutesToEachForm() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_SCREEN"] = UITestsScreenIdentifier.witlyOnboardingAuth.rawValue
        app.launch()
        
        let google = app.buttons["witlyGoogleProviderRow"]
        let apple = app.buttons["witlyAppleProviderRow"]
        let microsoft = app.buttons["witlyMicrosoftProviderRow"]
        let email = app.buttons["witlyEmailPasswordRow"]
        let mobile = app.buttons["witlyMobileNumberRow"]
        
        XCTAssertTrue(google.waitForExistence(timeout: 10))
        for card in [google, apple, microsoft, email, mobile] {
            XCTAssertTrue(card.isHittable)
            XCTAssertGreaterThanOrEqual(card.frame.height, 52 - 0.5) // 52 can come back as 51.99999999999997.
            XCTAssertEqual(card.frame.width, google.frame.width, accuracy: 1)
        }
        XCTAssertFalse(app.textFields["witlyEmailField"].exists)
        XCTAssertFalse(app.textFields["witlyPhoneField"].exists)
        
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Witly-Clear-Stack-Signup"
        preview.lifetime = .keepAlways
        add(preview)
        
        email.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["witlyEmailField"].waitForExistence(timeout: 5))
        app.buttons["witlyAuthBackButton"].tap()
        
        XCTAssertTrue(mobile.waitForExistence(timeout: 5))
        mobile.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["witlyPhoneField"].waitForExistence(timeout: 5))
    }
}
