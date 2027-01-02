//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The menu of a held message with the largest text, where it scrolls. A finger that scrolls it slowly is still over the button it
/// started on when it lifts, and must not press it. Today's menu has the same tests, once low as it opens, where the finger pulls the
/// sheet, and once pulled up, where it scrolls. Run it on an iPhone: on an iPad the menu may fit.
@MainActor
final class WitlyMessageMenuUITests: XCTestCase {
    func testASlowScrollFromAReactionSendsNothing() {
        checkSlowScroll { $0.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add reaction'")).firstMatch }
    }
    
    func testASlowScrollFromReplyPressesNothing() {
        checkSlowScroll { self.reply(in: $0) }
    }
    
    /// It is the last one, so this scrolls back up from the end.
    func testASlowScrollFromDeletePressesNothing() {
        checkSlowScroll(from: .end) { self.delete(in: $0) }
    }
    
    func testATapAndALongPressStillPress() {
        for duration in [0.05, 1.5] {
            let app = launch()
            reply(in: app).press(forDuration: duration)
            XCTAssertTrue(reply(in: app).waitForNonExistence(timeout: 5), "Pressed for \(duration) s")
        }
    }
    
    /// As the menu opens on an iPhone SE, the fade reaches up over Reply, and its word can still be read.
    func testATapOnTheLowerPartOfReplyPresses() {
        let app = launch()
        attach(app, "Reply-Pale")
        reply(in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.72)).tap()
        XCTAssertTrue(reply(in: app).waitForNonExistence(timeout: 5))
    }
    
    /// A finger that rests on the button before it scrolls. The tap gesture around the buttons is over after about half a second and
    /// stops nothing then.
    func testAScrollFromReplyAfterRestingPressesNothing() {
        // Each rest is tried, also after one that failed.
        checkDrag(by: -40, afterResting: 0.5) { self.reply(in: $0) }
        checkDrag(by: -40, afterResting: 1.2) { self.reply(in: $0) }
    }
    
    func testAScrollFromAReactionAfterRestingSendsNothing() {
        checkDrag(by: -40, afterResting: 0.5) { self.reaction(in: $0) }
        checkDrag(by: -40, afterResting: 1.2) { self.reaction(in: $0) }
    }
    
    func testAScrollBy60AfterRestingPressesNothing() {
        checkDrag(by: -60, afterResting: 1.2) { self.reply(in: $0) }
        checkDrag(by: -60, afterResting: 1.2) { self.reaction(in: $0) }
    }
    
    func testAScrollBy150AfterRestingPressesNothing() {
        checkDrag(by: -150, afterResting: 1.2) { self.reply(in: $0) }
        checkDrag(by: -150, afterResting: 1.2) { self.reaction(in: $0) }
    }
    
    /// Down from the top there is nothing to scroll, so the finger pulls at the sheet, too little to close it.
    func testASlowPullDownPressesNothing() {
        checkDrag(by: 50, afterResting: 0.05) { self.reply(in: $0) }
        checkDrag(by: 50, afterResting: 0.05) { self.reaction(in: $0) }
    }
    
    func testAPullDownAfterRestingPressesNothing() {
        checkDrag(by: 50, afterResting: 1.2) { self.reply(in: $0) }
        checkDrag(by: 50, afterResting: 1.2) { self.reaction(in: $0) }
    }
    
    private func reaction(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add reaction'")).firstMatch
    }
    
