//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The first pages of the app, with a picture of each in light and in dark. Run it on the smallest iPhone too.
@MainActor
final class WitlyOnboardingLookUITests: XCTestCase {
    /// What the app is started in. The simulator isn't asked to change: a new one doesn't.
    private var isDark = false
    
    func testWelcome() {
        inBothAppearances { appearance in
            let app = open("welcome")
            let words = app.staticTexts["Replies like you — just quicker, sharper and funnier."].firstMatch
            let start = app.buttons["Get started"].firstMatch
            XCTAssertTrue(words.waitForExistence(timeout: 20))
            XCTAssertTrue(start.isHittable)
            XCTAssertTrue(app.buttons["Already have an account? Sign in"].firstMatch.isHittable)
            // Dub and the logos say nothing to VoiceOver. They need 150 at the least.
            XCTAssertGreaterThan(start.frame.minY - words.frame.maxY, 150)
            XCTAssertFalse(app.staticTexts["Product preview"].exists)
            attach(app, "Welcome-\(appearance)")
        }
    }
    
    /// Dub is gone then, and the page scrolls to its buttons.
    func testWelcomeAtTheLargestTextSize() {
        let app = open("welcome", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let signIn = app.buttons["Already have an account? Sign in"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 20))
        attach(app, "Welcome-Largest-Text")
        // XCTest also calls a button hittable of which only the top edge shows.
        let bottom = app.windows.firstMatch.frame.maxY
        for _ in 0..<8 where signIn.frame.maxY > bottom {
            app.swipeUp()
        }
        XCTAssertLessThanOrEqual(signIn.frame.maxY, bottom)
        XCTAssertTrue(signIn.isHittable)
        attach(app, "Welcome-Largest-Text-End")
    }
    
    func testSignIn() {
        inBothAppearances { appearance in
            let app = open("signIn")
            let google = app.buttons["witlyGoogleProviderRow"].firstMatch
            XCTAssertTrue(google.waitForExistence(timeout: 20))
            var last = google.frame.minY - 1
            for row in ["witlyGoogleProviderRow", "witlyAppleProviderRow", "witlyEmailPasswordRow", "witlyMobileNumberRow"] {
                let row = app.buttons[row].firstMatch
                XCTAssertTrue(row.isHittable)
                XCTAssertGreaterThan(row.frame.minY, last)
                last = row.frame.minY
            }
            XCTAssertFalse(app.buttons["Continue with Microsoft"].exists)
            XCTAssertFalse(app.buttons["Passkey"].exists)
            attach(app, "Sign-In-\(appearance)")
        }
    }
    
    /// Somebody who signed up before, closed the app and doesn't think of "Sign in".
    func testSigningUpWithAnEmailThatHasAnAccount() {
        inBothAppearances { appearance in
            signUpAgain(textSize: "UICTContentSizeCategoryL", picture: "Sign-Up-Refused-\(appearance)")
        }
    }
    
    func testSigningUpWithAnEmailThatHasAnAccountAtTheLargestTextSize() {
        signUpAgain(textSize: "UICTContentSizeCategoryAccessibilityXXXL", picture: "Sign-Up-Refused-Largest-Text")
    }
    
