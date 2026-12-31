//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The ways to the new Ask Witly from a chat and from You. Run it on an iPhone.
@MainActor
final class WitlyAskUITests: XCTestCase {
    func testAChatsAnswerLeadsToItsMessageAndBack() {
        checkAnswerLeadsToItsMessageAndBack(in: launch("chat"))
    }
    
    func testAnAnswerInAChatFromTheListLeadsToItsMessageAndBack() {
        let app = launch("app")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Priya'")).firstMatch.tapWhenThere()
        checkAnswerLeadsToItsMessageAndBack(in: app)
    }
    
    /// The chat with Priya is open.
    private func checkAnswerLeadsToItsMessageAndBack(in app: XCUIApplication) {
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
        let isMessage = NSPredicate(format: "label CONTAINS 'karaoke friday'")
        let message = app.buttons.matching(isMessage).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        attach(app, "Sources")
        message.tap()
        
        XCTAssertTrue(sources.waitForNonExistence(timeout: 10), "Both sheets have to be gone")
        // Long enough for a chat that would open anew.
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Message")
        let backToAnswer = app.buttons["Back to answer"].firstMatch
        XCTAssertTrue(backToAnswer.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any).matching(isMessage).firstMatch.exists, "The chat shows its messages")
        XCTAssertTrue(app.buttons["Chat options"].firstMatch.isHittable)
        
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
        XCTAssertTrue(askTab(in: app).isSelected)
        attach(app, "Chosen")
        
        youTab(in: app).tap()
        // The bar is only on the first page of a tab.
        XCTAssertTrue(app.navigationBars["AI credits"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Past questions"].exists)
    }
    
    func testBackFromTheCreditsLeadsToAskWitly() {
        let app = launch("askTabNoCredits")
        app.buttons["See credits"].firstMatch.tapWhenThere()
        let credits = app.navigationBars["AI credits"]
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        attach(app, "Credits-From-Ask")
        
        credits.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["See credits"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Credits-Back-In-Ask")
        XCTAssertTrue(app.buttons["See credits"].firstMatch.isHittable)
        XCTAssertTrue(askTab(in: app).isSelected)
        
        youTab(in: app).tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(credits.exists, "You is at its first page")
    }
    
    func testATapOnYouLeavesTheCreditsForYou() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Only an iPad has the bar on this page")
        let app = launch("askTabNoCredits")
        app.buttons["See credits"].firstMatch.tapWhenThere()
        let credits = app.navigationBars["AI credits"]
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        
        youTab(in: app).tap()
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Credits-Tap-On-You")
        XCTAssertFalse(credits.exists, "You is at its first page")
        XCTAssertTrue(youTab(in: app).isSelected)
        XCTAssertFalse(askTab(in: app).isSelected)
    }
    
    // MARK: - An answer that was charged
    
    /// The connection is gone for 15 seconds after the question.
    func testAnAnswerSurvivesALostConnection() {
        let app = launch("askLost")
        let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
        field.firstMatch.tapWhenThere()
        field.firstMatch.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
        
        Thread.sleep(forTimeInterval: 8)
        attach(app, "Lost-Connection")
        XCTAssertFalse(failure(in: app).exists, "The answer can still come")
        XCTAssertTrue(app.buttons["Sources"].firstMatch.waitForExistence(timeout: 40))
        XCTAssertFalse(failure(in: app).exists)
        attach(app, "Answer-After-A-Lost-Connection")
    }
    
    /// Asked half a minute before the app was opened, which closed right after the question.
    func testAnAnswerSurvivesClosingTheApp() {
        let app = launch("askClosed")
        openPastQuestion(in: app)
        attach(app, "Opened-Again")
        let answer = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Nobody has told Jonah yet'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 40))
        XCTAssertFalse(failure(in: app).exists)
        attach(app, "Answer-After-Closing")
    }
    
    /// Asked six minutes before: the server doesn't have the answer any more.
    func testAnAnswerThatIsGoneIsAFailure() {
        let app = launch("askTooLate")
        openPastQuestion(in: app)
        XCTAssertTrue(failure(in: app).waitForExistence(timeout: 20))
        attach(app, "Too-Late")
    }
    
    private func openPastQuestion(in app: XCUIApplication) {
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Who tells Jonah?'")).firstMatch.tapWhenThere()
        XCTAssertTrue(app.navigationBars["Past questions"].waitForNonExistence(timeout: 10))
    }
    
    private func failure(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Witly couldn’t answer this'")).firstMatch
    }
    
    // MARK: - Slow scrolls in the sheet of a chat
    
    // As in `WitlySlowScrollUITests`: a finger that scrolls slowly must not press the button it started on.
    
    func testASlowScrollDoesNotOpenTheSources() {
        let app = launch("chat", textSize: Self.largestText)
        openAsk(in: app)
        let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
        field.firstMatch.tapWhenThere()
        field.firstMatch.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
        
        let sources = app.buttons["Sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 20))
        checkSlowScroll(app, from: sources, isAtEnd: true)
        // A finger that rests first. A tap gesture around the buttons stops nothing then.
        checkSlowScroll(app, from: sources, isAtEnd: true, afterResting: 1.2)
        sources.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'karaoke friday'")).firstMatch.waitForExistence(timeout: 10),
                      "A tap still opens them")
    }
    
    /// From the bin beside a question. The question itself can't show the fault: it has a menu for a held finger.
    func testASlowScrollDoesNotDeleteAPastQuestion() {
        let app = launch("chat", textSize: Self.largestText)
        openAsk(in: app)
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let bin = app.buttons["Delete question"].firstMatch
        XCTAssertTrue(bin.waitForExistence(timeout: 10))
        checkSlowScroll(app, from: bin, isAtEnd: false)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        bin.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "A tap still asks whether to delete it")
    }
    
