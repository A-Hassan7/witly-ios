//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// One more idea costs credits, so only a real tap on the chosen mood may ask for it. The made-up chat makes one for every request.
@MainActor
final class WitlyMoodUITests: XCTestCase {
    /// Also after a test that failed, which stops where it is and doesn't get to a `defer`.
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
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
    
    /// With large text that shows the mood large, to read it.
    func testHoldingTheChosenMoodMakesNoIdea() {
        let app = launch(moods: 3, hasLargeText: true)
        let mood = app.buttons["witly-mood-dry"].firstMatch
        XCTAssertTrue(mood.waitForExistence(timeout: 20))
        XCTAssertTrue(idea(1, of: 3, in: app).waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        for duration in [0.7, 1.5, 3] {
            mood.press(forDuration: duration)
            checkNoNewIdea(in: app, moods: 3, "held for \(duration) s")
        }
        mood.tap()
        XCTAssertTrue(idea(2, of: 4, in: app).waitForExistence(timeout: 10), "a real tap still makes one")
    }
    
    /// Its first row costs credits, and that is where a finger that closes the menu often starts.
    func testDraggingTheMenuDownMakesNoIdea() {
        for velocity in [150.0, 1500] {
            let app = launch(moods: 3, mood: "menu")
            let refresh = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Refresh this idea")).firstMatch
            XCTAssertTrue(refresh.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            let start = refresh.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 400)), withVelocity: .init(velocity), thenHoldForDuration: 0)
            XCTAssertTrue(refresh.waitForNonExistence(timeout: 5), "the menu closes")
            checkNoNewIdea(in: app, moods: 3, "the menu dragged down with \(velocity) points a second")
        }
    }
    
    /// With the keyboard open there is no room for the card on an iPhone on its side, so it waits, and the field is whole.
    func testOnItsSideTheCardGivesWayToTheMessageField() {
        for hasLargeText in [false, true] {
            let app = launch(moods: 5, hasLargeText: hasLargeText)
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 20))
            checkNothingIsCovered(in: app, "keyboard closed, large text \(hasLargeText)")
            
            openKeyboard(in: app)
            XCTAssertTrue(idea(1, of: 5, in: app).waitForNonExistence(timeout: 5), "large text \(hasLargeText)")
            XCTAssertFalse(app.buttons["witly-mood-dry"].exists)
            XCTAssertTrue(app.buttons["Dub, show reply ideas"].exists)
            checkNothingIsCovered(in: app, "keyboard open, large text \(hasLargeText)")
            
            field(in: app).typeText("ok")
            XCTAssertTrue(app.buttons["Dub, show reply ideas"].exists, "it still waits after typing")
            app.buttons["Dub, show reply ideas"].tap()
            XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 5), "a tap on the mascot brings it")
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            checkNothingIsCovered(in: app, "after the tap, large text \(hasLargeText)")
        }
    }
    
    /// On its side the mascot is the way to put the keyboard away, so it must not take away what the line says.
    func testTheMascotBringsTheNoteBeforeTheCard() {
        for (mood, button) in [("credits", "See credits"), ("failed", "Try again")] {
            for hasLargeText in [false, true] {
                let place = "\(mood), large text \(hasLargeText)"
                let app = launch(moods: 5, mood: mood, hasLargeText: hasLargeText)
                XCUIDevice.shared.orientation = .landscapeLeft
                XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 20), place)
                // While the phone turns.
                Thread.sleep(forTimeInterval: 1.5)
                // Whether both fit depends on the line, the text size and the phone.
                let fitsBoth = idea(1, of: 5, in: app).exists
                if !hasLargeText {
                    XCTAssertTrue(fitsBoth, place)
                }
                openKeyboard(in: app)
                XCTAssertFalse(app.buttons[button].exists, place)
                XCTAssertFalse(idea(1, of: 5, in: app).exists, place)
                
                app.buttons["Dub, show reply ideas"].tap()
                XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 5), place)
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), place)
                checkNothingIsCovered(in: app, place, note: button)
                XCTAssertEqual(idea(1, of: 5, in: app).exists, fitsBoth, place + ", as before the field was tapped")
                if fitsBoth {
                    app.buttons["Put Dub away"].tap()
                    XCTAssertTrue(idea(1, of: 5, in: app).waitForNonExistence(timeout: 5), place)
                } else {
                    app.buttons["Dub, show reply ideas"].tap()
                    XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 5), place)
                    XCTAssertFalse(app.buttons[button].exists, place)
                    checkNothingIsCovered(in: app, place + ", the card")
                }
            }
        }
    }
    
    /// The hint is written on a keyboard too, which has to go with the menu, or there would be no room for the new idea.
    func testAskingOnItsSidePutsTheKeyboardAway() {
        for mood in ["first", "credits"] {
            let app = launch(moods: 5, mood: mood)
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 20))
            let credits = app.buttons["See credits"]
            if mood == "credits" {
                XCTAssertTrue(credits.waitForExistence(timeout: 10))
            }
            // While the phone turns.
            Thread.sleep(forTimeInterval: 1.5)
            // So that the line at the end is the new one.
            app.buttons["Put Dub away"].tap()
            XCTAssertTrue(idea(1, of: 5, in: app).waitForNonExistence(timeout: 5))
            XCTAssertTrue(credits.waitForNonExistence(timeout: 5))
            openKeyboard(in: app)
            field(in: app).typeText("ok")
            
            app.buttons["Dub, show reply ideas"].press(forDuration: 1)
            let hint = app.textFields["witly-shortcuts-hint"].firstMatch
            XCTAssertTrue(hint.waitForExistence(timeout: 5))
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the menu has no room beside the keyboard")
            hint.tap()
            hint.typeText("keep it kind")
            let send = app.buttons["Get ideas with this hint"].firstMatch
            XCTAssertGreaterThanOrEqual(send.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "not under the top bar")
            XCTAssertLessThanOrEqual(send.frame.maxY, app.keyboards.firstMatch.frame.minY + 0.5)
            send.tap()
            let answer = mood == "first" ? idea(1, of: 5, in: app) : credits
            XCTAssertTrue(answer.waitForExistence(timeout: 10), mood)
            XCTAssertFalse(hint.exists, mood)
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), mood)
            XCTAssertEqual((field(in: app).value as? String)?.lowercased(), "ok", "what was typed stays")
            checkNothingIsCovered(in: app, "after a hint, \(mood)", note: "See credits")
        }
    }
    
    /// While the hint has the place of the message field, VoiceOver must not find the field. It comes back with what was typed.
    func testTheMessageFieldIsNotFoundWhileAHintHasItsPlace() {
        let app = launch(moods: 5)
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 20))
        // While the phone turns.
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Put Dub away"].tap()
        XCTAssertTrue(idea(1, of: 5, in: app).waitForNonExistence(timeout: 5))
        openKeyboard(in: app)
        field(in: app).typeText("ok")
        
        app.buttons["Dub, show reply ideas"].press(forDuration: 1)
        let hint = app.textFields["witly-shortcuts-hint"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        hint.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        hint.typeText("keep it kind")
        Thread.sleep(forTimeInterval: 1)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "hint-in-place-of-field"
        picture.lifetime = .keepAlways
        add(picture)
        XCTAssertFalse(field(in: app).exists)
        XCTAssertFalse(app.buttons[A11yIdentifiers.roomScreen.composerToolbar.openComposeOptions].exists)
        
        app.buttons["Get ideas with this hint"].firstMatch.tap()
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
        XCTAssertTrue(field(in: app).waitForExistence(timeout: 5), "it is back")
        XCTAssertEqual((field(in: app).value as? String)?.lowercased(), "ok", "what was typed stays")
    }
    
    /// The same for the hint in the row under the card. The message field gives way to it, and is back afterwards.
    func testTheHintInTheRowOnItsSide() {
        for isSent in [false, true] {
            let place = isSent ? "after a hint" : "after Back"
            let app = launch(moods: 5)
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 20))
            // While the phone turns.
            Thread.sleep(forTimeInterval: 1.5)
            app.buttons["witly-dub-hint"].firstMatch.tap()
            let hint = app.textFields["witly-dub-hint_field"].firstMatch
            XCTAssertTrue(hint.waitForExistence(timeout: 5))
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            hint.typeText("keep it kind")
            Thread.sleep(forTimeInterval: 1)
            
            let send = app.buttons["witly-dub-hint_send"].firstMatch
            let back = app.buttons["witly-dub-back"].firstMatch
            for button in [send, back] {
                XCTAssertGreaterThanOrEqual(button.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "\(button) is under the top bar")
                XCTAssertLessThanOrEqual(button.frame.maxY, keyboard.frame.minY + 0.5, "\(button) is under the keyboard")
            }
            (isSent ? send : back).tap()
            XCTAssertTrue(hint.waitForNonExistence(timeout: 5), place)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), place)
            XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 10), place)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(field(in: app).isHittable, place)
            checkNothingIsCovered(in: app, place)
        }
    }
    
    /// Run it on the smallest iPhone too, where this is the least room that there is upright.
    func testANoteGivesWayToTheMessageField() {
        for (mood, button) in [("credits", "See credits"), ("failed", "Try again")] {
            for hasLargeText in [false, true] {
                let app = launch(moods: 5, mood: mood, hasLargeText: hasLargeText, hasLongIdea: true)
                XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 20))
                for hasKeyboard in [false, true] {
                    for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
                        XCUIDevice.shared.orientation = orientation
                        // While the phone turns.
                        Thread.sleep(forTimeInterval: 1.5)
                        if hasKeyboard {
                            openKeyboard(in: app)
                        }
                        let isOnSide = orientation == .landscapeLeft
                        let place = "\(mood), large text \(hasLargeText), on its side \(isOnSide), keyboard \(hasKeyboard)"
                        checkNothingIsCovered(in: app, place, note: button)
                        // With the keyboard on its side the note waits until that is gone.
                        if !isOnSide || !hasKeyboard {
                            XCTAssertTrue(app.buttons[button].isHittable, place)
                        }
                    }
                }
            }
        }
    }
    
    /// The made-up notice stays for an hour. It stands right above the card, and its button is the only way to put it away here.
    func testLowCreditsAreSaidOnce() {
        for hasLargeText in [false, true] {
            let app = launch(moods: 3, mood: "low", hasLargeText: hasLargeText)
            let credits = app.buttons["See credits"]
            XCTAssertTrue(credits.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["AI credits are running low"].exists)
            XCTAssertTrue(credits.isHittable)
            XCTAssertGreaterThanOrEqual(credits.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1)
            Thread.sleep(forTimeInterval: 1)
            let card = idea(1, of: 3, in: app).frame
            XCTAssertLessThanOrEqual(credits.frame.maxY, card.minY + 0.5)
            XCTAssertLessThan(card.minY - credits.frame.maxY, 24, "right above the card")
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "Credits-Low\(hasLargeText ? "-Large-Text" : "")"
            picture.lifetime = .keepAlways
            add(picture)
            
            credits.tap()
            XCTAssertTrue(credits.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            app.buttons["witly-mood-dry"].firstMatch.tap()
            XCTAssertTrue(idea(2, of: 4, in: app).waitForExistence(timeout: 10))
            XCTAssertFalse(credits.waitForExistence(timeout: 2), "not on every idea")
        }
    }
    
    // MARK: - Movements
    
    // Also for films: the idea comes three times, and each time a tap puts it into the field. Nothing here can say whether the messages
    // move only once, so look at the film for that.
    
    func testAnIdeaComesAndIsChosen() {
        checkAnIdeaIsChosen()
    }
    
    /// The keyboard leaves less there than the card and the field have taken.
    func testAnIdeaIsChosenWithTheLargestText() {
        checkAnIdeaIsChosen(hasLargeText: true)
    }
    
    /// On a small iPhone the same goes for usual text.
    func testALongIdeaIsChosen() {
        checkAnIdeaIsChosen(hasLongIdea: true)
    }
    
    func testAnIdeaIsChosenOnItsSide() {
        XCUIDevice.shared.orientation = .landscapeLeft
        checkAnIdeaIsChosen()
    }
    
    /// The card has room beside it, and the messages go down to the field.
    func testAnIdeaIsChosenWithTheKeyboardOpen() {
        checkAnIdeaIsChosen(hasKeyboard: true)
    }
    
    private func checkAnIdeaIsChosen(hasLargeText: Bool = false, hasLongIdea: Bool = false, hasKeyboard: Bool = false) {
        for _ in 0..<3 {
            let app = launch(moods: 5, hasLargeText: hasLargeText, hasLongIdea: hasLongIdea)
            XCTAssertTrue(idea(1, of: 5, in: app).waitForExistence(timeout: 20))
            if !hasLargeText {
                XCTAssertTrue(app.buttons["witly-mood-dry"].firstMatch.exists, "the moods come with the card")
            }
            if hasKeyboard {
                openKeyboard(in: app)
                XCTAssertTrue(idea(1, of: 5, in: app).exists, "the card has room above the keyboard")
            }
            Thread.sleep(forTimeInterval: 2)
            checkNothingIsCovered(in: app, "the idea is there")
            
            idea(1, of: 5, in: app).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            XCTAssertFalse(idea(1, of: 5, in: app).exists, "the card has gone")
            XCTAssertFalse((field(in: app).value as? String ?? "").isEmpty, "its words are in the field")
            Thread.sleep(forTimeInterval: 2)
            checkNothingIsCovered(in: app, "the idea is chosen")
        }
    }
    
    // MARK: - Helpers
    
    /// A message is a text view as well.
    private func field(in app: XCUIApplication) -> XCUIElement {
        app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
    }
    
    private func openKeyboard(in app: XCUIApplication) {
        if !app.keyboards.firstMatch.exists {
            field(in: app).tap()
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// The field is a whole line high and above the keyboard, and what stands over it is below the top bar.
    private func checkNothingIsCovered(in app: XCUIApplication, _ place: String, note button: String? = nil) {
        let field = field(in: app).frame
        let keyboard = app.keyboards.firstMatch
        XCTAssertLessThanOrEqual(field.maxY, (keyboard.exists ? keyboard.frame.minY : app.frame.maxY) + 0.5, "the field, \(place)")
        XCTAssertGreaterThanOrEqual(field.height, 20 - 0.5, "the field, \(place)")
        let top = app.navigationBars.firstMatch.frame.maxY
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'witly-idea-' AND identifier != 'witly-idea-peek'")).firstMatch
        if card.exists {
            XCTAssertGreaterThanOrEqual(card.frame.minY, top - 1, "the card, \(place)")
            XCTAssertLessThanOrEqual(card.frame.maxY, field.minY + 0.5, "the card, \(place)")
        }
        if let button, app.buttons[button].exists {
            XCTAssertGreaterThanOrEqual(app.buttons[button].frame.minY, top - 0.5, "the button, \(place)")
            XCTAssertLessThanOrEqual(app.buttons[button].frame.maxY, field.minY + 0.5, "the button, \(place)")
        }
    }
    
    private func launch(moods: Int, mood: String = "first", hasLargeText: Bool = false, hasLongIdea: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-moods",
                                 "WITLY_MOODS": "\(moods)", "WITLY_MOOD": mood, "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]
        if hasLargeText {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        if hasLongIdea {
            app.launchEnvironment["WITLY_IDEA"] = "long"
        }
        app.launch()
        return app
    }
    
    private func idea(_ number: Int, of count: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "witly-idea-\(number)-of-\(count)").firstMatch
    }
    
    private func checkNoNewIdea(in app: XCUIApplication, moods: Int, _ swipe: String) {
        // The made-up answer takes less.
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertTrue(idea(1, of: moods, in: app).exists, "\(swipe) with \(moods) moods")
    }
}
