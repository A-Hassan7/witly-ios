//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// One more idea costs credits, so only a real tap on the chosen mood may ask for it. The made-up chat makes one for every request.
@MainActor
final class WitlyMoodUITests: XCTestCase {
    func testASwipeOnTheChosenMoodMakesNoIdea() {
        for count in [3, 5] {
            let app = launch(moods: count)
            let mood = app.buttons["witly-mood-dry"].firstMatch
            XCTAssertTrue(mood.waitForExistence(timeout: 20))
            XCTAssertTrue(idea(1, of: count, in: app).waitForExistence(timeout: 10))
            // A tap right after the card came up wouldn't count either.
            Thread.sleep(forTimeInterval: 1)
            
            let start = mood.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.5))
            for distance in [20.0, 60, 100, 170, -60] {
                // In 0.6 and in 0.12 seconds, and with the finger resting at the end.
                for (duration, rest) in [(0.6, 0.0), (0.12, 0), (0.6, 1.2)] {
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: distance, dy: 0)),
                                withVelocity: .init(abs(distance) / duration), thenHoldForDuration: rest)
                    checkNoNewIdea(in: app, moods: count, "\(distance) points in \(duration) s, then \(rest) s")
                }
            }
            // Up over the card, where the button would still take it for a tap.
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -50)), withVelocity: .init(100), thenHoldForDuration: 0)
            checkNoNewIdea(in: app, moods: count, "50 points up")
            
            mood.tap()
            XCTAssertTrue(idea(2, of: count + 1, in: app).waitForExistence(timeout: 10), "a real tap still makes one with \(count) moods")
        }
    }
    
    // MARK: - Helpers
    
    private func launch(moods: Int) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-moods",
                                 "WITLY_MOODS": "\(moods)", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]
        app.launch()
        return app
    }
    
    private func idea(_ number: Int, of count: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Idea \(number) of \(count)")).firstMatch
    }
    
    private func checkNoNewIdea(in app: XCUIApplication, moods: Int, _ swipe: String) {
        // The made-up answer takes less.
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertTrue(idea(1, of: moods, in: app).exists, "\(swipe) with \(moods) moods")
    }
}
