//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "Why these replies?" in the new look, on made-up data: each note with its own source, and the way to a message and back.
@MainActor
final class WitlyKnowsWhyUITests: XCTestCase {
    /// Each screen with a text that only it has. The locked one has none from behind the lock.
    private let states = [
        ("why", "What shaped the ideas?"),
        ("why-group", "About this group"),
        ("why-messages", "Witly used recent messages."),
        ("why-loading", "Loading…"),
        ("why-offline", "Try again"),
        ("why-failed", "Try again")
    ]
    
    func testPicturesInLight() {
        // It starts the app for each state.
        executionTimeAllowance = 240
        takePictures(isDark: false)
    }
    
    func testPicturesInDark() {
        // It starts the app for each state.
        executionTimeAllowance = 240
        takePictures(isDark: true)
    }
    
    func testPicturesWithTheLargestText() {
        let app = launch("why", isDark: true, size: "UICTContentSizeCategoryAccessibilityXXXL", colour: "mint")
        XCTAssertTrue(element("What shaped the ideas?", in: app).waitForExistence(timeout: 20))
        attach(app, "why-Largest")
        app.swipeUp()
        attach(app, "why-Largest-Further")
        app.swipeUp()
        attach(app, "why-Largest-End")
    }
    
    func testNothingShowsBehindTheLock() {
        for isDark in [false, true] {
            let app = launch("why-locked", isDark: isDark)
            Thread.sleep(forTimeInterval: 4)
            attach(app, "why-locked-\(isDark ? "Dark" : "Light")")
            for hidden in ["Friday is karaoke night.", "What shaped the ideas?", "Keep it friendly and short."] {
                XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", hidden)).firstMatch.exists)
            }
        }
    }
    
    /// Each kind of source, and never two at a time.
    func testEachNoteShowsItsOwnSource() {
        for isDark in [false, true] {
            let app = launch("why", isDark: isDark)
            let steps = [
                ("Friday is karaoke night.", "“so. karaoke friday”", true),
                ("Jonah wants the whole song.", "“the WHOLE thing”", true),
                ("Keep it friendly and short.", "Your rules", true),
                ("You met at a karaoke night.", "“so. karaoke friday”", true),
                ("Priya likes a dry joke.", "No saved source for this note.", false),
                ("You usually offer to sing together.", "This message is no longer available.", false),
                ("My oldest friend.", "In your words", true)
            ]
            for (index, (title, source, opens)) in steps.enumerated() {
                let note = note(title, in: app)
                XCTAssertTrue(note.waitForExistence(timeout: 20), title)
                XCTAssertEqual(note.value as? String, "Collapsed")
                bringIntoView(note, in: app)
                note.tap()
                
                let button = app.buttons["witly-why-source"].firstMatch
                if opens {
                    XCTAssertTrue(button.waitForExistence(timeout: 5), "\(title) has no source")
                    XCTAssertTrue(button.label.contains(source), "\(button.label) isn't \(source)")
                } else {
                    XCTAssertTrue(element(source, in: app).waitForExistence(timeout: 5), "\(title) doesn't say that there is no source")
                    XCTAssertFalse(button.exists, "There is nothing to open")
                }
                if title == "You met at a karaoke night." {
                    XCTAssertTrue(note.label.contains("you sang the last song together."), "Its second text is missing")
                }
                XCTAssertEqual(note.value as? String, "Expanded")
                XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier == 'witly-why-note' AND value == 'Expanded'")).count, 1)
                attach(app, "why-source-\(index)-\(isDark ? "Dark" : "Light")")
            }
        }
    }
    
