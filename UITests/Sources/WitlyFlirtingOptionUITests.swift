//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "Flirting" in Developer options decides whether Flirting shows anywhere. Run it on an iPhone.
@MainActor
final class WitlyFlirtingOptionUITests: XCTestCase {
    private let control = "witly-in_chat-control-flirt"
    private let option = "witly-developer-flirting"
    
    func testWithoutTheOptionAChatHasNothingAboutItAndNoGap() {
        // A server without any switch leaves nothing there, so this is where the rows belong.
        var app = launch("in-chat-no-switches")
        let place = ideas(in: app).frame
        attach(app, "No-Switches")
        
        app = launch("in-chat")
        XCTAssertEqual(ideas(in: app).frame.minY, place.minY, accuracy: 1)
        // The switches come with the server's answer.
        XCTAssertFalse(app.switches[control].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Applies to new ideas."].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Only in '")).firstMatch.exists)
        XCTAssertEqual(ideas(in: app).frame.minY, place.minY, accuracy: 1)
        attach(app, "Hidden")
        
        app = launch("in-chat-flirting-off")
        XCTAssertTrue(app.switches[control].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Applies to new ideas."].exists)
        XCTAssertGreaterThan(ideas(in: app).frame.minY, place.maxY)
        attach(app, "Shown")
    }
    
    /// From You to Developer options and back, in one go.
    func testTheOptionCountsAtOnce() {
        let app = launch("settings")
        app.buttons["witly-board-find"].firstMatch.tapWhenThere()
        let field = app.textFields["witly-board-search"].firstMatch
        XCTAssertTrue(app.buttons["Mute"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Flirting"].exists, "It isn't among the words to try")
        attach(app, "Find-Hidden")
        
        search("flirting", in: field)
        XCTAssertTrue(app.buttons["Clear search"].firstMatch.waitForExistence(timeout: 5))
        let found = app.buttons["witly-board-flirting"].firstMatch
        XCTAssertFalse(found.exists)
        
        switchOption(in: app, field: field)
        search("flirting", in: field)
        found.tapWhenThere()
        XCTAssertTrue(app.navigationBars["Flirting"].waitForExistence(timeout: 10))
        attach(app, "Page")
        app.navigationBars["Flirting"].buttons.firstMatch.tap()
        
        switchOption(in: app, field: field)
        search("flirting", in: field)
        XCTAssertTrue(found.waitForNonExistence(timeout: 5))
    }
    
    // MARK: - Helpers
    
    private func ideas(in app: XCUIApplication) -> XCUIElement {
        let row = app.buttons["witly-in_chat-ideas"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        return row
    }
    
    /// Through the search, and back to it.
    private func switchOption(in app: XCUIApplication, field: XCUIElement) {
        search("developer", in: field)
        app.buttons["witly-board-developerOptions"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.navigationBars.element(boundBy: 0).waitForExistence(timeout: 10))
        
        let toggle = app.switches[option].firstMatch
        for _ in 0..<6 where !toggle.waitForExistence(timeout: 2) || !toggle.isHittable {
            app.swipeUp()
        }
        let before = toggle.value as? String
        // On the switch itself, as the row doesn't take a tap.
        toggle.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap()
        XCTAssertNotEqual(toggle.value as? String, before)
        attach(app, "Developer-Options")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
    }
    
    private func search(_ text: String, in field: XCUIElement) {
        field.tapWhenThere()
        let old = (field.value as? String).map { $0 == field.placeholderValue ? "" : $0 } ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
    }
    
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        // The last one is only in Witly Dev without this.
        for name in ["LOOK", "BAR", "BOARD", "IN_CHAT", "IDEA_CARD", "DEVELOPER_OPTIONS"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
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

private extension XCUIElement {
    func tapWhenThere(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: 20), "\(self) isn't there", file: file, line: line)
        tap()
    }
}
