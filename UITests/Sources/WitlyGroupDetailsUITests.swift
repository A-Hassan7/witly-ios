//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Group details in the new look, on made-up data.
@MainActor
final class WitlyGroupDetailsUITests: XCTestCase {
    func testALongNameStaysAboveTheKeyboardWithLargeText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "groupDetails"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        
        let types = [XCUIElement.ElementType.textField, .textView].map(\.rawValue)
        let name = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@ AND value BEGINSWITH 'Flat 4'", types)).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        // Puts the cursor after the last word.
        name.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.95)).tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
        let height = name.frame.height
        
        app.typeText(" and everybody who ever lived here")
        XCTAssertGreaterThan(name.frame.height, height * 1.5, "The name takes more lines.")
        attach(app, "Group-Details-Long-Name")
        XCTAssertLessThanOrEqual(name.frame.maxY, keyboard.frame.minY + 0.5)
        
        app.typeText("\n")
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Flat 4 (no drama) and everybody who ever lived here")
    }
    
    /// WhatsApp calls it a description, and Slack a topic.
    func testTheTopicHasTheNameThatTheAppGivesIt() {
        for (screen, name, other) in [("groupDetails", "Description", "Topic"), ("groupDetailsEmpty", "Description", "Topic"),
                                      ("groupDetailsSlack", "Topic", "Description")] {
            let app = XCUIApplication()
            app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
            app.launch()
            let fields = app.descendants(matching: .any)
            XCTAssertTrue(fields.matching(NSPredicate(format: "label == %@", name)).firstMatch.waitForExistence(timeout: 20), screen)
            XCTAssertFalse(fields.matching(NSPredicate(format: "label == %@", other)).firstMatch.exists, screen)
            attach(app, screen)
        }
    }
    
    // MARK: - Helpers
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
