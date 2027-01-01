//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Log out on the page Account in You. Run it on an iPhone.
@MainActor
final class WitlyLogOutUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    /// The look for unsent messages takes 8 seconds there.
    func testADoubleTapShowsThatItLooksAndAsksOnce() {
        let app = launch("logOut")
        let account = app.buttons["witly-board-account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 20))
        account.tap()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 10))
        XCTAssertTrue(logOut.isEnabled)
        let height = logOut.frame.height
        attach(app, "Before")
        
        logOut.doubleTap()
        
        XCTAssertTrue(logOut.wait(for: \.isEnabled, toEqual: false, timeout: 3))
        XCTAssertEqual(logOut.value as? String, "Loading…")
        XCTAssertEqual(logOut.frame.height, height, accuracy: 1, "The row keeps its height")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        attach(app, "Looking")
        
        let question = app.alerts["Log out of Witly?"].firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers(timeout: 20))
        attach(app, "Question")
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(logOut.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertNotEqual(logOut.value as? String, "Loading…")
        
        // A second check would ask within 8 seconds.
        XCTAssertFalse(question.waitForExistence(timeout: 10))
        attach(app, "After-Cancel")
    }
    
    func testWithoutARecoveryCodeTheWarningOffersOne() {
        for isDark in [false, true] {
            let appearance = isDark ? "dark" : "light"
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "noCode"])
            let warning = openWarning(in: app)
            XCTAssertTrue(warning.buttons["Log out"].exists)
            XCTAssertTrue(warning.buttons["Cancel"].exists)
            XCTAssertFalse(warning.buttons["Settings"].exists)
            attach(app, "Warning-no-code-\(appearance)")
            
            warning.buttons["Get a recovery code"].firstMatch.tap()
            let title = app.staticTexts["Save your recovery code"].firstMatch
            // The page once stayed empty but for its title in the bar. The picture is there then too.
            let isThere = title.waitForExistence(timeout: 10)
            attach(app, "Save-your-recovery-code-\(appearance)")
            XCTAssertTrue(isThere, "The page is empty")
            XCTAssertTrue(app.buttons["Get my code"].firstMatch.exists)
            XCTAssertTrue(app.switches["Back up my chats"].firstMatch.exists)
            checkBackLeadsToAccount(from: title, in: app)
        }
    }
    
    /// Without a backup there is no code to get, so the button doesn't promise one.
    func testWithoutABackupTheWarningSaysSettings() {
        let app = launch("logOut", settings: ["WITLY_LOG_OUT": "noBackup"])
        let warning = openWarning(in: app)
        XCTAssertFalse(warning.buttons["Get a recovery code"].exists)
        attach(app, "Warning-no-backup")
        
        warning.buttons["Settings"].firstMatch.tap()
        let backup = app.switches["Back up my chats"].firstMatch
        let isThere = backup.waitForExistence(timeout: 10)
        attach(app, "No-backup")
        XCTAssertTrue(isThere, "The page is empty")
        XCTAssertFalse(app.buttons["Get my code"].firstMatch.exists)
        checkBackLeadsToAccount(from: backup, in: app)
    }
    
    /// The app was opened without a connection, so it can't know about the recovery, and the newest message isn't backed up.
    func testOpenedWithoutAConnectionItSaysThatTheBackupIsNotFinished() {
        for isDark in [false, true] {
            let appearance = isDark ? "dark" : "light"
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "openedOffline"])
            tapLogOut(in: app)
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertFalse(app.alerts.firstMatch.exists)
            XCTAssertFalse(app.buttons["Check my recovery code"].firstMatch.exists, "It would call the right code incorrect")
            XCTAssertFalse(app.buttons["Get a new code"].firstMatch.exists, "It would open a page that only says that an error occurred")
            checkOfflineIsInLineWithTheX(in: app)
            attach(app, "Opened-offline-question-\(appearance)")
            
            app.buttons[A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout].firstMatch.tap()
            let title = app.staticTexts["Your backup isn’t finished"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["Log out anyway"].firstMatch.exists)
            checkOfflineIsInLineWithTheX(in: app)
            attach(app, "Opened-offline-not-finished-\(appearance)")
            
            app.buttons["Stay signed in"].firstMatch.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    /// The page is up to its edge below the sign "Offline", and not half behind it. At the largest text the app once hung as soon as the iPhone
    /// was turned. The sizes between are in `WitlyConnectionNoticeTests.comesToRest`.
    func testOfflineStandsInLineWithTheXAtTheLargestTextAndOnItsSide() {
        for size in ["L", "AccessibilityXXXL"] {
            let app = launch("logOut", settings: ["WITLY_LOG_OUT": "openedOffline"], textSize: size)
            attach(app, "Offline-\(size)-before")
            tapLogOut(in: app)
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForExistence(timeout: 20))
            checkOfflineIsInLineWithTheX(in: app)
            attach(app, "Offline-\(size)-upright")
            
            turn(app, to: .landscapeLeft)
            checkOfflineIsInLineWithTheX(in: app)
            attach(app, "Offline-\(size)-on-its-side")
            
            turn(app, to: .portrait)
            checkOfflineIsInLineWithTheX(in: app)
            turn(app, to: .landscapeRight)
            checkOfflineIsInLineWithTheX(in: app)
            turn(app, to: .portrait)
            let sign = checkOfflineIsInLineWithTheX(in: app)
            // It takes nothing from the page: pulled down from there, the page closes.
            let start = sign.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            // At the accessibility sizes iOS shows its large picture after a rest of 0.1, and the page stays.
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: app.frame.height * 0.7)))
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForNonExistence(timeout: 5))
            attach(app, "Offline-\(size)-after")
        }
    }
    
    /// The page comes from the right, with its name where Element has the message.
    func testOfflineStandsBelowTheTitleOfAccount() {
        for size in ["L", "AccessibilityXXXL"] {
            let app = launch("logOut", settings: ["WITLY_LOG_OUT": "openedOffline"], textSize: size)
            openAccount(in: app)
            attach(app, "Account-Offline-\(size)")
            let sign = app.descendants(matching: .any)["witly-connection-notice"].firstMatch
            XCTAssertTrue(sign.exists)
            XCTAssertGreaterThan(sign.frame.minY, app.navigationBars["Account"].firstMatch.frame.maxY - 0.5, "It lies on the title")
            let profile = app.buttons["witly-board-profile"].firstMatch
            XCTAssertEqual(profile.frame.minY - sign.frame.maxY, 12, accuracy: 3)
        }
    }
    
    // MARK: - Helpers
    
    private func turn(_ app: XCUIApplication, to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        let isTurned = expectation(for: NSPredicate { _, _ in (app.frame.width > app.frame.height) == orientation.isLandscape }, evaluatedWith: nil)
        wait(for: [isTurned], timeout: 10)
    }
    
    /// The X is inside the page, and the sign isn't higher, so the sign is too.
    @discardableResult
    private func checkOfflineIsInLineWithTheX(in app: XCUIApplication) -> XCUIElement {
        let sign = app.descendants(matching: .any)["witly-connection-notice"].firstMatch
        XCTAssertTrue(sign.waitForExistence(timeout: 10))
        let close = app.navigationBars.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        // It looks for its place five times a second, and then moves there.
        let isThere = expectation(for: NSPredicate { _, _ in abs(sign.frame.midY - close.frame.midY) < 2 }, evaluatedWith: nil)
        let result = XCTWaiter.wait(for: [isThere], timeout: 5)
        if result != .completed {
            attach(app, "Offline-in-the-wrong-place")
        }
        XCTAssertEqual(result, .completed, "Offline is at \(sign.frame), the X at \(close.frame)")
        XCTAssertEqual(sign.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertFalse(sign.frame.intersects(close.frame))
        for title in ["Do you have your recovery code?", "Your backup isn’t finished"] {
            let title = app.staticTexts[title].firstMatch
            XCTAssertFalse(title.exists && title.frame.insetBy(dx: 0, dy: 1).intersects(sign.frame), "It lies on the title of the page")
        }
        XCTAssertLessThanOrEqual(sign.frame.height, 50.5, "As high as its words need it in the bar")
        return sign
    }
    
    /// The question of Log out on the page Account, with something to do before it.
    private func openWarning(in app: XCUIApplication) -> XCUIElement {
        tapLogOut(in: app)
        let warning = app.alerts.firstMatch
        XCTAssertTrue(warning.waitUntilItTakesAnswers(timeout: 20))
        return warning
    }
    
    private func tapLogOut(in app: XCUIApplication) {
        openAccount(in: app)
        let logOut = app.buttons["witly-account-logout"].firstMatch
        bringIntoTheMiddle(logOut, of: app)
        logOut.tap()
    }
    
    private func openAccount(in app: XCUIApplication) {
        let account = app.buttons["witly-board-account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 20))
        if account.frame.midY > app.frame.midY {
            // Away from the bar at the bottom.
            app.swipeUp()
        }
        account.tap()
        XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.waitForExistence(timeout: 10))
        // With "Offline" the page moves down for it, and takes no tap for a moment.
        Thread.sleep(forTimeInterval: 2)
    }
    
    /// At the largest text it is further down, and a whole swipe can take it under the bar at the top.
    private func bringIntoTheMiddle(_ element: XCUIElement, of app: XCUIApplication) {
        for _ in 0..<12 {
            let way = element.frame.midY - app.frame.midY
            // From a quarter of the screen to three quarters. Both bars are outside of that.
            guard abs(way) > app.frame.height / 4 else { break }
            let before = element.frame.midY
            let step = min(max(way, -app.frame.height / 4), app.frame.height / 4)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: step / 2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -step)), withVelocity: 200, thenHoldForDuration: 0.2)
            // At the end of the page.
            if abs(element.frame.midY - before) < 1 { break }
        }
        XCTAssertTrue(element.isHittable)
    }
    
    /// - Parameter element: something on the page Recovery code.
    private func checkBackLeadsToAccount(from element: XCUIElement, in app: XCUIApplication) {
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.waitForExistence(timeout: 5), "Back leads to the page Account")
        XCTAssertTrue(element.waitForNonExistence(timeout: 5))
    }
    
    private func launch(_ screen: String, isDark: Bool = false, settings: [String: String] = [:], textSize: String = "L") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": isDark ? "1" : "0"].merging(settings) { $1 }
        for name in ["LOOK", "BAR", "BOARD"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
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
