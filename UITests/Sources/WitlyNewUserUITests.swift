//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What somebody without an app and with only one device sees, on made-up data. Each test takes its pictures in light and dark.
@MainActor
final class WitlyNewUserUITests: XCTestCase {
    private static let newChat = "To start a new chat, send the first message in the other app."
    
    func testThePagesAfterASignUp() {
        inBothAppearances { appearance in
            for screen in ["analyticsQuestion", "notificationsQuestion"] {
                let app = launch(screen)
                XCTAssertTrue(app.buttons["Not now"].firstMatch.waitForExistence(timeout: 20))
                attach(app, "\(screen)-\(appearance)")
            }
        }
    }
    
    func testYouWithoutAnAppAndALock() {
        inBothAppearances { appearance in
            for (screen, apps, lock) in [("boardNoApps", "None yet", "Lock off"), ("boardReconnecting", "Reconnecting", "Lock on"), ("board", "3 connected", "Lock on")] {
                let app = launch(screen)
                XCTAssertTrue(tile("connectedApps", saying: apps, in: app).waitForExistence(timeout: 20), screen)
                XCTAssertTrue(tile("privacy", saying: lock, in: app).exists, screen)
                attach(app, "\(screen)-\(appearance)")
            }
        }
    }
    
    func testChatsWithoutAnAppOffersToConnectOne() {
        inBothAppearances { appearance in
            let app = launch("inbox_no_apps")
            let connect = app.buttons["witly-inbox-connect_app"].firstMatch
            XCTAssertTrue(connect.waitForExistence(timeout: 20))
            XCTAssertEqual(connect.label, "Connect an app")
            XCTAssertTrue(connect.isHittable)
            XCTAssertFalse(app.staticTexts[Self.newChat].exists)
            attach(app, "inbox_no_apps-\(appearance)")
        }
        
        let app = launch("inbox")
        XCTAssertTrue(app.staticTexts[Self.newChat].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["witly-inbox-connect_app"].exists)
    }
    
    func testChatsWithOnlyStoppedAppsOffersToReconnect() {
        inBothAppearances { appearance in
            let app = launch("inbox_stopped_three")
            XCTAssertTrue(app.buttons["Reconnect"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertFalse(app.staticTexts[Self.newChat].exists)
            XCTAssertFalse(app.buttons["witly-inbox-connect_app"].exists)
            attach(app, "inbox_stopped_three-\(appearance)")
        }
    }
    
    func testLogOutOnTheOnlyDevice() {
        inBothAppearances { appearance in
            let app = launch("logOutOnlyDevice")
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForExistence(timeout: 20))
            let buttons = ["Log out", "Check my recovery code", "Get a new code"].map { app.buttons[$0].firstMatch }
            XCTAssertTrue(buttons.allSatisfy(\.exists))
            XCTAssertEqual(buttons.map(\.frame.minY), buttons.map(\.frame.minY).sorted(), "The order stays")
            attach(app, "logOutOnlyDevice-\(appearance)")
        }
    }
    
    func testLogOutAfterTheCodeWasChecked() {
        inBothAppearances { appearance in
            let app = launch("logOutCodeChecked")
            let logOut = app.buttons["Log out"].firstMatch
            XCTAssertTrue(logOut.waitForExistence(timeout: 20))
            attach(app, "logOutCodeChecked-\(appearance)")
            
            logOut.tap()
            XCTAssertTrue(app.alerts["Log out of Witly?"].waitForExistence(timeout: 10), "The question stays")
        }
    }
    
    // MARK: - Helpers
    
    private func inBothAppearances(_ check: (String) -> Void) {
        defer { XCUIDevice.shared.appearance = .light }
        for (appearance, name) in [(XCUIDevice.Appearance.light, "Light"), (.dark, "Dark")] {
            XCUIDevice.shared.appearance = appearance
            check(name)
        }
    }
    
    private func tile(_ setting: String, saying text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "witly-board-\(setting)", text)).firstMatch
    }
    
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        for name in ["LOOK", "INBOX", "BOARD"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
