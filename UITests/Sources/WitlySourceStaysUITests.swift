//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A chat that opens at a message, such as a source of Ask Witly, stays there until somebody scrolls. On made-up data, with the app's own list.
@MainActor
final class WitlySourceStaysUITests: XCTestCase {
    func testAChatStaysAtTheMessageItOpenedAt() {
        check(hasNewLook: true)
    }
    
    func testAChatStaysAtTheMessageItOpenedAtInTodaysLook() {
        check(hasNewLook: false)
    }
    
    func testAChatStaysAtTheMessageItOpenedAtWithTheLargestText() {
        check(hasNewLook: true, textSize: "AccessibilityXXXL")
    }
    
    // MARK: - Helpers
    
    private func check(hasNewLook: Bool, textSize: String = "L") {
        continueAfterFailure = false
        let app = XCUIApplication()
        let isOn = hasNewLook ? "1" : "0"
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-source",
                                 "WITLY_LOOK": isOn, "WITLY_IDEA_CARD": isOn]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        
        let name = (hasNewLook ? "New" : "Today") + (textSize == "L" ? "" : "-Largest")
        let (source, newest) = (song(34, in: app), song(49, in: app))
        XCTAssertTrue(source.waitForExistence(timeout: 20))
        // Until the chat has come in.
        Thread.sleep(forTimeInterval: 1)
        let place = source.frame
        let arrow = app.buttons[A11yIdentifiers.roomScreen.scrollToBottom]
        XCTAssertTrue(arrow.exists)
        checkIsInSight(source, above: arrow, in: app)
        attach(app, "Source-Opened-\(name)")
        // What comes after it would be there after 1.3 seconds.
        Thread.sleep(forTimeInterval: 4)
        attach(app, "Source-Later-\(name)")
        XCTAssertTrue(source.exists, "The chat left the message")
        XCTAssertEqual(source.frame.midY, place.midY, accuracy: 2, "The message moved")
        checkIsInSight(source, above: arrow, in: app)
        XCTAssertFalse(newest.exists && newest.isHittable)
        
        // The user's own scrolling leads on to the newest message.
        for _ in 0..<(textSize == "L" ? 5 : 15) where !(newest.exists && newest.isHittable) {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertTrue(newest.isHittable)
    }
    
    /// All of it, between the bar at the top and the arrow.
    private func checkIsInSight(_ message: XCUIElement, above arrow: XCUIElement, in app: XCUIApplication) {
        XCTAssertGreaterThan(message.frame.height, 0)
        XCTAssertGreaterThanOrEqual(message.frame.minY, app.navigationBars.firstMatch.frame.maxY - 0.5, "The message is cut off at the top")
        XCTAssertLessThanOrEqual(message.frame.maxY, arrow.frame.minY + 0.5, "The message isn't above the arrow")
    }
    
    private func song(_ number: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Song \(number) for Friday")).firstMatch
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
