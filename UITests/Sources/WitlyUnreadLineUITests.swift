//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The arrow up leads to the line for new messages, with all of the first new message below it. On made-up data, with the app's own list.
@MainActor
final class WitlyUnreadLineUITests: XCTestCase {
    func testTheArrowUpLeadsToTheLine() {
        check("chat-unread")
    }
    
    func testTheArrowUpLeadsToTheLineWithTheLargestText() {
        check("chat-unread", textSize: "AccessibilityXXXL")
    }
    
    func testTheArrowUpLeadsToALineThatIsNotLoaded() {
        check("chat-unread-earlier")
    }
    
    func testTheArrowUpLeadsToALineThatIsNotLoadedWithTheLargestText() {
        check("chat-unread-earlier", textSize: "AccessibilityXXXL")
    }
    
    // MARK: - Helpers
    
    private func check(_ screen: String, textSize: String = "L") {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        
        let name = "\(screen)-\(textSize)"
        let arrowUp = app.buttons["Jump to unread"]
        XCTAssertTrue(arrowUp.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Unread-Opened-\(name)")
        
        arrowUp.tap()
        // For a line that isn't loaded, until the chat has gone there.
        let line = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "new")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "Unread-Line-\(name)")
        checkPlace(of: line, in: app)
        
        Thread.sleep(forTimeInterval: 3)
        attach(app, "Unread-Later-\(name)")
        checkPlace(of: line, in: app)
    }
    
    /// The line first, then all of song 20, clear of the arrow down.
    private func checkPlace(of line: XCUIElement, in app: XCUIApplication) {
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Song 20 for Friday")).firstMatch
        let top = app.navigationBars.firstMatch.frame.maxY
        XCTAssertTrue(first.exists)
        XCTAssertGreaterThanOrEqual(line.frame.minY, top - 0.5, "The line is cut off at the top")
        XCTAssertLessThan(line.frame.minY, top + 40, "The line isn't at the top")
        XCTAssertGreaterThanOrEqual(first.frame.minY, line.frame.maxY - 0.5, "The first new message isn't below the line")
        XCTAssertLessThanOrEqual(first.frame.maxY, app.buttons[A11yIdentifiers.roomScreen.scrollToBottom].frame.minY + 0.5, "The first new message isn't above the arrow")
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
