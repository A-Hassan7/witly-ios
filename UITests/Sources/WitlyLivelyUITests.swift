//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The mascot in the message field: pictures of its movements, and what a finger does.
@MainActor
final class WitlyLivelyUITests: XCTestCase {
    func testEveryPoseOfDub() {
        checkPoses(of: "dubB")
    }
    
    func testEveryPoseOfBloom() {
        checkPoses(of: "bloom")
    }
    
    func testEveryPoseOfKit() {
        checkPoses(of: "dub1")
    }
    
    func testEveryPoseOfMochi() {
        checkPoses(of: "mochi1")
    }
    
    /// Kit jumps highest, and Mochi gets the widest.
    func testKitAndMochiInTheField() {
        checkField("livelyReady", mascot: ("dub1", "Kit"))
        checkField("livelyHold", mascot: ("mochi1", "Mochi"))
    }
    
    func testHighestAndLowestPose() {
        checkField("livelyReady")
        checkField("livelyHold")
    }
    
    func testArrivalAndTap() {
        checkField("livelyArrival")
        checkField("livelyTap")
    }
    
    func testTypingAndSent() {
        checkField("livelyTyping")
        checkField("livelySent")
    }
    
    func testThinkingAndQuiet() {
        checkField("livelyThinking")
        checkField("livelyQuiet")
    }
    
    func testEntryAndLargestText() {
        checkField("livelyEntry")
        checkField("livelyReady", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }
    
    func testTapAndHold() {
        let app = open("dub")
        let dub = app.buttons["Dub, show reply ideas"]
        XCTAssertTrue(dub.waitForExistence(timeout: 20))
        
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Get an idea")).firstMatch
        
        // A finger that moves away before the menu opens does nothing.
        let middle = dub.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(.init(dx: 0, dy: -90)), withVelocity: .fast, thenHoldForDuration: 0.6)
        XCTAssertFalse(app.buttons["Put Dub away"].exists)
        XCTAssertFalse(menu.exists)
        
        dub.press(forDuration: 0.6)
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        attach(app, "dub-Held")
        
        let again = open("dub")
        XCTAssertTrue(again.buttons["Dub, show reply ideas"].waitForExistence(timeout: 20))
        again.buttons["Dub, show reply ideas"].tap()
        XCTAssertTrue(again.buttons["Put Dub away"].waitForExistence(timeout: 10))
    }
    
    private func checkPoses(of mascot: String) {
        for isDark in [false, true] {
            let app = open("lively", isDark: isDark, mascot: mascot)
            XCTAssertTrue(app.staticTexts["quiet"].waitForExistence(timeout: 20))
            attach(app, "lively-\(mascot)-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// The button stays where it is, whatever the mascot does.
    private func checkField(_ screen: String, textSize: String = "UICTContentSizeCategoryL", mascot: (id: String, name: String) = ("dubB", "Dub")) {
        let app = open(screen, textSize: textSize, mascot: mascot.id)
        let dub = app.buttons["\(mascot.name), show reply ideas"]
        XCTAssertTrue(dub.waitForExistence(timeout: 20), screen)
        let before = dub.frame
        // It is in the pose after a second.
        Thread.sleep(forTimeInterval: 2.5)
        let after = dub.frame
        XCTAssertGreaterThanOrEqual(after.width, 43.5, screen)
        XCTAssertGreaterThanOrEqual(after.height, 43.5, screen)
        XCTAssertEqual(before.width, after.width, accuracy: 0.5, screen)
        XCTAssertEqual(before.height, after.height, accuracy: 0.5, screen)
        attach(app, "\(screen)-\(mascot.name)-\(textSize.hasSuffix("XXXL") ? "Largest-Text" : "Light")")
    }
    
    private func open(_ screen: String, isDark: Bool = false, textSize: String = "UICTContentSizeCategoryL", mascot: String = "dubB") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_MASCOT": mascot, "WITLY_DARK": isDark ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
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
