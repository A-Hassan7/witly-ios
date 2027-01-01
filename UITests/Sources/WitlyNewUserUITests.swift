//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What somebody without an app and with only one device sees, on made-up data. Each test takes its pictures in light and dark.
@MainActor
final class WitlyNewUserUITests: XCTestCase {
    private enum Appearance: String, CaseIterable {
        case light = "Light"
        case dark = "Dark"
    }
    
    private static let newChat = "To start a new chat, send the first message in the other app."
    
    func testThePagesAfterASignUp() {
        for appearance in Appearance.allCases {
            for screen in ["analyticsQuestion", "notificationsQuestion"] {
                let app = launch(screen, appearance)
                XCTAssertTrue(app.buttons["Not now"].firstMatch.waitForExistence(timeout: 20))
                attach(app, screen, appearance)
            }
        }
    }
    
    func testYouWithoutAnAppAndALock() {
        for appearance in Appearance.allCases {
            for (screen, apps, lock) in [("boardNoApps", "None yet", "Lock off"), ("boardReconnecting", "Reconnecting", "Lock on"), ("board", "3 connected", "Lock on")] {
                let app = launch(screen, appearance)
                XCTAssertTrue(tile("connectedApps", saying: apps, in: app).waitForExistence(timeout: 20), screen)
                XCTAssertTrue(tile("privacy", saying: lock, in: app).exists, screen)
                attach(app, screen, appearance)
            }
        }
    }
    
    func testChatsWithoutAnAppOffersToConnectOne() {
        for appearance in Appearance.allCases {
            let app = launch("inbox_no_apps", appearance)
            let connect = app.buttons["witly-inbox-connect_app"].firstMatch
            XCTAssertTrue(connect.waitForExistence(timeout: 20))
            XCTAssertEqual(connect.label, "Connect an app")
            XCTAssertTrue(connect.isHittable)
            XCTAssertGreaterThanOrEqual(connect.frame.height.rounded(), 44, "The area to tap")
            XCTAssertFalse(app.staticTexts[Self.newChat].exists)
            attach(app, "inbox_no_apps", appearance)
        }
        
        let app = launch("inbox", .light)
        let lastChat = scrollToTheLastChat(in: app)
        let newChat = app.staticTexts[Self.newChat].firstMatch
        XCTAssertTrue(newChat.waitForExistence(timeout: 20))
        XCTAssertGreaterThanOrEqual(newChat.frame.minY, lastChat.frame.maxY - 0.5, "It stands after the last chat")
        XCTAssertFalse(app.buttons["witly-inbox-connect_app"].exists)
    }
    
    /// The account is gone completely, and its chats are still there.
    func testAnAccountThatIsGoneStoppedOnBothPages() {
        for appearance in Appearance.allCases {
            var app = launch("boardSignedOut", appearance)
            XCTAssertTrue(tile("connectedApps", saying: "WhatsApp stopped", in: app).waitForExistence(timeout: 20))
            let reconnect = app.buttons["witly-board-needs"].firstMatch
            XCTAssertTrue(reconnect.exists)
            XCTAssertTrue(reconnect.label.contains("Reconnect WhatsApp"), reconnect.label)
            attach(app, "boardSignedOut", appearance)
            
            app = launch("inbox_signed_out", appearance)
            let stopped = app.buttons["witly-inbox-stopped"].firstMatch
            XCTAssertTrue(stopped.waitForExistence(timeout: 20))
            XCTAssertTrue(stopped.label.contains("WhatsApp stopped"), stopped.label)
            attach(app, "inbox_signed_out", appearance)
        }
    }
    
