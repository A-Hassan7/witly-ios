//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The first pages of the app, with a picture of each in light and in dark. Run it on the smallest iPhone too.
@MainActor
final class WitlyOnboardingLookUITests: XCTestCase {
    /// For where its title and its lowest button stand. Nil for what isn't at the usual place.
    private struct HighPage {
        let screen: String
        var settings: [String: String] = [:]
        var title: String?
        var lowest: String?
    }
    
    /// What the app is started in. The simulator isn't asked to change: a new one doesn't.
    private var isDark = false
    
    func testWelcome() {
        inBothAppearances { appearance in
            let app = open("welcome")
            let title = app.staticTexts["Say it with a wink."].firstMatch
            let start = app.buttons["Get started"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["All your chats in one place. Lines when you’re stuck."].exists)
            XCTAssertTrue(start.isHittable)
            XCTAssertTrue(app.buttons["Already have an account? Sign in"].firstMatch.isHittable)
            // Dub says nothing to VoiceOver. He and the words stand in the middle together, so without him the title would be above it.
            let middle = (app.navigationBars.firstMatch.frame.maxY + start.frame.minY) / 2
            XCTAssertGreaterThan(title.frame.midY, middle)
            attach(app, "Welcome-\(appearance)", isCoral: true)
        }
    }
    
    /// The page scrolls to its buttons then.
    func testWelcomeAtTheLargestTextSize() {
        let app = open("welcome", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let signIn = app.buttons["Already have an account? Sign in"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 20))
        attach(app, "Welcome-Largest-Text", isCoral: true)
        // XCTest also calls a button hittable of which only the top edge shows.
        let bottom = app.windows.firstMatch.frame.maxY
        for _ in 0..<8 where signIn.frame.maxY > bottom {
            app.swipeUp()
        }
        XCTAssertLessThanOrEqual(signIn.frame.maxY, bottom)
        XCTAssertTrue(signIn.isHittable)
        attach(app, "Welcome-Largest-Text-End", isCoral: true)
    }
    
