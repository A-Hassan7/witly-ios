//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The x of a message that is edited or answered, in the message field. Its sign is small, and it can be tapped on 44 by 44. And what lies under
/// the bar for a voice message.
@MainActor
final class WitlyFieldUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testTheXOfAnEditCanBeTappedAllOver() {
        checkClose("edit", orientation: .portrait)
    }
    
    func testTheXOfAnEditCanBeTappedAllOverOnItsSide() {
        checkClose("edit", orientation: .landscapeLeft)
    }
    
    func testTheXOfAReplyCanBeTappedAllOver() {
        checkClose("reply", orientation: .portrait)
    }
    
    func testTheXOfAReplyCanBeTappedAllOverOnItsSide() {
        checkClose("reply", orientation: .landscapeLeft)
    }
    
    /// Our bar stands in place of Element's field. VoiceOver must not find that, nor the buttons beside it. After the bin the keyboard is there again, and the
    /// text is kept.
    func testNothingIsFoundUnderTheBarForAVoiceMessage() {
        checkVoiceBar(over: "ok")
    }
    
    /// The usual case. The field says "Message" then.
    func testNothingIsFoundUnderTheBarForAVoiceMessageWithAnEmptyField() {
        checkVoiceBar(over: "")
    }
    
    /// What was typed isn't part of the voice message.
    func testTheTextAndTheKeyboardAreBackAfterAVoiceMessageIsSent() {
        checkVoiceBar(over: "ok", endsWith: "witly-voice-send")
    }
    
    // MARK: - Helpers
    
    private func checkVoiceBar(over text: String, endsWith end: String = "witly-voice-discard") {
        continueAfterFailure = false
        let app = XCUIApplication()
        // The recorder needs five seconds, so that there is time to write something.
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-send",
                                 "WITLY_RECORDER": "5000", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_PLUS": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Record voice message'")).firstMatch.tap()
        if !text.isEmpty {
            field.typeText(text)
        }
        
        let discard = app.buttons["witly-voice-discard"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1)
        let name = text.isEmpty ? "empty" : "written"
        attach("voice-bar-\(name)")
        XCTAssertFalse(field.exists, "the field")
        for button in [A11yIdentifiers.roomScreen.composerToolbar.openComposeOptions, A11yIdentifiers.roomScreen.sendButton] {
            XCTAssertFalse(app.buttons[button].exists, button)
        }
        // Ours have other words.
        let others = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Record voice message' OR label IN {'Stop recording', 'Delete'}"))
        XCTAssertEqual(others.count, 0, "Element's buttons for a voice message")
        let hints = app.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Message', 'Message…'}"))
        XCTAssertEqual(hints.count, 0, "what an empty field says")
        
        app.buttons[end].firstMatch.tap()
        XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
        XCTAssertTrue(field.waitForExistence(timeout: 5), "it is back")
        XCTAssertEqual((field.value as? String)?.lowercased(), text, "what was typed stays")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the keyboard is there again")
        XCTAssertTrue(app.buttons[A11yIdentifiers.roomScreen.composerToolbar.openComposeOptions].exists)
        // Without a tap, so the cursor is there again too.
        field.typeText("ay")
        XCTAssertEqual((field.value as? String)?.lowercased(), text + "ay")
        attach("voice-bar-\(name)-after-\(end)")
    }
    
    /// Taps close to each corner of the area, each time in a new start of the app.
    private func checkClose(_ shown: String, orientation: UIDeviceOrientation) {
        for corner in [CGPoint(x: 2, y: 2), CGPoint(x: 42, y: 2), CGPoint(x: 2, y: 42), CGPoint(x: 42, y: 42)] {
            let app = XCUIApplication()
            app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-idea",
                                     "WITLY_IDEA": shown, "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
            app.launch()
            XCUIDevice.shared.orientation = orientation
            
            let close = app.buttons["Close"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 20))
            let isTurned = expectation(for: NSPredicate { _, _ in (app.frame.width > app.frame.height) == orientation.isLandscape }, evaluatedWith: nil)
            wait(for: [isTurned], timeout: 10)
            
            // The area ends at the trailing side of the button and starts at its top. That of an edit is 39 high and has the title in
            // its middle. The frame that iOS gives for the button may be the area, or only the sign.
            let title = app.staticTexts["Editing"].firstMatch
            let top = title.exists ? title.frame.midY - 19.5 : close.frame.minY
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: close.frame.maxX - corner.x, dy: top + corner.y))
                .tap()
            let isClosed = close.waitForNonExistence(timeout: 5)
            attach("\(shown)-\(orientation.isLandscape ? "side" : "upright")-\(Int(corner.x))-\(Int(corner.y))")
            XCTAssertTrue(isClosed, "\(corner.x) from the side and \(corner.y) from the top")
        }
    }
    
    /// Of the whole screen, as a picture of the app is cut while the phone is on its side.
    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
