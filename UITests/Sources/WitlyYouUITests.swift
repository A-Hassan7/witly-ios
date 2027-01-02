//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// You and its page Account on made-up data, with pictures in light and dark. Run it on an iPhone.
@MainActor
final class WitlyYouUITests: XCTestCase {
    private enum Appearance: String, CaseIterable {
        case light, dark
    }
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
    }
    
    func testTheAccountComesFirst() {
        for appearance in Appearance.allCases {
            let app = launch("board", appearance)
            let account = button("account", in: app)
            wait(for: account, toSay: "2 devices")
            XCTAssertEqual(account.label, "Sam, Account, 2 devices")
            checkOrder(["account", "rules", "connectedApps", "look", "knows"], in: app)
            XCTAssertFalse(app.buttons["witly-board-needs"].exists)
            XCTAssertFalse(app.buttons["witly-board-profile"].exists, "The profile is on Account.")
            XCTAssertEqual(button("knows", in: app).label, "What Witly knows, Locked")
            wait(for: button("privacy", in: app), toSay: "Code saved")
            attach(app, "board", appearance)
        }
    }
    
    func testWhatNeedsTheUserStandsUnderTheRules() {
        for appearance in Appearance.allCases {
            let app = launch("boardNeeds", appearance)
            XCTAssertTrue(app.buttons["witly-board-needs"].firstMatch.waitForExistence(timeout: 20))
            wait(for: button("needs", in: app), toSay: "2 things need you")
            wait(for: button("privacy", in: app), toSay: "Code needed")
            checkOrder(["account", "rules", "needs", "connectedApps", "look", "knows"], in: app)
            attach(app, "boardNeeds", appearance)
        }
    }
    
    /// In the whole app: the page Account opens from the top of You, its first row opens the profile, and both lead back.
    func testTheProfileIsTheFirstRowOfAccount() {
        for appearance in Appearance.allCases {
            let app = launch("logOut", appearance, ["WITLY_BAR": "1"])
            let account = button("account", in: app)
            XCTAssertTrue(account.waitForExistence(timeout: 20))
            account.tap()
            
            let profile = button("profile", in: app)
            let logOut = app.buttons["witly-account-logout"].firstMatch
            XCTAssertTrue(profile.waitForExistence(timeout: 10))
            XCTAssertTrue(logOut.waitForExistence(timeout: 10))
            XCTAssertLessThan(profile.frame.maxY, logOut.frame.minY + 0.5)
            attach(app, "account", appearance)
            
            profile.tap()
            let bar = app.navigationBars["Profile"].firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 10))
            bar.buttons.firstMatch.tap()
            XCTAssertTrue(logOut.waitForExistence(timeout: 10))
        }
    }
    
    /// In the whole app, as the page has to slide in first. The words are typed without a tap on the field.
    func testFindASettingOpensWithTheKeyboard() {
        for appearance in Appearance.allCases {
            let app = launch("settings", appearance, ["WITLY_BAR": "1"])
            let find = app.buttons["witly-board-find"].firstMatch
            XCTAssertTrue(find.waitForExistence(timeout: 20))
            find.tap()
            let field = app.textFields["witly-board-search"].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            attach(app, "find", appearance)
            app.typeText("mute")
            XCTAssertEqual(field.value as? String, "mute")
            let found = button("notifications", in: app)
            XCTAssertTrue(found.waitForExistence(timeout: 5))
            
            // Back from what was found, the words are still there, and the keyboard doesn't cover the rest.
            found.tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 10))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            attach(app, "find-back", appearance)
            XCTAssertEqual(field.value as? String, "mute")
            XCTAssertFalse(app.keyboards.firstMatch.exists)
        }
    }
    
    /// One tile in each row, from the top and from the end of the page. Look at the pictures: no word may break.
    func testLargeText() {
        for (name, size) in [("large", "AccessibilityM"), ("largest", "AccessibilityXXXL")] {
            var app = launch("board", .light, size: size)
            wait(for: button("account", in: app), toSay: "2 devices")
            attach(app, "board-\(name)", .light)
            let height = button("account", in: app).frame.height
            app.swipeUp()
            attach(app, "board-\(name)-tiles", .light)
            let (apps, notifications) = (button("connectedApps", in: app), button("notifications", in: app))
            XCTAssertLessThanOrEqual(apps.frame.maxY, notifications.frame.minY + 0.5, "One tile in each row")
            app = launch("boardLongName", .light, size: size)
            wait(for: button("account", in: app), toSay: "2 devices")
            attach(app, "board-\(name)-name", .light)
            XCTAssertTrue(button("account", in: app).label.hasPrefix("Christopher"))
            XCTAssertLessThanOrEqual(button("account", in: app).frame.height, height + 0.5, "A long name stays on one line")
            app = launch("boardEnd", .light, size: size)
            XCTAssertTrue(button("help", in: app).waitForExistence(timeout: 20))
            attach(app, "board-\(name)-end", .light)
            app = launch("account", .light, size: size)
            XCTAssertTrue(button("profile", in: app).waitForExistence(timeout: 20))
            attach(app, "account-\(name)", .light)
        }
    }
    
    /// The address stands beside its label, then below it, and breaks only if it is longer than the row. Run it on an iPhone SE, which
    /// has the least room. Look at the pictures too, those with the largest text most of all: nothing may be cut.
    func testTheAddressBreaksOnlyWhenItMust() {
        func rows(_ email: String, _ appearance: Appearance = .light, size: String = "L") -> (method: CGRect, email: CGRect) {
            let app = launch("account", appearance, ["WITLY_EMAIL": email], size: size)
            let row = app.descendants(matching: .any)["witly-account-email"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 20))
            attach(app, "account-email-\(email)-\(size)", appearance)
            return (app.descendants(matching: .any)["witly-account-sign_in_method"].firstMatch.frame, row.frame)
        }
        
        for appearance in Appearance.allCases {
            let usual = rows("usual", appearance)
            XCTAssertEqual(usual.email.height, usual.method.height, accuracy: 0.5, "It fits beside the label")
        }
        let wide = rows("wide")
        let long = rows("long")
        XCTAssertGreaterThan(long.email.height, wide.email.height + 10, "It is longer than the row, so it has to break")
        for email in ["short", "usual", "wide", "long"] {
            _ = rows(email, size: "AccessibilityXXXL")
        }
    }
    
    /// Look at the pictures: what uses credits is four lines without a card, as nothing there can be tapped.
    func testWhatUsesCreditsIsNoButton() {
        for appearance in Appearance.allCases {
            let app = launch("credits", appearance)
            let heading = app.staticTexts["What uses credits"].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 20))
            attach(app, "credits", appearance)
        }
    }
    
    /// Off, which Instagram follows only later, and on again. The stand-in server keeps what was chosen.
    func testReadingAndTypingAreSwitchedOffAndOn() {
        let app = launch("readMarks", .light, ["WITLY_READS": "waiting"])
        let toggle = app.switches["witly-board-reads"].firstMatch
        func says(_ text: String) -> Bool {
            app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch.waitForExistence(timeout: 20)
        }
        let on = "People can see when you’ve read their messages and when you’re typing, if their app shows it. This goes for all your chat apps and devices."
        let off = "From now on, people don’t see when you’ve read their messages or when you’re typing. This goes for all your chat apps and devices."
        
        XCTAssertTrue(says(on))
        XCTAssertEqual(toggle.value as? String, "1")
        attach(app, "reads-on", .light)
        
        toggle.tap()
        XCTAssertTrue(says("Still switching off in Instagram. This can take 5 minutes, and until then people may still see it."))
        XCTAssertEqual(toggle.value as? String, "0")
        attach(app, "reads-switching-off", .light)
        XCTAssertTrue(says("\(off) Chats you read here stay unread in the Instagram app."), "It asks again by itself.")
        attach(app, "reads-off", .light)
        
        toggle.tap()
        XCTAssertTrue(says("Still switching on in Instagram."))
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertTrue(says("\(on) On Instagram, this can include older messages you read while it was off."))
        attach(app, "reads-on-again", .light)
    }
    
    // MARK: - Helpers
    
    private func button(_ setting: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["witly-board-\(setting)"].firstMatch
    }
    
    /// The names of the settings from the top to the bottom.
    private func checkOrder(_ settings: [String], in app: XCUIApplication) {
        let frames = settings.map { button($0, in: app).frame }
        for (index, (above, below)) in zip(frames, frames.dropFirst()).enumerated() {
            XCTAssertLessThanOrEqual(above.maxY, below.minY + 0.5, "\(settings[index]) is above \(settings[index + 1])")
        }
    }
    
    private func wait(for element: XCUIElement, toSay text: String) {
        let expectation = expectation(for: NSPredicate(format: "exists == true AND label CONTAINS %@", text), evaluatedWith: element)
        wait(for: [expectation], timeout: 20)
    }
    
    private func launch(_ screen: String, _ appearance: Appearance, _ settings: [String: String] = [:], size: String = "L") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_BOARD": "1",
                                 "WITLY_DARK": appearance == .dark ? "1" : "0"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ app: XCUIApplication, _ name: String, _ appearance: Appearance) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "you-\(name)-\(appearance.rawValue)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
