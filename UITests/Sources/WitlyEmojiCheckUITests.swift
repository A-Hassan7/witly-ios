//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What the page says after a check with emojis that failed, and while it waits for the next one, in today's look and in the redesign, light and dark. Run it on an iPhone.
@MainActor
final class WitlyEmojiCheckUITests: XCTestCase {
    private enum Look: String, CaseIterable {
        case today, redesign
    }
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }
    
    func testAFailedCheckSaysWhatToDoAndStartsANewOne() {
        let device = "The device wasn’t confirmed. Keep Witly open on both devices, then try again."
        check("failed", title: "That didn’t work", message: device)
        check("asked", title: "That didn’t work", message: device, otherButton: "Done")
        check("person", title: "That didn’t work", message: "Nothing was confirmed. Try again when you’re both in Witly.", otherButton: "Cancel",
              waiting: ("Waiting for Bob…", "Ask them to open Witly and accept the request."))
    }
    
    func testEmojisThatDontMatchAreSaidWhereSomebodyTappedIt() {
        check("", title: "The emoji didn’t match",
              message: "The device wasn’t confirmed. Try again, and if they’re different again, don’t confirm it.") { app in
            let decline = app.buttons[A11yIdentifiers.sessionVerificationScreen.declineChallenge].firstMatch
            XCTAssertTrue(decline.waitForExistence(timeout: 20))
            decline.tap()
        }
    }
    
    func testAPageThatWaitsInVainOffersToAskAgain() {
        checkAskAgain("noAnswer", title: "Check your other device",
                      message: "Nothing there? Unlock your other device and open Witly. If it still doesn’t show, ask again.")
        checkAskAgain("noAnswerPerson", title: "Waiting for Bob…",
                      message: "Nothing there for Bob? Ask them to open Witly. If it still doesn’t show, ask again.")
    }
    
    // MARK: - Helpers
    
    private func checkAskAgain(_ setting: String, title: String, message: String) {
        for look in Look.allCases {
            for isDark in [false, true] {
                let app = launch(setting, look, isDark: isDark)
                XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 20))
                XCTAssertTrue(app.staticTexts[message].firstMatch.waitForExistence(timeout: 2))
                let name = "emoji-\(setting)-\(look)-\(isDark ? "dark" : "light")"
                attach(app, name)
                let titleTop = app.staticTexts[title].firstMatch.frame.minY
                let askAgain = app.buttons["Ask again"].firstMatch
                XCTAssertTrue(askAgain.isHittable)
                XCTAssertLessThan(app.staticTexts[message].firstMatch.frame.maxY, askAgain.frame.minY, "The sentence is over the button")
                
                askAgain.tap()
                XCTAssertTrue(askAgain.waitForNonExistence(timeout: 1))
                attach(app, "\(name)-again")
                XCTAssertFalse(app.staticTexts[message].exists)
                XCTAssertEqual(app.staticTexts[title].firstMatch.frame.minY, titleTop, accuracy: 1, "The words stay where they are")
                XCTAssertTrue(app.buttons[A11yIdentifiers.sessionVerificationScreen.acceptChallenge].firstMatch.waitForExistence(timeout: 15))
            }
        }
    }
    
    private func check(_ setting: String, title: String, message: String, otherButton: String? = nil,
                       waiting: (title: String, message: String) = ("Check your other device", "Open Witly there and accept the request."),
                       before: (XCUIApplication) -> Void = { _ in }) {
        for look in Look.allCases {
            for isDark in [false, true] {
                let app = launch(setting, look, isDark: isDark)
                before(app)
                XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 20))
                // The made-up check says a second time that it ended, after a second.
                Thread.sleep(forTimeInterval: 2)
                let name = "emoji-\(setting.isEmpty ? "different" : setting)-\(look)-\(isDark ? "dark" : "light")"
                attach(app, name)
                XCTAssertTrue(app.staticTexts[message].firstMatch.exists)
                if let otherButton {
                    XCTAssertTrue(app.buttons[otherButton].firstMatch.isHittable)
                }
                let tryAgain = app.buttons["Try again"].firstMatch
                XCTAssertTrue(tryAgain.isHittable)
                let titleTop = app.staticTexts[title].firstMatch.frame.minY
                
                tryAgain.tap()
                XCTAssertTrue(app.staticTexts[waiting.title].firstMatch.waitForExistence(timeout: 2))
                attach(app, "\(name)-waiting")
                XCTAssertTrue(app.staticTexts[waiting.message].firstMatch.exists)
                XCTAssertEqual(app.staticTexts[waiting.title].firstMatch.frame.minY, titleTop, accuracy: 1, "The words stay where they are")
                XCTAssertFalse(app.buttons["Start verification"].exists)
                XCTAssertFalse(app.buttons["Ignore"].exists)
                XCTAssertFalse(app.activityIndicators.firstMatch.exists, "VoiceOver reads only the words")
                // In the app the first two are on a page that was opened from another one, and the others in a sheet.
                let wayOut = ["", "failed"].contains(setting) ? app.navigationBars.buttons.firstMatch : app.buttons["Cancel"].firstMatch
                XCTAssertTrue(wayOut.isHittable, "There is a way out")
                XCTAssertTrue(app.buttons[A11yIdentifiers.sessionVerificationScreen.acceptChallenge].firstMatch.waitForExistence(timeout: 15))
                XCTAssertFalse(app.staticTexts[title].exists)
            }
        }
    }
    
    private func launch(_ setting: String, _ look: Look, isDark: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue,
                                 "WITLY_SCREEN": "compareEmojis",
                                 "WITLY_EMOJIS": setting,
                                 "WITLY_DARK": isDark ? "1" : "0"]
        for name in ["LOOK", "BAR", "BOARD", "INBOX"] {
            app.launchEnvironment["WITLY_\(name)"] = look == .redesign ? "1" : "0"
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
