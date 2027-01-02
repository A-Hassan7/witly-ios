//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Connected apps, on made-up data: nothing reaches a server.
@MainActor
class WitlyConnectedAppsUITests: XCTestCase {
    /// Today's pages, then those of the redesign.
    func testAStoppedAppIsRemovedAndItsPageCloses() {
        for isRedesign in [false, true] {
            let app = launch("appsRemove", isRedesign: isRedesign)
            openInstagram(in: app)
            let remove = app.buttons["witlyPlatformRemove.Instagram"].firstMatch
            XCTAssertTrue(remove.waitForExistence(timeout: 10))
            remove.tap()
            
            let question = app.alerts["Remove Instagram?"].firstMatch
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            attach(app, "Remove-Question-\(isRedesign ? "New" : "Today")")
            question.buttons["Cancel"].firstMatch.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 5))
            XCTAssertTrue(remove.exists, "Cancel removes nothing.")
            
            remove.tap()
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            question.buttons["Remove Instagram"].firstMatch.tap()
            
            XCTAssertTrue(remove.waitForNonExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["WhatsApp"].firstMatch.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Removed-\(isRedesign ? "New" : "Today")")
            XCTAssertFalse(app.staticTexts["Couldn’t remove Instagram"].exists)
        }
    }
    
    /// Under the button and in the question, in both looks: all chats of this app are deleted, and it is named. Also on a phone on its side and
    /// with the largest text, where an alert scrolls.
    func testWhatRemovingDeletesIsSaid() {
        // It starts the app for each look, size and colour.
        executionTimeAllowance = 600
        defer { XCUIDevice.shared.orientation = .portrait }
        let foot = "Deletes its chats from Witly. Your Slack account and your chats there stay as they are."
        let message = "All your Slack chats and their messages are deleted from Witly, on all your devices. "
            + "Your Slack account, your chats there and your other apps stay as they are. "
            + "If you connect Slack again, its chats come back as new ones, and older messages may be missing."
        for (screen, isRedesign) in [("oneAppStoppedToday", false), ("oneAppStopped", true)] {
            for size in ["L", "AccessibilityXXXL"] {
                for isDark in [false, true] {
                    XCUIDevice.shared.orientation = .portrait
                    let app = launch(screen, isRedesign: isRedesign, size: size, isDark: isDark)
                    let name = "Remove-\(isRedesign ? "New" : "Today")-\(size)-\(isDark ? "Dark" : "Light")"
                    let remove = app.buttons["witlyPlatformRemove.Slack"].firstMatch
                    let footText = app.staticTexts.matching(NSPredicate(format: "label == %@", foot)).firstMatch
                    XCTAssertTrue(app.staticTexts["Slack"].firstMatch.waitForExistence(timeout: 20), name)
                    for _ in 0..<10 where !(app.shows(allOf: remove) && footText.exists) {
                        app.swipeUp(velocity: .slow)
                    }
                    XCTAssertTrue(footText.exists, name)
                    attach(app, "\(name)-Button")
                    remove.tap()
                    
                    let question = app.alerts["Remove Slack?"].firstMatch
                    XCTAssertTrue(question.waitForExistence(timeout: 5), name)
                    XCTAssertTrue(question.staticTexts.matching(NSPredicate(format: "label == %@", message)).firstMatch.exists, name)
                    for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
                        XCUIDevice.shared.orientation = orientation
                        // Until the alert stands.
                        Thread.sleep(forTimeInterval: 2)
                        attach(app, "\(name)-Question-\(orientation.isLandscape ? "Side" : "Upright")")
                        for title in ["Remove Slack", "Cancel"] {
                            let button = question.buttons[title].firstMatch
                            for _ in 0..<10 where !app.shows(allOf: button) {
                                question.swipeUp(velocity: .slow)
                            }
                            XCTAssertTrue(app.shows(allOf: button), "\(name): \(title)")
                        }
                    }
                    question.buttons["Cancel"].firstMatch.tap()
                    XCTAssertTrue(question.waitForNonExistence(timeout: 5), name)
                }
            }
        }
    }
    
    /// The made-up server refuses it.
    func testAStoppedAppThatCouldNotBeRemovedKeepsReconnect() {
        for (screen, isRedesign) in [("oneAppStoppedToday", false), ("oneAppStopped", true)] {
            let app = launch(screen, isRedesign: isRedesign)
            let remove = app.buttons["witlyPlatformRemove.Slack"].firstMatch
            XCTAssertTrue(remove.waitForExistence(timeout: 20))
            remove.tap()
            let question = app.alerts["Remove Slack?"].firstMatch
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            question.buttons["Remove Slack"].firstMatch.tap()
            
            XCTAssertTrue(app.staticTexts["Couldn’t remove Slack"].firstMatch.waitForExistence(timeout: 10))
            // Also after the page has asked the server how the app is.
            Thread.sleep(forTimeInterval: 2)
            attach(app, "\(screen)-Not-Removed")
            XCTAssertTrue(app.buttons[isRedesign ? "Reconnect" : "Reconnect Slack"].firstMatch.exists)
            XCTAssertTrue(remove.exists)
            if isRedesign {
                XCTAssertTrue(app.buttons["Report a problem"].firstMatch.exists)
            }
        }
    }
    
    /// The page always has a button for what can be done then.
    func testAfterAFailedRemovalThereIsAlwaysAWayOn() {
        for (screen, status, button) in [("appsRemoveOffline", "Couldn’t remove Instagram", "Try again"), ("appsRemoveSignedOut", "Not connected", "Connect")] {
            for isRedesign in [false, true] {
                let app = launch(screen, isRedesign: isRedesign)
                openInstagram(in: app)
                let remove = app.buttons["witlyPlatformRemove.Instagram"].firstMatch
                XCTAssertTrue(remove.waitForExistence(timeout: 10))
                // The account, as "Username, @madeupbakery" or on its own.
                let account = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'madeupbakery'")).firstMatch
                XCTAssertTrue(account.waitForExistence(timeout: 10), "\(screen), redesign: \(isRedesign)")
                remove.tap()
                let question = app.alerts["Remove Instagram?"].firstMatch
                XCTAssertTrue(question.waitUntilItTakesAnswers())
                question.buttons["Remove Instagram"].firstMatch.tap()
                
                XCTAssertTrue(app.staticTexts[status].firstMatch.waitForExistence(timeout: 10), "\(screen), redesign: \(isRedesign)")
                Thread.sleep(forTimeInterval: 2)
                attach(app, "\(screen)-\(isRedesign ? "New" : "Today")")
                // Nobody is logged in to an app that isn't connected, even if the made-up server still names the account.
                XCTAssertEqual(account.exists, status != "Not connected", "\(screen), redesign: \(isRedesign)")
                XCTAssertTrue(app.buttons[isRedesign ? button : "\(button) Instagram"].firstMatch.isHittable, "\(screen), redesign: \(isRedesign)")
            }
        }
    }
    
    // MARK: - Private
    
    private func openInstagram(in app: XCUIApplication) {
        let name = app.staticTexts["Instagram"].firstMatch
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Instagram'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        (name.exists ? name : row).tap()
    }
    
    private func launch(_ screen: String, isRedesign: Bool, size: String = "L", isDark: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_BOARD": isRedesign ? "1" : "0", "WITLY_DARK": isDark ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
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