    /// Moves the finger in one and a half seconds.
    /// - Parameter distance: up if it is negative, which has to scroll the menu.
    private func checkDrag(by distance: CGFloat, afterResting rest: TimeInterval, on button: (XCUIApplication) -> XCUIElement) {
        let app = launch()
        let element = button(app)
        guard element.waitForExistence(timeout: 5), element.isHittable else {
            XCTFail("The button can't be reached")
            return
        }
        let before = reply(in: app).frame.minY
        let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: rest, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)),
                    withVelocity: .init(abs(distance) / 1.5), thenHoldForDuration: 0)
        // What it does comes a moment after the menu has closed.
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "Rested-\(rest)-Moved-\(Int(distance))")
        // Any button closes the menu. A reaction can be scrolled out of sight, and Reply can't.
        guard reply(in: app).exists else {
            XCTFail("Moving by \(Int(distance)) points after \(rest) s pressed it")
            return
        }
        if distance < 0 {
            XCTAssertGreaterThan(before - reply(in: app).frame.minY, 5, "It has to scroll, or this proves nothing")
        }
    }
    
    /// The fade is 72 high. The middle of the two lines is about 43 above the edge, and that of "everyone" only about 11, where it can't be read.
    func testDeleteTakesNoTapBeforeItsWordsShow() {
        continueAfterFailure = false
        let app = launch()
        let button = delete(in: app)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        // The finger rests at the end of each drag, so that nothing goes on by itself.
        for _ in 0..<40 {
            let way = button.frame.maxY - (app.frame.maxY + 30)
            guard abs(way) > 3 else { break }
            let step = min(max(way, -250), 250) + (way > 0 ? 10 : -10)
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).withOffset(.init(dx: 0, dy: step / 2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -step)), withVelocity: abs(way) < 50 ? 60 : 300, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertEqual(button.frame.maxY, app.frame.maxY + 30, accuracy: 4, "The row has to stand there, or this proves nothing")
        attach(app, "Delete-Without-Words")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.minY + 6)).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(button.exists, "It was pressed before its last line could be read.")
    }
    
    func testATapOnDeleteStillAsks() {
        let app = launch()
        scrollToTheEnd(of: app)
        delete(in: app).tap()
        let question = app.alerts["Delete for everyone?"].firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers())
        attach(app, "Delete-Asks")
        XCTAssertTrue(question.staticTexts["This cannot be undone."].exists)
        XCTAssertTrue(question.buttons["Delete"].exists)
        XCTAssertEqual(question.textFields.count + question.textViews.count, 0, "It asks for no reason")
        XCTAssertFalse(delete(in: app).exists)
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
    }
    
    // MARK: - Today's menu
    
    /// The sheet comes up a little with the finger, and goes back.
    func testPullingTodaysMenuFromReplyPressesNothing() {
        checkSlowScroll(from: .low, isToday: true) { self.reply(in: $0) }
    }
    
    func testASlowScrollInTodaysMenuFromReplyPressesNothing() {
        checkSlowScroll(isToday: true) { self.reply(in: $0) }
    }
    
    /// The last one here too.
    func testASlowScrollInTodaysMenuFromRemovePressesNothing() {
        checkSlowScroll(from: .end, isToday: true) { $0.buttons["Remove message"].firstMatch }
    }
    
    func testATapAndALongPressStillPressInTodaysMenu() {
        for duration in [0.05, 1.5] {
            let app = launch(isToday: true)
            reply(in: app).press(forDuration: duration)
            XCTAssertTrue(reply(in: app).waitForNonExistence(timeout: 5), "Pressed for \(duration) s")
        }
    }
    
    // MARK: - A reply in progress
    
    func testCopyKeepsTheQuoteOfAReply() {
        checkCopyKeepsTheQuote(isToday: false)
    }
    
    func testCopyInTodaysMenuKeepsTheQuoteOfAReply() {
        checkCopyKeepsTheQuote(isToday: true)
    }
    
    // MARK: - Suggest
    
    /// On somebody else's message and on the user's own.
    func testSuggestGivesIdeasAndSendsNothing() {
        for (words, name) in [("the WHOLE thing", "Theirs"), ("i'm listening", "Own")] {
            let app = launchChat(isToday: false)
            hold(words, in: app)
            let suggest = app.buttons["Suggest"].firstMatch
            XCTAssertTrue(suggest.waitForExistence(timeout: 5), name)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Suggest-Menu-\(name)")
            suggest.tap()
            
            let idea = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Use reply'")).firstMatch
            XCTAssertTrue(idea.waitForExistence(timeout: 20), name)
            attach(app, "Suggest-Ideas-\(name)")
            XCTAssertTrue(app.buttons["Close"].firstMatch.exists, "The message is quoted")
            let send = app.buttons["Send"].firstMatch
            XCTAssertFalse(send.exists && send.isEnabled, "Nothing is in the field")
        }
    }
    
    // MARK: - Make
    
    /// "Use these words" beside the message puts them into the empty description, where they can be changed. A photo has no such button.
    func testUseTheWordsOfAMessage() {
        for (name, isDark, textSize) in [("Light", false, "UICTContentSizeCategoryL"), ("Dark", true, "UICTContentSizeCategoryL"),
                                         ("Largest-Text", false, "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = openMake("make", isDark: isDark, textSize: textSize)
            let use = app.buttons["witly-make-use-words"].firstMatch
            XCTAssertTrue(use.waitForExistence(timeout: 20), name)
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            XCTAssertGreaterThanOrEqual(use.frame.height, 43.5, name)
            XCTAssertLessThanOrEqual(use.frame.maxX, app.frame.maxX - 19.5, name)
            attach(app, "Make-Use-Words-\(name)")
            
            use.tap()
            let scene = app.textFields["witly-make-prompt"].firstMatch
            XCTAssertEqual(scene.value as? String, "ok but who's telling him 😭", name)
            XCTAssertFalse(use.isEnabled, name)
            XCTAssertFalse(app.descendants(matching: .any)["witly-make-news"].firstMatch.exists, "\(name): only Make orders")
            attach(app, "Make-Use-Words-Done-\(name)")
            guard textSize == "UICTContentSizeCategoryL" else { continue }
            scene.tap()
            scene.typeText("!")
            XCTAssertTrue(use.isEnabled, name)
        }
        
        let app = openMake("makePhoto")
        XCTAssertTrue(app.textFields["witly-make-prompt"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["witly-make-use-words"].exists)
    }
    
    // MARK: - Helpers
    
    /// In the whole app, as only that has the menu and the message field of a chat work together.
    private func checkCopyKeepsTheQuote(isToday: Bool) {
        let app = launchChat(isToday: isToday)
        
        hold("the WHOLE thing", in: app)
        XCTAssertTrue(reply(in: app).waitForExistence(timeout: 5))
        reply(in: app).tap()
        // The x of the quote.
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("oh no")
        
        hold("already told everyone", in: app)
        let copy = app.buttons.matching(NSPredicate(format: "label IN {'Copy', 'Copy text'}")).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))
        // The quote went a moment after the menu.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Copied-While-Replying-\(isToday ? "Today" : "New")")
        XCTAssertTrue(close.exists, "The quote stays")
        XCTAssertEqual((field.value as? String)?.lowercased(), "oh no")
    }
    
    private func launchChat(isToday: Bool) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat"]
            .merging(["WITLY_LOOK", "WITLY_IDEA_CARD", "WITLY_MESSAGE_MENU"].map { ($0, isToday ? "0" : "1") }) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }
    
    private func hold(_ words: String, in app: XCUIApplication) {
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        message.press(forDuration: 1.2)
    }
    
    private enum Place {
        /// The start of the list.
        case top
        case end
        /// Today's menu as it opens. Nothing scrolls before it is pulled up.
        case low
    }
    
    /// Moves the finger by less than the height of a button, in one and a half seconds.
    private func checkSlowScroll(from place: Place = .top, isToday: Bool = false, on button: (XCUIApplication) -> XCUIElement) {
        // Each distance is tried, also after one that failed.
        for distance in [34, 60] as [CGFloat] {
            let app = launch(isToday: isToday)
            if isToday, place != .low {
                pullUp(app)
            }
            if place == .end {
                scrollToTheEnd(of: app)
            }
            let element = button(app)
            guard element.waitForExistence(timeout: 5), element.isHittable else {
                XCTFail("The button can't be reached")
                continue
            }
            let before = element.frame.minY
            let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: place == .end ? distance : -distance)),
                        withVelocity: .init(distance / 1.5), thenHoldForDuration: 0)
            // What it does comes a moment after the menu has closed.
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Scrolled-\(Int(distance))")
            guard element.exists else {
                XCTFail("Scrolling by \(Int(distance)) points pressed it")
                continue
            }
            if place != .low {
                XCTAssertGreaterThan(abs(element.frame.minY - before), 5, "It has to scroll, or this proves nothing")
            }
        }
    }
    
    private func reply(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Reply"].firstMatch
    }
    
    private func delete(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Delete for everyone"].firstMatch
    }
    
    /// By the message above the list, so that the list doesn't scroll.
    private func pullUp(_ app: XCUIApplication) {
        let before = reply(in: app).frame.minY
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.55))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.05)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(reply(in: app).frame.minY, before - 100, "The sheet has to come up")
    }
    
    /// Quickly, which presses nothing.
    private func scrollToTheEnd(of app: XCUIApplication) {
        for _ in 0..<4 {
            app.swipeUp()
        }
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// Opens the menu of the user's own message, with the largest text.
    private func launch(isToday: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "message", "WITLY_MESSAGE": "own",
                                 "WITLY_MESSAGE_MENU": isToday ? "0" : "1", "WITLY_MAKE": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(reply(in: app).waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func openMake(_ message: String, isDark: Bool = false, textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "message", "WITLY_MESSAGE": message,
                                 "WITLY_MESSAGE_MENU": "1", "WITLY_MAKE": "1", "WITLY_DARK": isDark ? "1" : "0"]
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
