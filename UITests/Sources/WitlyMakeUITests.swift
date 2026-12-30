//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The Make sheet with the largest text, on made-up data. Its fields are as high as their text, so they take most of the screen.
@MainActor
final class WitlyMakeUITests: XCTestCase {
    func testTheSheetScrollsFromItsFields() {
        let app = open("make")
        let scene = app.textViews["Meme scene"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 10))
        assertScrolls(app, from: scene)
        assertScrolls(app, from: app.textViews["Words on the meme"].firstMatch)
        attach(app, "Make-Scrolled-From-Fields")
    }
    
    func testThePageWithPhotosScrollsFromItsDescription() {
        let app = open("make-options")
        let description = app.textViews["Description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10))
        assertScrolls(app, from: description)
    }
    
    /// With the keys of a hardware keyboard, which move the cursor without typing.
    func testThePageFollowsTheCursor() {
        let app = open("make-typing")
        let description = app.textViews["Description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10))
        let isTyped = XCTNSPredicateExpectation(predicate: .init(format: "value ENDSWITH 'at the door.'"), object: description)
        XCTAssertEqual(XCTWaiter.wait(for: [isTyped], timeout: 30), .completed)
        let bar = app.navigationBars.firstMatch.frame.maxY
        XCTAssertLessThan(description.frame.minY, bar, "It is higher than the room, with its end in sight.")
        
        description.typeKey(.upArrow, modifierFlags: .command)
        assertBecomesTrue { description.frame.minY >= bar - 20 }
        attach(app, "Make-Cursor-Start")
        
        let start = description.frame.minY
        for _ in 0..<14 {
            description.typeKey(.downArrow, modifierFlags: [])
        }
        assertBecomesTrue { description.frame.minY < start - 50 }
        attach(app, "Make-Cursor-Down")
        
        description.typeKey(.downArrow, modifierFlags: .command)
        assertBecomesTrue { description.frame.maxY <= app.frame.maxY }
        attach(app, "Make-Cursor-End")
    }
    
    // MARK: - Helpers
    
    private func open(_ screen: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        return app
    }
    
    /// Drags up with a finger that starts on the field.
    private func assertScrolls(_ app: XCUIApplication, from field: XCUIElement, line: UInt = #line) {
        let before = field.frame
        let visible = before.intersection(app.frame)
        XCTAssertGreaterThan(visible.height, 20, "The field has to be in sight.", line: line)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: visible.midX, dy: visible.midY))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -150)))
        XCTAssertLessThan(field.frame.minY, before.minY - 50, line: line)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "A drag isn't a tap.", line: line)
    }
    
    private func assertBecomesTrue(line: UInt = #line, _ condition: () -> Bool) {
        let end = Date.now.addingTimeInterval(5)
        while !condition(), Date.now < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        XCTAssertTrue(condition(), line: line)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