    /// The older messages open in the place of the button, for this note only.
    func testOlderMessagesOpenInPlace() {
        for isDark in [false, true] {
            let app = launch("why", isDark: isDark)
            let note = note("Jonah wants the whole song.", in: app)
            XCTAssertTrue(note.waitForExistence(timeout: 20))
            note.tap()
            let showMore = app.buttons["witly-why-show_more"].firstMatch
            XCTAssertTrue(showMore.waitForExistence(timeout: 5))
            XCTAssertEqual(showMore.label, "Show 3 more")
            let messages = app.buttons.matching(identifier: "witly-why-source")
            XCTAssertEqual(messages.count, 1)
            attach(app, "why-older-closed-\(isDark ? "Dark" : "Light")")
            
            bringIntoView(showMore, in: app)
            showMore.tap()
            XCTAssertTrue(messages.element(boundBy: 3).waitForExistence(timeout: 5))
            XCTAssertFalse(showMore.exists)
            for (index, text) in ["the WHOLE thing", "bohemian rhapsody", "i'm listening", "karaoke friday"].enumerated() {
                XCTAssertTrue(messages.element(boundBy: index).label.contains(text), "\(messages.element(boundBy: index).label) isn't \(text)")
            }
            attach(app, "why-older-open-\(isDark ? "Dark" : "Light")")
            
            if !note.isHittable {
                app.swipeDown()
            }
            note.tap()
            note.tap()
            XCTAssertTrue(showMore.waitForExistence(timeout: 5), "Opened again it shows the newest only")
        }
    }
    
    func testASlowDragPressesNothing() {
        let app = launch("why")
        let note = note("Friday is karaoke night.", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 20))
        for distance in [30, -30] as [CGFloat] {
            let start = note.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: 0.5))
            start.press(forDuration: 0.6, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: 20, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(note.value as? String, "Collapsed", "Dragging by \(Int(distance)) points pressed it")
        }
    }
    
    /// In the whole app, as only that has a chat to open. The message has a line around it, and Back returns to the same open note.
    func testAMessageOpensOnTopAndBackReturnsToItsNote() {
        for isDark in [false, true] {
            let app = launch("chat", isDark: isDark, more: ["WITLY_BAR": "1", "WITLY_IDEA_CARD": "1", "WITLY_IN_CHAT": "1"])
            let options = app.buttons["Chat options"].firstMatch
            XCTAssertTrue(options.waitForExistence(timeout: 20))
            options.tap()
            let page = app.buttons["Witly in this chat"].firstMatch
            XCTAssertTrue(page.waitForExistence(timeout: 5))
            page.tap()
            let why = app.buttons["witly-in_chat-why"].firstMatch
            XCTAssertTrue(why.waitForExistence(timeout: 5))
            why.tap()
            
            let note = note("Your oldest friend", in: app)
            XCTAssertTrue(note.waitForExistence(timeout: 10))
            bringIntoView(note, in: app)
            note.tap()
            let source = app.buttons["witly-why-source"].firstMatch
            XCTAssertTrue(source.waitForExistence(timeout: 5))
            XCTAssertTrue(source.label.contains("karaoke friday"))
            source.tap()
            
            XCTAssertTrue(options.waitForExistence(timeout: 10), "The chat is on top")
            XCTAssertFalse(source.exists)
            // At once, as the line fades after two seconds.
            attach(app, "why-message-\(isDark ? "Dark" : "Light")")
            Thread.sleep(forTimeInterval: 3)
            attach(app, "why-message-later-\(isDark ? "Dark" : "Light")")
            
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(source.waitForExistence(timeout: 10), "The same note is still open")
            XCTAssertEqual(note.value as? String, "Expanded")
        }
    }
    
    // MARK: - Helpers
    
    private func takePictures(isDark: Bool) {
        for (screen, text) in states {
            let app = launch(screen, isDark: isDark)
            XCTAssertTrue(element(text, in: app).waitForExistence(timeout: 20), "\(screen) has no \(text)")
            attach(app, "\(screen)-\(isDark ? "Dark" : "Light")")
        }
    }
    
    private func note(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'witly-why-note' AND label BEGINSWITH %@", title)).firstMatch
    }
    
    private func bringIntoView(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !element.isHittable {
            app.swipeUp()
        }
    }
    
    private func element(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
    }
    
    private func launch(_ screen: String, isDark: Bool = false, size: String = "UICTContentSizeCategoryL", colour: String = "coral",
                        more: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_KNOWS": "1", "WITLY_DARK": isDark ? "1" : "0", "WITLY_COLOUR": colour].merging(more) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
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
