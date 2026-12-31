//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "In your words" in the new look, on made-up data. Its buttons are below the box, so with large text they start behind the keyboard.
@MainActor
final class WitlyKnowsWordsUITests: XCTestCase {
    func testTheButtonsCanBeReachedWithLargeText() {
        let app = openWords(textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
        
        // Up to the end of the page.
        for _ in 0..<8 {
            drag(app, from: 0.4, to: 0.12)
        }
        attach(app, "Words-End-Keyboard")
        XCTAssertTrue(keyboard.exists)
        let save = app.buttons["Save"].firstMatch
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertGreaterThan(save.frame.minY, app.navigationBars.firstMatch.frame.maxY)
        XCTAssertGreaterThan(cancel.frame.minY, save.frame.maxY - 1)
        XCTAssertLessThan(cancel.frame.maxY, keyboard.frame.minY)
        
        drag(app, from: 0.2, to: 0.98)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        attach(app, "Words-Keyboard-Closed")
        XCTAssertTrue(save.exists, "The page itself stays open.")
    }
    
    func testDraggingDownClosesTheKeyboard() {
        let app = openWords(textSize: "UICTContentSizeCategoryL")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
        // With something to lose, the sheet can't be dragged away.
        app.typeText("Likes tea")
        
        drag(app, from: 0.4, to: 0.12)
        drag(app, from: 0.2, to: 0.98)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        attach(app, "Words-Keyboard-Closed-Usual-Text")
        XCTAssertTrue(app.buttons["Save"].firstMatch.exists)
    }
    
    func testYourRulesOpensTheirOwnPage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "knowsYou"]
        app.launch()
        
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your rules'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        for _ in 0..<5 where !row.isHittable {
            drag(app, from: 0.7, to: 0.3)
        }
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["witly-board-rules_text"].waitForExistence(timeout: 5))
        attach(app, "Rules-From-Your-Page")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }
    
    /// Where Witly is off, the page says so before the words, and that they aren't used after them.
    func testAChatThatIsOffExplainsItself() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "knowsOffLong"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        
        let turnOn = app.buttons["witly-knows-turn_on"].firstMatch
        let words = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'In your words'")).firstMatch
        let note = app.staticTexts["What you wrote in “In your words” stays, but isn’t used."].firstMatch
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10))
        XCTAssertEqual(words.frame.minY - turnOn.frame.maxY, 20, accuracy: 1)
        XCTAssertGreaterThanOrEqual(note.frame.minY, words.frame.maxY - 1)
        
        for _ in 0..<12 where note.frame.maxY > app.frame.maxY - 40 {
            drag(app, from: 0.7, to: 0.3)
        }
        attach(app, "Off-Long-End")
        XCTAssertLessThanOrEqual(note.frame.maxY, app.frame.maxY + 0.5)
        XCTAssertGreaterThan(note.frame.minY, app.navigationBars.firstMatch.frame.maxY, "All of it fits on the screen.")
        
        // The bar is blurred now. Back at the top it has to be clear again, which only the picture shows.
        let top = turnOn.frame.minY
        for _ in 0..<12 {
            drag(app, from: 0.3, to: 0.8)
        }
        XCTAssertGreaterThan(turnOn.frame.minY, top)
        attach(app, "Off-Long-Back-At-Top")
    }
    
    // MARK: - Helpers
    
    /// From a person's page, as in the app, so that it is a sheet.
    private func openWords(textSize: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "knowsPerson"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        
        let words = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'In your words' OR label BEGINSWITH 'Describe'")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.tap()
        return app
    }
    
    private func drag(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: start))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: end)))
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
