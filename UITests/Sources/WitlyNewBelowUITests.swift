//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The dot on the arrow of a chat that was opened at a message, such as a source of Ask Witly, while somebody writes a new one.
/// On made-up data: Priya writes song 80 ten seconds after the start.
@MainActor
final class WitlyNewBelowUITests: XCTestCase {
    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"
    
    func testTheArrowSaysThatThereIsANewMessage() {
        check("Light")
    }
    
    func testTheArrowSaysThatThereIsANewMessageInDark() {
        check("Dark", isDark: true)
    }
    
    func testTheArrowSaysThatThereIsANewMessageWithTheLargestText() {
        check("Largest", textSize: Self.largestText)
    }
    
    func testTheArrowSaysThatThereIsANewMessageInTodaysLook() {
        check("Today", hasNewLook: false)
    }
    
    func testScrollingToTheNewestMessageTakesTheDotAway() {
        let app = launch()
        waitForDot(in: app)
        let newest = song(80, in: app)
        for _ in 0..<15 where !(newest.exists && newest.isHittable) {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1.5)
        }
        XCTAssertTrue(newest.isHittable)
        checkThereIsNoDotFurtherUp(in: app)
    }
    
    // MARK: - Helpers
    
    private func check(_ name: String, isDark: Bool = false, hasNewLook: Bool = true, textSize: String = "UICTContentSizeCategoryL") {
        let app = launch(isDark: isDark, hasNewLook: hasNewLook, textSize: textSize)
        let source = song(34, in: app)
        XCTAssertTrue(source.waitForExistence(timeout: 20))
        let arrow = arrow(in: app)
        XCTAssertTrue(arrow.exists)
        XCTAssertFalse(hasDot(arrow), "There is nothing new yet")
        attach(app, "Dot-Before-\(name)")
        
        waitForDot(in: app)
        XCTAssertTrue(source.exists, "The chat left the message")
        attach(app, "Dot-\(name)")
        
        arrow.tap()
        let newest = song(80, in: app)
        XCTAssertTrue(newest.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(newest.isHittable)
        attach(app, "Dot-After-\(name)")
        checkThereIsNoDotFurtherUp(in: app)
    }
    
    private func checkThereIsNoDotFurtherUp(in app: XCUIApplication) {
        app.swipeDown()
        let arrow = arrow(in: app)
        XCTAssertTrue(arrow.waitForExistence(timeout: 5))
        XCTAssertFalse(hasDot(arrow), "The newest message has been in view")
    }
    
    private func waitForDot(in app: XCUIApplication) {
        let hasDot = expectation(for: NSPredicate(format: "value == %@", "New messages"), evaluatedWith: arrow(in: app))
        wait(for: [hasDot], timeout: 30)
        // Until it has faded in.
        Thread.sleep(forTimeInterval: 0.5)
    }
    
    private func hasDot(_ arrow: XCUIElement) -> Bool {
        arrow.value as? String == "New messages"
    }
    
    private func arrow(in app: XCUIApplication) -> XCUIElement {
        app.buttons[A11yIdentifiers.roomScreen.scrollToBottom]
    }
    
    private func song(_ number: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Song \(number) for Friday")).firstMatch
    }
    
    private func launch(isDark: Bool = false, hasNewLook: Bool = true, textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        let isOn = hasNewLook ? "1" : "0"
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-source-new",
                                 "WITLY_LOOK": isOn, "WITLY_IDEA_CARD": isOn, "WITLY_DARK": isDark ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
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
