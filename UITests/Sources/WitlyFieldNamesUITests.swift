//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Fields whose hint is a text of its own, on made-up data. VoiceOver has to say what they are for.
@MainActor
final class WitlyFieldNamesUITests: XCTestCase {
    func testProfile() {
        assertFields(["Display name"], on: "profile", isBelowItsName: true)
    }
    
    func testReportAProblem() {
        assertFields(["What happened?"], on: "report")
        // Also once the hint is gone.
        assertFields(["What happened?"], on: "reportFilled")
    }
    
    func testGroupDetails() {
        assertFields(["Name", "Description"], on: "groupDetails", isBelowItsName: true)
    }
    
    func testYourRules() {
        assertFields(["What should Witly always do or never do?"], on: "rulesEmpty")
    }
    
    func testInYourWords() {
        assertFields(["Write in your own words"], on: "knowsWords")
    }
    
    func testDeleteAccount() {
        assertFields(["Password"], on: "deleteAccountPassword", isSecure: true)
        assertFields(["Type DELETE"], on: "deleteAccountConfirm")
    }
    
    // MARK: - Helpers
    
    private func assertFields(_ names: [String], on screen: String, isSecure: Bool = false, isBelowItsName: Bool = false) {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launch()
        
        for name in names {
            // One that wraps can count as either kind. A secure one has to stay secure.
            let kinds = isSecure ? [app.secureTextFields] : [app.textFields, app.textViews]
            let fields = kinds.map { $0[name].firstMatch }
            XCTAssertTrue(fields.contains { $0.waitForExistence(timeout: 5) }, "No field called \(name) on \(screen).")
            if isBelowItsName {
                XCTAssertFalse(app.staticTexts[name].exists, "VoiceOver meets \(name) twice on \(screen).")
            }
        }
    }
}
