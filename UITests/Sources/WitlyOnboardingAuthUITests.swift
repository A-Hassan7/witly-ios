//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

@MainActor
final class WitlyOnboardingAuthUITests: XCTestCase {
    func testBlankCardSpaceRoutesToEachForm() {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_SCREEN"] = UITestsScreenIdentifier.witlyOnboardingAuth.rawValue
        app.launch()
        
        let google = app.buttons["witlyGoogleProviderRow"]
        let apple = app.buttons["witlyAppleProviderRow"]
        let email = app.buttons["witlyEmailPasswordRow"]
        let mobile = app.buttons["witlyMobileNumberRow"]
        
        XCTAssertTrue(google.waitForExistence(timeout: 10))
        waitUntilItsFrameIsStill(mobile)
        for card in [google, apple, email, mobile] {
            XCTAssertTrue(card.isHittable)
            XCTAssertGreaterThanOrEqual(card.frame.height, 52 - 0.5) // 52 can come back as 51.99999999999997.
            XCTAssertEqual(card.frame.width, google.frame.width, accuracy: 1)
        }
        XCTAssertFalse(app.textFields["witlyEmailField"].exists)
        XCTAssertFalse(app.textFields["witlyPhoneField"].exists)
        
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Witly-Clear-Stack-Signup"
        preview.lifetime = .keepAlways
        add(preview)
        
        email.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["witlyEmailField"].waitForExistence(timeout: 5))
        app.buttons["witlyAuthBackButton"].tap()
        
