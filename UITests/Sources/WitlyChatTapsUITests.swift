//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What a tap in an open chat does to the keyboard, and what copying says. On made-up data. The simulator needs its own keyboard, without a
/// hardware one. Run it on an iPhone SE too.
@MainActor
final class WitlyChatTapsUITests: XCTestCase {
    private static let theirs = "Are you eating with us tonight?"
    /// From the left edge of what is found for a message. That starts 37 points before its bubble, as the hidden arrow for a reply belongs to it.
    /// This is on the edge of the bubble, before its text.
    private static let toEdge: CGFloat = 41
    private static let toText: CGFloat = 60
    
    func testATapOnTheBackgroundClosesTheKeyboardAndKeepsTheDraft() {
        checkBackground(hasNewLook: true)
    }
    
    func testATapOnTheBackgroundInTodaysLook() {
        checkBackground(hasNewLook: false)
    }
    
    /// Uses nothing that is new, so it also runs on an older app, to see what it did before.
    func testATapOnAMessageIsAsBefore() {
        let app = open("chat")
        let message = text("the WHOLE thing", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        let keyboard = app.keyboards.firstMatch
        Thread.sleep(forTimeInterval: 1)
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        Thread.sleep(forTimeInterval: 1)
        tap(x: message.frame.minX + Self.toEdge, y: message.frame.midY, in: app)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Message-Tapped")
        XCTAssertTrue(keyboard.exists, "A tap on the edge of a message closed the keyboard. \(message.frame)")
    }
    
    /// By itself iOS gives the text the focus, as it can be selected, and the keyboard closes.
    func testATapOnTheTextKeepsTheKeyboard() {
        checkText(hasNewLook: true)
    }
    
    func testATapOnTheTextInTodaysLook() {
        checkText(hasNewLook: false)
    }
    
    /// Right above it, with the keyboard open and on its side too.
    func testANoticeStandsAboveTheMessageField() {
        for hasNewLook in [true, false] {
            let app = open("chat-notice-above-field", hasNewLook: hasNewLook)
            defer { XCUIDevice.shared.orientation = .portrait }
            let name = hasNewLook ? "New" : "Today"
            let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
            XCTAssertTrue(app.buttons["witly-undo"].firstMatch.waitForExistence(timeout: 20))
            checkNotice(above: field, hasNewLook: hasNewLook, in: app, "Notice-\(name)")
            
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            checkNotice(above: field, hasNewLook: hasNewLook, in: app, "Notice-\(name)-Keyboard")
            XCUIDevice.shared.orientation = .landscapeLeft
            checkNotice(above: field, hasNewLook: hasNewLook, in: app, "Notice-\(name)-Side-Keyboard")
            XCUIDevice.shared.orientation = .portrait
        }
    }
    
    /// 12 above the message field, which has some space of its own around its text. In today's look the bar with "Witly" and the suggestions is
    /// always there above the field, so the notice stands above that. It has 4 points around "Undo".
    private func checkNotice(above field: XCUIElement, hasNewLook: Bool, in app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 2)
        attach(app, name)
        let undo = app.buttons["witly-undo"].firstMatch.frame
        if hasNewLook {
            let gap = field.frame.minY - undo.maxY - 4
            XCTAssertGreaterThanOrEqual(gap, 11, name)
            XCTAssertLessThanOrEqual(gap, 40, name)
            return
        }
        let witly = app.buttons["Witly"].firstMatch
        XCTAssertTrue(witly.exists, "\(name): the bar has to be there")
        // The button is in the middle of the bar, which is 66 high (`WitlySuggestionsBarView.minHeight`).
        let bar = witly.frame.midY - 33
        if bar - 12 >= undo.height + 8 {
            XCTAssertEqual(bar - undo.maxY - 4, 12, accuracy: 2, name)
        } else {
            // A small iPhone on its side with the keyboard has no room for it. Then it stays on the screen.
            XCTAssertEqual(undo.minY - 4, 0, accuracy: 4, name)
        }
    }
    
