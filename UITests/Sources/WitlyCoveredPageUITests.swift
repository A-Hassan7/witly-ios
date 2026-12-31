//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// From a chat with the keyboard open to a page over it and back, in the whole app on made-up data. The keyboard is closed then, and
/// the message field isn't under it. Run it on an iPhone whose simulator shows its own keyboard.
@MainActor
final class WitlyCoveredPageUITests: XCTestCase {
    func testChatInfo() {
        let app = openChat(redesign: true)
        type("See you", in: app)
        title(in: app).tap()
        comeBack(from: app.buttons["witly-chat_info-mute"].firstMatch, in: app)
        checkField(in: app)
    }
    
    func testChatInfoInTodaysLook() {
        let app = openChat(redesign: false)
        type("See you", in: app)
        title(in: app).tap()
        comeBack(from: app.descendants(matching: .any)[A11yIdentifiers.roomDetailsScreen.avatar].firstMatch, in: app)
        checkField(in: app)
    }
    
    func testWitlyInThisChat() {
        let app = openChat(redesign: true)
        type("See you", in: app)
        app.buttons["Chat options"].firstMatch.tap()
        let row = app.buttons["Witly in this chat"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        // Until the menu stands.
        Thread.sleep(forTimeInterval: 1)
        row.tap()
        comeBack(from: app.descendants(matching: .any)["witly-in_chat-ask"].firstMatch, in: app)
        checkField(in: app)
    }
    
    // MARK: - Helpers
    
    private func openChat(redesign: Bool) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat",
                                 "WITLY_REDESIGN": redesign ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        XCTAssertTrue(field(in: app).waitForExistence(timeout: 20))
        // Until the chat stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func type(_ text: String, in app: XCUIApplication) {
        field(in: app).tap()
        checkIsAboveKeyboard(in: app)
        field(in: app).typeText(text)
        XCTAssertTrue(value(in: app).contains(text))
    }
    
    /// - Parameter part: What only that page has.
    private func comeBack(from part: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(part.waitForExistence(timeout: 10))
        // Until the page stands.
        Thread.sleep(forTimeInterval: 1)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(part.waitForNonExistence(timeout: 10))
        XCTAssertTrue(field(in: app).waitForExistence(timeout: 10))
        // A keyboard that comes back does so with the chat.
        Thread.sleep(forTimeInterval: 2)
    }
    
    private func checkField(in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name)-back"
        attachment.lifetime = .keepAlways
        add(attachment)
        
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard is closed after coming back")
        XCTAssertTrue(field(in: app).isHittable)
        XCTAssertTrue(value(in: app).contains("See you"), "The draft is still there")
        
        field(in: app).tap()
        checkIsAboveKeyboard(in: app)
        field(in: app).typeText(" soon")
        XCTAssertTrue(value(in: app).contains("soon"))
        checkIsAboveKeyboard(in: app)
    }
    
    private func checkIsAboveKeyboard(in app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        // Until it stands.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(field(in: app).frame.maxY, keyboard.frame.minY + 0.5)
    }
    
    private func title(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[A11yIdentifiers.roomScreen.name].firstMatch
    }
    
    /// A message is a text view as well.
    private func field(in app: XCUIApplication) -> XCUIElement {
        app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
    }
    
    private func value(in app: XCUIApplication) -> String {
        field(in: app).value as? String ?? ""
    }
}
