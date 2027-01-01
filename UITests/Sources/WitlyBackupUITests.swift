//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What Chats and You say about a recovery code, with and without a backup, in today's look and in the redesign. Run it on an iPhone.
@MainActor
final class WitlyBackupUITests: XCTestCase {
    private enum Look: String, CaseIterable {
        case today, redesign
    }
    
    private static let offer = "Get a recovery code"
    private static let offerButton = "home_screen-recovery_key_confirmation_continue"
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
    }
    
    /// A code would switch it on again.
    func testNothingOffersACodeWhileTheBackupIsSwitchedOff() {
        for look in Look.allCases {
            let app = openChats(look, isBackupOff: true)
            // It would be there by now.
            Thread.sleep(forTimeInterval: 3)
            attach(app, "chats-off-\(look)")
            XCTAssertFalse(app.buttons[Self.offerButton].exists)
            XCTAssertFalse(text(containing: "backed up", in: app).exists)
            
            guard look == .redesign else { continue }
            app.tabBars.buttons["You"].firstMatch.tap()
            let privacy = app.buttons["witly-board-privacy"].firstMatch
            XCTAssertTrue(privacy.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "you-off")
            XCTAssertFalse(text(containing: "Save recovery code", in: app).exists)
            XCTAssertFalse(privacy.label.contains("Code needed"))
        }
    }
    
    func testWithoutACodeTheCardSaysWhatItIsFor() {
        for look in Look.allCases {
            let app = openChats(look, isBackupOff: false)
            XCTAssertTrue(app.buttons[Self.offerButton].firstMatch.waitForExistence(timeout: 10))
            attach(app, "chats-no-code-\(look)")
            XCTAssertTrue(app.staticTexts[Self.offer].firstMatch.exists)
            XCTAssertTrue(app.staticTexts["Use it to open old messages on a new phone. Keep it somewhere safe."].firstMatch.exists)
            XCTAssertFalse(text(containing: "backed up", in: app).exists)
        }
    }
    
    func testAfterANewCodeTheRightPagesAreNamed() {
        for look in Look.allCases {
            let app = launch("newRecoveryCode", look)
            let copy = app.buttons["secure_backup_recovery_key-copy_recovery_key"].firstMatch
            XCTAssertTrue(copy.waitForExistence(timeout: 20))
            copy.tap()
            let next = app.buttons["Continue"].firstMatch
            XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            next.tap()
            let question = app.alerts["Have you saved your recovery code?"].firstMatch
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            question.buttons["Continue"].firstMatch.tap()
            
            let place = look == .today ? "Settings → Privacy and security → Recovery code" : "You → Privacy and lock → Recovery code"
            let notice = app.staticTexts["To change your recovery code, go to \(place)"].firstMatch
            let isThere = notice.waitForExistence(timeout: 10)
            attach(app, "new-code-\(look)")
            XCTAssertTrue(isThere)
        }
    }
    
    /// The phone has every key, but the code from before opens nothing any more.
    func testWithoutABackupTheRecoveryPageOffersOnlyANewCode() {
        for look in Look.allCases {
            let app = launch("recoveryBackupGone", look)
            let newCode = app.buttons["Get a new code"].firstMatch
            XCTAssertTrue(newCode.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "recovery-backup-gone-\(look)")
            XCTAssertTrue(newCode.isHittable)
            XCTAssertTrue(text(containing: "Your messages aren’t being backed up", in: app).exists)
            XCTAssertTrue(text(containing: "The code you saved can’t open your old messages on a new phone any more. Get a new one. "
                    + "That starts your backup again, with every message this phone can still open.", in: app).exists)
            for other in ["Code saved", "Show my code", "I already have a code", "A new code replaces the old one.", "Enter recovery key"] {
                XCTAssertFalse(text(containing: other, in: app).exists, other)
            }
            if look == .redesign {
                XCTAssertEqual(app.switches["Back up my chats"].firstMatch.value as? String, "0")
            }
        }
    }
    
    // MARK: - Helpers
    
    private func openChats(_ look: Look, isBackupOff: Bool) -> XCUIApplication {
        let app = launch("noCode", look, ["WITLY_BACKUP": isBackupOff ? "off" : "on"])
        XCTAssertTrue(text(containing: "Priya", in: app).waitForExistence(timeout: 20))
        return app
    }
    
    private func text(containing words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
    
    private func launch(_ screen: String, _ look: Look, _ settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": "0"].merging(settings) { $1 }
        for name in ["LOOK", "BAR", "BOARD", "INBOX"] {
            app.launchEnvironment["WITLY_\(name)"] = look == .redesign ? "1" : "0"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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
