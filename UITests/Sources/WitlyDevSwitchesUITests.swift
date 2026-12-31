//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The way of a tester who is signed in, with the settings that Witly Dev really has.
@MainActor
final class WitlyDevSwitchesUITests: XCTestCase {
    private var isWitlyDev: Bool {
        Bundle(for: Self.self).bundleIdentifier?.hasPrefix("uk.agchat.witly.dev.") == true
    }
    
    func testATesterSwitchesTheRedesignOffAndOn() throws {
        try XCTSkipUnless(isWitlyDev, "Only Witly Dev has the switches.")
        continueAfterFailure = false
        // Four starts and all the scrolling take longer than the two minutes of the test plan.
        executionTimeAllowance = 600
        
        var app = launch()
        openDeveloperOptionsFromYou(in: app)
        attach(app, "Developer-Options-New-Look")
        switchEverything(on: false, in: app)
        
        app = launch()
        assertIsTodaysLook(app)
        openDeveloperOptionsFromTodaysSettings(in: app)
        attach(app, "Developer-Options-Todays-Look")
        switchEverything(on: true, in: app)
        
        app = launch()
        openDeveloperOptionsFromYou(in: app)
        switchEverything(on: false, in: app, thenResets: true)
        
        // With nothing saved, as at the first start.
        app = launch()
        XCTAssertTrue(you(in: app).waitForExistence(timeout: 20))
        attach(app, "As-It-Came")
    }
    
    /// Whatever the default is, and whatever is switched in the app.
    func testASettingStartsEitherLook() {
        continueAfterFailure = false
        var app = launch(["WITLY_REDESIGN": "1"])
        XCTAssertTrue(you(in: app).waitForExistence(timeout: 20))
        attach(app, "Setting-New-Look")
        
        app = launch(["WITLY_REDESIGN": "0"])
        assertIsTodaysLook(app)
        attach(app, "Setting-Todays-Look")
    }
    
    func testTheNormalAppHasNoRow() throws {
        try XCTSkipIf(isWitlyDev, "Witly Dev has it.")
        continueAfterFailure = false
        
        let app = launch(["WITLY_REDESIGN": "0", "WITLY_DEVELOPER_OPTIONS": "1"])
        openDeveloperOptionsFromTodaysSettings(in: app)
        for _ in 0..<4 {
            XCTAssertFalse(app.buttons[row].exists)
            app.swipeUp()
        }
    }
    
    /// As users get it. A debug build has them switched on from the start, so this is also somebody who had them before.
    func testTheNormalAppHasNoDeveloperOptions() throws {
        try XCTSkipIf(isWitlyDev, "Witly Dev has them.")
        continueAfterFailure = false
        
        var app = launch(["WITLY_REDESIGN": "0"])
        tap(app.buttons[avatar].firstMatch)
        checkTapsDoNothing(option: app.buttons["settings_developer-options"].firstMatch, in: app)
        attach(app, "No-Developer-Options-Todays-Look")
        
        app = launch(["WITLY_REDESIGN": "1"])
        tap(you(in: app))
        tap(scroll(to: app.buttons["witly-board-help"].firstMatch, in: app))
        checkTapsDoNothing(option: app.buttons["witly-board-developerOptions"].firstMatch, in: app)
        attach(app, "No-Developer-Options-New-Look")
    }
    
