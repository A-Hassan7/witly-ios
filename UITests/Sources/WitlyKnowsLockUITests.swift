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
    
    /// Every page behind the lock and every sheet opened from one, by itself. Of what it showed, nothing is left in the accessibility tree
    /// once the cover is there, whether or not it can be seen.
    func testNothingIsLeftBehindTheCover() throws {
        // It starts the app many times. The plan allows two minutes.
        executionTimeAllowance = 600
        for (screen, words) in Self.pages + [("rules", "Never agree to plans"), ("knowsTrace", "Priya")] {
            try checkNothingIsLeft(of: screen, showing: words, isToday: false)
        }
    }
    
    /// The same in today's look, where most pages are a form.
    func testNothingIsLeftBehindTheCoverInTodaysLook() throws {
        // It starts the app many times. The plan allows two minutes.
        executionTimeAllowance = 600
        for (screen, words) in Self.pages {
            try checkNothingIsLeft(of: screen, showing: words, isToday: true)
        }
    }
    
    /// A sheet that is open stays open, with its page behind it, and what was in both is there again after "Unlock". So are the buttons
    /// of its bar, and no others. Covered it has only its ×.
    func testASheetOverAPageComesBack() throws {
        executionTimeAllowance = 600
        for isToday in [false, true] {
            let app = launch("knowsRefused", isDark: false, isToday: isToday)
            let person = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Priya'")).firstMatch
            XCTAssertTrue(person.waitForExistence(timeout: 20))
            person.tap()
            let words = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'In your words'")).firstMatch
            open(words, in: app)
            let shown = try settledWords(in: app, containing: "My oldest friend")
            let inBar = buttonsInFrontBar(of: app)
            
            leaveAndReturn(app)
            XCTAssertTrue(app.buttons["Unlock"].firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(try leftovers(of: shown, in: app), [])
            XCTAssertEqual(buttonsInFrontBar(of: app), ["Close"])
            attach(app, isToday ? "Words-Covered-Today" : "Words-Covered")
            
            let unlock = app.buttons.matching(identifier: "Unlock").allElementsBoundByIndex.first { $0.isHittable }
            try XCTUnwrap(unlock).tap()
            _ = try settledWords(in: app, containing: "My oldest friend")
            XCTAssertEqual(buttonsInFrontBar(of: app), inBar)
            attach(app, isToday ? "Words-Back-Today" : "Words-Back")
        }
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
        // A card of our own, not an alert.
        let question = app.descendants(matching: .any)["witly-question"].firstMatch
        XCTAssertTrue(question.buttons["Discard"].waitForExistence(timeout: 5))
        attach(app, "Rules-Covered-Leaving")
        XCTAssertTrue(question.staticTexts["Discard changes?"].exists)
        XCTAssertTrue(question.staticTexts["Unlock first if you want to save them."].exists)
        XCTAssertFalse(question.buttons["Save"].exists)
        // The card takes no tap at first, and its place none for as long after the answer.
        Thread.sleep(forTimeInterval: 0.8)
        question.buttons["Cancel"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        
        // Once open, what was typed is there and can be saved.
        Thread.sleep(forTimeInterval: 0.8)
        app.buttons["Unlock"].tap()
        XCTAssertTrue(app.buttons["Unlock"].waitForNonExistence(timeout: 5))
        app.navigationBars.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(question.buttons["Save"].waitForExistence(timeout: 5))
        XCTAssertTrue(question.staticTexts["Save changes?"].exists)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Rules-Save-Changes")
    }
    
    /// The × above the cover asks as Back on Your rules does, in both looks. Nothing typed can be read or saved there.
    func testUnsavedWordsAreNotSavedOverTheCover() throws {
        executionTimeAllowance = 600
        continueAfterFailure = false
        for isToday in [false, true] {
            let app = launch("knowsRefused", isDark: false, isToday: isToday)
            let person = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Priya'")).firstMatch
            XCTAssertTrue(person.waitForExistence(timeout: 20))
            person.tap()
            open(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'In your words'")).firstMatch, in: app)
            // The box has the cursor from the start.
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
            app.typeText("Hello")
            XCTAssertTrue(try words(in: app).contains { $0.contains("Hello") })
            
            leaveAndReturn(app)
            XCTAssertTrue(app.buttons["Unlock"].firstMatch.waitForExistence(timeout: 10))
            try tapInFront("Close", in: app)
            let question = app.descendants(matching: .any)["witly-question"].firstMatch
            XCTAssertTrue(question.buttons["Discard"].waitForExistence(timeout: 5), "What was typed is gone without a question")
            attach(app, isToday ? "Words-Covered-Leaving-Today" : "Words-Covered-Leaving")
            XCTAssertTrue(question.staticTexts["Discard changes?"].exists)
            XCTAssertTrue(question.staticTexts["Unlock first if you want to save them."].exists)
            XCTAssertFalse(question.buttons["Save"].exists)
            XCTAssertFalse(try words(in: app).contains { $0.contains("Hello") || $0.contains("My oldest friend") })
            // The card takes no tap at first, and its place none for as long after the answer.
            Thread.sleep(forTimeInterval: 0.8)
            // One answer in each look, as only the first way back is refused here.
            question.buttons[isToday ? "Discard" : "Cancel"].tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 0.8)
            try tapInFront("Unlock", in: app)
            if isToday {
                let left = try settledWords(in: app, containing: "Priya")
                XCTAssertFalse(left.contains("Cancel"), "The sheet is closed")
                XCTAssertFalse(left.contains { $0.contains("Hello") })
            } else {
                XCTAssertTrue(try settledWords(in: app, containing: "Hello").contains("Cancel"), "What was typed is still there")
            }
        }
    }
    
    // MARK: - Helpers
    
    /// A page behind the sheet can have the same button.
    private func tapInFront(_ button: String, in app: XCUIApplication) throws {
        try XCTUnwrap(app.buttons.matching(identifier: button).allElementsBoundByIndex.first { $0.isHittable }, "No \(button)").tap()
    }
    
    /// Each with something it shows only once it has loaded, in both looks.
    private static let pages = [("knows", "Priya"), ("knowsPerson", "My oldest friend"), ("knowsGroup", "Keep it friendly"), ("knowsYou", "Describe yourself"),
                                ("knowsEverything", "How you talk"), ("knowsTopic", "The six-minute solo"), ("knowsPeople", "Books the pitch"),
                                ("knowsWords", "My oldest friend"), ("knowsForget", "Jonah wants to sing"), ("knowsForgetChat", "Priya")]
    
    private func checkNothingIsLeft(of screen: String, showing words: String, isToday: Bool) throws {
        try XCTContext.runActivity(named: "\(screen)\(isToday ? " in today's look" : "")") { _ in
            let app = launch(screen, isDark: false, isToday: isToday)
            let shown = try settledWords(in: app, containing: words)
            
            leaveAndReturn(app)
            _ = try settledWords(in: app, containing: "Is that you?")
            attach(app, "Covered-\(screen)\(isToday ? "-Today" : "")")
            XCTAssertEqual(try leftovers(of: shown, in: app), [], screen)
        }
    }
    
    /// What was there before and still is, without the ways out and what belongs to iOS.
    private func leftovers(of shown: Set<String>, in app: XCUIApplication) throws -> [String] {
        try words(in: app).intersection(shown)
            .subtracting(["", "Back", "Close", "Sheet Grabber", "dismiss popup", "PopoverDismissRegion"])
            .filter { !$0.contains("scroll bar") }
            .sorted()
    }
    
    /// Without those of a page behind a sheet, which can't be tapped.
    private func buttonsInFrontBar(of app: XCUIApplication) -> Set<String> {
        Set(app.navigationBars.buttons.allElementsBoundByIndex.filter(\.isHittable).map(\.label))
    }
    
    /// Returns once something is there and nothing changes any more.
    private func settledWords(in app: XCUIApplication, containing text: String) throws -> Set<String> {
        var last: Set<String> = []
        for _ in 0..<30 {
            let now = try words(in: app)
            if now == last, now.contains(where: { $0.contains(text) }) {
                return now
            }
            last = now
            Thread.sleep(forTimeInterval: 0.7)
        }
        XCTFail("\(text) isn't there. There is: \(last.sorted())")
        return last
    }
    
    /// All that the accessibility tree says, also of what can't be seen or tapped, and what is written in fields.
    private func words(in app: XCUIApplication) throws -> Set<String> {
        var words: Set<String> = []
        var elements = try app.snapshot().children
        while let element = elements.popLast() {
            // What iOS calls the container of a bar. What is in it counts.
            if element.elementType != .toolbar || element.label != "Toolbar" {
                words.insert(element.label)
            }
            if let text = element.value as? String, [.textField, .textView, .searchField].contains(element.elementType) {
                words.insert(text)
            }
            elements += element.children
        }
        return words
    }
    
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
    
    private func launch(_ screen: String, isDark: Bool, colour: String? = nil, isToday: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": isDark ? "1" : "0"]
        if let colour {
            app.launchEnvironment["WITLY_LOOK"] = "1"
            app.launchEnvironment["WITLY_COLOUR"] = colour
        }
        if isToday {
            app.launchEnvironment["WITLY_KNOWS"] = "0"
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
