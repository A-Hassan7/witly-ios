//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A held message over the chat, with its reactions above it and the card below. It takes pictures of every kind.
@MainActor
final class WitlyHeldMessageUITests: XCTestCase {
    func testEveryKindOfMessageHasItsPlace() {
        for message in ["theirs", "own", "photo", "voice", "top", "long", "more", "failed"] {
            let app = launch(message)
            attach(app, message)
            checkPlaces(in: app, message)
        }
    }
    
    func testDarkAndLargerText() {
        attach(launch("own", isDark: true), "own-dark")
        let app = launch("own", textSize: "UICTContentSizeCategoryXXXL")
        attach(app, "own-XXXL")
        checkPlaces(in: app, "own-XXXL")
    }
    
    func testTheLargestTextHasTheMenuAtTheBottom() {
        let app = launch("own", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        attach(app, "own-largest")
        XCTAssertFalse(message(in: app).exists)
    }
    
    func testAPhotoHasSaveInPlaceOfCopy() {
        let app = launch("photo")
        let rows = ["Reply", "Save", "Forward"].map { app.buttons[$0].frame.minY }
        XCTAssertEqual(rows, rows.sorted())
        XCTAssertTrue(app.buttons["Save"].isHittable)
        XCTAssertFalse(app.buttons["Copy"].exists)
    }
    
    func testMoreAndBack() {
        let app = launch("theirs")
        let top = card(in: app).frame.minY
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Report message"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Reply"].exists)
        XCTAssertEqual(card(in: app).frame.minY, top, accuracy: 1, "The card keeps its upper edge")
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
    }
    
    func testATapBesideTheCardClosesIt() {
        let app = launch("theirs")
        app.coordinate(withNormalizedOffset: .init(dx: 0.95, dy: 0.97)).tap()
        XCTAssertTrue(message(in: app).waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Reply"].exists)
    }
    
    func testOneFingerHoldsSlidesAndChooses() {
        let app = launch("theirs")
        let more = app.buttons["More"].frame
        app.coordinate(withNormalizedOffset: .init(dx: 0.95, dy: 0.97)).tap()
        XCTAssertTrue(message(in: app).waitForNonExistence(timeout: 5))
        
        let held = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "telling him")).firstMatch
        let start = held.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: more.midX, dy: more.midY))
        start.press(forDuration: 1.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["Report message"].waitForExistence(timeout: 5), "It lifted over More")
    }
    
    func testAFingerThatOnlyHoldsLeavesTheCardOpen() {
        let app = launch("theirs")
        app.coordinate(withNormalizedOffset: .init(dx: 0.95, dy: 0.97)).tap()
        XCTAssertTrue(message(in: app).waitForNonExistence(timeout: 5))
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "telling him")).firstMatch.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons["Reply"].exists)
    }
    
    func testDeleteAsksFirst() {
        let app = launch("own")
        app.buttons["Delete for everyone"].tap()
        XCTAssertTrue(app.alerts["Delete for everyone?"].waitForExistence(timeout: 5))
    }
    
    // MARK: - Helpers
    
    private func message(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-held_message"].firstMatch
    }
    
    private func reactions(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-held_message-reactions"].firstMatch
    }
    
    private func card(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[A11yIdentifiers.roomScreen.timelineItemActionMenu].firstMatch
    }
    
    private func checkPlaces(in app: XCUIApplication, _ name: String) {
        let (message, card) = (message(in: app).frame, card(in: app).frame)
        XCTAssertGreaterThanOrEqual(card.minY, message.maxY - 1, name)
        XCTAssertLessThanOrEqual(card.maxY, app.frame.maxY + 0.5, name)
        // One that wasn't sent takes none.
        if name != "failed" {
            let reactions = reactions(in: app).frame
            XCTAssertGreaterThan(reactions.minY, 0, name)
            XCTAssertLessThanOrEqual(reactions.maxY, message.minY + 1, name)
        }
    }
    
    private func launch(_ message: String, textSize: String = "UICTContentSizeCategoryL", isDark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "message", "WITLY_MESSAGE": message, "WITLY_DARK": isDark ? "1" : "0"]
            .merging(["WITLY_LOOK", "WITLY_IDEA_CARD", "WITLY_MAKE", "WITLY_MESSAGE_MENU", "WITLY_HELD_MESSAGE"].map { ($0, "1") }) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        XCTAssertTrue(card(in: app).waitForExistence(timeout: 20), message)
        // Until everything stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Held-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
