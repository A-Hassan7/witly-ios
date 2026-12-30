//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Fields whose hint is a text of its own, on made-up data. VoiceOver has to say what they are for.
@MainActor
final class WitlyFieldNamesUITests: XCTestCase {
    func testProfile() {
        assertFields(["Display name"], on: "profile")
    }
    
    func testReportAProblem() {
        assertFields(["What happened?"], on: "report")
        // Also once the hint is gone.
        assertFields(["What happened?"], on: "reportFilled")
    }
    
    func testGroupDetails() {
        assertFields(["Name", "Topic"], on: "groupDetails")
    }
    
    func testYourRules() {
        assertFields(["What should Witly always do or never do?"], on: "rulesEmpty")
    }
    
    func testInYourWords() {
        assertFields(["Write in your own words"], on: "knowsWords")
    }
    
    func testDeleteAccount() {
        assertFields(["Password"], on: "deleteAccountPassword")
        assertFields(["Type DELETE"], on: "deleteAccountConfirm")
    }
    
    // MARK: - Helpers
    
    private func assertFields(_ names: [String], on screen: String) {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launch()
        
        for name in names {
            // One that wraps can count as either kind.
            let fields = [app.textFields, app.textViews, app.secureTextFields].map { $0[name].firstMatch }
            XCTAssertTrue(fields.contains { $0.waitForExistence(timeout: 5) }, "No field called \(name) on \(screen).")
        }
    }
}
