//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Group details in the new look, on made-up data.
@MainActor
final class WitlyGroupDetailsUITests: XCTestCase {
    /// "Accept" doesn't ask, and the next person's comes up under the finger. On our page and on Element's.
    func testASecondQuickTapOnAcceptLetsNobodyElseIn() throws {
        // It starts the app eight times. The plan allows two minutes.
        executionTimeAllowance = 600
        continueAfterFailure = false
        for isOurs in [true, false] {
            // Where the one of the second person is once the first has gone.
            var app = launchJoinRequests(isOurs: isOurs)
            accept(in: app).tap()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertEqual(app.buttons.matching(identifier: "Accept").count, 1)
            let place = accept(in: app).frame
            
            for gap in [0.15, 0.3, 0.6] {
                app = launchJoinRequests(isOurs: isOurs)
                let (first, bar) = (accept(in: app).frame, app.navigationBars.firstMatch.frame)
                // XCTest plays taps this close together only beside a finger that is down all the time, so one rests on the title.
                try WitlyFingers.play([.init(down: 0, at: .init(x: bar.midX, y: bar.midY), up: 1),
                                       .tap(.init(x: first.midX, y: first.midY), at: 0.1),
                                       .tap(.init(x: place.midX, y: place.midY), at: 0.1 + gap)])
                Thread.sleep(forTimeInterval: 2)
                attach(app, "Join-Requests-Twice-\(isOurs ? "Ours" : "Element")-\(gap)")
                XCTAssertEqual(app.buttons.matching(identifier: "Accept").count, 1, "One is let in, and \(gap) s later nobody else")
                // Or that tap had nothing to press.
                app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: place.midX, dy: place.midY)).tap()
                XCTAssertTrue(accept(in: app).waitForNonExistence(timeout: 5), "Later the same tap lets the second one in")
            }
        }
    }
    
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
    
    private func launchJoinRequests(isOurs: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "joinRequests",
                                 "WITLY_CHAT_INFO": isOurs ? "1" : "0"]
        app.launch()
        XCTAssertTrue(accept(in: app).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func accept(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Accept"].firstMatch
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