    func testCopyingAMessageSaysSo() {
        let app = open("chat-short")
        let message = text(Self.theirs, in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        // Until the chat stands.
        Thread.sleep(forTimeInterval: 1)
        message.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.5)).withOffset(.init(dx: 60, dy: 0)).press(forDuration: 1)
        let copy = app.buttons["Copy"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        copy.tap()
        let copied = app.staticTexts["Copied"].firstMatch
        XCTAssertTrue(copied.waitForExistence(timeout: 2))
        attach(app, "Copied")
        XCTAssertTrue(copied.waitForNonExistence(timeout: 5))
    }
    
    /// Everybody has a name or a number, or is "Unknown person". An address starts with "@" and has a colon.
    func testWhoReactedHasNoAddress() {
        let app = open("chat-names-reactions")
        XCTAssertTrue(text("Unknown person", in: app).waitForExistence(timeout: 20))
        attach(app, "Who-Reacted")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES '.*@.+:.+'")).firstMatch.exists)
    }
    
    // MARK: - Helpers
    
    private func checkText(hasNewLook: Bool, line: UInt = #line) {
        let app = open("chat", hasNewLook: hasNewLook)
        let message = text("the WHOLE thing", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 20), line: line)
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        let keyboard = app.keyboards.firstMatch
        Thread.sleep(forTimeInterval: 1)
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one", line: line)
        field.typeText("not")
        Thread.sleep(forTimeInterval: 1)
        tap(x: message.frame.minX + Self.toText, y: message.frame.midY, in: app)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(keyboard.exists, "A tap on the text of a message closed the keyboard. \(message.frame)", line: line)
        // The field still has the cursor.
        app.typeText(" yet")
        XCTAssertEqual(field.value as? String, "not yet", line: line)
        attach(app, "Text-Tapped-\(hasNewLook ? "New" : "Today")")
        
        // Holding the text opens the menu of the message as before.
        message.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.5)).withOffset(.init(dx: Self.toText, dy: 0)).press(forDuration: 1)
        XCTAssertTrue(app.buttons[hasNewLook ? "Copy" : "Copy text"].firstMatch.waitForExistence(timeout: 5), line: line)
    }
    
    private func checkBackground(hasNewLook: Bool, line: UInt = #line) {
        let app = open("chat-short", hasNewLook: hasNewLook)
        let message = text(Self.theirs, in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 20), line: line)
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), line: line)
        let keyboard = app.keyboards.firstMatch
        Thread.sleep(forTimeInterval: 1)
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one", line: line)
        field.typeText("not yet")
        // Until the messages stand above the keyboard.
        Thread.sleep(forTimeInterval: 1)
        
        // On the message itself nothing changes.
        tap(x: message.frame.minX + Self.toEdge, y: message.frame.midY, in: app)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(keyboard.exists, "A tap on the edge of a message is as before. \(message.frame)", line: line)
        
        // Beside it, at the other side of the screen.
        tap(x: app.frame.maxX - 12, y: message.frame.midY, in: app)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "beside a message", line: line)
        XCTAssertEqual(field.value as? String, "not yet", line: line)
        attach(app, "Background-Tapped-\(hasNewLook ? "New" : "Today")")
        
        // Above all messages, where there is no row.
        Thread.sleep(forTimeInterval: 1)
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), line: line)
        Thread.sleep(forTimeInterval: 1)
        tap(x: 4, y: app.navigationBars.firstMatch.frame.maxY + 40, in: app)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "above the messages", line: line)
        XCTAssertEqual(field.value as? String, "not yet", line: line)
    }
    
    private func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
    
    private func tap(x: CGFloat, y: CGFloat, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: x, dy: y)).tap()
    }
    
    private func open(_ screen: String, hasNewLook: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        let isOn = hasNewLook ? "1" : "0"
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": isOn, "WITLY_IDEA_CARD": isOn, "WITLY_MESSAGE_MENU": isOn]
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
