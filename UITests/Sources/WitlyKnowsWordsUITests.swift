//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "In your words" in the new look, on made-up data. Its buttons are below the box, so with large text they start behind the keyboard.
@MainActor
final class WitlyKnowsWordsUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testTheButtonsCanBeReachedWithLargeText() {
        let app = openWords(textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
        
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
        XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
        // With something to lose, the sheet can't be dragged away.
        app.typeText("Likes tea")
        
        drag(app, from: 0.4, to: 0.12)
        drag(app, from: 0.2, to: 0.98)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        attach(app, "Words-Keyboard-Closed-Usual-Text")
        XCTAssertTrue(app.buttons["Save"].firstMatch.exists)
    }
    
    func testYourRulesOpensTheirOwnPage() {
        let (app, _) = openRules()
        attach(app, "Rules-From-Your-Page")
        // Nothing was typed, so it doesn't ask.
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(rulesRow(in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(question(in: app).exists)
    }
    
    /// As Back does. Only "Discard" throws it away.
    func testCancelOnYourRulesAsksOnceSomethingIsTyped() {
        let (app, text) = openRules()
        let cancel = typeHello(in: text, of: app)
        cancel.tap()
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5), "What was typed is gone without a question")
        XCTAssertTrue(question.staticTexts["Save changes?"].exists)
        XCTAssertTrue(question.buttons["Save"].exists)
        attach(app, "Rules-Cancel-Asks")
        answer("Cancel", to: question)
        XCTAssertTrue(hasHello(text), "What was typed is still there")
        
        cancel.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        answer("Discard", to: question)
        XCTAssertTrue(text.waitForNonExistence(timeout: 5), "The page closes")
        XCTAssertTrue(rulesRow(in: app).waitForExistence(timeout: 5))
    }
    
    /// "Cancel" of the page lies about where "Save" of the question comes up, and threw away what was typed.
    func testASecondQuickTapAfterBackLosesNothing() throws {
        for gap in [0.15, 0.25] {
            let (app, text) = openRules()
            let cancel = typeHello(in: text, of: app).frame
            let bar = app.navigationBars.firstMatch.frame
            let back = app.navigationBars.buttons["Back"].firstMatch.frame
            // XCTest plays taps this close together only beside a finger that is down all the time, so one rests on the title.
            try WitlyFingers.play([.init(down: 0, at: .init(x: bar.midX, y: bar.midY), up: 0.8),
                                   .tap(.init(x: back.midX, y: back.midY), at: 0.1),
                                   .tap(.init(x: cancel.midX, y: cancel.midY), at: 0.1 + gap)])
            let question = question(in: app)
            XCTAssertTrue(question.waitForExistence(timeout: 5), "Back asks, and a tap \(gap) s later answers nothing")
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Rules-Back-Then-Cancel-\(gap)")
            XCTAssertTrue(question.exists, "A tap \(gap) s after Back answered it")
            answer("Cancel", to: question)
            XCTAssertTrue(hasHello(text), "What was typed is gone, \(gap) s after Back")
        }
    }
    
    /// From "Why these replies?" the page is in a sheet.
    func testPullingDownTheSheetOfYourRulesLosesNothing() {
        // Without changes the same pull closes it, or this would prove nothing.
        for isTyped in [false, true] {
            let (app, text) = openRules(inSheet: true)
            if isTyped {
                _ = typeHello(in: text, of: app)
            }
            let title = app.navigationBars.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            title.press(forDuration: 0.05, thenDragTo: title.withOffset(.init(dx: 0, dy: app.frame.height * 0.7)))
            if isTyped {
                // As long as a sheet needs to close.
                Thread.sleep(forTimeInterval: 2)
                attach(app, "Rules-Sheet-Pulled")
                XCTAssertTrue(hasHello(text), "What was typed went with the sheet")
            } else {
                XCTAssertTrue(text.waitForNonExistence(timeout: 5), "The pull closes the sheet")
            }
        }
    }
    
    /// In both looks. Only "Discard" throws it away.
    func testCancelOnInYourWordsAsksOnceSomethingIsTyped() {
        for isToday in [false, true] {
            let app = openWords(textSize: "UICTContentSizeCategoryL", isToday: isToday)
            let typed = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Hello'")).firstMatch
            // The box has the cursor from the start.
            XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
            app.typeText("Hello")
            XCTAssertTrue(typed.waitForExistence(timeout: 5))
            let cancel = app.buttons["Cancel"].firstMatch
            showAboveKeyboard(cancel, in: app)
            cancel.tap()
            let question = question(in: app)
            XCTAssertTrue(question.waitForExistence(timeout: 5), "What was typed is gone without a question")
            XCTAssertTrue(question.staticTexts["Save changes?"].exists)
            XCTAssertTrue(question.buttons["Save"].exists)
            attach(app, isToday ? "Words-Cancel-Asks-Today" : "Words-Cancel-Asks")
            answer("Cancel", to: question)
            XCTAssertTrue(typed.exists, "What was typed is still there")
            
            cancel.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            answer("Discard", to: question)
            XCTAssertTrue(typed.waitForNonExistence(timeout: 5), "The sheet closes")
            XCTAssertFalse(cancel.exists)
        }
    }
    
