//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What is being made for a chat, on made-up data: hiding it, its page, stopping it, and several at once.
@MainActor
final class WitlyMakingUITests: XCTestCase {
    func testTheCrossOnlyHidesIt() {
        let app = open("creation-making")
        let close = app.buttons["witly-creation-card-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 20))
        XCTAssertEqual(close.label, "Put away")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    func testStoppingAsksFirst() {
        let app = open("creation-making")
        openCard(app, title: "Making your picture…")
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        XCTAssertEqual(stop.label, "Stop making")
        attach(app, "Making-Page")
        
        stop.tap()
        let question = app.alerts["Stop making this picture?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.staticTexts["This attempt still counts towards the daily limit."].exists)
        attach(app, "Stop-Question")
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists)
        
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Stop"].tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["witly-creation-card-close"].waitForNonExistence(timeout: 5), "Its card goes too.")
    }
    
    /// There is nothing left to stop then, and the page below is the finished one.
    func testTheQuestionGoesOnceItIsReady() {
        let app = open("creation-finishes")
        openCard(app, title: "Making your picture…")
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        let question = app.alerts["Stop making this picture?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        attach(app, "Question-Before")
        
        XCTAssertTrue(question.waitForNonExistence(timeout: 60))
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(stop.exists)
        attach(app, "Question-After")
        // Nothing lies over the page any more, so it can be closed.
        app.navigationBars["Your creation"].buttons.firstMatch.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
    }
    
    func testSeveralOnOneLine() {
        let app = open("creationsMaking")
        openCard(app, title: "Making 2")
        XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Still making your picture"].exists)
        XCTAssertTrue(app.buttons["Still making your video"].exists)
        attach(app, "Several-Page")
    }
    
    func testOneReadyAndOneMaking() {
        let app = open("creationsReady")
        openCard(app, title: "1 ready · 1 making")
        XCTAssertTrue(app.buttons["Still making your video"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Just made"].exists)
        attach(app, "One-Ready-Page")
    }
    
    // MARK: - Helpers
    
    private func openCard(_ app: XCUIApplication, title: String) {
        let card = app.buttons["witly-creation-card-open"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.hasPrefix(title), card.label)
        attach(app, "Card")
        card.tap()
    }
    
    private func open(_ screen: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
            .merging(["WITLY_CREATIONS", "WITLY_IDEA_CARD", "WITLY_LOOK"].map { ($0, "1") }) { $1 }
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
