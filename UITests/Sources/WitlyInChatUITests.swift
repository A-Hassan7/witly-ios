//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "Witly in this chat" and the question before Witly is turned off, on made-up data, where nothing is deleted.
@MainActor
final class WitlyInChatUITests: XCTestCase {
    /// Each screen with a text that only it has.
    private let states = [
        ("in-chat", "Turn Witly off in this chat"),
        ("in-chat-flirting-off", "Applies to new ideas."),
        ("in-chat-off", "Turn on"),
        ("in-chat-turn-off", "The 23 things Witly learned here are deleted, with everything made from them."),
        ("in-chat-turn-off-one", "The 1 thing Witly learned here is deleted, with everything made from it."),
        ("in-chat-turn-off-other", "This goes"),
        ("in-chat-turn-off-answers", "3 saved Ask Witly answers based on this chat are deleted too."),
        ("in-chat-turn-off-nothing", "Turn off"),
        ("in-chat-turn-off-checking", "Checking what goes with it…"),
        ("in-chat-turn-off-check-failed", "Couldn’t check what goes with it"),
        ("in-chat-turn-off-failed", "Couldn’t turn Witly off"),
        ("in-chat-turn-off-unconfirmed", "Couldn’t confirm this"),
        ("in-chat-turn-off-offline", "No signal")
    ]
    
    func testPicturesInLight() {
        // It starts the app for each state.
        executionTimeAllowance = 300
        takePictures(isDark: false)
    }
    
    func testPicturesInDark() {
        // It starts the app for each state.
        executionTimeAllowance = 300
        takePictures(isDark: true)
    }
    
    func testPicturesWithTheLargestText() {
        for (screen, text) in [states[1], states[3]] {
            let app = launch(screen, isDark: true, size: "UICTContentSizeCategoryAccessibilityXXXL", colour: "mint")
            XCTAssertTrue(element(text, in: app).waitForExistence(timeout: 20), "\(screen) has no \(text)")
            Thread.sleep(forTimeInterval: 1)
            attach("\(screen)-Largest")
        }
    }
    
    /// In the new look and in today's. The number comes from the check, and stands there once.
    func testTheQuestionSaysWhatGoesOfAskWitly() {
        // It starts the app for each of them.
        executionTimeAllowance = 300
        let none: String? = nil
        let one: String? = "1 saved Ask Witly answer based on this chat is deleted too."
        let three: String? = "3 saved Ask Witly answers based on this chat are deleted too."
        // With a list of what goes it is the last point there.
        let point: String? = "1 saved Ask Witly answer"
        for (screen, isNewLook, sentence) in [("in-chat-turn-off", true, one), ("in-chat-turn-off-one", true, none), ("in-chat-turn-off-other", true, point),
                                              ("in-chat-turn-off-answers", true, three), ("in-chat-turn-off-nothing", true, none),
                                              ("knowsTurnOff", true, three), ("knowsTurnOff", false, three)] {
            let app = launch(screen, isNewLook: isNewLook)
            let name = "\(screen), new look: \(isNewLook)"
            XCTAssertTrue(element("Ask Witly conversations that used this chat, or may have, end for good.", in: app).waitForExistence(timeout: 20), name)
            let answers = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'saved Ask Witly answer'"))
            XCTAssertEqual(answers.count, sentence == nil ? 0 : 1, name)
            if let sentence {
                XCTAssertEqual(answers.firstMatch.label, sentence, name)
            }
        }
    }
    