    /// The same on Connected apps. The chats stay when the app is removed, and then nothing says that it stopped.
    func testAnAccountThatIsGoneStoppedOnConnectedAppsUntilItIsRemoved() {
        for appearance in Appearance.allCases {
            let app = launch("appsSignedOut", appearance)
            let row = app.buttons["witlyPlatformOpen.WhatsApp"].firstMatch
            let stopped = NSPredicate(format: "label CONTAINS 'Stopped'")
            XCTAssertTrue(row.waitForExistence(timeout: 20))
            wait(for: [expectation(for: stopped, evaluatedWith: row)], timeout: 10)
            attach(app, "appsSignedOut", appearance)
            
            row.tap()
            XCTAssertTrue(app.staticTexts["WhatsApp stopped"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["Reconnect"].firstMatch.isHittable)
            let remove = app.buttons["witlyPlatformRemove.WhatsApp"].firstMatch
            XCTAssertTrue(remove.exists)
            attach(app, "appsSignedOut-Page", appearance)
            
            remove.tap()
            let question = app.alerts.firstMatch
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            question.buttons["Remove WhatsApp"].firstMatch.tap()
            XCTAssertTrue(remove.waitForNonExistence(timeout: 10), "The page closes")
            wait(for: [expectation(for: NSCompoundPredicate(notPredicateWithSubpredicate: stopped), evaluatedWith: row)], timeout: 10)
            // Also after the list has asked the server how the app is.
            Thread.sleep(forTimeInterval: 2)
            XCTAssertFalse(stopped.evaluate(with: row), row.label)
            XCTAssertFalse(app.staticTexts["Couldn’t remove WhatsApp"].exists)
            attach(app, "appsSignedOut-Removed", appearance)
        }
    }
    
    /// Today's list has the same view model.
    func testAnAccountThatIsGoneIsDisconnectedInTodaysList() {
        for appearance in Appearance.allCases {
            let app = launch("appsSignedOut", appearance, isRedesign: false)
            let words = NSPredicate(format: "label BEGINSWITH 'WhatsApp' AND label CONTAINS 'Disconnected'")
            XCTAssertTrue(app.descendants(matching: .any).matching(words).firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.buttons["Reconnect WhatsApp"].firstMatch.isHittable)
            attach(app, "appsSignedOut-Today", appearance)
        }
    }
    
    /// The same on Flirting, which shows it only without a chat to list.
    func testAnAccountThatIsGoneStoppedOnFlirting() {
        for appearance in Appearance.allCases {
            let app = launch("flirting-signed-out", appearance)
            XCTAssertTrue(app.staticTexts["WhatsApp stopped"].firstMatch.waitForExistence(timeout: 20))
            let reconnect = app.buttons["witly-flirting-connect_app"].firstMatch
            XCTAssertTrue(reconnect.exists)
            XCTAssertEqual(reconnect.label, "Reconnect")
            attach(app, "flirting-signed-out", appearance)
        }
    }
    
    func testChatsWithOnlyStoppedAppsOffersToReconnect() {
        for appearance in Appearance.allCases {
            let app = launch("inbox_stopped_three", appearance)
            XCTAssertTrue(app.buttons["witly-inbox-stopped"].firstMatch.waitForExistence(timeout: 20))
            attach(app, "inbox_stopped_three", appearance)
            
            // Both would stand after the last chat.
            scrollToTheLastChat(in: app)
            XCTAssertFalse(app.staticTexts[Self.newChat].exists)
            XCTAssertFalse(app.buttons["witly-inbox-connect_app"].exists)
        }
    }
    
    func testLogOutOnTheOnlyDevice() {
        for appearance in Appearance.allCases {
            let app = launch("logOutOnlyDevice", appearance)
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForExistence(timeout: 20))
            let buttons = ["Log out", "Check my recovery code", "Get a new code"].map { app.buttons[$0].firstMatch }
            XCTAssertTrue(buttons.allSatisfy(\.exists))
            XCTAssertEqual(buttons.map(\.frame.minY), buttons.map(\.frame.minY).sorted(), "The order stays")
            attach(app, "logOutOnlyDevice", appearance)
        }
    }
    
