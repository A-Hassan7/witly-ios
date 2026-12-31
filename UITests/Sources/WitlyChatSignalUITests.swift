//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// An open chat without a connection. With the new look the line under the name says "No signal", and no message of Element's lies
/// on the name. Run it on an iPhone.
@MainActor
final class WitlyChatSignalUITests: XCTestCase {
    func testWithoutAConnectionInLightMode() {
        checkNoSignal("chat_offline", spoken: "WhatsApp, No signal", isDark: false)
    }
    
    func testWithoutAConnectionInDarkMode() {
        checkNoSignal("chat_offline", spoken: "WhatsApp, No signal", isDark: true)
    }
    
    func testAChatFromNoOtherApp() {
        let title = checkNoSignal("chat_offline_no_app", spoken: "No signal", isDark: false)
        XCTAssertFalse(title.label.contains("WhatsApp"))
    }
    
    func testTheAppComesBackWithTheConnection() {
        let app = open("chat_offline_back", later: 8)
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue { title.label.hasSuffix("WhatsApp, No signal") })
        XCTAssertTrue(becomesTrue(within: 20) { title.label.hasSuffix("WhatsApp") })
        attach(app, "Signal-Back")
    }
    
    /// Chat info doesn't say it itself, so Element's message has to.
    func testAPageOverTheChat() {
        let app = open("chat_offline")
        let title = findTitle(in: app)
        let message = app.staticTexts["Offline"].firstMatch
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        title.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        attach(app, "Signal-ChatInfo")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(findTitle(in: app).label.hasSuffix("WhatsApp, No signal"))
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
    }
    
    func testAServerThatDoesNotAnswerInLightMode() {
        checkServerMessage(isDark: false)
    }
    
    func testAServerThatDoesNotAnswerInDarkMode() {
        checkServerMessage(isDark: true)
    }
    
    /// Also shows that these tests can find Element's message where it is.
    func testTodaysLookKeepsElementsMessage() {
        let app = open("chat_offline", hasNewLook: false)
        XCTAssertTrue(app.staticTexts["Offline"].firstMatch.waitForExistence(timeout: 20))
        // Until the chat stands.
        Thread.sleep(forTimeInterval: 3)
        attach(app, "Signal-Today")
        XCTAssertTrue(app.staticTexts["Offline"].firstMatch.exists)
        XCTAssertFalse(findTitle(in: app).label.contains("No signal"))
    }
    
    // MARK: - Helpers
    
    @discardableResult
    private func checkNoSignal(_ screen: String, spoken: String, isDark: Bool) -> XCUIElement {
        let app = open(screen, isDark: isDark)
        let title = findTitle(in: app)
        // Looks once all has settled, as the message may show for a moment while the app starts.
        Thread.sleep(forTimeInterval: 3)
        attach(app, "Signal-\(screen)-\(isDark ? "Dark" : "Light")")
        XCTAssertTrue(title.label.hasPrefix("Priya"), title.label)
        XCTAssertTrue(title.label.hasSuffix(", \(spoken)"), title.label)
        XCTAssertFalse(app.staticTexts["Offline"].firstMatch.exists)
        return title
    }
    
    private func checkServerMessage(isDark: Bool) {
        let app = open("chat_unreachable", isDark: isDark)
        let title = findTitle(in: app)
        let message = app.staticTexts["Server unreachable"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertTrue(becomesTrue { message.frame.minY >= title.frame.maxY })
        attach(app, "Signal-Server-\(isDark ? "Dark" : "Light")")
        XCTAssertLessThan(message.frame.minY, title.frame.maxY + 60)
        XCTAssertTrue(title.label.hasSuffix("WhatsApp"), title.label)
    }
    
    /// The name with what stands under it, as VoiceOver reads it.
    private func findTitle(in app: XCUIApplication) -> XCUIElement {
        let title = app.descendants(matching: .any)[A11yIdentifiers.roomScreen.name].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        return title
    }
    
    private func open(_ screen: String, hasNewLook: Bool = true, isDark: Bool = false, later: TimeInterval? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": isDark ? "1" : "0"]
        if hasNewLook {
            for name in ["WITLY_LOOK", "WITLY_IDEA_CARD", "WITLY_INBOX", "WITLY_BAR"] {
                app.launchEnvironment[name] = "1"
            }
        }
        if let later {
            app.launchEnvironment["WITLY_LATER"] = "\(later)"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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
