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
    
    /// The clock and the arrow back are dark on coral, also in dark.
    func testSettingUp() throws {
        try inBothAppearances { appearance in
            let app = open("settingUp")
            XCTAssertTrue(app.staticTexts["Setting up your Witly…"].firstMatch.waitForExistence(timeout: 20))
            let bar = app.navigationBars.firstMatch
            let arrow = bar.buttons.firstMatch
            XCTAssertTrue(arrow.waitForExistence(timeout: 5))
            // It slides in.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Setting-Up-\(appearance)", isCoral: true)
            
            let screenshot = app.screenshot()
            let width = app.frame.width
            let clock = CGRect(x: 0, y: 0, width: width / 2, height: bar.frame.minY)
            XCTAssertLessThan(try darkest(in: clock, of: screenshot, width: width), 55, "The clock in \(appearance)")
            XCTAssertLessThan(try darkest(in: arrow.frame, of: screenshot, width: width), 55, "The arrow in \(appearance)")
        }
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
    
    /// The darkest grey in a part of the screen, from 0 to 255.
    /// - Parameter width: of the screen, in points.
    private func darkest(in frame: CGRect, of screenshot: XCUIScreenshot, width: CGFloat) throws -> UInt8 {
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let scale = CGFloat(image.width) / width
        let part = try XCTUnwrap(image.cropping(to: frame.applying(.init(scaleX: scale, y: scale))))
        let context = try XCTUnwrap(CGContext(data: nil, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        let greys = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return try XCTUnwrap(UnsafeBufferPointer(start: greys, count: part.width * part.height).min())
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