    /// The keys can't be backed up, and the page says so. Nothing else comes on top of it.
    func testLogOutOffline() {
        for appearance in Appearance.allCases {
            let app = launch("logOutOffline", appearance)
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            logOut.tap()
            XCTAssertTrue(app.staticTexts["Your backup isn’t finished"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Witly can’t connect right now, and")).firstMatch.exists)
            let (stay, logOutAnyway) = (app.buttons["Stay signed in"].firstMatch, app.buttons["Log out anyway"].firstMatch)
            XCTAssertTrue(stay.exists)
            XCTAssertTrue(logOutAnyway.exists)
            XCTAssertGreaterThanOrEqual(logOutAnyway.frame.minY, stay.frame.maxY - 0.5, "The order stays")
            XCTAssertFalse(logOut.exists)
            XCTAssertFalse(app.buttons["Remove this device"].exists)
            XCTAssertTrue(app.buttons["Close"].firstMatch.exists)
            attach(app, "logOutOffline", appearance)
        }
    }
    
    func testOfflineOnlyLogOutAnywayLogsOut() {
        for (button, result) in [("Stay signed in", "Still signed in"), ("Close", "Still signed in"), ("Log out anyway", "Logged out")] {
            let app = launch("logOutOffline", .light)
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            logOut.tap()
            XCTAssertTrue(app.buttons["Stay signed in"].firstMatch.waitForExistence(timeout: 10))
            // Longer than the tap from before counts, which alone never logs out.
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(app.buttons[button].firstMatch.exists, button)
            app.buttons[button].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[result].firstMatch.waitForExistence(timeout: 5), button)
            attach(app, "logOutOffline-\(button)", .light)
        }
    }
    
    /// Witly is connected, but nothing of the backup gets through for five seconds. The backup gets on after twelve.
    func testLogOutWithASlowBackup() {
        for appearance in Appearance.allCases {
            let app = launch("logOutSlow", appearance, settings: ["WITLY_LOG_OUT": "moves"])
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            logOut.tap()
            let title = app.staticTexts["Your backup isn’t finished"].firstMatch
            XCTAssertFalse(title.waitForExistence(timeout: 2), "It gets five seconds")
            XCTAssertEqual(logOut.value as? String, "Loading…", "VoiceOver says that it is busy")
            attach(app, "logOutSlow-waits", appearance)
            
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Some of your messages aren’t backed up yet. This can")).firstMatch.exists)
            let (stay, logOutAnyway) = (app.buttons["Stay signed in"].firstMatch, app.buttons["Log out anyway"].firstMatch)
            XCTAssertGreaterThanOrEqual(logOutAnyway.frame.minY, stay.frame.maxY - 0.5, "The order stays")
            XCTAssertFalse(logOut.exists)
            XCTAssertFalse(app.alerts.firstMatch.exists)
            attach(app, "logOutSlow", appearance)
            
            XCTAssertTrue(title.waitForNonExistence(timeout: 20), "The page returns to its progress once the backup moves")
            XCTAssertTrue(app.progressIndicators.firstMatch.exists)
            XCTAssertFalse(app.staticTexts["Logged out"].exists)
            attach(app, "logOutSlow-moves", appearance)
            XCTAssertTrue(app.staticTexts["Logged out"].firstMatch.waitForExistence(timeout: 20), "With everything backed up it logs out")
        }
    }
    
    func testWithASlowBackupOnlyLogOutAnywayLogsOut() {
        for (button, result) in [("Stay signed in", "Still signed in"), ("Close", "Still signed in"), ("Log out anyway", "Logged out")] {
            let app = launch("logOutSlow", .light, settings: ["WITLY_LOG_OUT": "tapped"])
            XCTAssertTrue(app.buttons["Stay signed in"].firstMatch.waitForExistence(timeout: 20))
            // "Log out anyway" takes no tap for a second.
            Thread.sleep(forTimeInterval: 2)
            app.buttons[button].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[result].firstMatch.waitForExistence(timeout: 5), button)
        }
    }
    