    /// Also on a phone on its side, and with the largest text, where the buttons come after the last sentence.
    func testTheAnswersToTheQuestionStayInReach() {
        // It starts the app for each look, size and colour.
        executionTimeAllowance = 600
        defer { XCUIDevice.shared.orientation = .portrait }
        for isNewLook in [true, false] {
            for size in ["L", "AccessibilityXXXL"] {
                for isDark in [false, true] {
                    XCUIDevice.shared.orientation = .portrait
                    let app = launch("knowsTurnOff", isDark: isDark, size: "UICTContentSizeCategory\(size)", isNewLook: isNewLook)
                    let (confirm, keep) = (app.buttons["witly-off-confirm"].firstMatch, app.buttons["witly-off-keep"].firstMatch)
                    XCTAssertTrue(confirm.waitForExistence(timeout: 20))
                    for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
                        XCUIDevice.shared.orientation = orientation
                        // Until the sheet stands.
                        Thread.sleep(forTimeInterval: 2)
                        let name = "Off-\(isNewLook ? "New" : "Today")-\(size)-\(isDark ? "Dark" : "Light")-\(orientation.isLandscape ? "Side" : "Upright")"
                        attach(name)
                        for (button, title) in [(confirm, "Turn off and delete"), (keep, "Keep Witly on")] {
                            XCTAssertTrue(app.scroll(toAllOf: button), "\(name): all of \(title)")
                        }
                        attach("\(name)-End")
                    }
                    keep.tap()
                    XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
                }
            }
        }
    }
    
    /// At the usual text size too: above buttons that stay, a phone on its side has room for little of the text. In both looks.
    func testOnItsSideTheButtonsComeAfterTheText() {
        // It starts the app for each of them.
        executionTimeAllowance = 300
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        for (screen, name, last) in [("knowsTurnOff", "off", "You can turn it on again"), ("knowsForget", "forget", "Some older Ask Witly answers"),
                                     ("knowsForgetChat", "forget", "Some older Ask Witly answers")] {
            for isNewLook in [true, false] {
                let app = launch(screen, isNewLook: isNewLook)
                let (confirm, keep) = (app.buttons["witly-\(name)-confirm"].firstMatch, app.buttons["witly-\(name)-keep"].firstMatch)
                let ending = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", last)).firstMatch
                let place = "Side-\(screen)-\(isNewLook ? "New" : "Today")"
                XCTAssertTrue(ending.waitForExistence(timeout: 20), place)
                // Until the sheet stands.
                Thread.sleep(forTimeInterval: 2)
                attach("\(place)-Top")
                XCTAssertFalse(app.shows(allOf: keep), "\(place): the buttons scroll")
                XCTAssertTrue(app.scroll(toAllOf: keep), "\(place): all of the last button")
                attach("\(place)-End")
                XCTAssertTrue(app.shows(allOf: confirm), "\(place): all of the red button")
                XCTAssertLessThanOrEqual(ending.frame.maxY, confirm.frame.minY + 0.5, "\(place): the buttons come after the last sentence")
            }
        }
        
        // Where all of it fits they stay, and nothing has to be scrolled.
        let app = launch("in-chat-turn-off-check-failed")
        let keep = app.buttons["witly-off-keep"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        attach("Side-in-chat-turn-off-check-failed")
        XCTAssertTrue(app.shows(allOf: keep))
        XCTAssertTrue(app.shows(allOf: app.buttons["witly-off-try_again"].firstMatch))
    }
    
    /// Off happens once the server has confirmed it, and then the page shows Off.
    func testTurningOffAndOn() {
        let app = launch("in-chat")
        let turnOff = app.buttons["witly-in_chat-turn_off"].firstMatch
        XCTAssertTrue(turnOff.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["witly-in_chat-why"].exists)
        
        turnOff.tap()
        let keep = app.buttons["witly-off-keep"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 10))
        keep.tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
        XCTAssertTrue(turnOff.exists, "Witly stays on")
        
        turnOff.tap()
        let confirm = app.buttons["witly-off-confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        let turnOn = app.buttons["witly-in_chat-turn_on"].firstMatch
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10))
        for gone in ["why", "ideas", "ask", "turn_off"] {
            XCTAssertFalse(app.buttons["witly-in_chat-\(gone)"].exists, "\(gone) is still there")
        }
        XCTAssertTrue(app.buttons["witly-in_chat-knows"].exists, "The user's own words stay")
        attach("After-Turning-Off")
        
        turnOn.tap()
        XCTAssertTrue(turnOff.waitForExistence(timeout: 10))
    }
    
    // MARK: - Helpers
    
    private func takePictures(isDark: Bool) {
        for (screen, text) in states {
            let app = launch(screen, isDark: isDark)
            XCTAssertTrue(element(text, in: app).waitForExistence(timeout: 20), "\(screen) has no \(text)")
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            attach("\(screen)-\(isDark ? "Dark" : "Light")")
        }
    }
    
    private func element(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
    }
    
    private func launch(_ screen: String, isDark: Bool = false, size: String = "UICTContentSizeCategoryL", colour: String = "coral",
                        isNewLook: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": isNewLook ? "1" : "0", "WITLY_KNOWS": isNewLook ? "1" : "0", "WITLY_IN_CHAT": "1", "WITLY_DARK": isDark ? "1" : "0", "WITLY_COLOUR": colour]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
        app.launch()
        return app
    }
    
    private func attach(_ name: String) {
        // That of the app is cut with the phone on its side.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
