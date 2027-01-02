//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A held message over the chat, with its reactions above it and the card below. It takes pictures of every kind.
@MainActor
final class WitlyHeldMessageUITests: XCTestCase {
    func testEveryKindOfMessageHasItsPlace() {
        for message in ["theirs", "own", "photo", "voice", "top", "long", "more", "group", "failed"] {
            let app = launch(message)
            attach(app, message)
            checkPlaces(in: app, message)
        }
    }
    
    func testDarkAndLargerText() {
        for message in ["own", "theirs", "photo", "group", "voice"] {
            attach(launch(message, isDark: true), "\(message)-dark")
        }
        for message in ["own", "group", "voice", "long"] {
            let app = launch(message, textSize: "UICTContentSizeCategoryXXXL")
            attach(app, "\(message)-XXXL")
            checkPlaces(in: app, "\(message)-XXXL")
        }
    }
    
    func testTheLargestTextHasTheMenuAtTheBottom() {
        let app = launch("own", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        attach(app, "own-largest")
        XCTAssertFalse(message(in: app).exists)
        let places = ["Suggest", "Make", "GIFs and memes", "Reply"].map { sheet(in: app).buttons[$0].frame.minY }
        XCTAssertEqual(places, places.sorted(), "What Witly does comes first")
        XCTAssertFalse(places.contains(0), "All four are there")
        let edit = sheet(in: app).buttons[A11yIdentifiers.roomScreen.timelineItemActionMenuAction.edit]
        XCTAssertTrue(edit.label.contains("min left"), edit.label)
    }
    
    func testTheLargestTextHasTheSameRowsForAPhoto() {
        let app = launch("photo", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        attach(app, "photo-largest")
        let heights = ["Suggest", "Make", "Reply", "Save", "Forward"].map { sheet(in: app).buttons[$0].frame.height }
        XCTAssertGreaterThan(heights.min() ?? 0, 0, "All are there")
        XCTAssertEqual(heights.min() ?? 0, heights.max() ?? 0, accuracy: 1)
        sheet(in: app).swipeUp()
        Thread.sleep(forTimeInterval: 1)
        attach(app, "photo-largest-below")
    }
    
    func testAGroupHasThreeTiles() {
        let app = launch("group")
        let tiles = ["Suggest", "Make", "GIFs and memes"].map { card(in: app).buttons[$0] }
        XCTAssertTrue(tiles.allSatisfy(\.isHittable))
        XCTAssertEqual(Set(tiles.map { $0.frame.minY.rounded() }).count, 1, "They stand beside each other")
    }
    
    func testAVoiceMessageHasSuggestAndGIFs() {
        let app = launch("voice")
        XCTAssertTrue(card(in: app).buttons["Suggest"].isHittable)
        XCTAssertTrue(card(in: app).buttons["GIFs and memes"].isHittable)
        XCTAssertFalse(card(in: app).buttons["Make"].exists)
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
        XCTAssertTrue(app.buttons["View source"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "theirs-more")
        // The last row stands on the card with all of its height, so nothing is cut off.
        XCTAssertLessThanOrEqual(app.buttons["View source"].frame.maxY, card(in: app).frame.maxY + 0.5)
        XCTAssertLessThanOrEqual(card(in: app).frame.maxY, app.frame.maxY + 0.5)
        XCTAssertLessThanOrEqual(card(in: app).frame.minY, top + 1, "It only moves up")
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(card(in: app).frame.minY, top, accuracy: 1, "It is back where it was")
    }
    
    func testATapBesideTheCardClosesIt() {
        let app = launch("theirs")
        tapBesideTheCard(in: app)
        XCTAssertFalse(app.buttons["Reply"].exists)
    }
    
    func testOneFingerHoldsSlidesAndChooses() {
        let app = launch("theirs")
        let more = app.buttons["More"].frame
        tapBesideTheCard(in: app)
        
        let held = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "telling him")).firstMatch
        let start = held.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: more.midX, dy: more.midY))
        start.press(forDuration: 1.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["Report message"].waitForExistence(timeout: 5), "It lifted over More")
    }
    
    func testAFingerThatOnlyHoldsLeavesTheCardOpen() {
        let app = launch("theirs")
        tapBesideTheCard(in: app)
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "telling him")).firstMatch.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons["Reply"].exists)
    }
    
    func testHoldingALinkOrCodeOpensOnlyTheCard() {
        for (message, words) in [("link", "example.com/karaoke"), ("code", "sing(louder: true)")] {
            let app = launch(message)
            tapBesideTheCard(in: app)
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch.press(forDuration: 1.5)
            XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5), "\(message): the card")
            Thread.sleep(forTimeInterval: 1)
            attach(app, "\(message)-held")
            XCTAssertEqual(app.state, .runningForeground, "\(message): lifting the finger opens no page")
            XCTAssertTrue(self.message(in: app).exists, message)
            XCTAssertFalse(app.buttons["Open Link"].exists, "\(message): the menu of iOS")
            XCTAssertEqual(app.buttons.matching(identifier: "Copy").count, 1, "\(message): only Copy of the card")
        }
    }
    
    func testATapOnALinkOpensIt() {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.terminate()
        defer { safari.terminate() }
        let app = launch("link")
        tapBesideTheCard(in: app)
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "example.com/karaoke")).firstMatch.tap()
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20))
    }
    
    func testDeleteAsksFirst() {
        let app = launch("own")
        app.buttons["Delete for everyone"].tap()
        XCTAssertTrue(app.alerts["Delete for everyone?"].waitForExistence(timeout: 5))
    }
    
    // MARK: - Helpers
    
    /// Not at the lower edge, where iOS waits for a swipe and can keep a tap to itself.
    private func tapBesideTheCard(in app: XCUIApplication, line: UInt = #line) {
        // If it stays, that makes the next ones act on another page, as a press on the message does while the menu is still there.
        continueAfterFailure = false
        let card = card(in: app).frame
        XCTAssertLessThan(card.maxX, app.frame.width * 0.95 - 5, "There is room beside it", line: line)
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: app.frame.width * 0.95, dy: card.midY)).tap()
        XCTAssertTrue(message(in: app).waitForNonExistence(timeout: 5), line: line)
    }
    
    private func message(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-held_message"].firstMatch
    }
    
    private func reactions(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-held_message-reactions"].firstMatch
    }
    
    private func card(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[A11yIdentifiers.roomScreen.timelineItemActionMenu].firstMatch
    }
    
    /// What scrolls in the menu at the bottom. Empty elements can have its identifier as well, and come first.
    private func sheet(in app: XCUIApplication) -> XCUIElement {
        app.scrollViews[A11yIdentifiers.roomScreen.timelineItemActionMenu].firstMatch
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