    /// The page is the same for an email that has an account, for which no mail comes.
    func testCheckYourEmailLeadsToSigningIn() {
        for (textSize, name) in [("UICTContentSizeCategoryL", "Usual"), ("UICTContentSizeCategoryAccessibilityXXXL", "Largest")] {
            let app = signUp(["WITLY_SIGN_UP": "confirm"], textSize: textSize)
            XCTAssertTrue(app.staticTexts["Check your email"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["No email? Check your spam folder. If you’ve used Witly before, sign in instead."].exists)
            attach(app, "Check-Your-Email-\(name)-Text")
            
            let signIn = app.buttons["witlySignInInsteadButton"].firstMatch
            scroll(app, to: signIn)
            attach(app, "Check-Your-Email-\(name)-Text-End")
            signIn.tap()
            XCTAssertTrue(app.staticTexts["Welcome back"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.textFields["witlyEmailField"].firstMatch.value as? String, "sam@example.com")
        }
    }
    
    func testAWeakPasswordStaysToBeChanged() {
        let app = signUp(["WITLY_SIGN_UP": "weak"], textSize: "UICTContentSizeCategoryL")
        let message = app.staticTexts["witlyPasswordErrorMessage"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.label, "That password is too easy to guess. Try a longer one that you don’t use anywhere else.")
        
        let password = app.secureTextFields["witlyPasswordField"].firstMatch
        XCTAssertGreaterThanOrEqual(message.frame.minY, password.frame.maxY - 0.5)
        XCTAssertEqual((password.value as? String)?.count, "example-password".count, "It stays typed")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The cursor is in the field again")
        Thread.sleep(forTimeInterval: 1) // The page moves with the keyboard.
        attach(app, "Weak-Password")
        // With the row above the keys, which isn't a part of the keyboard for a test.
        let row = app.otherElements["SystemInputAssistantView"].firstMatch
        let top = row.exists && row.frame.height > 0 ? min(row.frame.minY, keyboard.frame.minY) : keyboard.frame.minY
        let submit = app.buttons["witlySubmitEmailPasswordButton"].firstMatch
        XCTAssertLessThanOrEqual(message.frame.maxY, top + 0.5, "Why it was refused can be read")
        XCTAssertLessThanOrEqual(submit.frame.maxY, top + 0.5, "The button is above the keyboard too")
        XCTAssertGreaterThanOrEqual(password.frame.minY, app.navigationBars.firstMatch.frame.maxY - 0.5)
    }
    
    /// The app is opened again after it was closed during the set-up.
    func testTheSetupGoesOn() {
        let app = open("setupGoesOn")
        XCTAssertTrue(app.staticTexts["Setting up your Witly…"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Get started"].firstMatch.isHittable)
        attach(app, "Setup-Goes-On")
        
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Get started"].firstMatch.waitForExistence(timeout: 5), "Back leads to the start page")
    }
    
    /// Who left the set-up isn't pulled back into it, and can sign in to another account.
    func testBackEndsAPausedSetup() {
        let app = open("setupGoesOn", ["WITLY_SERVER": "away"])
        XCTAssertTrue(app.staticTexts["Setup is paused"].firstMatch.waitForExistence(timeout: 40))
        app.navigationBars.buttons.firstMatch.tap()
        
        let signIn = app.buttons["Already have an account? Sign in"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        signIn.tap()
        let row = app.buttons["witlyEmailPasswordRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 15) // Longer than until the set-up would try again.
        XCTAssertTrue(row.isHittable)
        XCTAssertFalse(app.staticTexts["Something went wrong. Please try again."].exists)
    }
    
    private func signUpAgain(textSize: String, picture: String) {
        let app = signUp(textSize: textSize)
        let email = app.textFields["witlyEmailField"].firstMatch
        let password = app.secureTextFields["witlyPasswordField"].firstMatch
        let signIn = app.buttons["witlySignInInsteadButton"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["We couldn’t create an account with this email. If you’ve used Witly before, sign in instead."].exists)
        XCTAssertTrue(app.staticTexts["Create your account"].exists, "It doesn't switch by itself")
        for _ in 0..<8 where !signIn.isHittable {
            app.swipeDown()
        }
        attach(app, picture)
        signIn.tap()
        
        XCTAssertTrue(app.staticTexts["Welcome back"].waitForExistence(timeout: 5))
        XCTAssertEqual(email.value as? String, "sam@example.com")
        XCTAssertNotEqual((password.value as? String)?.count, "example-password".count, "The password is gone")
        XCTAssertFalse(signIn.exists)
        attach(app, "\(picture)-Sign-In")
    }
    
    /// Fills in the form and sends it, to the made-up server.
    private func signUp(_ settings: [String: String] = [:], textSize: String) -> XCUIApplication {
        let app = open("signIn", settings, textSize: textSize)
        let row = app.buttons["witlyEmailPasswordRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        scroll(app, to: row)
        row.tap()
        
        let email = app.textFields["witlyEmailField"].firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1) // The form slides in.
        scroll(app, to: email)
        email.tap()
        email.typeText("sam@example.com")
        let password = app.secureTextFields["witlyPasswordField"].firstMatch
        scroll(app, to: password)
        password.tap()
        password.typeText("example-password")
        let submit = app.buttons["witlySubmitEmailPasswordButton"].firstMatch
        scroll(app, to: submit)
        submit.tap()
        return app
    }
    
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<8 where !element.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
    
    /// Nobody waits in front of a page that can't finish without being told.
    func testTheSetupSaysThatTheServerDoesNotAnswerAndGoesOn() {
        let app = open("setup", ["WITLY_SERVER": "comesBack"])
        let settingUp = app.staticTexts["Setting up your Witly…"].firstMatch
        let paused = app.staticTexts["Setup is paused"].firstMatch
        XCTAssertTrue(settingUp.waitForExistence(timeout: 20))
        XCTAssertFalse(paused.exists)
        
        XCTAssertTrue(paused.waitForExistence(timeout: 20))
        XCTAssertFalse(settingUp.exists)
        XCTAssertTrue(app.staticTexts["Witly can’t connect right now. Nothing is lost, and setup carries on by itself once it can."].exists)
        
        XCTAssertTrue(settingUp.waitForExistence(timeout: 20), "It goes on by itself")
        XCTAssertFalse(paused.exists)
    }
    
    func testTheSetupIsPaused() {
        inBothAppearances { appearance in
            let app = open("setup", ["WITLY_SERVER": "away"])
            XCTAssertTrue(app.staticTexts["Setup is paused"].firstMatch.waitForExistence(timeout: 20))
            attach(app, "Setup-Paused-\(appearance)")
        }
    }
    
    func testTheSetupIsPausedAtTheLargestTextSize() {
        let app = open("setup", ["WITLY_SERVER": "away"], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let title = app.staticTexts["Setup is paused"].firstMatch
        let message = app.staticTexts["Witly can’t connect right now. Nothing is lost, and setup carries on by itself once it can."].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        attach(app, "Setup-Paused-Largest-Text")
        let bottom = app.windows.firstMatch.frame.maxY
        for _ in 0..<5 where message.frame.maxY > bottom + 0.5 {
            app.swipeUp()
        }
        XCTAssertLessThanOrEqual(message.frame.maxY, bottom + 0.5)
        attach(app, "Setup-Paused-Largest-Text-End")
    }
    
    func testWhatsAppReady() {
        inBothAppearances { appearance in
            let app = open("connect")
            let heading = app.staticTexts["How connecting WhatsApp works"].firstMatch
            let step = app.staticTexts["1. Open WhatsApp"].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 20))
            XCTAssertEqual(heading.frame.minX, step.frame.minX, accuracy: 1)
            XCTAssertLessThan(step.frame.minY - heading.frame.maxY, 12)
            XCTAssertFalse(app.staticTexts["Tutorial preview"].exists)
            attach(app, "WhatsApp-Ready-\(appearance)")
        }
    }
    
    /// What it says for each kind is in `WitlyInstagramWebChallengeTests`.
    func testInstagramsCheck() {
        for kind in ["instagramSignIn", "instagramCaptcha", "instagramOther"] {
            let app = open("connect", ["WITLY_CONNECT": kind])
            XCTAssertTrue(app.buttons["witlyInstagramOpenChallengeButton"].firstMatch.waitForExistence(timeout: 20))
            attach(app, kind)
        }
    }
    
    /// Why the login ended stands above "Log in", and nothing asks for a password that was right.
    func testInstagramsApprovalEnds() {
        let texts = ["instagramRefused": "Instagram didn’t let this login through. Please log in again.",
                     "instagramServerAway": "Witly couldn’t finish the login. Check your internet connection and try again in a moment."]
        for (page, text) in texts {
            let app = open("connect", ["WITLY_CONNECT": page])
            let error = app.staticTexts["witlyInstagramErrorMessage"].firstMatch
            XCTAssertTrue(error.waitForExistence(timeout: 20))
            XCTAssertEqual(error.label, text)
            attach(app, page)
        }
    }
    
    /// Once the login has ended there is no code, so the page doesn't ask for one.
    func testWhatsAppsCodeGoesWithAnError() {
        let sentence = "Open WhatsApp → Linked devices → Link a device, then enter this code."
        var app = open("connect", ["WITLY_CONNECT": "whatsAppCode"])
        XCTAssertTrue(app.buttons["witlyCopyWhatsAppPairingCode"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts[sentence].exists)
        attach(app, "WhatsApp-Code")
        
        app = open("connect", ["WITLY_CONNECT": "whatsAppServerAway"])
        let error = app.staticTexts["witlyWhatsAppErrorMessage"].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 20))
        XCTAssertEqual(error.label, "Witly couldn’t finish the login. Check your internet connection and try again in a moment.")
        XCTAssertTrue(app.staticTexts["That didn’t work"].exists)
        XCTAssertFalse(app.staticTexts[sentence].exists)
        XCTAssertFalse(app.staticTexts["Check your phone for a WhatsApp alert"].exists)
        XCTAssertFalse(app.buttons["witlyCopyWhatsAppPairingCode"].exists)
        XCTAssertTrue(app.buttons["Start over"].firstMatch.isHittable)
        attach(app, "WhatsApp-Error")
    }
    
    // MARK: - Private
    
    private func inBothAppearances(_ check: (String) -> Void) {
        for name in ["Light", "Dark"] {
            isDark = name == "Dark"
            check(name)
        }
        isDark = false
    }
    
    /// Of the background at the left edge halfway down, where none of these pages has anything else. Nil if it can't be read.
    private func isDarkAtTheEdge(of screenshot: XCUIScreenshot) -> Bool? {
        guard let image = screenshot.image.cgImage,
              let edge = image.cropping(to: CGRect(x: 0, y: image.height / 2, width: 4, height: 4)),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.draw(edge, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return context.data.map { $0.load(as: UInt8.self) < 128 }
    }
    
    private func open(_ screen: String, _ settings: [String: String] = [:], textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": isDark ? "1" : "0"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// A picture in the wrong appearance fails the test.
    private func attach(_ app: XCUIApplication, _ name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(isDarkAtTheEdge(of: screenshot), isDark, "\(name) isn't \(isDark ? "dark" : "light")")
    }
}