    func testSignIn() {
        inBothAppearances { appearance in
            let app = open("signIn")
            let google = app.buttons["witlyGoogleProviderRow"].firstMatch
            XCTAssertTrue(google.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["Create your account"].exists)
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
    
    /// The pictures show what no test can: the icon stands above the words, and no word breaks. Run it on an iPhone SE.
    func testSignInAtTheLargestTextSize() {
        let app = open("signIn", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssertTrue(app.buttons["witlyGoogleProviderRow"].firstMatch.waitForExistence(timeout: 20))
        let window = app.windows.firstMatch.frame
        for name in ["witlyGoogleProviderRow", "witlyAppleProviderRow", "witlyEmailPasswordRow", "witlyMobileNumberRow"] {
            let row = app.buttons[name].firstMatch
            for _ in 0..<10 where row.frame.maxY > window.maxY {
                app.swipeUp(velocity: .slow)
            }
            XCTAssertLessThanOrEqual(row.frame.maxY, window.maxY + 0.5, name)
            XCTAssertTrue(row.isHittable, name)
            attach(app, "Sign-In-Largest-Text-\(name)")
        }
    }
    
    /// Each form has its own title, and what it had before.
    func testTheFormsForSigningIn() {
        let pages = [(page: "email", title: "Email & password", button: "Create account", second: "Use a code instead"),
                     (page: "phone", title: "Your phone number", button: "Continue", second: nil),
                     (page: "code", title: "Enter your code", button: "Continue", second: "Resend code"),
                     (page: "confirm", title: "Check your email", button: nil, second: nil),
                     (page: "apple", title: "Apple isn’t available yet", button: nil, second: nil)]
        inBothAppearances { appearance in
            for page in pages {
                let app = open("signIn", ["WITLY_SIGN_IN": page.page])
                XCTAssertTrue(app.staticTexts[page.title].firstMatch.waitForExistence(timeout: 20), page.page)
                XCTAssertTrue(app.buttons["witlyAuthBackButton"].firstMatch.isHittable, page.page)
                for button in [page.button, page.second].compactMap(\.self) {
                    XCTAssertTrue(app.buttons[button].firstMatch.isHittable, "\(page.page): \(button)")
                }
                attach(app, "Sign-In-\(page.page)-\(appearance)")
            }
        }
    }
    
    func testSomebodyWithAnAccount() {
        inBothAppearances { appearance in
            let app = open("signIn", ["WITLY_SIGN_IN": "back"])
            XCTAssertTrue(app.staticTexts["Welcome back"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertFalse(app.staticTexts["Create your account"].exists)
            attach(app, "Sign-In-back-\(appearance)")
            
            app.buttons["witlyEmailPasswordRow"].firstMatch.tap()
            let signIn = app.buttons["witlySubmitEmailPasswordButton"].firstMatch
            XCTAssertTrue(signIn.waitForExistence(timeout: 5))
            XCTAssertEqual(signIn.label, "Sign in")
        }
    }
    
    /// The chats are still there. "Not now" is the lowest button, and the cards may be higher than the screen.
    func testSigningInAgain() {
        inBothAppearances { appearance in
            for (page, title) in [("again", "Sign in again"), ("other", "That’s a different account")] {
                let app = open("signIn", ["WITLY_SIGN_IN": page])
                XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 20))
                XCTAssertFalse(app.staticTexts["Welcome back"].exists)
                attach(app, "Sign-In-\(page)-\(appearance)")
                let notNow = app.buttons["Not now"].firstMatch
                scroll(app, to: notNow)
                XCTAssertTrue(notNow.isHittable)
                XCTAssertGreaterThan(notNow.frame.minY, app.buttons["witlyMobileNumberRow"].firstMatch.frame.maxY)
            }
        }
    }
    
    /// There is a page below, and no way back to it.
    func testSettingUp() {
        inBothAppearances { appearance in
            let app = open("settingUp")
            let title = app.staticTexts["Setting up your Witly…"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            // It slides in.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-\(appearance)", isCoral: true)
            XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
            XCTAssertFalse(app.buttons["Log out"].exists)
            swipeBack(in: app)
            XCTAssertFalse(title.waitForNonExistence(timeout: 2))
        }
    }
    
    func testSettingUpTakesLong() {
        inBothAppearances { appearance in
            let app = open("settingUp", ["WITLY_SETUP": "long"])
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-Long-\(appearance)", isCoral: true)
            XCTAssertTrue(app.staticTexts["Setting up your Witly…"].exists)
            XCTAssertTrue(app.staticTexts["This is taking longer than usual."].exists)
            XCTAssertTrue(logOut.isHittable)
            XCTAssertGreaterThanOrEqual(logOut.frame.height, 43.5)
            XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
        }
    }
    
    func testSettingUpFails() {
        inBothAppearances { appearance in
            let app = open("settingUp", ["WITLY_SETUP": "failed"])
            let tryAgain = app.buttons["Try again"].firstMatch
            XCTAssertTrue(tryAgain.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-failed-\(appearance)")
            XCTAssertTrue(app.staticTexts["Setup didn’t finish"].exists)
            XCTAssertTrue(app.staticTexts["Your account is safe. Try again in a moment."].exists)
            XCTAssertTrue(app.buttons["Log out"].firstMatch.isHittable)
            XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
            
            tryAgain.tap()
            XCTAssertTrue(app.staticTexts["Setting up your Witly…"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Log out"].exists)
        }
    }
    
    /// Without an answer of the server, after the two minutes.
    func testSettingUpIsPausedForLong() {
        inBothAppearances { appearance in
            let app = open("settingUp", ["WITLY_SETUP": "paused"])
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-paused-\(appearance)", isCoral: true)
            let title = app.staticTexts["Setup is paused"].firstMatch
            XCTAssertTrue(title.exists)
            XCTAssertTrue(app.staticTexts["Witly can’t connect right now. Nothing is lost, and setup carries on by itself once it can."].exists)
            XCTAssertTrue(logOut.isHittable)
            XCTAssertGreaterThanOrEqual(logOut.frame.height, 43.5)
            XCTAssertFalse(app.buttons["Try again"].exists)
            XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
            swipeBack(in: app)
            XCTAssertFalse(title.waitForNonExistence(timeout: 2))
        }
    }
    
    func testSettingUpAnAccountThatIsBeingDeleted() {
        inBothAppearances { appearance in
            let app = open("settingUp", ["WITLY_SETUP": "deleting"])
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-deleting-\(appearance)")
            XCTAssertTrue(app.staticTexts["This account is being deleted"].exists)
            XCTAssertTrue(app.staticTexts["This can take a few minutes. After that, you can create a new one."].exists)
            XCTAssertTrue(logOut.isHittable)
            XCTAssertFalse(app.buttons["Try again"].exists)
            XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
        }
    }
    
    /// Run it on an iPhone SE.
    func testSettingUpAtTheLargestTextSize() {
        for page in ["long", "paused", "failed", "deleting"] {
            let app = open("settingUp", ["WITLY_SETUP": page], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20), page)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-\(page)-Largest-Text", isCoral: ["long", "paused"].contains(page))
            let bottom = app.windows.firstMatch.frame.maxY
            for _ in 0..<8 where logOut.frame.maxY > bottom {
                app.swipeUp()
            }
            XCTAssertLessThanOrEqual(logOut.frame.maxY, bottom + 0.5, page)
            XCTAssertTrue(logOut.isHittable, page)
            attach(app, "Setting-Up-\(page)-Largest-Text-End", isCoral: ["long", "paused"].contains(page))
        }
    }
    
    /// The clock is dark on coral, also in dark, and has its own colour again on the next page. Bare coral is about 140, so without a clock this fails.
    func testTheClockOnCoral() throws {
        try inBothAppearances { appearance in
            var app = open("welcome", ["WITLY_CLOCK": "1"])
            XCTAssertTrue(app.buttons["Get started"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertLessThan(try clock(in: app, "Clock-Welcome-\(appearance)").lowerBound, 55, "Welcome in \(appearance)")
            
            app = open("connect", ["WITLY_CLOCK": "1", "WITLY_CONNECT": "connected"])
            let title = app.staticTexts["WhatsApp is connected!"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            XCTAssertLessThan(try clock(in: app, "Clock-Connected-\(appearance)").lowerBound, 55, "Connected in \(appearance)")
            
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            let after = try clock(in: app, "Clock-After-Connected-\(appearance)")
            if isDark {
                XCTAssertGreaterThan(after.upperBound, 200, "The page below in dark")
            } else {
                XCTAssertLessThan(after.lowerBound, 55, "The page below in light")
            }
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
            waitForSignIn(app)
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
        XCTAssertGreaterThan(message.frame.height, 30, "It is cut to one line")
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
    
    /// The sentence stands above the fields, as every error about the whole form, and everything stays typed.
    func testSigningUpWithoutAnAnswer() {
        inBothAppearances { appearance in
            let app = signUp(["WITLY_SIGN_UP": "offline"], textSize: "UICTContentSizeCategoryL")
            let password = app.secureTextFields["witlyPasswordField"].firstMatch
            let email = app.textFields["witlyEmailField"].firstMatch
            checkNoAnswer(app, above: email, picture: "No-Answer-Email-\(appearance)")
            XCTAssertEqual(email.value as? String, "sam@example.com")
            XCTAssertEqual((password.value as? String)?.count, "example-password".count, "It stays typed")
        }
    }
    
    /// The picture shows whether a word breaks. Run it on an iPhone SE.
    func testSigningUpWithoutAnAnswerAtTheLargestTextSize() {
        let app = signUp(["WITLY_SIGN_UP": "offline"], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        checkNoAnswer(app, above: app.textFields["witlyEmailField"].firstMatch, picture: "No-Answer-Email-Largest-Text")
    }
    
    func testANumberAndACodeWithoutAnAnswer() {
        sendNumberAndCode(textSize: "UICTContentSizeCategoryL", picture: "No-Answer")
    }
    
    /// Run it on an iPhone SE.
    func testANumberAndACodeWithoutAnAnswerAtTheLargestTextSize() {
        sendNumberAndCode(textSize: "UICTContentSizeCategoryAccessibilityXXXL", picture: "No-Answer-Largest-Text")
    }
    
    /// The keyboard is open when they are sent, as long as there is room for the button above it.
    private func sendNumberAndCode(textSize: String, picture: String) {
        for (page, field, typed) in [("phone", "witlyPhoneField", "5550100"), ("code", "witlyCodeField", "123456")] {
            let app = open("signIn", ["WITLY_SIGN_UP": "offline", "WITLY_SIGN_IN": page], textSize: textSize)
            let field = app.textFields[field].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 20))
            field.tap()
            field.typeText(typed)
            let submit = app.buttons["Continue"].firstMatch
            Thread.sleep(forTimeInterval: 1) // The page moves with the keyboard.
            scroll(app, to: submit)
            submit.tap()
            checkNoAnswer(app, above: field, picture: "\(picture)-\(page)")
            XCTAssertEqual(field.value as? String, typed)
        }
    }
    
    private func checkNoAnswer(_ app: XCUIApplication, above field: XCUIElement, picture: String) {
        let message = app.staticTexts["witlyAuthErrorMessage"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.label, "Witly can’t connect right now. Check your internet connection and try again.")
        Thread.sleep(forTimeInterval: 2) // It is scrolled into view, also once the keyboard is gone.
        attach(app, picture)
        XCTAssertLessThanOrEqual(message.frame.maxY, field.frame.minY + 0.5)
        XCTAssertGreaterThan(message.frame.height, 30, "It is cut to one line")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "It would be over the largest text")
        // That it exists says nothing about it: so does a text below the edge.
        XCTAssertGreaterThanOrEqual(message.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "All of it can be read: \(message.frame)")
        XCTAssertLessThanOrEqual(message.frame.maxY, app.windows.firstMatch.frame.maxY + 0.5, "All of it can be read: \(message.frame)")
    }
    
    /// The app is opened again after it was closed during the set-up.
    func testTheSetupGoesOn() {
        let app = open("setupGoesOn", ["WITLY_SETUP": "long"])
        XCTAssertTrue(app.staticTexts["Setting up your Witly…"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Get started"].firstMatch.isHittable)
        attach(app, "Setup-Goes-On", isCoral: true)
        
        let logOut = app.buttons["Log out"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 20))
        XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
        logOut.tap()
        XCTAssertTrue(app.buttons["Get started"].firstMatch.waitForExistence(timeout: 5), "Log out leads to the start page")
    }
    
    /// Who left the set-up isn't pulled back into it, and can sign in to another account.
    func testLogOutEndsAPausedSetup() {
        let app = open("setupGoesOn", ["WITLY_SERVER": "away", "WITLY_SETUP": "long"])
        XCTAssertTrue(app.staticTexts["Setup is paused"].firstMatch.waitForExistence(timeout: 40))
        XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
        app.buttons["Log out"].firstMatch.tap()
        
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
        let refusal = app.staticTexts["We couldn’t create an account with this email. If you’ve used Witly before, sign in instead."].firstMatch
        XCTAssertTrue(refusal.exists)
        if textSize == "UICTContentSizeCategoryL" {
            XCTAssertGreaterThan(refusal.frame.height, 30, "It is cut to one line")
        }
        XCTAssertEqual(app.buttons["witlySubmitEmailPasswordButton"].firstMatch.label, "Create account", "It doesn't switch by itself")
        for _ in 0..<8 where !signIn.isHittable {
            app.swipeDown()
        }
        attach(app, picture)
        signIn.tap()
        
        waitForSignIn(app)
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
    
    /// The form looks the same for signing up and for signing in, except for its button.
    private func waitForSignIn(_ app: XCUIApplication) {
        let submit = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "witlySubmitEmailPasswordButton", "Sign in")).firstMatch
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
    }
    
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<8 where !app.shows(allOf: element) {
            if app.keyboards.firstMatch.exists {
                dragAboveTheKeyboard(app)
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(app.shows(allOf: element))
    }
    
    /// Drags the page up beside its fields, which also puts the keyboard away. On an iPhone SE `swipeUp()` starts on the keys and moves nothing.
    private func dragAboveTheKeyboard(_ app: XCUIApplication) {
        // The row above the keys isn't a part of the keyboard for a test.
        let row = app.otherElements["SystemInputAssistantView"].firstMatch
        let keys = app.keyboards.firstMatch.frame.minY
        let top = row.exists && row.frame.height > 0 ? min(row.frame.minY, keys) : keys
        let bar = app.navigationBars.firstMatch.frame.maxY
        let edge = app.windows.firstMatch.frame.maxX - 10
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(.init(dx: edge, dy: top - 20))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(.init(dx: edge, dy: bar + 20)), withVelocity: .default, thenHoldForDuration: 0.1)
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
            XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
            XCTAssertFalse(app.buttons["Log out"].exists, "Only once the two minutes are over")
            attach(app, "Setup-Paused-\(appearance)", isCoral: true)
        }
    }
    
    func testTheSetupIsPausedAtTheLargestTextSize() {
        let app = open("setup", ["WITLY_SERVER": "away"], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let title = app.staticTexts["Setup is paused"].firstMatch
        let message = app.staticTexts["Witly can’t connect right now. Nothing is lost, and setup carries on by itself once it can."].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        attach(app, "Setup-Paused-Largest-Text", isCoral: true)
        let bottom = app.windows.firstMatch.frame.maxY
        for _ in 0..<5 where message.frame.maxY > bottom + 0.5 {
            app.swipeUp()
        }
        XCTAssertLessThanOrEqual(message.frame.maxY, bottom + 0.5)
        attach(app, "Setup-Paused-Largest-Text-End", isCoral: true)
    }
    
    func testWhatsAppReady() {
        inBothAppearances { appearance in
            let app = open("connect")
            let heading = app.staticTexts["How connecting WhatsApp works"].firstMatch
            let step = app.staticTexts["1. Type in your WhatsApp number"].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 20))
            XCTAssertEqual(heading.frame.minX, step.frame.minX, accuracy: 1)
            XCTAssertLessThan(step.frame.minY - heading.frame.maxY, 12)
            XCTAssertTrue(app.staticTexts["WhatsApp is ready"].exists)
            XCTAssertTrue(app.staticTexts["Here’s what you’ll do next."].exists)
            XCTAssertFalse(app.staticTexts["Getting WhatsApp ready…"].exists)
            XCTAssertTrue(app.staticTexts["2. Tap the alert from WhatsApp"].exists)
            XCTAssertTrue(app.staticTexts["3. Enter the code we give you"].exists)
            XCTAssertTrue(app.buttons["Continue"].firstMatch.isHittable)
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
        inBothAppearances { appearance in
            var app = open("connect", ["WITLY_CONNECT": "whatsAppCode"])
            let code = app.buttons["witlyCopyWhatsAppPairingCode"].firstMatch
            XCTAssertTrue(code.waitForExistence(timeout: 20))
            XCTAssertEqual(code.value as? String, "ABCD-EFGH")
            XCTAssertTrue(app.staticTexts["1. Tap the alert"].exists)
            XCTAssertTrue(app.staticTexts["2. Enter this code"].exists)
            XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "Waiting for your phone…")).count, 1)
            let help = app.staticTexts["No alert? In WhatsApp, go to Linked devices, Link device, then “Link with phone number instead”."].firstMatch
            XCTAssertTrue(help.exists)
            XCTAssertLessThanOrEqual(help.frame.maxY, app.buttons["Copy code"].firstMatch.frame.minY + 0.5, "The button covers the help")
            XCTAssertTrue(app.buttons["Start over"].firstMatch.isHittable)
            attach(app, "WhatsApp-Code-\(appearance)")
            
            app = open("connect", ["WITLY_CONNECT": "whatsAppServerAway"])
            let error = app.staticTexts["witlyWhatsAppErrorMessage"].firstMatch
            XCTAssertTrue(error.waitForExistence(timeout: 20))
            XCTAssertEqual(error.label, "Witly couldn’t finish the login. Check your internet connection and try again in a moment.")
            XCTAssertTrue(app.staticTexts["That didn’t work"].exists)
            XCTAssertFalse(app.staticTexts["2. Enter this code"].exists)
            XCTAssertFalse(app.staticTexts["Waiting for your phone…"].exists)
            XCTAssertFalse(app.staticTexts["Check your phone for a WhatsApp alert"].exists)
            XCTAssertFalse(app.buttons["witlyCopyWhatsAppPairingCode"].exists)
            XCTAssertFalse(app.buttons["Copy code"].exists)
            XCTAssertTrue(app.buttons["Start over"].firstMatch.isHittable)
            attach(app, "WhatsApp-Error-\(appearance)")
        }
    }
    
    func testInstagramWaitsForTheApproval() {
        inBothAppearances { appearance in
            let app = open("connect", ["WITLY_CONNECT": "instagramWaiting"])
            XCTAssertTrue(app.staticTexts["Waiting for you…"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.buttons["Start over"].firstMatch.isHittable)
            attach(app, "Instagram-Waiting-\(appearance)")
        }
    }
    
    /// The code and the button below it do the same, and the button says so for two seconds.
    func testCopyingWhatsAppsCode() {
        let app = open("connect", ["WITLY_CONNECT": "whatsAppCode"])
        let code = app.buttons["witlyCopyWhatsAppPairingCode"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 20))
        for button in [app.buttons["Copy code"].firstMatch, code] {
            button.tap()
            XCTAssertTrue(app.buttons["Copied"].firstMatch.waitForExistence(timeout: 2))
            XCTAssertTrue(app.buttons["Copy code"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    func testChooseAnApp() {
        inBothAppearances { appearance in
            let app = open("connect", ["WITLY_CONNECT": "choose"])
            XCTAssertTrue(app.staticTexts["Connect your first app"].firstMatch.waitForExistence(timeout: 20))
            var last: CGFloat = 0
            for (identifier, label) in [("witlyConnectWhatsAppRow", "Connect WhatsApp"), ("witlyConnectInstagramRow", "Connect Instagram"),
                                        ("witlyConnectSlackRow", "Connect Slack")] {
                let row = app.buttons[identifier].firstMatch
                XCTAssertTrue(row.isHittable, identifier)
                XCTAssertEqual(row.label, label)
                XCTAssertGreaterThan(row.frame.minY, last)
                last = row.frame.minY
            }
            XCTAssertTrue(app.buttons["Skip for now"].firstMatch.isHittable)
            attach(app, "Choose-\(appearance)")
        }
    }
    
    /// Neither the arrow nor a swipe leads to the form that made the account. There it couldn't be made again.
    func testBackFromAnAppLeadsToTheChoice() {
        let app = open("firstApp")
        let choice = app.staticTexts["Connect your first app"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 20))
        let apps = [(row: "witlyConnectWhatsAppRow", name: "WhatsApp", page: app.staticTexts["Getting WhatsApp ready…"].firstMatch),
                    (row: "witlyConnectInstagramRow", name: "Instagram", page: app.staticTexts["Getting Instagram ready…"].firstMatch),
                    (row: "witlyConnectSlackRow", name: "Slack", page: app.staticTexts["Getting Slack ready…"].firstMatch)]
        for (row, name, page) in apps {
            let ways: [(name: String, move: () -> Void)] = [("arrow", { app.navigationBars.buttons.firstMatch.tap() }),
                                                            ("swipe", { self.swipeBack(in: app) })]
            for way in ways {
                app.buttons[row].firstMatch.tap()
                XCTAssertTrue(page.waitForExistence(timeout: 5), "\(name), \(way.name)")
                XCTAssertFalse(app.staticTexts["WhatsApp is ready"].exists)
                // It slides in.
                Thread.sleep(forTimeInterval: 1)
                way.move()
                XCTAssertTrue(page.waitForNonExistence(timeout: 5), "\(name), \(way.name)")
                XCTAssertTrue(choice.isHittable, "\(name), \(way.name)")
                attach(app, "Back-From-\(name)-\(way.name)")
            }
        }
        
        XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists, "The choice has no arrow")
        swipeBack(in: app)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(choice.isHittable)
        XCTAssertFalse(app.buttons["Get started"].exists, "The page below the choice")
    }
    
    /// The arrow would lead to the choice, to connect the same app again.
    func testTheFirstAppIsConnected() {
        let app = open("connect", ["WITLY_CONNECT": "connectedFirst"])
        let title = app.staticTexts["WhatsApp is connected!"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
        swipeBack(in: app)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(title.isHittable)
    }
    
    /// From page to page, with the arrow back and without. The titles say where the marks are, which VoiceOver doesn't get. Run it on the largest
    /// iPhone too, where the pages have more space above and below.
    func testTheMarkAndTheLowestButtonKeepTheirHeight() {
        let pages: [HighPage] = [
            .init(screen: "signIn", settings: ["WITLY_SIGN_IN": "email"], title: "Email & password", lowest: "Use a code instead"),
            .init(screen: "signIn", settings: ["WITLY_SIGN_IN": "phone"], title: "Your phone number", lowest: "Continue"),
            .init(screen: "signIn", settings: ["WITLY_SIGN_IN": "code"], title: "Enter your code", lowest: "Resend code"),
            .init(screen: "signIn", title: "Create your account"), // Its cards scroll, and may be higher than the screen.
            .init(screen: "firstApp", title: "Connect your first app", lowest: "Skip for now"),
            .init(screen: "connect", title: "WhatsApp is ready", lowest: "Continue"),
            .init(screen: "connect", settings: ["WITLY_CONNECT": "whatsAppNumber"], title: "What’s your WhatsApp number?", lowest: "Send me a code"),
            .init(screen: "notificationsQuestion", title: "Allow notifications and never miss a message", lowest: "Not now"),
            .init(screen: "settingUp", settings: ["WITLY_SETUP": "failed"], title: "Setup didn’t finish", lowest: "Log out"),
            .init(screen: "settingUp", settings: ["WITLY_SETUP": "long"], lowest: "Log out"),
            .init(screen: "settingUp", settings: ["WITLY_SETUP": "paused"], lowest: "Log out"),
            .init(screen: "welcome", lowest: "Already have an account? Sign in"),
            .init(screen: "connect", settings: ["WITLY_CONNECT": "connected"], lowest: "Take me to my chats"),
            .init(screen: "connect", settings: ["WITLY_CONNECT": "connectedFirst"], lowest: "Take me to my chats")
        ]
        var top: CGFloat?
        var bottom: CGFloat?
        for page in pages {
            let app = open(page.screen, page.settings)
            let name = ([page.screen] + page.settings.values).joined(separator: "-")
            let first = page.lowest.map { app.buttons[$0].firstMatch } ?? app.staticTexts[page.title ?? ""].firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 20), name)
            // It may slide in.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Height-\(name)", isCoral: page.title == nil)
            if let title = page.title {
                let y = app.staticTexts[title].firstMatch.frame.minY
                XCTAssertEqual(y, top ?? y, accuracy: 1, "The title of \(name)")
                top = top ?? y
            }
            if page.lowest != nil {
                let y = first.frame.maxY
                XCTAssertEqual(y, bottom ?? y, accuracy: 1, "The lowest button of \(name)")
                bottom = bottom ?? y
            }
        }
        
        // An app's page with the arrow, on top of the choice without one.
        let app = open("firstApp")
        let row = app.buttons["witlyConnectWhatsAppRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let title = app.staticTexts["Getting WhatsApp ready…"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(title.frame.minY, top ?? 0, accuracy: 1)
    }
    
    func testWhatsAppsNumber() {
        inBothAppearances { appearance in
            let app = open("connect", ["WITLY_CONNECT": "whatsAppNumber"])
            let field = app.textFields["witlyWhatsAppPhoneNumberField"].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 20))
            let country = app.buttons["Country code"].firstMatch
            XCTAssertTrue(country.isHittable)
            XCTAssertEqual(country.frame.midY, field.frame.midY, accuracy: 2, "Both stand on one line")
            XCTAssertLessThan(country.frame.maxX, field.frame.minX)
            XCTAssertTrue(app.buttons["Send me a code"].firstMatch.isHittable)
            attach(app, "WhatsApp-Number-\(appearance)")
        }
    }
    
    func testInstagramsAndSlacksForms() {
        inBothAppearances { appearance in
            for (page, button) in [("instagramLogin", "witlyInstagramLoginButton"), ("instagramCode", "witlyInstagramVerifyButton"),
                                   ("slackEmail", "witlySlackEmailButton"), ("slackWorkspace", "witlySlackWorkspaceOption")] {
                let app = open("connect", ["WITLY_CONNECT": page])
                let button = app.buttons[button].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 20), page)
                XCTAssertTrue(button.isHittable, page)
                attach(app, "\(page)-\(appearance)")
            }
        }
    }
    
    /// The arrow back is dark on coral, also in dark.
    func testConnected() throws {
        try inBothAppearances { appearance in
            let app = open("connect", ["WITLY_CONNECT": "connected"])
            XCTAssertTrue(app.staticTexts["WhatsApp is connected!"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.buttons["Take me to my chats"].firstMatch.isHittable)
            let arrow = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(arrow.waitForExistence(timeout: 5))
            // It slides in.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Connected-\(appearance)", isCoral: true)
            
            let inArrow = try greys(in: arrow.frame, of: app.screenshot(), width: app.frame.width)
            XCTAssertLessThan(inArrow.lowerBound, 55, "The arrow in \(appearance)")
        }
    }
    
    /// Everything can be reached by scrolling, down to the last button.
    func testConnectingAtTheLargestTextSize() {
        for (page, last) in [("whatsAppCode", "Start over"), ("whatsAppNumber", "Send me a code"), ("instagramLogin", "Skip for now")] {
            let app = open("connect", ["WITLY_CONNECT": page], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
            let button = app.buttons[last].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20), page)
            attach(app, "\(page)-Largest-Text")
            let bottom = app.windows.firstMatch.frame.maxY
            for _ in 0..<10 where button.frame.maxY > bottom {
                app.swipeUp()
            }
            XCTAssertLessThanOrEqual(button.frame.maxY, bottom + 0.5, page)
            XCTAssertTrue(button.isHittable, page)
            attach(app, "\(page)-Largest-Text-End")
        }
    }
    
    // MARK: - Private
    
    private func inBothAppearances(_ check: (String) throws -> Void) rethrows {
        for name in ["Light", "Dark"] {
            isDark = name == "Dark"
            try check(name)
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
    
    /// The greys around the clock. It is in the middle on an iPhone without a notch. On the others it is at the left, and the middle stays out:
    /// what is there is always black.
    private func clock(in app: XCUIApplication, _ name: String) throws -> ClosedRange<UInt8> {
        // The page may still be sliding in or out.
        Thread.sleep(forTimeInterval: 1)
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let screen = app.frame
        let hasNotch = screen.height / screen.width > 2
        return try greys(in: CGRect(x: 0, y: 0, width: hasNotch ? screen.width * 0.3 : screen.width, height: hasNotch ? 44 : 20),
                         of: screenshot, width: screen.width)
    }
    
    /// From the darkest grey in a part of the screen to the lightest, of 0 to 255.
    /// - Parameter width: of the screen, in points.
    private func greys(in frame: CGRect, of screenshot: XCUIScreenshot, width: CGFloat) throws -> ClosedRange<UInt8> {
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let scale = CGFloat(image.width) / width
        let part = try XCTUnwrap(image.cropping(to: frame.applying(.init(scaleX: scale, y: scale))))
        let context = try XCTUnwrap(CGContext(data: nil, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        let all = UnsafeBufferPointer(start: data, count: part.width * part.height)
        return try XCTUnwrap(all.min())...XCTUnwrap(all.max())
    }
    
    private func swipeBack(in app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.6))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.6)))
    }
    
    private func open(_ screen: String, _ settings: [String: String] = [:], textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": isDark ? "1" : "0"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// A picture in the wrong appearance fails the test. The coral pages are the same in both, and not dark.
    private func attach(_ app: XCUIApplication, _ name: String, isCoral: Bool = false) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let shouldBeDark = isDark && !isCoral
        XCTAssertEqual(isDarkAtTheEdge(of: screenshot), shouldBeDark, "\(name) isn't \(shouldBeDark ? "dark" : "light")")
    }
}
