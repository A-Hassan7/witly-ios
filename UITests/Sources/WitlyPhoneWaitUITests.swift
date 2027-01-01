//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Chats while the import from WhatsApp waits for the phone: one quiet line under the title, or the words of the page without chats.
@MainActor
final class WitlyPhoneWaitUITests: XCTestCase {
    private let words = "Waiting for WhatsApp. Opening it on your phone may help."
    private let usualWords = "They’ll appear as they arrive. This takes a few minutes."
    
    func testTheLineStandsUnderTheTitleInLightMode() {
        checkLine(isDark: false)
    }
    
    func testTheLineStandsUnderTheTitleInDarkMode() {
        checkLine(isDark: true)
    }
    
    func testTheLineWithTheLargestText() {
        checkLine(isDark: false, textSize: "AccessibilityXXXL")
    }
    
    /// Then it says in the same place that chats are being brought in.
    func testTheLineChangesOnceThePhoneGoesOn() {
        let app = open("inbox_waiting_for_phone_goes", later: 8)
        let line = line(in: app)
        XCTAssertTrue(line.waitForExistence(timeout: 20))
        let place = line.frame.minY
        XCTAssertTrue(line.waitForNonExistence(timeout: 20))
        let importing = app.staticTexts["witly-inbox-importing"].firstMatch
        XCTAssertTrue(importing.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Phone-Gone")
        XCTAssertEqual(importing.frame.minY, place, accuracy: 1)
    }
    
    /// Once all are there the chats move back up.
    func testTheLineAboutTheImportGoesAtItsEnd() {
        for isDark in [false, true] {
            let app = open("inbox_importing", isDark: isDark, later: 12)
            let line = app.staticTexts["witly-inbox-importing"].firstMatch
            XCTAssertTrue(line.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Importing-\(isDark ? "Dark" : "Light")")
            XCTAssertEqual(line.label, "Bringing in your chats…")
            XCTAssertEqual(line.frame.midX, app.frame.midX, accuracy: 2)
            let unread = app.buttons["Unread"].firstMatch
            let place = unread.frame.minY
            XCTAssertLessThanOrEqual(line.frame.maxY, place + 0.5)
            XCTAssertTrue(line.waitForNonExistence(timeout: 25))
            Thread.sleep(forTimeInterval: 1)
            XCTAssertLessThan(unread.frame.minY, place - 10)
        }
    }
    
    func testNoSignalGoesFirst() {
        let app = open("inbox_waiting_for_phone_offline")
        XCTAssertTrue(app.descendants(matching: .any)["witly-inbox-no_signal"].firstMatch.waitForExistence(timeout: 20))
        // Longer than the app takes to look.
        Thread.sleep(forTimeInterval: 4)
        attach(app, "Phone-Offline")
        XCTAssertFalse(line(in: app).exists)
    }
    
    func testThePageHasItsUsualWordsWithoutASignal() {
        let app = open("inbox_empty_waiting_for_phone_offline")
        XCTAssertTrue(app.staticTexts["Bringing in your chats"].firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 4)
        attach(app, "Phone-Page-Offline")
        XCTAssertTrue(app.staticTexts[usualWords].exists)
        XCTAssertFalse(app.staticTexts[words].exists)
    }
    
    func testSyncingGoesFirst() {
        let app = open("inbox_waiting_for_phone_syncing", later: 15)
        XCTAssertTrue(app.buttons["Unread"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(line(in: app).exists)
        XCTAssertTrue(line(in: app).waitForExistence(timeout: 25))
    }
    
    func testThePageWithoutChatsSaysIt() {
        for (isDark, textSize) in [(false, "L"), (true, "L"), (false, "AccessibilityXXXL")] {
            let app = open("inbox_empty_waiting_for_phone", isDark: isDark, textSize: textSize)
            checkSaysItInPlace(app, name: "Phone-Page-\(isDark ? "Dark" : "Light")-\(textSize)")
            XCTAssertFalse(app.buttons["witly-inbox-apps_action"].exists)
        }
    }
    
    /// The list has a page about the import then, so there is no line too.
    func testOnlyWhatsAppWithoutItsChats() {
        checkSaysItInPlace(open("inbox_waiting_for_phone_app"), name: "Phone-App")
    }
    
    // MARK: - Helpers
    
    private func checkLine(isDark: Bool, textSize: String = "L") {
        let app = open("inbox_waiting_for_phone", isDark: isDark, textSize: textSize)
        let line = line(in: app)
        XCTAssertTrue(line.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Phone-Line-\(isDark ? "Dark" : "Light")-\(textSize)")
        XCTAssertEqual(line.label, words)
        XCTAssertEqual(line.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertGreaterThanOrEqual(line.frame.minY, app.staticTexts["Chats"].firstMatch.frame.maxY - 0.5)
        XCTAssertLessThanOrEqual(line.frame.maxY, app.buttons["Unread"].firstMatch.frame.minY + 0.5)
    }
    
    /// In place of the usual words, and only once.
    private func checkSaysItInPlace(_ app: XCUIApplication, name: String) {
        XCTAssertTrue(app.staticTexts[words].firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        attach(app, name)
        XCTAssertTrue(app.staticTexts["Bringing in your chats"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts[usualWords].exists)
        XCTAssertFalse(line(in: app).exists)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", words)).count, 1)
    }
    
    private func line(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts["witly-inbox-phone_wait"].firstMatch
    }
    
    private func open(_ screen: String, isDark: Bool = false, textSize: String = "L", later: TimeInterval? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_BAR": "1", "WITLY_LOOK": "1", "WITLY_DARK": isDark ? "1" : "0"]
        if let later {
            app.launchEnvironment["WITLY_LATER"] = "\(later)"
        }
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