    /// `WitlyLogOutUITests` has the way through the new code.
    func testLogOutWithoutABackup() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoBackup", appearance)
            XCTAssertTrue(app.staticTexts["You won’t be able to get back in"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", "This is your only device, and you don’t have a recovery code. "
                    + "If you log out now, you can’t open this account again, even if you sign back in. Get a code first. "
                    + "It also starts your backup, and you can log out once that’s finished.")).firstMatch.exists)
            let buttons = ["Stay signed in", "Get a recovery code", "Log out anyway"].map { app.buttons[$0].firstMatch }
            XCTAssertTrue(buttons.allSatisfy(\.exists))
            for (upper, lower) in zip(buttons, buttons.dropFirst()) {
                XCTAssertGreaterThanOrEqual(lower.frame.minY, upper.frame.maxY - 0.5, "The order stays")
            }
            XCTAssertFalse(app.buttons["Check my recovery code"].exists)
            attach(app, "logOutNoBackup", appearance)
            // "Log out anyway" takes no tap for a second.
            Thread.sleep(forTimeInterval: 2)
            buttons[2].tap()
            XCTAssertTrue(app.staticTexts["Logged out"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    /// Only messages are lost then, not the account.
    func testLogOutWithoutABackupButWithACode() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoBackup", appearance, settings: ["WITLY_LOG_OUT": "hasCode"])
            XCTAssertTrue(app.staticTexts["Your messages aren’t being backed up"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "If you log out now, you may not be able to open some")).firstMatch.exists)
            XCTAssertTrue(["Stay signed in", "Get a new code", "Log out anyway"].allSatisfy { app.buttons[$0].firstMatch.exists })
            attach(app, "logOutNoBackup-hasCode", appearance)
        }
    }
    
    /// Nobody can get a new code there, so the text says what to do once Witly is connected.
    func testLogOutWithoutABackupAndAConnection() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoBackup", appearance, settings: ["WITLY_LOG_OUT": "offline"])
            XCTAssertTrue(app.staticTexts["You won’t be able to get back in"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "Witly can’t connect right now, so stay signed in and get a code once it can.")).firstMatch.exists)
            let (stay, logOut) = (app.buttons["Stay signed in"].firstMatch, app.buttons["Log out anyway"].firstMatch)
            XCTAssertGreaterThanOrEqual(logOut.frame.minY, stay.frame.maxY - 0.5, "The order stays")
            XCTAssertFalse(app.buttons["Get a recovery code"].exists)
            attach(app, "logOutNoBackup-offline", appearance)
            stay.tap()
            XCTAssertTrue(app.staticTexts["Still signed in"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    func testLogOutWithoutABackupWhereANewCodeWouldNotHelp() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoBackup", appearance, settings: ["WITLY_LOG_OUT": "noCode"])
            XCTAssertTrue(app.staticTexts["Your messages aren’t being backed up"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["If you log out now, you may not be able to open some of your messages again, even if you have a recovery code."].exists)
            XCTAssertFalse(app.buttons["Get a new code"].exists)
            XCTAssertTrue(app.buttons["Log out anyway"].exists)
            attach(app, "logOutNoBackup-noCode", appearance)
        }
    }
    
    func testLogOutWithoutARecoveryCode() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoCode", appearance)
            XCTAssertTrue(app.staticTexts["You won’t be able to get back in"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "even if you sign back in. Get a code first, then you can log out.")).firstMatch.exists)
            let buttons = ["Stay signed in", "Get a recovery code", "Log out anyway"].map { app.buttons[$0].firstMatch }
            XCTAssertTrue(buttons.allSatisfy(\.exists))
            for (upper, lower) in zip(buttons, buttons.dropFirst()) {
                XCTAssertGreaterThanOrEqual(lower.frame.minY, upper.frame.maxY - 0.5, "The order stays")
            }
            XCTAssertFalse(app.buttons["Remove this device anyway"].exists)
            attach(app, "logOutNoCode", appearance)
        }
    }
    
    func testLogOutWithoutARecoveryCodeAndAConnection() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoCode", appearance, settings: ["WITLY_LOG_OUT": "offline"])
            XCTAssertTrue(app.staticTexts["You won’t be able to get back in"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "so stay signed in and get a code once it can.")).firstMatch.exists)
            XCTAssertTrue(app.buttons["Stay signed in"].exists && app.buttons["Log out anyway"].exists)
            XCTAssertFalse(app.buttons["Get a recovery code"].exists)
            attach(app, "logOutNoCode-offline", appearance)
        }
    }
    
    /// Only messages are lost then, as far as anybody knows.
    func testLogOutWithoutARecoveryCodeButMaybeWithAnotherDevice() {
        for appearance in Appearance.allCases {
            let app = launch("logOutNoCode", appearance, settings: ["WITLY_LOG_OUT": "otherDevice"])
            let getCode = app.buttons["Get a recovery code"].firstMatch
            XCTAssertTrue(getCode.waitForExistence(timeout: 20))
            let logOut = app.buttons["Log out anyway"].firstMatch
            XCTAssertTrue(logOut.exists)
            XCTAssertLessThan(getCode.frame.minY, logOut.frame.minY, "The order stays")
            XCTAssertFalse(app.staticTexts["You won’t be able to get back in"].exists)
            attach(app, "logOutNoCode-otherDevice", appearance)
        }
    }
    
    /// Each has the logo of its app.
    func testAnAppIsBeingPrepared() {
        for appearance in Appearance.allCases {
            for (screen, title) in [("preparingWhatsApp", "Getting WhatsApp ready…"), ("preparingInstagram", "Getting Instagram ready…"),
                                    ("preparingSlack", "Getting Slack ready…")] {
                let app = launch(screen, appearance)
                XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 20), screen)
                XCTAssertFalse(app.staticTexts["🟢"].exists, screen)
                if screen == "preparingWhatsApp" {
                    XCTAssertTrue(app.staticTexts["We’re preparing your connection. Here’s what you’ll do next."].exists)
                } else {
                    XCTAssertTrue(app.staticTexts["This only takes a moment."].exists, screen)
                }
                attach(app, screen, appearance)
            }
        }
    }
    
    func testLogOutAfterTheCodeWasChecked() {
        for appearance in Appearance.allCases {
            let app = launch("logOutCodeChecked", appearance)
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["Your recovery code is ready"].exists)
            XCTAssertTrue(app.staticTexts["You’ll need it to open your old messages when you sign in again."].exists)
            attach(app, "logOutCodeChecked", appearance)
            
            logOut.tap()
            XCTAssertTrue(app.alerts["Log out of Witly?"].waitForExistence(timeout: 10), "The question stays")
        }
    }
    
    // MARK: - Helpers
    
    private func tile(_ setting: String, saying text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "witly-board-\(setting)", text)).firstMatch
    }
    
    /// Down to the end of the list of all made-up chats, until nothing moves any more. On an iPhone SE they fill the screen, and the list only
    /// has what is near it, so what comes after them can't be found before.
    @discardableResult
    private func scrollToTheLastChat(in app: XCUIApplication) -> XCUIElement {
        let chat = { (name: String) in app.buttons[A11yIdentifiers.homeScreen.roomName(name)].firstMatch }
        XCTAssertTrue(chat("Priya").waitForExistence(timeout: 20))
        let last = chat("Leila")
        var before: CGFloat?
        for _ in 0..<6 {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            let now = last.exists ? last.frame.maxY : nil
            if let before, let now, abs(now - before) < 0.5 { return last }
            before = now
        }
        XCTFail("The end of the list isn't reached")
        return last
    }
    
    private func launch(_ screen: String, _ appearance: Appearance, isRedesign: Bool = true, settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": appearance == .dark ? "1" : "0"].merging(settings) { $1 }
        if isRedesign {
            for name in ["LOOK", "INBOX", "BOARD"] {
                app.launchEnvironment["WITLY_\(name)"] = "1"
            }
        } else {
            app.launchEnvironment["WITLY_REDESIGN"] = "0"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more. A picture in the wrong appearance fails the test.
    private func attach(_ app: XCUIApplication, _ name: String, _ appearance: Appearance) {
        Thread.sleep(forTimeInterval: 1)
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(name)-\(appearance.rawValue)"
        attachment.lifetime = .keepAlways
        add(attachment)
        
        guard let brightness = Self.brightness(of: screenshot) else { return XCTFail("\(name) can't be read") }
        XCTAssertEqual(brightness < 0.5, appearance == .dark, "\(name) isn't \(appearance.rawValue), its brightness is \(brightness)")
    }
    
    /// Of the whole picture, from 0 for black to 1 for white.
    private static func brightness(of screenshot: XCUIScreenshot) -> Double? {
        let side = 32
        guard let image = screenshot.image.cgImage,
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return nil }
        let pixels = UnsafeRawBufferPointer(start: data, count: side * side)
        return pixels.reduce(0) { $0 + Double($1) } / Double(side * side * 255)
    }
}