        XCTAssertTrue(mobile.waitForExistence(timeout: 5))
        mobile.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["witlyPhoneField"].waitForExistence(timeout: 5))
    }
    
    /// The cards and the title scroll together there, so that an error above the cards can be seen.
    func testTheCardsScrollOnAnIPhoneOnItsSide() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_SCREEN"] = UITestsScreenIdentifier.witlyOnboardingAuth.rawValue
        app.launch()
        
        let google = app.buttons["witlyGoogleProviderRow"]
        XCTAssertTrue(google.waitForExistence(timeout: 10))
        attach(app, "On-Its-Side")
        let before = google.frame.minY
        app.swipe(.up)
        XCTAssertLessThan(google.frame.minY, before - 20)
        attach(app, "On-Its-Side-End")
    }
    
    // MARK: - Putting the keyboard away
    
    /// This form fits above the keyboard, which has no key to put it away. Nothing is sent: the number is empty when Continue is tapped.
    func testTheKeyboardGoesOnTheFormForANumber() {
        let app = launchForm("witlyMobileNumberRow")
        let phone = app.textFields["witlyPhoneField"]
        openKeyboard(in: app, from: phone)
        app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["witlyAuthErrorMessage"].waitForExistence(timeout: 5), "A button works while the keyboard is open")
        
        checkKeyboardGoes(in: app, from: phone, text: "5550100", name: "Number")
    }
    
    /// Nothing is sent: what is typed is no address.
    func testTheKeyboardGoesOnTheFormForAnEmail() {
        let app = launchForm("witlyEmailPasswordRow")
        let email = app.textFields["witlyEmailField"]
        checkKeyboardGoes(in: app, from: email, text: "dora", name: "Email")
        
        openKeyboard(in: app, from: email)
        let password = app.secureTextFields["witlyPasswordField"]
        password.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The keyboard stays when another field is tapped")
        password.typeText("abc")
        XCTAssertEqual(email.value as? String, "dora", "The other field has the keyboard now")
        let submit = app.buttons["witlySubmitEmailPasswordButton"]
        attach(app, "Keyboard-Password")
        XCTAssertLessThanOrEqual(submit.frame.maxY, keyboardTop(app) - 10, "The button \(submit.frame), the keyboard from \(keyboardTop(app))")
        
        beside(password, in: app).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        submit.tap()
        let error = app.staticTexts["witlyAuthErrorMessage"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        
        // The error makes the form higher than the room above the keyboard. It scrolls by itself then, to both buttons.
        for (field, name) in [(email, "Email"), (password, "Password")] {
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            attach(app, "Keyboard-\(name)-With-An-Error")
            let lowest = app.buttons["Use a code instead"].firstMatch
            XCTAssertLessThanOrEqual(lowest.frame.maxY, keyboardTop(app) - 10, "\(name): the button \(lowest.frame), the keyboard from \(keyboardTop(app))")
            XCTAssertGreaterThanOrEqual(field.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "\(name): the field \(field.frame)")
        }
    }
    
    /// Run it on an iPhone SE: there the keyboard covered the lower half of the field.
    func testTheCodeShowsAtTheLargestTextSize() {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "signIn", "WITLY_SIGN_IN": "code"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let code = app.textFields["witlyCodeField"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 20))
        openKeyboard(in: app, from: code)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Keyboard-Code-Largest-Text")
        // The grey around the text, which isn't a part of the field for a test, is 11 points high.
        XCTAssertLessThanOrEqual(code.frame.maxY + 11, keyboardTop(app), "The field \(code.frame), the keyboard from \(keyboardTop(app))")
        XCTAssertGreaterThanOrEqual(code.frame.minY - 11, app.navigationBars.firstMatch.frame.maxY - 1, "The field \(code.frame)")
    }
    
    /// Types something, and puts the keyboard away in each way. What was typed has to stay.
    private func checkKeyboardGoes(in app: XCUIApplication, from field: XCUIElement, text: String, name: String) {
        openKeyboard(in: app, from: field)
        field.typeText(text)
        
        // The name of the field, right above it.
        let label = field.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 8, dy: -29))
        let ways: [(name: String, move: () -> Void)] = [
            ("Tap-Beside-The-Field", { self.beside(field, in: app).tap() }),
            ("Tap-On-Its-Name", { label.tap() }),
            ("Short-Drag", { label.press(forDuration: 0.05, thenDragTo: label.withOffset(.init(dx: 0, dy: 80)), withVelocity: 200, thenHoldForDuration: 0.3) })
        ]
        for way in ways {
            openKeyboard(in: app, from: field)
            attach(app, "Keyboard-\(name)-Before-\(way.name)")
            way.move()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "\(name): the keyboard is still there after \(way.name)")
            XCTAssertEqual(field.value as? String, text, "\(name): what was typed has to stay after \(way.name)")
            attach(app, "Keyboard-\(name)-After-\(way.name)")
        }
    }
    
    private func openKeyboard(in app: XCUIApplication, from field: XCUIElement) {
        let keyboard = app.keyboards.firstMatch
        if !keyboard.exists {
            field.tap()
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The simulator needs its own keyboard, without a hardware one")
        }
        // It may still be moving, and the form with it.
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// With the row of words above the keys, which isn't a part of the keyboard for a test.
    private func keyboardTop(_ app: XCUIApplication) -> CGFloat {
        let words = app.otherElements["SystemInputAssistantView"].firstMatch
        let keys = app.keyboards.firstMatch.frame.minY
        return words.exists && words.frame.height > 0 ? min(words.frame.minY, keys) : keys
    }
    
    /// At the edge of the screen.
    private func beside(_ field: XCUIElement, in app: XCUIApplication) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 6, dy: field.frame.midY))
    }
    
    private func launchForm(_ row: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_SCREEN"] = UITestsScreenIdentifier.witlyOnboardingAuth.rawValue
        app.launch()
        XCTAssertTrue(app.buttons[row].waitForExistence(timeout: 10))
        app.buttons[row].tap()
        XCTAssertTrue(app.buttons["witlyAuthBackButton"].waitForExistence(timeout: 5))
        // The form slides in.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    /// Right after the launch the app is still zooming open on a busy Mac, and everything measures smaller. The last card moves the most.
    private func waitUntilItsFrameIsStill(_ element: XCUIElement) {
        let end = Date.now.addingTimeInterval(10)
        var before: CGRect?
        while Date.now < end {
            let now = element.frame
            if now == before { return }
            before = now
            Thread.sleep(forTimeInterval: 0.5)
        }
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
