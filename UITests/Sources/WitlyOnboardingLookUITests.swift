//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The first pages of the app, with a picture of each in light and in dark. Run it on the smallest iPhone too.
@MainActor
final class WitlyOnboardingLookUITests: XCTestCase {
    /// What `inBothAppearances` asked for.
    private var isDark: Bool?
    
    override func tearDown() async throws {
        XCUIDevice.shared.appearance = .light
    }
    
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
    
    // MARK: - Private
    
    private func inBothAppearances(_ check: (String) -> Void) {
        for (name, appearance) in [("Light", XCUIDevice.Appearance.light), ("Dark", .dark)] {
            XCUIDevice.shared.appearance = appearance
            isDark = appearance == .dark
            check(name)
        }
        isDark = nil
    }
    
    /// A new simulator can take a while to change, and the app then still shows the other one.
    private func waitForAppearance(isDark: Bool) {
        let end = Date.now.addingTimeInterval(15)
        while isDarkAtTheEdge() != isDark {
            guard Date.now < end else { return XCTFail("The app isn't \(isDark ? "dark" : "light").") }
            XCUIDevice.shared.appearance = isDark ? .dark : .light
            RunLoop.current.run(until: .now.addingTimeInterval(0.5))
        }
    }
    
    /// Of the background at the left edge halfway down, where none of these pages has anything else. Nil if it can't be read.
    private func isDarkAtTheEdge() -> Bool? {
        guard let image = XCUIScreen.main.screenshot().image.cgImage,
              let edge = image.cropping(to: CGRect(x: 0, y: image.height / 2, width: 4, height: 4)),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.draw(edge, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return context.data.map { $0.load(as: UInt8.self) < 128 }
    }
    
    private func open(_ screen: String, _ settings: [String: String] = [:], textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// In both appearances, only once the app has the one that the picture is for.
    private func attach(_ app: XCUIApplication, _ name: String) {
        if let isDark {
            waitForAppearance(isDark: isDark)
        }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
