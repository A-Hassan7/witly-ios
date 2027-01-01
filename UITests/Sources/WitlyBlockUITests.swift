//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Block and Unblock on made-up data, where the bridges are invented too: nothing is sent to anybody. Run it on an iPhone.
@MainActor
final class WitlyBlockUITests: XCTestCase {
    private let onlyInWitly = "You won’t see their messages in Witly. They may still be able to message and call you on WhatsApp."
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
    }
    
    func testBlockAndUnblockInAChatBetweenTwo() {
        let app = launch("chatInfoApp")
        let row = blockRow(in: app)
        XCTAssertTrue(row.label.contains("Also blocks them on WhatsApp."), row.label)
        row.tap()
        
        answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
        wait(for: row, toSay: "They won’t be able to message or call you on WhatsApp.")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Blocked in Witly and WhatsApp"].firstMatch.exists)
        attach(app, "blocked")
        XCTAssertTrue(undo(in: app).waitForNonExistence(timeout: 10))
        
        row.tap()
        answer(in: app, "You’ll see new messages from them again. Also unblocks them on WhatsApp.", with: "Unblock")
        wait(for: row, toSay: "Also blocks them on WhatsApp.")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    func testUndoInAChatBetweenTwo() {
        let app = launch("chatInfoApp")
        let row = blockRow(in: app)
        row.tap()
        answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
        XCTAssertTrue(undo(in: app).waitForExistence(timeout: 20))
        undo(in: app).tap()
        wait(for: row, toSay: "Also blocks them on WhatsApp.")
        XCTAssertFalse(undo(in: app).exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    func testABridgeThatRefuses() {
        let app = launch("chatInfoApp", ["WITLY_BRIDGE": "refuses"])
        let row = blockRow(in: app)
        row.tap()
        answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
        
        let alert = app.alerts["Blocked only in Witly"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        XCTAssertTrue(alert.staticTexts[onlyInWitly].exists)
        XCTAssertFalse(undo(in: app).exists)
        attach(app, "refused")
        alert.buttons.firstMatch.tap()
        wait(for: row, toSay: "Only in Witly")
        XCTAssertTrue(row.label.contains("Unblock this person"), row.label)
    }
    
    /// Somebody in a group is only blocked in Witly.
    func testAPersonInAGroup() {
        let app = launch("person", ["WITLY_CHAT_INFO": "1"])
        let block = scroll(to: app.buttons["room_member_details-ignore"].firstMatch, in: app)
        XCTAssertTrue(block.isHittable)
        XCTAssertTrue(block.label.contains("Only in Witly. This won’t change anything in WhatsApp."), block.label)
        XCTAssertFalse(block.label.contains("Also"), block.label)
        attach(app, "group")
        
        block.tap()
        app.alerts.firstMatch.buttons["Block"].firstMatch.tap()
        XCTAssertTrue(undo(in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Blocked only in Witly"].firstMatch.exists)
        undo(in: app).tap()
        wait(for: block, toSay: "This won’t change anything in WhatsApp.")
    }
    
    /// "Decline and block in Witly" in the question about an invitation.
    func testAnInvitation() {
        let app = launch("requests_join")
        let button = app.buttons["witly-requests-decline_and_block"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(undo(in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Blocked only in Witly"].firstMatch.exists)
        attach(app, "invitation")
        undo(in: app).tap()
        XCTAssertTrue(undo(in: app).waitForNonExistence(timeout: 2))
    }
    
    func testBlockedPeople() {
        let app = launch("blockedInApps")
        for (name, place) in [("Nadia", "Also on WhatsApp"), ("Omar", "Only in Witly"), ("Theo", "Blocked in WhatsApp"),
                              ("Vera", "Only in Witly"), ("Robin Vale", "Blocked from Witly on ")] {
            wait(for: person(name, in: app), toSay: place)
        }
        XCTAssertTrue(app.staticTexts["Changes you make in Instagram don’t show here."].firstMatch.exists)
        attach(app, "people")
        
        person("Omar", in: app).tap()
        answer(in: app, "You’ll see new messages from them again.", with: "Unblock")
        XCTAssertTrue(person("Omar", in: app).waitForNonExistence(timeout: 20))
        
        person("Nadia", in: app).tap()
        answer(in: app, "You’ll see new messages from them again. Also unblocks them on WhatsApp.", with: "Unblock")
        XCTAssertTrue(person("Nadia", in: app).waitForNonExistence(timeout: 20))
        XCTAssertTrue(person("Theo", in: app).exists)
    }
    
    /// They stay in the list, with where they are still blocked.
    func testAnUnblockThatIsNotConfirmed() {
        let app = launch("blockedInApps", ["WITLY_BRIDGE": "refuses"])
        wait(for: person("Nadia", in: app), toSay: "Also on WhatsApp")
        person("Nadia", in: app).tap()
        answer(in: app, "You’ll see new messages from them again. Also unblocks them on WhatsApp.", with: "Unblock")
        
        let alert = app.alerts["Unblocked only in Witly"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        XCTAssertTrue(alert.staticTexts["They may still be blocked on WhatsApp. You can try again in Blocked people."].exists)
        attach(app, "unblock-refused")
        alert.buttons.firstMatch.tap()
        wait(for: person("Nadia", in: app), toSay: "Blocked in WhatsApp")
        XCTAssertTrue(person("Nadia", in: app).label.contains("Unblock"))
    }
    
    /// Somebody who is only blocked in the other app is missing then, and the page says so.
    func testAppsThatCannotBeAsked() {
        let missing = "Couldn’t check WhatsApp and Instagram"
        let note = "People blocked there may be missing here."
        var app = launch("blockedInApps", ["WITLY_BRIDGE": "silent"])
        wait(for: person("Nadia", in: app), toSay: "Couldn’t check WhatsApp")
        XCTAssertFalse(person("Theo", in: app).exists)
        let foot = app.staticTexts.matching(.init(format: "label CONTAINS %@ AND label CONTAINS %@", missing + ".", note)).firstMatch
        XCTAssertTrue(foot.exists)
        attach(app, "unchecked")
        
        app = launch("blockedNobody", ["WITLY_BRIDGE": "silent"])
        let title = app.descendants(matching: .any).matching(.init(format: "label CONTAINS %@", missing)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any).matching(.init(format: "label CONTAINS %@", note)).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(.init(format: "label CONTAINS 'Nobody blocked'")).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(.init(format: "label CONTAINS %@", missing + ".")).firstMatch.exists, "A title")
        attach(app, "unchecked-nobody")
    }
    
    // MARK: - Helpers
    
    private func blockRow(in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.buttons["witly-chat_info-mute"].firstMatch.waitForExistence(timeout: 20))
        let row = scroll(to: app.buttons["witly-chat_info-block"].firstMatch, in: app)
        XCTAssertTrue(row.isHittable)
        return row
    }
    
    private func undo(in app: XCUIApplication) -> XCUIElement {
        app.buttons["witly-undo"].firstMatch
    }
    
    private func person(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(.init(format: "label BEGINSWITH %@", name)).firstMatch
    }
    
    private func answer(in app: XCUIApplication, _ question: String, with button: String) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertTrue(alert.staticTexts[question].exists, alert.debugDescription)
        alert.buttons[button].firstMatch.tap()
    }
    
    /// The bridge has up to ten seconds.
    private func wait(for element: XCUIElement, toSay text: String) {
        let says = XCTNSPredicateExpectation(predicate: .init(format: "exists == true AND label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [says], timeout: 25), .completed, "\(text): \(element.debugDescription)")
    }
    
    private func scroll(to element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 2), element.isHittable { break }
            app.swipeUp()
        }
        return element
    }
    
    private func launch(_ screen: String, _ settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_REDESIGN": "1", "WITLY_BLOCK": "1"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "block-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
