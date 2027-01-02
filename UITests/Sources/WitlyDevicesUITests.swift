//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The mark of a device that isn't confirmed, on made-up data, with pictures. Run it on an iPhone SE, which has the least room.
@MainActor
final class WitlyDevicesUITests: XCTestCase {
    private static let text = "It’s signed in to your account, but nobody has confirmed that it’s yours. If it is, open Witly on it and confirm it there, with this iPhone at hand. " +
        "If it isn’t, sign it out now: it can see new messages and send as you."
    private static let textOfThis = "This iPhone isn’t confirmed yet, so Witly can’t tell whether your other devices are. If you don’t know one of them, sign it out now."
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
    }
    
    func testADeviceThatIsNotConfirmedSaysSo() {
        for screen in ["devicesNotConfirmed", "devicesNotConfirmedToday"] {
            for isDark in [false, true] {
                let app = launch(screen, isDark: isDark)
                let signOut = checkTheMark(in: app)
                attach("\(screen)-\(isDark ? "dark" : "light")")
                
                signOut.tap()
                let question = app.staticTexts["Sign out iPad Air?"].firstMatch
                XCTAssertTrue(question.waitForExistence(timeout: 5))
                XCTAssertTrue((question.value as? String)?.hasPrefix("Not confirmed, Last active ") == true, "VoiceOver reads the line with the title")
                attach("\(screen)-question-\(isDark ? "dark" : "light")")
                app.buttons["Cancel"].firstMatch.tap()
                XCTAssertTrue(question.waitForNonExistence(timeout: 5))
            }
        }
    }
    
    /// Then it can't tell about the others, and says that once.
    func testAPhoneThatIsNotConfirmedItselfMarksNoOther() {
        for screen in ["devicesThisNotConfirmed", "devicesThisNotConfirmedToday"] {
            for size in ["L", "XXXL", "AccessibilityXXXL"] {
                let app = launch(screen, size: size)
                // Today's page only has what was scrolled to.
                XCTAssertTrue(element("iPhone 17", in: app).waitForExistence(timeout: 20))
                let text = app.staticTexts.matching(NSPredicate(format: "label == %@", Self.textOfThis)).firstMatch
                scroll(to: text, in: app)
                XCTAssertTrue(text.exists)
                attach("\(screen)-\(size)")
                let other = element("iPad Air", in: app)
                scroll(to: other, in: app)
                XCTAssertTrue(other.exists)
                XCTAssertFalse(row(in: app).exists)
            }
        }
    }
    
    func testWithoutAnAnswerThePageSaysThatItCanNotTell() {
        for screen in ["devicesNoAnswer", "devicesNoAnswerToday"] {
            let app = launch(screen)
            XCTAssertTrue(app.staticTexts["Checking which devices are confirmed…"].firstMatch.waitForExistence(timeout: 20))
            attach("\(screen)-checking")
            XCTAssertTrue(app.staticTexts["Witly can’t check right now which devices are confirmed."].firstMatch.waitForExistence(timeout: 40))
            XCTAssertFalse(app.staticTexts["Checking which devices are confirmed…"].exists)
            attach("\(screen)-failing")
        }
    }
    
    func testTwoOfTheSameNameShowTheTime() {
        let app = launch("devicesTwins")
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "iPhone 16", " at "))
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 20))
        XCTAssertNotEqual(rows.element(boundBy: 0).label, rows.element(boundBy: 1).label)
        attach("twins")
        rows.element(boundBy: 1).tap()
        let question = app.staticTexts["Sign out iPhone 16?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue((question.value as? String)?.contains(" at ") == true)
        attach("twins-question")
    }
    
    func testComingFromAStartThatWasntTheUsers() {
        for screen in ["devicesNotConfirmed", "devicesNotConfirmedToday"] {
            let app = launch(screen, settings: ["WITLY_FROM": "question"])
            XCTAssertTrue(app.staticTexts["If you don’t recognise a device here, sign it out."].firstMatch.waitForExistence(timeout: 20))
            attach("\(screen)-from-question")
        }
    }
    
    /// Look at the pictures: nothing may be cut, and no word may break.
    func testTheMarkWithLargeText() {
        for screen in ["devicesNotConfirmed", "devicesNotConfirmedToday"] {
            for size in ["XXXL", "AccessibilityXXXL"] {
                let app = launch(screen, size: size)
                // Today's page only has what was scrolled to, and with the largest text that isn't the iPad yet.
                XCTAssertTrue(element("iPhone 17", in: app).waitForExistence(timeout: 20))
                attach("\(screen)-\(size)")
                // To "Sign out" below the text.
                for _ in 0..<12 where !signOut(in: app).exists || signOut(in: app).frame.maxY > app.frame.maxY - 40 {
                    app.swipeUp(velocity: .slow)
                }
                attach("\(screen)-\(size)-end")
                let signOut = checkTheMark(in: app)
                XCTAssertLessThanOrEqual(signOut.frame.maxY, app.frame.maxY + 0.5, "It can be reached")
            }
        }
    }
    
    func testAConfirmedDeviceHasNoMark() {
        let app = launch("devices")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "iPad Air")).firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Not confirmed")).firstMatch.exists)
    }
    
    /// The page for signing in comes once the one before it has closed.
    func testASignOutThatNeedsANewSignInAsksForItInPlace() {
        for screen in ["devicesSignInAgain", "devicesSignInAgainToday"] {
            let app = launch(screen)
            let signOut = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR label == %@", "iPad Air", "Sign out iPad Air")).firstMatch
            XCTAssertTrue(signOut.waitForExistence(timeout: 20))
            signOut.tap()
            let confirm = app.buttons["witly-devices-confirm"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1) // No tap counts at first.
            confirm.tap()
            
            let title = app.staticTexts["Sign in again first"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Sign in, and Witly will sign out iPad Air for you.")).firstMatch.exists)
            // precheck:ignore test-old-words: it checks that the button from before is gone
            XCTAssertFalse(app.buttons["Log out here"].exists)
            attach(screen)
            app.buttons["Not now"].firstMatch.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(signOut.exists, "The page is as before")
        }
    }
    
    // MARK: - Helpers
    
    /// VoiceOver reads the name, the mark and then the line.
    /// - Returns: "Sign out", the only button that stands below it.
    private func checkTheMark(in app: XCUIApplication) -> XCUIElement {
        let row = row(in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(row.label.hasPrefix("iPad Air, Not confirmed. \(Self.text)"), row.label)
        let signOut = signOut(in: app)
        XCTAssertTrue(signOut.exists)
        XCTAssertGreaterThanOrEqual(signOut.frame.minY, row.frame.maxY - 0.5, "It stands below the text")
        XCTAssertFalse(app.buttons["Confirm"].exists)
        return signOut
    }
    
    private func scroll(to element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !element.exists {
            app.swipeUp(velocity: .slow)
        }
    }
    
    private func element(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }
    
    private func row(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "iPad Air, Not confirmed")).firstMatch
    }
    
    private func signOut(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Sign out iPad Air"].firstMatch
    }
    
    private func launch(_ screen: String, isDark: Bool = false, size: String = "L", settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_BOARD": "1", "WITLY_DARK": isDark ? "1" : "0"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "devices-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
