//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Send with the name of a chat on it, on made-up data: the picture is in that chat, once, without Element's preview.
/// From the page for popular ones: `WitlyPopularUITests`.
@MainActor
final class WitlySendAtOnceUITests: XCTestCase {
    func testTheCardInTheChat() {
        let app = open("creation-ready")
        let send = app.buttons["witly-creation-card-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        send.doubleTap()
        Self.assertIsSentOnce(in: app)
        XCTAssertTrue(send.waitForNonExistence(timeout: 5), "The card goes once it is sent.")
        attach(app, "Sent-From-Card")
    }
    
    func testTheSheetOfTheCard() {
        let app = open("creation-ready")
        openSheet(app)
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertEqual(send.label, "Send to Priya")
        send.doubleTap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
        Self.assertIsSentOnce(in: app)
        attach(app, "Sent-From-Sheet")
    }
    
    /// Over the inbox, so the chat opens too.
    func testYourCreation() {
        let app = open("app-creation")
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        XCTAssertEqual(send.label, "Send to Priya")
        send.doubleTap()
        Self.assertIsSentOnce(in: app)
        attach(app, "Sent-From-Your-Creation")
    }
    
    func testAnotherChat() {
        let app = open("app-creation")
        let another = app.buttons["Send to another chat"]
        XCTAssertTrue(another.waitForExistence(timeout: 20))
        another.tap()
        let chat = Self.chatToPick("Mum", in: app)
        XCTAssertTrue(chat.waitForExistence(timeout: 10))
        attach(app, "Choose-Another-Chat")
        chat.tap()
        XCTAssertTrue(chat.waitForNonExistence(timeout: 5))
        let send = app.buttons["witly-creation-send"]
        XCTAssertEqual(send.label, "Send to Mum", "Nothing is sent yet, and the page is still there.")
        attach(app, "Another-Chat-Chosen")
        send.tap()
        Self.assertIsSentOnce(in: app)
        attach(app, "Sent-To-Another-Chat")
    }
    
    func testOneThatFailsStandsInTheChat() {
        let app = open("creation-ready", setting: ["WITLY_SEND": "failed"])
        let send = app.buttons["witly-creation-card-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        send.tap()
        Self.assertIsSentOnce(in: app)
        let isNotSent = NSPredicate(format: "label CONTAINS 'Not sent'")
        XCTAssertTrue(app.descendants(matching: .any).matching(isNotSent).firstMatch.waitForExistence(timeout: 5))
        attach(app, "Not-Sent")
    }
    
    /// The first frames are those of one message on an iPhone, as a test run saw them.
    func testCountingMessages() {
        let message = CGRect(x: 81, y: 442.33, width: 300, height: 300.33663)
        let picture = CGRect(x: 81, y: 442.33, width: 300, height: 300.337)
        let chat = CGRect(x: 0, y: 0, width: 402, height: 874)
        let second = message.offsetBy(dx: 0, dy: -304)
        XCTAssertEqual(Self.messages(among: []), [])
        XCTAssertEqual(Self.messages(among: [message]).count, 1)
        XCTAssertEqual(Self.messages(among: [chat, message, picture]).count, 1)
        XCTAssertEqual(Self.messages(among: [chat, message, picture, second, picture.offsetBy(dx: 0, dy: -304)]).count, 2)
    }
    
    // MARK: - Helpers
    
    /// A row of the chat picker, which is a switch and not a button.
    static func chatToPick(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: A11yIdentifiers.roomSelectionScreen.roomName(name)).firstMatch
    }
    
    /// For every way to send.
    static func assertIsSentOnce(in app: XCUIApplication, line: UInt = #line) {
        assertAreSent(1, in: app, line: line)
    }
    
    /// - Parameter count: how many pictures the chat has.
    static func assertAreSent(_ count: Int, in app: XCUIApplication, line: UInt = #line) {
        let pictures = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Photo'"))
        XCTAssertTrue(pictures.firstMatch.waitForExistence(timeout: 15), "It is in the chat.", line: line)
        // Long enough for one too many.
        RunLoop.current.run(until: .now.addingTimeInterval(3))
        let messages = messages(among: pictures.allElementsBoundByIndex.map(\.frame))
        XCTAssertEqual(messages.count, count, line: line)
        XCTAssertLessThan(messages.map(\.maxY).max() ?? .infinity, app.windows.firstMatch.frame.maxY, "It is in sight.", line: line)
        XCTAssertFalse(app.buttons[A11yIdentifiers.mediaUploadPreviewScreen.send].exists, "Element's preview stays away.", line: line)
    }
    
    /// One frame for each message. The picture, its message and what is around them can all be there, one inside the other, and their
    /// edges differ by a rounding error. Two messages are never inside each other.
    private static func messages(among frames: [CGRect]) -> [CGRect] {
        var messages: [CGRect] = []
        for frame in frames.sorted(by: { $0.width * $0.height < $1.width * $1.height }) {
            let withSlack = frame.insetBy(dx: -1, dy: -1)
            if !messages.contains(where: { withSlack.contains($0) }) {
                messages.append(frame)
            }
        }
        return messages
    }
    
    private func openSheet(_ app: XCUIApplication) {
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'ready'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
    }
    
    private func open(_ screen: String, setting: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
            .merging(["WITLY_CREATIONS", "WITLY_IDEA_CARD", "WITLY_LOOK"].map { ($0, "1") }) { $1 }
            .merging(setting) { $1 }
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
