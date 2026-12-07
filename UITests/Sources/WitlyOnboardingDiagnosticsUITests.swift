//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import XCTest

/// Drives the real sign-up and WhatsApp connect screens through `WitlyOnboardingDiagnosticsFixture`: a synthetic
/// failure, plus a recording sender whose state is read from the fixture host (never from the production views).
@MainActor
final class WitlyOnboardingDiagnosticsUITests: XCTestCase {
    private let recordIdentifier = "witlyDiagnosticsFixtureRecord"
    private let offerTitle = "Share diagnostics?"
    
    func testSignUpServerErrorSharesExactlyOneReportOnlyWhenAsked() {
        let app = launch(.witlyDiagnosticsSignUp)
        
        let emailRow = app.buttons["witlyEmailPasswordRow"]
        XCTAssertTrue(emailRow.waitForExistence(timeout: 10))
        emailRow.tap()
        
        let email = app.textFields["witlyEmailField"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap()
        email.typeText("diagnostics@example.com")
        
        submitSignUp(in: app)
        XCTAssertTrue(app.alerts[offerTitle].waitForExistence(timeout: 10))
        app.alerts.buttons["Not now"].tap()
        
        XCTAssertTrue(app.staticTexts["witlyAuthErrorMessage"].waitForExistence(timeout: 5))
        XCTAssertEqual(record(in: app), "count=0;none")
        
        submitSignUp(in: app)
        XCTAssertTrue(app.alerts[offerTitle].waitForExistence(timeout: 10))
        app.alerts.buttons["Share diagnostics"].tap()
        XCTAssertTrue(app.alerts["Diagnostics sent"].waitForExistence(timeout: 10))
        app.alerts.buttons["OK"].tap()
        
        XCTAssertEqual(record(in: app), expectedRecord(flow: "sign_up", stage: "email_password", code: "server_error"))
        XCTAssertTrue(app.staticTexts["witlyAuthErrorMessage"].exists)
        
        app.buttons["witlyAuthBackButton"].tap()
        XCTAssertTrue(app.buttons["witlyEmailPasswordRow"].waitForExistence(timeout: 5))
    }
    
    func testWhatsAppPrepareFailureSharesExactlyOneReportOnlyWhenAsked() {
        let app = launch(.witlyDiagnosticsWhatsAppConnect)
        
        let whatsApp = app.buttons["witlyConnectWhatsAppRow"]
        XCTAssertTrue(whatsApp.waitForExistence(timeout: 10))
        whatsApp.tap()
        
        XCTAssertTrue(app.alerts[offerTitle].waitForExistence(timeout: 10))
        app.alerts.buttons["Not now"].tap()
        
        XCTAssertTrue(app.staticTexts["witlyConnectErrorMessage"].waitForExistence(timeout: 5))
        XCTAssertEqual(record(in: app), "count=0;none")
        
        app.buttons["witlyConnectRetryButton"].tap()
        XCTAssertTrue(app.alerts[offerTitle].waitForExistence(timeout: 10))
        app.alerts.buttons["Share diagnostics"].tap()
        XCTAssertTrue(app.alerts["Diagnostics sent"].waitForExistence(timeout: 10))
        app.alerts.buttons["OK"].tap()
        
        let expected = expectedRecord(flow: "whatsapp_connect", stage: "bridge_prepare", code: "bridge_failed")
        XCTAssertEqual(record(in: app), expected)
        
        // Still usable: a further failure offers a new report, and declining it sends nothing more.
        let retry = app.buttons["witlyConnectRetryButton"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        retry.tap()
        XCTAssertTrue(app.alerts[offerTitle].waitForExistence(timeout: 10))
        app.alerts.buttons["Not now"].tap()
        XCTAssertEqual(record(in: app), expected)
    }
    
    // MARK: - Helpers
    
    private func launch(_ screen: UITestsScreenIdentifier) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_SCREEN"] = screen.rawValue
        app.launch()
        return app
    }
    
    /// The password field is cleared after every attempt, so it is typed again each time.
    private func submitSignUp(in app: XCUIApplication) {
        let password = app.secureTextFields["witlyPasswordField"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("correct-horse-battery")
        
        let returnKey = app.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'return'")).firstMatch
        if returnKey.exists {
            returnKey.tap()
        }
        app.buttons["witlySubmitEmailPasswordButton"].tap()
    }
    
    private func record(in app: XCUIApplication) -> String {
        let element = app.staticTexts[recordIdentifier]
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        return element.label
    }
    
    /// One report with only the allowlisted top-level keys and tags, and the fingerprint `[flow, stage, code]`.
    private func expectedRecord(flow: String, stage: String, code: String) -> String {
        "count=1;flow=\(flow);stage=\(stage);code=\(code);fingerprint=\(flow),\(stage),\(code);" +
            "keys=environment,event_id,extra,fingerprint,level,logentry,logger,platform,sdk,tags,timestamp;" +
            "tags=build,code,flow,stage;eventID=valid"
    }
}
#endif
