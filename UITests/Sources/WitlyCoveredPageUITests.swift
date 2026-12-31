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
    
    /// On an iPhone SE the cursor stood in front of the draft.
    func testChatInfoWithTheLargestText() {
        let app = openChat(redesign: true, textSize: "AccessibilityXXXL")
        type("See you", in: app)
        title(in: app).tap()
        comeBack(from: app.buttons["witly-chat_info-mute"].firstMatch, in: app)
        checkField(in: app)
    }
    
    func testChatInfoInTodaysLookWithTheLargestText() {
        let app = openChat(redesign: false, textSize: "AccessibilityXXXL")
        type("See you", in: app)
        title(in: app).tap()
        comeBack(from: app.descendants(matching: .any)[A11yIdentifiers.roomDetailsScreen.avatar].firstMatch, in: app)
        checkField(in: app)
    }
    
    /// In today's look, as the new menu of the + first asks for the photos.
    func testChatInfoWithTheFormattingBar() {
        let app = openChat(redesign: false)
        app.buttons[A11yIdentifiers.roomScreen.composerToolbar.openComposeOptions].firstMatch.tap()
        let formatting = app.buttons[A11yIdentifiers.roomScreen.attachmentPickerTextFormatting].firstMatch
        XCTAssertTrue(formatting.waitForExistence(timeout: 5))
        formatting.tap()
        XCTAssertTrue(app.buttons[A11yIdentifiers.roomScreen.composerToolbar.closeFormattingOptions].firstMatch.waitForExistence(timeout: 5))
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
    
    /// The field for a hint under the reply card takes the cursor by itself, but only when it opens.
    func testChatInfoFromAHint() {
        let app = openChat(redesign: true)
        let suggestions = app.buttons["witly-dub-suggestions"].firstMatch
        // The reply may come by itself.
        if !suggestions.waitForExistence(timeout: 3) {
            app.buttons["Dub, show reply ideas"].firstMatch.tap()
        }
        XCTAssertTrue(suggestions.waitForExistence(timeout: 10))
        // Until the card stands.
        Thread.sleep(forTimeInterval: 1)
        suggestions.tap()
        let key = app.buttons["witly-dub-hint"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        key.tap()
        let hint = app.textFields["witly-dub-hint_field"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        checkIsAboveKeyboard(hint, in: app)
        hint.typeText("say yes")
        
        title(in: app).tap()
        comeBack(from: app.buttons["witly-chat_info-mute"].firstMatch, in: app)
        attachPicture(of: app)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard is closed after coming back")
        XCTAssertTrue(hint.isHittable)
        XCTAssertEqual(hint.value as? String, "say yes", "The hint is still there")
        hint.tap()
        checkIsAboveKeyboard(hint, in: app)
    }
    
    // MARK: - Helpers
    
    private func openChat(redesign: Bool, textSize: String = "L") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat",
                                 "WITLY_REDESIGN": redesign ? "1" : "0", "WITLY_MASCOT": "dubB"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        XCTAssertTrue(field(in: app).waitForExistence(timeout: 20))
        // Until the chat stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func type(_ text: String, in app: XCUIApplication) {
        field(in: app).tap()
        checkIsAboveKeyboard(field(in: app), in: app)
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
    
    private func attachPicture(of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "\(name)-back"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    private func checkField(in app: XCUIApplication) {
        attachPicture(of: app)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard is closed after coming back")
        XCTAssertTrue(field(in: app).isHittable)
        XCTAssertTrue(value(in: app).contains("See you"), "The draft is still there")
        
        field(in: app).tap()
        checkIsAboveKeyboard(field(in: app), in: app)
        field(in: app).typeText(" soon")
        XCTAssertTrue(value(in: app).contains("See you soon"), "The cursor has to be at the end of the draft: \(value(in: app))")
        checkIsAboveKeyboard(field(in: app), in: app)
    }
    
    private func checkIsAboveKeyboard(_ field: XCUIElement, in app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        // Until it stands.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 0.5)
    }
    
    private func title(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[A11yIdentifiers.roomScreen.name].firstMatch
    }
    
    /// A message is a text view as well. The field with formatting may keep the name that its package gives it.
    private func field(in app: XCUIApplication) -> XCUIElement {
        app.textViews.matching(NSPredicate(format: "identifier IN %@", [A11yIdentifiers.roomScreen.messageComposer, "WysiwygComposer"])).firstMatch
    }
    
    private func value(in app: XCUIApplication) -> String {
        field(in: app).value as? String ?? ""
    }
}
