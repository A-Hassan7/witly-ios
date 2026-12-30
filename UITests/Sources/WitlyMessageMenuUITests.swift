//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The menu of a held message with the largest text, where it scrolls. A finger that scrolls it slowly is still over the button it
/// started on when it lifts, and must not press it. Run it on an iPhone: on an iPad the menu may fit.
@MainActor
final class WitlyMessageMenuUITests: XCTestCase {
    func testASlowScrollFromAReactionSendsNothing() {
        checkSlowScroll { $0.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add reaction'")).firstMatch }
    }
    
    /// With `TEST_RUNNER_WITLY_MESSAGE_MENU=0` for `xcodebuild` this one tries today's menu.
    func testASlowScrollFromReplyPressesNothing() {
        checkSlowScroll { self.reply(in: $0) }
    }
    
    /// It is the last one, so this scrolls back up from the end.
    func testASlowScrollFromDeletePressesNothing() {
        checkSlowScroll(fromTheEnd: true) { self.delete(in: $0) }
    }
    
    func testATapAndALongPressStillPress() {
        for duration in [0.05, 1.5] {
            let app = launch()
            reply(in: app).press(forDuration: duration)
            XCTAssertTrue(reply(in: app).waitForNonExistence(timeout: 5), "Pressed for \(duration) s")
        }
    }
    
    func testATapOnDeleteStillAsks() {
        let app = launch()
        scrollToTheEnd(of: app)
        delete(in: app).tap()
        XCTAssertTrue(app.staticTexts["Remove message?"].firstMatch.waitForExistence(timeout: 5))
        attach(app, "Delete-Asks")
        XCTAssertFalse(delete(in: app).exists)
    }
    
    // MARK: - Helpers
    
    /// Moves the finger by less than the height of a button, in one and a half seconds.
    private func checkSlowScroll(fromTheEnd isAtEnd: Bool = false, on button: (XCUIApplication) -> XCUIElement) {
        // Each distance is tried, also after one that failed.
        for distance in [34, 60] as [CGFloat] {
            let app = launch()
            if isAtEnd {
                scrollToTheEnd(of: app)
            }
            let element = button(app)
            guard element.waitForExistence(timeout: 5), element.isHittable else {
                XCTFail("The button can't be reached")
                continue
            }
            let before = element.frame.minY
            let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: isAtEnd ? distance : -distance)),
                        withVelocity: .init(distance / 1.5), thenHoldForDuration: 0)
            // What it does comes a moment after the menu has closed.
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Scrolled-\(Int(distance))")
            guard element.exists else {
                XCTFail("Scrolling by \(Int(distance)) points pressed it")
                continue
            }
            XCTAssertGreaterThan(abs(element.frame.minY - before), 5, "It has to scroll, or this proves nothing")
        }
    }
    
    private func reply(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Reply"].firstMatch
    }
    
    private func delete(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Delete for everyone"].firstMatch
    }
    
    /// Quickly, which presses nothing.
    private func scrollToTheEnd(of app: XCUIApplication) {
        for _ in 0..<4 {
            app.swipeUp()
        }
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// Opens the menu of the user's own message, with the largest text.
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "message", "WITLY_MESSAGE": "own",
                                 "WITLY_MESSAGE_MENU": ProcessInfo.processInfo.environment["WITLY_MESSAGE_MENU"] ?? "1", "WITLY_MAKE": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(reply(in: app).waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