    func testCancelOnInYourWordsJustClosesWithoutChanges() {
        for isToday in [false, true] {
            let app = openWords(textSize: "UICTContentSizeCategoryL", isToday: isToday)
            let cancel = app.buttons["Cancel"].firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 10))
            showAboveKeyboard(cancel, in: app)
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "The sheet closes")
            XCTAssertFalse(question(in: app).exists)
        }
    }
    
    /// The page moves down for "Offline" and back up, while somebody types.
    func testOfflineStandsAboveTheBoxAndTypingGoesOn() {
        for isToday in [false, true] {
            let look = isToday ? "Today" : "New"
            let app = openWords(textSize: "UICTContentSizeCategoryL", isToday: isToday, notice: "comesAndGoes")
            let sign = app.descendants(matching: .any)["witly-connection-notice"].firstMatch
            XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
            app.typeText("Hello")
            let typed = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Hello'")).firstMatch
            XCTAssertTrue(typed.waitForExistence(timeout: 5))
            
            XCTAssertTrue(sign.waitForNonExistence(timeout: 15))
            Thread.sleep(forTimeInterval: 1)
            let usual = typed.frame.minY
            XCTAssertTrue(sign.waitForExistence(timeout: 15))
            XCTAssertLessThan(sign.frame.maxY, typed.frame.minY + 0.5, "It shows before the box has moved away")
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Words-Offline-\(look)")
            XCTAssertGreaterThan(sign.frame.minY, app.navigationBars.firstMatch.frame.maxY)
            XCTAssertLessThan(sign.frame.maxY, typed.frame.minY + 0.5, "It lies on the field")
            XCTAssertGreaterThan(typed.frame.minY, usual + 30)
            checkGap(below: sign, to: typed, isToday: isToday)
            checkCursorCanBeSeen(in: app)
            app.typeText(" there")
            
            XCTAssertTrue(sign.waitForNonExistence(timeout: 15))
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertEqual(typed.frame.minY, usual, accuracy: 2)
            XCTAssertTrue(app.keyboards.firstMatch.exists)
            app.typeText(" again")
            XCTAssertTrue((typed.value as? String)?.contains("Hello there again") == true, "The cursor stays where it was")
            attach(app, "Words-After-Offline-\(look)")
        }
    }
    
    func testOfflineStandsAboveTheBoxWithTheLargestText() {
        for isToday in [false, true] {
            let app = openWords(textSize: "UICTContentSizeCategoryAccessibilityXXXL", isToday: isToday, notice: "1")
            let sign = app.descendants(matching: .any)["witly-connection-notice"].firstMatch
            XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
            app.typeText("Hello")
            let typed = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Hello'")).firstMatch
            XCTAssertTrue(typed.waitForExistence(timeout: 5))
            // To the start of the page, from the line that was typed in. It was there from the beginning.
            drag(app, from: 0.25, to: 0.5)
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Words-Offline-Largest-\(isToday ? "Today" : "New")")
            XCTAssertTrue(sign.exists)
            XCTAssertLessThan(sign.frame.maxY, typed.frame.minY + 0.5, "It lies on the field")
            checkGap(below: sign, to: typed, isToday: isToday)
            // Typing shows the line again.
            app.typeText("!")
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Words-Offline-Largest-Typed-\(isToday ? "Today" : "New")")
            checkCursorCanBeSeen(in: app)
        }
    }
    
    /// As without "Offline". On a low iPhone they are behind the keyboard either way, and the page scrolls to them.
    func testSaveAndCancelStayAboveTheKeyboardWithOffline() {
        let app = openWords(textSize: "UICTContentSizeCategoryL", notice: "1")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
        XCTAssertTrue(app.descendants(matching: .any)["witly-connection-notice"].firstMatch.waitForExistence(timeout: 10))
        app.typeText("Hello")
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "Words-Offline-Buttons")
        let save = app.buttons["Save"].firstMatch
        let cancel = app.buttons["Cancel"].firstMatch
        if app.frame.height < 800 {
            showAboveKeyboard(save, in: app)
            showAboveKeyboard(cancel, in: app)
            attach(app, "Words-Offline-Buttons-Scrolled")
        }
        XCTAssertLessThan(save.frame.maxY, cancel.frame.minY + 1)
        XCTAssertLessThan(cancel.frame.maxY, keyboard.frame.minY + 0.5)
        XCTAssertTrue(save.isHittable)
        XCTAssertTrue(cancel.isHittable)
    }
    
    /// On an iPhone SE little is left between "Offline" and the keyboard, with the largest text a little less than a line.
    func testOfflineOnItsSideWithTheKeyboard() {
        for (name, size) in [("Usual", "L"), ("Largest", "AccessibilityXXXL")] {
            for isToday in [false, true] {
                let app = openWords(textSize: "UICTContentSizeCategory\(size)", isToday: isToday, notice: "1")
                let keyboard = app.keyboards.firstMatch
                XCTAssertTrue(app.waitForKeyboardOnScreen(), "The simulator has to show its own keyboard.")
                XCUIDevice.shared.orientation = .landscapeLeft
                let isTurned = expectation(for: NSPredicate { _, _ in app.frame.width > app.frame.height }, evaluatedWith: nil)
                wait(for: [isTurned], timeout: 10)
                XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
                app.typeText("Hello")
                // The page scrolls to the line once the keyboard is there again.
                Thread.sleep(forTimeInterval: 2.5)
                attach(app, "Words-Offline-Side-\(name)-\(isToday ? "Today" : "New")")
                
                let typed = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS 'Hello'")).firstMatch
                XCTAssertTrue(typed.exists)
                let sign = app.descendants(matching: .any)["witly-connection-notice"].firstMatch
                XCTAssertTrue(sign.exists)
                XCTAssertGreaterThan(sign.frame.minY, app.navigationBars.firstMatch.frame.maxY - 0.5, "It has to stand above the box, or this proves nothing")
                XCTAssertLessThan(sign.frame.maxY, keyboard.frame.minY + 0.5)
                checkCursorCanBeSeen(in: app, isWhole: name == "Usual")
                XCUIDevice.shared.orientation = .portrait
            }
        }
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
    
    /// From the user's own page, so that there is one to go back to.
    private func openRules(inSheet: Bool = false) -> (app: XCUIApplication, text: XCUIElement) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "knowsYou"]
        if inSheet {
            app.launchEnvironment["WITLY_SHEET"] = "1"
        }
        app.launch()
        
        let row = rulesRow(in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        for _ in 0..<5 where !row.isHittable {
            drag(app, from: 0.7, to: 0.3)
        }
        row.tap()
        let text = app.descendants(matching: .any)["witly-board-rules_text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        return (app, text)
    }
    
    private func rulesRow(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your rules'")).firstMatch
    }
    
    /// - Returns: "Cancel" of the page, above the keyboard.
    private func typeHello(in text: XCUIElement, of app: XCUIApplication) -> XCUIElement {
        text.tap()
        text.typeText("Hello")
        XCTAssertTrue(hasHello(text))
        let cancel = app.buttons["Cancel"].firstMatch
        showAboveKeyboard(cancel, in: app)
        return cancel
    }
    
    private func showAboveKeyboard(_ button: XCUIElement, in app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        for _ in 0..<8 where !app.shows(allOf: button, above: keyboard) {
            drag(app, from: 0.4, to: 0.12)
        }
        XCTAssertTrue(app.shows(allOf: button, above: keyboard))
        // Until the page stands.
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// In the new look the box starts 12 below "Offline", and its text 12 below that.
    private func checkGap(below sign: XCUIElement, to typed: XCUIElement, isToday: Bool) {
        guard !isToday else { return }
        XCTAssertEqual(typed.frame.minY - sign.frame.maxY, 24, accuracy: 3)
    }
    
    /// - Parameter isWhole: false where the room is lower than a line. Then only what is empty above its letters may be missing, about a sixth.
    private func checkCursorCanBeSeen(in app: XCUIApplication, isWhole: Bool = true) {
        let cursor = app.descendants(matching: .any)["witly-cursor"].firstMatch
        XCTAssertTrue(cursor.exists)
        XCTAssertGreaterThan(cursor.frame.height, 10)
        XCTAssertLessThan(cursor.frame.maxY, app.keyboards.firstMatch.frame.minY + 1.5, "The line with the cursor is behind the keyboard")
        let sign = app.descendants(matching: .any)["witly-connection-notice"].firstMatch.frame
        let top = cursor.frame.minY + (isWhole ? 0 : cursor.frame.height / 6)
        XCTAssertGreaterThan(top, sign.maxY - 1.5, "The line with the cursor is behind Offline")
    }
    
    private func hasHello(_ text: XCUIElement) -> Bool {
        text.exists && (text.value as? String)?.contains("Hello") == true
    }
    
    /// Our card, not an alert.
    private func question(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-question"].firstMatch
    }
    
    /// It takes no tap at first, and the page none for as long after the answer (`WitlyRestTime.question`).
    private func answer(_ button: String, to question: XCUIElement) {
        Thread.sleep(forTimeInterval: 0.8)
        question.buttons[button].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
    }
    
    /// From a person's page, as in the app, so that it is a sheet.
    private func openWords(textSize: String, isToday: Bool = false, notice: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "knowsPerson"]
        if isToday {
            app.launchEnvironment["WITLY_KNOWS"] = "0"
        }
        app.launchEnvironment["WITLY_NOTICE"] = notice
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
