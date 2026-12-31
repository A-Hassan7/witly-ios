//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Chat info in the whole app on made-up data, with pictures in light and dark. Run it on an iPhone.
@MainActor
final class WitlyChatInfoUITests: XCTestCase {
    private enum Appearance: String, CaseIterable {
        case light, dark
    }
    
    func testBetweenTwo() {
        checkNewLook("chatInfoApp", name: "person") { app, appearance in
            let profile = scroll(to: app.buttons["Profile"].firstMatch, in: app)
            XCTAssertTrue(profile.exists)
            XCTAssertFalse(app.buttons["room_details-polls_history"].exists, "The chat is from WhatsApp and has no poll")
            // Its page would only have what is a tile here.
            XCTAssertFalse(app.buttons["witly-chat_info-security"].exists)
            attach(app, "person-rows", appearance)
        }
    }
    
    func testBetweenTwoWithAPoll() {
        checkNewLook("chatInfoPollApp", name: "poll") { app, appearance in
            let polls = scroll(to: app.buttons["room_details-polls_history"].firstMatch, in: app)
            let profile = scroll(to: app.buttons["Profile"].firstMatch, in: app)
            XCTAssertTrue(polls.exists && profile.exists)
            XCTAssertLessThan(profile.frame.minY - polls.frame.maxY, 40, "Nothing is left between them")
            attach(app, "poll-rows", appearance)
        }
    }
    
    func testAGroup() {
        checkNewLook("chatInfoGroupApp", name: "group") { app, appearance in
            let security = scroll(to: app.buttons["witly-chat_info-security"].firstMatch, in: app)
            XCTAssertTrue(security.isHittable)
            attach(app, "group-rows", appearance)
            security.tap()
            
            let bar = app.navigationBars["Security and privacy"].firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 10))
            let witly = app.buttons["witly-chat_info-witly_switch"].firstMatch
            XCTAssertTrue(witly.waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons.matching(.init(format: "label CONTAINS 'Share private link'")).firstMatch.exists)
            XCTAssertFalse(app.staticTexts["Who can read this chat?"].exists, "Its texts aren't approved.")
            XCTAssertFalse(app.staticTexts.matching(.init(format: "label CONTAINS 'Witly’s servers'")).firstMatch.exists)
            XCTAssertLessThan(witly.frame.minY - bar.frame.maxY, 40, "Nothing is left in its place")
            attach(app, "group-security", appearance)
        }
    }
    
    /// Element's page, which today's look keeps.
    func testTodaysLook() {
        let app = launch("chatInfoApp", ["WITLY_REDESIGN": "0"])
        let chatSwitch = app.descendants(matching: .any)["witly-chat_info-witly_switch"].firstMatch
        XCTAssertTrue(scroll(to: chatSwitch, in: app).exists)
        XCTAssertFalse(app.buttons["witly-chat_info-witly"].exists)
        XCTAssertFalse(app.buttons["witly-chat_info-security"].exists)
        attach(app, "todays-look")
    }
    
    // MARK: - Helpers
    
    /// With the new look alone, as Witly Dev has it: nothing here switches chat info on by itself.
    private func checkNewLook(_ screen: String, name: String, then check: (XCUIApplication, Appearance) -> Void) {
        continueAfterFailure = false
        // Every start loads the whole app.
        executionTimeAllowance = 300
        for appearance in Appearance.allCases {
            let app = launch(screen, ["WITLY_REDESIGN": "1", "WITLY_DARK": appearance == .dark ? "1" : "0"])
            XCTAssertTrue(app.buttons["witly-chat_info-mute"].firstMatch.waitForExistence(timeout: 20))
            attach(app, "\(name)-top", appearance)
            XCTAssertFalse(app.staticTexts["New members see history"].exists)
            check(app, appearance)
        }
    }
    
    private func scroll(to element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 2), element.isHittable { break }
            app.swipeUp()
        }
        return element
    }
    
    private func launch(_ screen: String, _ settings: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ app: XCUIApplication, _ name: String, _ appearance: Appearance? = nil) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = ["chatInfo", name, appearance?.rawValue].compactMap(\.self).joined(separator: "-")
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
