//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The ways to the new Ask Witly from a chat and from You. Run it on an iPhone.
@MainActor
final class WitlyAskUITests: XCTestCase {
    func testAChatsAnswerLeadsToItsMessageAndBack() {
        let app = launch("chat")
        app.buttons["Chat options"].firstMatch.tapWhenThere()
        app.buttons["Ask about this chat"].firstMatch.tapWhenThere()
        
        let backToChat = app.buttons["Back to Priya"].firstMatch
        XCTAssertTrue(backToChat.waitForExistence(timeout: 10))
        attach(app, "Empty")
        
        let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
        field.firstMatch.tapWhenThere()
        field.firstMatch.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
        let sources = app.buttons["Sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 20))
        attach(app, "Answer")
        
        sources.tap()
        let message = app.buttons.matching(NSPredicate(format: "label CONTAINS 'karaoke friday'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        attach(app, "Sources")
        message.tap()
        
        let backToAnswer = app.buttons["Back to answer"].firstMatch
        XCTAssertTrue(backToAnswer.waitForExistence(timeout: 15))
        XCTAssertFalse(sources.exists, "Both sheets have to be gone")
        attach(app, "Message")
        
        backToAnswer.tap()
        XCTAssertTrue(sources.waitForExistence(timeout: 10), "The answer is still there")
        attach(app, "Back-To-Answer")
        
        backToChat.tapWhenThere()
        XCTAssertTrue(sources.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Chat options"].firstMatch.waitForExistence(timeout: 5))
        attach(app, "Back-To-Chat")
    }
    
    /// They are pushed inside the sheet, with only Back.
    func testTheClockOfAChatOpensItsPastQuestions() {
        let app = launch("chat")
        app.buttons["Chat options"].firstMatch.tapWhenThere()
        app.buttons["Ask about this chat"].firstMatch.tapWhenThere()
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.staticTexts["Only this chat"].firstMatch.waitForExistence(timeout: 10))
        attach(app, "Past-Questions-Of-A-Chat")
        
        app.navigationBars["Past questions"].buttons.firstMatch.tapWhenThere()
        XCTAssertTrue(app.buttons["Back to Priya"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testAPastQuestionUnderAICreditsOpensInAskWitly() {
        let app = launch("settings")
        let credits = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'AI credits'")).firstMatch
        for _ in 0..<5 where !credits.waitForExistence(timeout: 5) || !credits.isHittable {
            app.swipeUp()
        }
        credits.tap()
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let question = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        attach(app, "Past-Questions")
        app.navigationBars["Past questions"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["AI credits"].waitForExistence(timeout: 5), "Back leads to the credits")
        
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        question.tapWhenThere()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Bohemian Rhapsody'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Ask Witly"].firstMatch.isSelected)
        attach(app, "Chosen")
        
        app.tabBars.buttons["You"].firstMatch.tap()
        // The bar is only on the first page of a tab.
        XCTAssertTrue(app.navigationBars["AI credits"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Past questions"].exists)
    }
    
    // MARK: - Helpers
    
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        for name in ["LOOK", "BAR", "ASK", "BOARD", "IN_CHAT", "IDEA_CARD", "MAKE"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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

private extension XCUIElement {
    func tapWhenThere(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: 20), "\(self) isn't there", file: file, line: line)
        tap()
    }
}
