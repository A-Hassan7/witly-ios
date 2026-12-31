//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The top bar of a chat: the app's logo on the picture, and beside it the name and the app. Run it on an iPhone.
@MainActor
final class WitlyChatTitleUITests: XCTestCase {
    func testAChatFromWhatsApp() {
        check("chat", says: "Priya, WhatsApp")
    }
    
    func testAChatFromInstagram() {
        check("chat-title-instagram", says: "Kofi, Instagram")
    }
    
    func testAChatFromSlack() {
        check("chat-title-slack", says: "Design team, Slack")
    }
    
    func testAGroup() {
        check("chat-title-group", says: "Flat 4 (no drama), WhatsApp")
    }
    
    func testAChatFromNoApp() {
        check("chat-title-no-app", says: "Priya")
    }
    
    func testALongName() {
        check("chat-title-long-name", says: "Priya Chandrasekhar from the choir, WhatsApp")
    }
    
    /// The largest text size. The bar doesn't grow, and nothing goes under the buttons beside the title.
    func testALongNameWithTheLargestText() {
        check("chat-title-long-name", says: "Priya Chandrasekhar from the choir, WhatsApp", textSize: "AccessibilityXXXL")
    }
    
    func testATapOpensChatInfo() {
        let app = open("chat", isDark: false)
        findTitle(in: app).tap()
        XCTAssertTrue(app.buttons["Chat options"].firstMatch.waitForNonExistence(timeout: 10))
        attach(app, "ChatTitle-ChatInfo")
    }
    
    // MARK: - Helpers
    
    private func check(_ screen: String, says label: String, textSize: String = "L") {
        for isDark in [false, true] {
            let app = open(screen, isDark: isDark, textSize: textSize)
            let title = findTitle(in: app)
            // The app is known a moment after the start.
            let isRead = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: title)
            XCTAssertEqual(XCTWaiter().wait(for: [isRead], timeout: 15), .completed, title.label)
            let options = app.buttons["Chat options"].firstMatch
            XCTAssertTrue(options.waitForExistence(timeout: 5))
            XCTAssertLessThanOrEqual(title.frame.maxX, options.frame.minX + 0.5)
            XCTAssertGreaterThan(title.frame.minY, 0)
            attach(app, "ChatTitle-\(screen)-\(textSize)-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// The name and the app, as VoiceOver reads them.
    private func findTitle(in app: XCUIApplication) -> XCUIElement {
        let title = app.descendants(matching: .any)[A11yIdentifiers.roomScreen.name].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        return title
    }
    
    private func open(_ screen: String, isDark: Bool, textSize: String = "L") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": isDark ? "1" : "0", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_INBOX": "1", "WITLY_BAR": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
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
