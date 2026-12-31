//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// You and Ask Witly while something is wrong with the connection. It stands under the title, and none of Element's messages lies over the
/// page. Run it on an iPhone.
@MainActor
final class WitlyPageSignalUITests: XCTestCase {
    private let find = "witly-board-find"
    private let rules = "witly-board-rules"
    
    // MARK: - You
    
    func testYouWithoutAConnectionInLightMode() {
        checkYou("settings_offline", says: "No signal", isDark: false)
    }
    
    func testYouWithoutAConnectionInDarkMode() {
        checkYou("settings_offline", says: "No signal", isDark: true)
    }
    
    func testYouWhileTheServerDoesNotAnswer() {
        checkYou("settings_unreachable", says: "Server unreachable", isDark: false)
    }
    
    func testYouWithTheLargestText() {
        checkYou("settings_offline", says: "No signal", isDark: false, textSize: "AccessibilityXXXL")
    }
    
    func testYouMovesBackWithTheConnection() {
        let app = open("settings_offline_back", later: 8)
        let line = findLine(in: app)
        let tile = app.buttons[rules].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        let place = tile.frame.minY
        XCTAssertTrue(line.waitForNonExistence(timeout: 20))
        XCTAssertTrue(becomesTrue { tile.frame.minY < place - 10 })
        attach(app, "Page-You-Back")
    }
    
    /// A page of You doesn't say it itself, so Element's message has to.
    func testAPageOverYou() {
        let app = open("settings_offline")
        XCTAssertTrue(findLine(in: app).exists)
        let message = app.staticTexts["Offline"].firstMatch
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        app.buttons[find].firstMatch.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 10))
        XCTAssertTrue(findLine(in: app).exists)
    }
    
    // MARK: - Ask Witly
    
    func testAskWitlyWithoutAConnectionInLightMode() {
        checkAskWitly("askTab_offline", says: "No signal", isDark: false)
    }
    
    func testAskWitlyWithoutAConnectionInDarkMode() {
        checkAskWitly("askTab_offline", says: "No signal", isDark: true)
    }
    
    func testAskWitlyWhileTheServerDoesNotAnswer() {
        checkAskWitly("askTab_unreachable", says: "Server unreachable", isDark: false)
    }
    
    func testAskWitlyWithTheLargestText() {
        checkAskWitly("askTab_offline", says: "No signal", isDark: false, textSize: "AccessibilityXXXL")
    }
    
    func testAskWitlyLosesTheLineWithTheConnection() {
        let app = open("askTab_offline_back", later: 8)
        XCTAssertTrue(findLine(in: app).waitForNonExistence(timeout: 20))
        attach(app, "Page-Ask-Back")
    }
    
    // MARK: - From one to the other
    
    func testTheTabsOneAfterTheOther() {
        let app = open("settings_offline")
        XCTAssertTrue(findLine(in: app).exists)
        app.tabBars.buttons["Ask Witly"].firstMatch.tap()
        XCTAssertTrue(app.buttons["New question"].firstMatch.waitForExistence(timeout: 10))
        checkSaysItOnce("No signal", in: app)
        app.tabBars.buttons["You"].firstMatch.tap()
        XCTAssertTrue(app.buttons[find].firstMatch.waitForExistence(timeout: 10))
        checkSaysItOnce("No signal", in: app)
    }
    
    // MARK: - Helpers
    
    private func checkYou(_ screen: String, says text: String, isDark: Bool, textSize: String = "L") {
        let app = open(screen, isDark: isDark, textSize: textSize)
        let line = checkSaysItOnce(text, in: app)
        attach(app, "Page-\(screen)-\(isDark ? "Dark" : "Light")-\(textSize)")
        XCTAssertGreaterThanOrEqual(line.frame.minY, app.buttons[find].firstMatch.frame.maxY - 0.5)
        let tile = app.buttons[rules].firstMatch
        if tile.exists {
            XCTAssertGreaterThanOrEqual(tile.frame.minY, line.frame.maxY - 0.5)
        }
    }
    
    private func checkAskWitly(_ screen: String, says text: String, isDark: Bool, textSize: String = "L") {
        let app = open(screen, isDark: isDark, textSize: textSize)
        let line = checkSaysItOnce(text, in: app)
        attach(app, "Page-\(screen)-\(isDark ? "Dark" : "Light")-\(textSize)")
        // The buttons beside the title, which are as high as the bar.
        XCTAssertGreaterThanOrEqual(line.frame.minY, app.buttons["New question"].firstMatch.frame.maxY - 0.5)
        XCTAssertEqual(line.frame.midX, app.frame.midX, accuracy: 2)
    }
    
    /// Looks once all has settled, as Element's message may show for a moment while the app starts.
    @discardableResult
    private func checkSaysItOnce(_ text: String, in app: XCUIApplication) -> XCUIElement {
        let line = findLine(in: app)
        XCTAssertTrue(becomesTrue(within: 10) { line.label == text }, line.label)
        Thread.sleep(forTimeInterval: 3)
        XCTAssertEqual(line.label, text)
        XCTAssertFalse(app.staticTexts["Offline"].firstMatch.exists)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", text)).count, 1)
        return line
    }
    
    private func findLine(in app: XCUIApplication) -> XCUIElement {
        let line = app.staticTexts["witly-page-connection"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 20))
        return line
    }
    
    private func open(_ screen: String, isDark: Bool = false, textSize: String = "L", later: TimeInterval? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": isDark ? "1" : "0"]
        for name in ["WITLY_BAR", "WITLY_LOOK", "WITLY_INBOX", "WITLY_BOARD", "WITLY_ASK"] {
            app.launchEnvironment[name] = "1"
        }
        if let later {
            app.launchEnvironment["WITLY_LATER"] = "\(later)"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        return app
    }
    
    private func becomesTrue(within seconds: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
        while !condition(), Date.now < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        return condition()
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