    /// In today's look, which has a button to start one in every chat.
    func testOnlyWitlyDevHasCalls() {
        continueAfterFailure = false
        var app = launch(["WITLY_REDESIGN": "0"])
        openChat(in: app)
        XCTAssertEqual(app.buttons["Start a voice call"].firstMatch.waitForExistence(timeout: 5), isWitlyDev)
        XCTAssertEqual(app.buttons["Start a video call"].firstMatch.exists, isWitlyDev)
        attach(app, isWitlyDev ? "Calls" : "No-Calls")
        
        // So the names above are right.
        app = launch(["WITLY_REDESIGN": "0", "WITLY_CALLS": "1"])
        openChat(in: app)
        XCTAssertTrue(app.buttons["Start a voice call"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Start a video call"].firstMatch.exists)
    }
    
    // MARK: - Helpers
    
    private let avatar = "home_screen-user_avatar"
    private let row = "witly-dev-redesign"
    
    /// Only with the bottom bar, whose tabs have no identifiers here.
    private func you(in app: XCUIApplication) -> XCUIElement {
        app.tabBars.buttons["You"].firstMatch
    }
    
    private func openDeveloperOptionsFromTodaysSettings(in app: XCUIApplication) {
        tap(app.buttons[avatar].firstMatch)
        showDeveloperOptions(from: app.staticTexts.matching(.init(format: "label BEGINSWITH 'Version'")).firstMatch,
                             option: app.buttons["settings_developer-options"].firstMatch, in: app)
    }
    
    /// With the bottom bar, under You and Help.
    private func openDeveloperOptionsFromYou(in app: XCUIApplication) {
        tap(you(in: app))
        tap(scroll(to: app.buttons["witly-board-help"].firstMatch, in: app))
        let version = app.descendants(matching: .any).matching(.init(format: "label BEGINSWITH 'Version'")).firstMatch
        showDeveloperOptions(from: version, option: app.buttons["witly-board-developerOptions"].firstMatch, in: app)
    }
    
    /// Twice, as seven taps would hide what is there.
    private func checkTapsDoNothing(option: XCUIElement, in app: XCUIApplication) {
        let version = app.descendants(matching: .any).matching(.init(format: "label BEGINSWITH 'Version'")).firstMatch
        _ = scroll(to: version, in: app)
        XCTAssertTrue(version.isHittable)
        XCTAssertFalse(option.exists)
        for _ in 0..<2 {
            version.tap(withNumberOfTaps: 7, numberOfTouches: 1)
            XCTAssertFalse(option.waitForExistence(timeout: 3))
        }
    }
    
    private func openChat(in app: XCUIApplication) {
        tap(app.buttons.matching(.init(format: "label CONTAINS 'Priya'")).firstMatch)
        XCTAssertTrue(app.buttons["room-name"].firstMatch.waitForExistence(timeout: 20))
    }
    
    /// Seven taps hide them too, and a debug build has them from the start. Made-up data forgets the taps with each start.
    private func showDeveloperOptions(from version: XCUIElement, option: XCUIElement, in app: XCUIApplication) {
        _ = scroll(to: version, in: app)
        if option.exists {
            version.tap(withNumberOfTaps: 7, numberOfTouches: 1)
            XCTAssertTrue(option.waitForNonExistence(timeout: 10))
        }
        version.tap(withNumberOfTaps: 7, numberOfTouches: 1)
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        tap(scroll(to: option, in: app))
        XCTAssertTrue(app.navigationBars["Developer options"].waitForExistence(timeout: 10))
    }
    
    private func assertIsTodaysLook(_ app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(app.buttons[avatar].firstMatch.waitForExistence(timeout: 20), line: line)
        XCTAssertFalse(you(in: app).exists, line: line)
    }
    
    private func switchEverything(on: Bool, in app: XCUIApplication, thenResets: Bool = false) {
        tap(scroll(to: app.buttons[row].firstMatch, in: app))
        let onButton = app.buttons["witly-dev-everything-on"].firstMatch
        let offButton = app.buttons["witly-dev-everything-off"].firstMatch
        XCTAssertTrue((on ? onButton : offButton).waitForExistence(timeout: 10))
        XCTAssertFalse((on ? offButton : onButton).exists)
        
        // With only some on there are both ways.
        toggle("witly-dev-plus", in: app)
        XCTAssertTrue(onButton.waitForExistence(timeout: 5))
        XCTAssertTrue(offButton.exists)
        attach(app, "Some-On")
        
        (on ? onButton : offButton).tap()
        XCTAssertTrue((on ? onButton : offButton).waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.switches["witly-dev-app"].firstMatch.value as? String, on ? "1" : "0")
        XCTAssertEqual(app.switches["witly-dev-plus"].firstMatch.value as? String, on ? "1" : "0")
        attach(app, on ? "Everything-On" : "Everything-Off")
        XCTAssertEqual(scroll(to: app.switches["witly-dev-chat-info"].firstMatch, in: app).value as? String, on ? "1" : "0")
        XCTAssertEqual(scroll(to: app.switches["witly-dev-chat-readers"].firstMatch, in: app).value as? String, "0", "Its texts aren't approved.")
        
        if thenResets {
            tap(scroll(to: app.buttons["witly-dev-reset"].firstMatch, in: app))
            XCTAssertTrue(onButton.waitForNonExistence(timeout: 5), "Everything is on again.")
        }
        app.buttons["Done"].firstMatch.tap()
    }
    
    /// On the switch itself, as the row doesn't take a tap.
    private func toggle(_ identifier: String, in app: XCUIApplication) {
        let toggle = app.switches[identifier].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let before = toggle.value as? String
        toggle.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap()
        XCTAssertNotEqual(toggle.value as? String, before)
    }
    
    private func tap(_ element: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(element) isn't there", line: line)
        element.tap()
    }
    
    private func scroll(to element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 1), element.isHittable { break }
            app.swipeUp()
        }
        return element
    }
    
    private func launch(_ settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "app"].merging(settings) { $1 }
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
