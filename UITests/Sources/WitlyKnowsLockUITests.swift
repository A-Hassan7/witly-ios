//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The cover over What Witly knows once Face ID was cancelled, on made-up data.
@MainActor
final class WitlyKnowsLockUITests: XCTestCase {
    func testUnlockAsksAgain() {
        checkUnlock(isDark: false)
    }
    
    func testUnlockAsksAgainInDark() {
        checkUnlock(isDark: true)
    }
    
    /// The colour the app has unless the user chose another: the same fill as on every main button.
    func testUnlockInCoral() {
        let app = launch("knowsUnlock", isDark: false, colour: "coral")
        XCTAssertTrue(app.buttons["Unlock"].waitForExistence(timeout: 20))
        attach(app, "Unlock-Coral")
    }
    
    /// There is no "Unlock" while the iPhone's own question may be in front.
    func testWhileItAsksThereIsOnlyTheWayOut() {
        let app = launch("knowsLocked", isDark: false)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Unlock"].exists)
        XCTAssertFalse(app.navigationBars.staticTexts["What Witly knows"].exists)
    }
    
    /// A person's page that was open, left and refused: all of it is covered, and Back says nobody's name.
    func testAnOpenPageComesBackCovered() {
        continueAfterFailure = false
        let app = launch("knowsRefused", isDark: false)
        let person = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Priya'")).firstMatch
        XCTAssertTrue(person.waitForExistence(timeout: 20))
        person.tap()
        let everything = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Everything Witly knows'")).firstMatch
        open(everything, in: app)
        // The topic whose title has the name in it.
        let topic = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'You with Priya'")).firstMatch
        open(topic, in: app)
        XCTAssertTrue(app.navigationBars.staticTexts["You with Priya"].waitForExistence(timeout: 5))
        attach(app, "Topic-Open")
        
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["Unlock"].waitForExistence(timeout: 10))
        attach(app, "Topic-Covered")
        assertNoName(in: app)
        let before = app.buttons.allElementsBoundByIndex.map(\.label)
        let inBar = app.navigationBars.buttons.allElementsBoundByIndex.map(\.label)
        
        // Letting go chooses a page from the list and closes it.
        var held: [String]?
        whileHolding(app.navigationBars.buttons.firstMatch) {
            self.attach(app, "Topic-Covered-Back-Held")
            held = app.buttons.allElementsBoundByIndex.map(\.label)
            self.assertNoName(in: app)
        }
        XCTAssertNotNil(held, "Nothing was looked at while it was held.")
        XCTAssertNotEqual(held, before, "The list of pages is open.")
        
        // Last, for a failure here not to hide the others: no line of the page can be reached behind the cover.
        XCTAssertEqual(before.filter { !inBar.contains($0) }, ["Unlock"])
    }
    
    /// The question before leaving opens above the cover, and has no Save there.
    func testUnsavedRulesAreNotSavedOverTheCover() {
        continueAfterFailure = false
        let app = launch("knowsRefused", isDark: false)
        let you = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'You'")).firstMatch
        XCTAssertTrue(you.waitForExistence(timeout: 20))
        you.tap()
        open(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your rules'")).firstMatch, in: app)
        let text = app.descendants(matching: .any)["witly-board-rules_text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("Hello")
        
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["Unlock"].waitForExistence(timeout: 10))
        app.navigationBars.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.alerts.buttons["Discard"].waitForExistence(timeout: 5))
        attach(app, "Rules-Covered-Leaving")
        XCTAssertTrue(app.alerts["Discard changes?"].exists)
        XCTAssertTrue(app.alerts.staticTexts["Unlock first if you want to save them."].exists)
        XCTAssertFalse(app.alerts.buttons["Save"].exists)
        app.alerts.buttons["Cancel"].tap()
        
        // Once open, what was typed is there and can be saved.
        app.buttons["Unlock"].tap()
        XCTAssertTrue(app.buttons["Unlock"].waitForNonExistence(timeout: 5))
        app.navigationBars.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.alerts.buttons["Save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts["Save changes?"].exists)
    }
    
    // MARK: - Helpers
    
    private func leaveAndReturn(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        app.activate()
    }
    
    /// Looks after two seconds of a press of five. A press returns only once the finger is up, but timers go on meanwhile.
    private func whileHolding(_ element: XCUIElement, look: @escaping @MainActor () -> Void) {
        var isHeld = true
        let lookIfHeld: @MainActor () -> Void = {
            if isHeld {
                look()
            }
        }
        let timer = Timer(timeInterval: 2, repeats: false) { _ in MainActor.assumeIsolated(lookIfHeld) }
        RunLoop.main.add(timer, forMode: .common)
        element.press(forDuration: 5)
        isHeld = false
        timer.invalidate()
    }
    
    /// Scrolls to it first.
    private func open(_ row: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        for _ in 0..<6 where !row.isHittable {
            app.swipeUp()
        }
        row.tap()
    }
    
    private func assertNoName(in app: XCUIApplication) {
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Priya'")).count, 0)
    }
    
    private func checkUnlock(isDark: Bool) {
        continueAfterFailure = false
        let app = launch("knowsUnlock", isDark: isDark)
        let unlock = app.buttons["Unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 20))
        attach(app, isDark ? "Unlock-Dark" : "Unlock-Light")
        XCTAssertTrue(app.buttons["Close"].isHittable)
        XCTAssertGreaterThan(unlock.frame.minY, app.frame.height * 0.7, "It stands at the bottom.")
        XCTAssertLessThanOrEqual(unlock.frame.width, 400.5)
        XCTAssertEqual(unlock.frame.midX, app.frame.midX, accuracy: 1)
        // Nothing of the page behind it.
        XCTAssertFalse(app.navigationBars.staticTexts["What Witly knows"].exists)
        XCTAssertFalse(app.staticTexts["Priya"].exists)
        
        unlock.tap()
        XCTAssertTrue(app.navigationBars.staticTexts["What Witly knows"].waitForExistence(timeout: 10))
        XCTAssertFalse(unlock.exists)
    }
    
    private func launch(_ screen: String, isDark: Bool, colour: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": isDark ? "1" : "0"]
        if let colour {
            app.launchEnvironment["WITLY_LOOK"] = "1"
            app.launchEnvironment["WITLY_COLOUR"] = colour
        }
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
