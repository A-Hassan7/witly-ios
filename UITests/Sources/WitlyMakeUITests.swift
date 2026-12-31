//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The Make sheet on made-up data. With the largest text its fields are as high as their text, so they take most of the screen.
@MainActor
final class WitlyMakeUITests: XCTestCase {
    func testTheSheetScrollsFromItsFields() {
        let app = open("make")
        let scene = app.textFields["Meme scene"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 10))
        assertScrolls(app, from: scene)
        let words = app.textFields["Words on the meme"].firstMatch
        // The words can leave the screen with it.
        assertScrolls(app, from: words, seenOn: app.buttons["Picture"].firstMatch)
        attach(app, "Make-Scrolled-From-Fields")
    }
    
    func testThePageWithPhotosScrollsFromItsDescription() {
        let app = open("make-options")
        let description = app.textFields["Description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10))
        assertScrolls(app, from: description)
    }
    
    /// There is little to scroll then, and only while the keyboard is up.
    func testTheSheetScrollsFromTheWordsAtTheUsualSize() throws {
        let app = open("make", textSize: "UICTContentSizeCategoryL")
        let words = app.textFields["Words on the meme"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.tap()
        try XCTSkipUnless(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
        let before = words.frame.minY
        // Away from the cursor, which a drag beside it would move.
        let start = words.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -150)))
        XCTAssertLessThan(words.frame.minY, before - 10)
        attach(app, "Make-Usual-Size")
    }
    
    /// With the keys of a hardware keyboard, which move the cursor without typing.
    func testThePageFollowsTheCursor() {
        let app = open("make-typing")
        let description = app.textFields["Description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10))
        let isTyped = XCTNSPredicateExpectation(predicate: .init(format: "value ENDSWITH 'at the door.'"), object: description)
        XCTAssertEqual(XCTWaiter.wait(for: [isTyped], timeout: 30), .completed)
        let bar = app.navigationBars.firstMatch.frame.maxY
        XCTAssertLessThan(description.frame.minY, bar, "It is higher than the room, with its end in sight.")
        
        // The first key puts the simulator's own keyboard away, and is sometimes lost with it.
        for _ in 0..<3 where description.frame.minY < bar - 20 {
            description.typeKey(.upArrow, modifierFlags: .command)
            _ = becomesTrue { description.frame.minY >= bar - 20 }
        }
        XCTAssertGreaterThanOrEqual(description.frame.minY, bar - 20)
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
    
    private func open(_ screen: String, textSize: String = "UICTContentSizeCategoryAccessibilityXXXL") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// Drags up with a finger that starts on the field, and that rests at the end so that the sheet hardly glides on.
    /// - Parameter mark: what has to move and is still in sight afterwards. Without it the field itself.
    private func assertScrolls(_ app: XCUIApplication, from field: XCUIElement, seenOn mark: XCUIElement? = nil, line: UInt = #line) {
        let mark = mark ?? field
        XCTAssertTrue(mark.exists, line: line)
        let before = mark.frame.minY
        let visible = field.frame.intersection(app.frame)
        XCTAssertGreaterThan(visible.height, 20, "The field has to be in sight.", line: line)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: visible.midX, dy: visible.midY))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -120)), withVelocity: .default, thenHoldForDuration: 0.2)
        XCTAssertTrue(mark.exists, line: line)
        XCTAssertLessThan(mark.frame.minY, before - 50, line: line)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "A drag isn't a tap.", line: line)
    }
    
    private func assertBecomesTrue(line: UInt = #line, _ condition: () -> Bool) {
        XCTAssertTrue(becomesTrue(condition), line: line)
    }
    
    private func becomesTrue(_ condition: () -> Bool) -> Bool {
        let end = Date.now.addingTimeInterval(5)
        while !condition(), Date.now < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        return condition()
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
