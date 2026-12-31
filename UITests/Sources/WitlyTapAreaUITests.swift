//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A finger beside a small sign counts too, up to 22 points from its middle. On made-up data.
@MainActor
final class WitlyTapAreaUITests: XCTestCase {
    func testCloseOnABanner() {
        let app = launch("banner")
        let close = app.buttons["Close"]
        tap(18, below: close)
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "The banner goes.")
    }
    
    /// Its style is Compound's, with an area of its own.
    func testViewAllOnABanner() {
        let app = launch("banner")
        let viewAll = app.buttons["View all"]
        tap(20, below: viewAll)
        XCTAssertTrue(viewAll.waitForNonExistence(timeout: 5), "The banner goes.")
    }
    
    /// It stands in the system's bar, which gives it no more room than it draws in.
    func testInfoOnAPhoto() {
        let app = launch("photo")
        let info = app.buttons["Info"]
        tap(18, below: info)
        XCTAssertTrue(app.staticTexts["Name"].waitForExistence(timeout: 5), "What is known about the photo.")
        attach(app, "Info")
    }
    
    // MARK: - Helpers
    
    private func launch(_ place: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "iconNames", "WITLY_ICON": place]
        app.launch()
        return app
    }
    
    /// - Parameter distance: From the middle of the button.
    private func tap(_ distance: CGFloat, below button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).withOffset(.init(dx: 0, dy: distance)).tap()
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