    func testHoldingAPastQuestionOpensItsMenu() {
        let app = launch("chat")
        openAsk(in: app)
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let question = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        XCTAssertFalse(menuItem(in: app).exists)
        question.press(forDuration: 1)
        XCTAssertTrue(menuItem(in: app).waitForExistence(timeout: 5))
        attach(app, "Menu-Of-A-Past-Question")
        XCTAssertFalse(app.buttons["Sources"].firstMatch.exists, "Holding doesn't open the question")
    }
    
    /// A usual scroll starts long before the menu would come, also if the finger rests afterwards.
    func testScrollingFromAPastQuestionOpensNoMenu() {
        let app = launch("chat", textSize: Self.largestText)
        openAsk(in: app)
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let question = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let before = question.frame.minY
        let start = question.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -60)), withVelocity: 400, thenHoldForDuration: 1)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Scroll-From-A-Past-Question")
        XCTAssertFalse(menuItem(in: app).exists)
        XCTAssertTrue(question.exists && question.isHittable, "The question was opened")
        XCTAssertGreaterThan(abs(question.frame.minY - before), 5, "It has to scroll, or this proves nothing")
    }
    
    /// Also for a film: the hint comes back while the field goes down with the keyboard, and has to be in it all the way. VoiceOver has
    /// the hint as the name of the field, so nothing here can say where it stands: look at the film for that.
    func testTheHintComesBackAfterSending() {
        for _ in 0..<3 {
            let app = launch("ask")
            XCTAssertTrue(app.buttons["Send question"].firstMatch.waitForExistence(timeout: 20))
            let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
            field.tapWhenThere()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            field.typeText("What did I miss?")
            Thread.sleep(forTimeInterval: 1)
            app.buttons["Send question"].firstMatch.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 2)
            let next = app.textViews["Ask a follow-up"].exists ? app.textViews["Ask a follow-up"] : app.textFields["Ask a follow-up"]
            XCTAssertTrue(next.exists)
        }
    }
    
    // MARK: - Helpers
    
    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"
    
    private func askTab(in app: XCUIApplication) -> XCUIElement {
        tab("Ask Witly", identifier: "witly-tabs-ask", in: app)
    }
    
    private func youTab(in app: XCUIApplication) -> XCUIElement {
        tab("You", identifier: "witly-tabs-you", in: app)
    }
    
    /// An iPad has no tab bar for a test, only the buttons in it.
    private func tab(_ name: String, identifier: String, in app: XCUIApplication) -> XCUIElement {
        UIDevice.current.userInterfaceIdiom == .pad ? app.buttons[identifier].firstMatch : app.tabBars.buttons[name].firstMatch
    }
    
    private func openAsk(in app: XCUIApplication) {
        app.buttons["Chat options"].firstMatch.tapWhenThere()
        let ask = app.buttons["Ask about this chat"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 20))
        for _ in 0..<4 where !ask.isHittable {
            app.swipeUp()
        }
        ask.tap()
        XCTAssertTrue(app.buttons["Back to Priya"].firstMatch.waitForExistence(timeout: 10))
    }
    
    /// In the menu of a past question. The button beside each question is called "Delete question".
    private func menuItem(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Delete"].firstMatch
    }
    
    /// Moves the finger slowly, in one and a half seconds. Either button shows something over the page when it is pressed.
    private func checkSlowScroll(_ app: XCUIApplication, from button: XCUIElement, isAtEnd: Bool, afterResting rest: TimeInterval = 0.05) {
        for distance in [34, 60] as [CGFloat] {
            // Quickly, which presses nothing. The other way it would close the sheet.
            for _ in 0..<4 where isAtEnd {
                app.swipeUp()
            }
            Thread.sleep(forTimeInterval: 1)
            guard button.exists, button.isHittable else {
                attach(app, "Slow-Scroll-Missing")
                XCTFail("\(button) can't be reached")
                return
            }
            let before = button.frame.minY
            let start = button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: rest, thenDragTo: start.withOffset(.init(dx: 0, dy: isAtEnd ? distance : -distance)),
                        withVelocity: .init(distance / 1.5), thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Slow-Scroll-\(rest)-\(Int(distance))")
            guard button.exists, button.isHittable else {
                XCTFail("Scrolling by \(Int(distance)) points pressed \(button)")
                return
            }
            XCTAssertGreaterThan(abs(button.frame.minY - before), 5, "It has to scroll, or this proves nothing")
        }
    }
    
    private func launch(_ screen: String, textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        for name in ["LOOK", "BAR", "ASK", "BOARD", "IN_CHAT", "IDEA_CARD", "MAKE"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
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

private extension XCUIElement {
    func tapWhenThere(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: 20), "\(self) isn't there", file: file, line: line)
        tap()
    }
}
