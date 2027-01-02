//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Delete account, one step on each page, on made-up data that deletes nothing. With pictures in light and dark. Run it on an iPhone.
@MainActor
final class WitlyDeleteAccountUITests: XCTestCase {
    private enum Appearance: String, CaseIterable {
        case light, dark
    }
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
    }
    
    func testEveryStepToTheEnd() {
        for appearance in Appearance.allCases {
            let app = launch("deleteAccount", appearance)
            XCTAssertTrue(app.staticTexts["This can’t be undone"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertFalse(app.staticTexts["Step 1 of 2"].exists)
            attach(app, "what-changes", appearance)
            
            app.buttons["Continue"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["This can’t be undone"].firstMatch.waitForNonExistence(timeout: 5))
            attach(app, "check", appearance)
            
            verify(in: app)
            let field = field(in: app)
            let delete = app.buttons["witly-account-delete-submit"].firstMatch
            XCTAssertFalse(delete.isEnabled)
            attach(app, "confirm", appearance)
            
            field.tap()
            field.typeText("Delete")
            XCTAssertFalse(delete.isEnabled, "Only DELETE in capitals counts")
            XCTAssertTrue(field.isHittable && delete.isHittable, "Both stay above the keyboard")
            attach(app, "wrong-word", appearance)
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "DELETE")
            XCTAssertTrue(delete.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            XCTAssertTrue(field.isHittable && delete.isHittable, "Both stay above the keyboard")
            attach(app, "ready", appearance)
            
            delete.tap()
            XCTAssertTrue(app.staticTexts["Deleting your account…"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Back"].exists || app.buttons["Close"].exists || app.buttons["Cancel"].exists)
            attach(app, "deleting", appearance)
            swipeBack(in: app)
            XCTAssertTrue(app.staticTexts["Deleting your account…"].exists, "Nothing leads away now")
            XCTAssertTrue(app.staticTexts["Your account is deleted"].firstMatch.waitForExistence(timeout: 15))
            attach(app, "deleted", appearance)
        }
    }
    
    /// An account without a recovery code or another device. The page once offered only "Try again", which did nothing that showed.
    func testAnAccountThatNothingCanOpenCanBeDeleted() {
        for appearance in Appearance.allCases {
            for size in ["L", "AccessibilityXXXL"] {
                let app = launch("lockedAccount", appearance, size: size)
                XCTAssertTrue(app.staticTexts["Your messages are locked"].firstMatch.waitForExistence(timeout: 20))
                let delete = app.buttons["witly-locked-account-delete"].firstMatch
                XCTAssertTrue(delete.waitForExistence(timeout: 10))
                XCTAssertEqual(delete.label, "Delete account")
                attach(app, "locked-\(size)", appearance)
                
                let unchanged = app.staticTexts["We checked again, and nothing has changed."].firstMatch
                XCTAssertFalse(unchanged.exists)
                scroll(to: app.buttons["Try again"].firstMatch, in: app).tap()
                XCTAssertTrue(unchanged.waitForExistence(timeout: 10))
                XCTAssertTrue(app.staticTexts["Your messages are locked"].exists)
                attach(app, "locked-checked-again-\(size)", appearance)
                
                XCTAssertTrue(delete.waitForExistence(timeout: 5))
                scroll(to: delete, in: app).tap()
                XCTAssertTrue(app.staticTexts["This can’t be undone"].firstMatch.waitForExistence(timeout: 10), "It starts at the first step")
                attach(app, "locked-delete-\(size)", appearance)
            }
        }
    }
    
    func testAnAccountThatNothingCanOpenSaysThatTheServerDoesNotAnswer() {
        let app = launch("lockedAccount", .light, settings: ["WITLY_IDENTITY": "offline"])
        let again = app.buttons["Try again"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        again.tap()
        XCTAssertTrue(app.staticTexts["Witly can’t connect right now. Try again in a moment."].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["witly-locked-account-delete"].firstMatch.exists)
        attach(app, "locked-no-answer", .light)
    }
    
    /// Nobody who has lost their recovery code ends at "Confirm your digital identity".
    func testALostCodeLeadsToAWayOn() {
        for appearance in Appearance.allCases {
            for size in ["L", "AccessibilityXXXL"] {
                let app = launch("lostCode", appearance, size: size)
                openLostCode("I can’t find my code", in: app, size: size, appearance)
                XCTAssertTrue(text("so look for it first: in your password manager", in: app).exists)
                XCTAssertTrue(app.buttons["Enter recovery code"].firstMatch.exists)
                
                scroll(to: app.buttons["witly-lost-code-delete"].firstMatch, in: app)
                attach(app, "lost-code-end-\(size)", appearance)
                app.buttons["witly-lost-code-delete"].firstMatch.tap()
                XCTAssertTrue(app.staticTexts["This can’t be undone"].firstMatch.waitForExistence(timeout: 10), "It starts at the first step")
            }
        }
    }
    
    func testWithoutACodeOrAnotherDeviceThereIsAWayOn() {
        for (offer, question, message, button) in [("both", "I don’t have either", "so look for them first", "Enter recovery code"),
                                                   ("device", "I don’t have another device", "so look for an old one first", "Use another device")] {
            for size in ["L", "AccessibilityXXXL"] {
                let app = launch("lostCode", .light, size: size, settings: ["WITLY_IDENTITY": offer])
                openLostCode(question, in: app, size: "\(offer)-\(size)", .light)
                XCTAssertTrue(text(message, in: app).exists)
                XCTAssertTrue(app.buttons[button].firstMatch.exists)
                XCTAssertEqual(app.buttons["witly-lost-code-delete"].firstMatch.label, "Delete account")
                
                app.navigationBars.buttons.firstMatch.tap()
                XCTAssertTrue(app.buttons["witly-lost-code-question"].firstMatch.waitForExistence(timeout: 10), "Back leads to the first page")
            }
        }
    }
    
    /// On the phone that still has the code from before.
    func testAChangedCodeAsksForTheNewOne() {
        for (appearance, size) in [(Appearance.light, "L"), (.dark, "L"), (.light, "AccessibilityXXXL")] {
            let app = launch("changedCode", appearance, size: size)
            XCTAssertTrue(app.staticTexts["Your recovery code has changed"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(text("so the one saved here no longer works. Enter the new one.", in: app).exists)
            XCTAssertFalse(app.buttons["Try the saved code again"].exists)
            XCTAssertFalse(text("Check your connection", in: app).exists)
            attach(app, "changed-code-\(size)", appearance)
            XCTAssertTrue(scroll(to: app.buttons["Enter recovery code"].firstMatch, in: app).isHittable)
        }
        
        let app = launch("changedCode", .light, settings: ["WITLY_CODE": "offline"])
        XCTAssertTrue(app.buttons["Try the saved code again"].firstMatch.waitForExistence(timeout: 20), "Nobody knows whether it has changed")
        XCTAssertTrue(text("Check your connection and try again", in: app).exists)
        XCTAssertFalse(app.staticTexts["Your recovery code has changed"].exists)
        XCTAssertTrue(app.staticTexts["Enter your recovery code"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["It opens your old messages on this phone."].exists)
        XCTAssertTrue(app.buttons["Enter recovery code"].exists)
        attach(app, "changed-code-offline", .light)
    }
    
    private func openLostCode(_ question: String, in app: XCUIApplication, size: String, _ appearance: Appearance) {
        let button = app.buttons["witly-lost-code-question"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        XCTAssertEqual(button.label, question)
        attach(app, "lost-code-question-\(size)", appearance)
        scroll(to: button, in: app).tap()
        XCTAssertTrue(app.buttons["witly-lost-code-delete"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Your messages are locked"].firstMatch.exists)
        attach(app, "lost-code-\(size)", appearance)
    }
    
    /// With the largest text the buttons scroll.
    @discardableResult
    private func scroll(to button: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<8 where !button.isHittable {
            app.swipeUp()
        }
        return button
    }
    
    /// Back leads one page back and empties the field, and then the user has to verify again.
    func testGoingBack() {
        let app = launch("deleteAccount", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        verify(in: app)
        let field = field(in: app)
        field.tap()
        field.typeText("DELETE")
        
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForExistence(timeout: 5))
        attach(app, "back", .light)
        app.buttons["Back"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.staticTexts["This can’t be undone"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back"].firstMatch.waitForExistence(timeout: 1))
        
        app.buttons["Continue"].firstMatch.tapWhenThere()
        verify(in: app)
        XCTAssertNotEqual(self.field(in: app).value as? String, "DELETE")
        XCTAssertFalse(app.buttons["witly-account-delete-submit"].firstMatch.isEnabled)
    }
    
    /// The same with a swipe from the edge, as on every other page.
    func testSwipingBack() {
        let app = launch("deleteAccount", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        verify(in: app)
        let field = field(in: app)
        field.tap()
        field.typeText("DELETE")
        
        swipeBack(in: app)
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 2 of 2"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.exists, "One page back, and to verify again")
        swipeBack(in: app)
        XCTAssertTrue(app.staticTexts["This can’t be undone"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForNonExistence(timeout: 5))
        
        app.buttons["Continue"].firstMatch.tapWhenThere()
        verify(in: app)
        XCTAssertNotEqual(self.field(in: app).value as? String, "DELETE")
    }
    
    /// The red button starts close to the edge, so a finger can start and lift on it.
    func testASwipeOverTheRedButtonDeletesNothing() {
        let app = launch("deleteAccount", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        let deleting = app.staticTexts["Deleting your account…"].firstMatch
        let delete = typeTheWord(in: app)
        for start in [1.0, 22] {
            for velocity in [XCUIGestureVelocity.slow, .fast] {
                for distance in [60.0, 260] {
                    if !delete.exists {
                        typeTheWord(in: app)
                    }
                    let finger = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: start, dy: delete.frame.midY))
                    finger.press(forDuration: 0.05, thenDragTo: finger.withOffset(.init(dx: distance, dy: 0)), withVelocity: velocity, thenHoldForDuration: 0)
                    XCTAssertFalse(deleting.waitForExistence(timeout: 1.5), "From \(start), \(distance) points, \(velocity)")
                    if start == 1, distance == 260 {
                        XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.exists, "This one leads back, \(velocity)")
                    }
                }
            }
        }
        
        // A tap still does it.
        if !delete.exists {
            typeTheWord(in: app)
        }
        delete.tap()
        XCTAssertTrue(deleting.waitForExistence(timeout: 5))
    }
    
    /// What went wrong shows with the check, whichever step it was.
    func testWhatWentWrong() {
        var app = launch("deleteAccountNotSignedIn", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        app.buttons["Sign in"].firstMatch.tapWhenThere()
        app.buttons["Continue with Google"].firstMatch.tapWhenThere()
        XCTAssertTrue(text("That didn’t work. Check your details and try again.", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].exists)
        
        app = launch("deleteAccountRejected", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        verify(in: app)
        let field = field(in: app)
        field.tap()
        field.typeText("DELETE")
        app.buttons["witly-account-delete-submit"].firstMatch.tap()
        XCTAssertTrue(text("Witly couldn’t delete your account. Nothing was changed.", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].exists)
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.isEnabled)
        attach(app, "rejected", .light)
        
        for appearance in Appearance.allCases {
            app = launch("deleteAccountFailed", appearance)
            XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForExistence(timeout: 20))
            attach(app, "failed", appearance)
            app = launch("deleteAccountOffline", appearance)
            XCTAssertTrue(text("No signal", in: app).waitForExistence(timeout: 20))
            attach(app, "offline", appearance)
        }
    }
    
    /// Look at the pictures: nothing may be cut, and the buttons stay at the bottom.
    func testLargeText() {
        for (name, size) in [("large", "AccessibilityM"), ("largest", "AccessibilityXXXL")] {
            for screen in ["deleteAccount", "deleteAccountOffline", "deleteAccountConfirm"] {
                let app = launch(screen, .dark, size: size)
                XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 20))
                attach(app, "\(screen)-\(name)", .dark)
                app.swipeUp()
                attach(app, "\(screen)-\(name)-end", .dark)
            }
        }
    }
    
    // MARK: - Helpers
    
    private func swipeBack(in app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.4))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.4)))
    }
    
    private func verify(in app: XCUIApplication) {
        app.buttons["Sign in"].firstMatch.tapWhenThere()
        app.buttons["Continue with Google"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.staticTexts["Step 2 of 2"].firstMatch.waitForExistence(timeout: 5))
    }
    
    /// From the check to the page with the red button, which can be pressed then.
    @discardableResult
    private func typeTheWord(in app: XCUIApplication) -> XCUIElement {
        verify(in: app)
        let field = field(in: app)
        field.tap()
        field.typeText("DELETE")
        let delete = app.buttons["witly-account-delete-submit"].firstMatch
        XCTAssertTrue(delete.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        return delete
    }
    
    /// Once the page before it is gone.
    private func field(in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForNonExistence(timeout: 5))
        let field = app.textFields["Type DELETE"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        return field
    }
    
    private func text(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    
    private func launch(_ screen: String, _ appearance: Appearance, size: String = "L", settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_BOARD": "1", "WITLY_DARK": appearance == .dark ? "1" : "0"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ app: XCUIApplication, _ name: String, _ appearance: Appearance) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "deleteAccount-\(name)-\(appearance.rawValue)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElement {
    func tapWhenThere(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: 20), "\(self) isn't there", file: file, line: line)
        tap()
    }
}
