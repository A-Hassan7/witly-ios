//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A chat that opens at a message, such as a source of Ask Witly, stays there until somebody scrolls. On made-up data, with the app's own list.
@MainActor
final class WitlySourceStaysUITests: XCTestCase {
    func testAChatStaysAtTheMessageItOpenedAt() {
        check(hasNewLook: true)
    }
    
    func testAChatStaysAtTheMessageItOpenedAtInTodaysLook() {
        check(hasNewLook: false)
    }
    
    // MARK: - Helpers
    
    private func check(hasNewLook: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        let isOn = hasNewLook ? "1" : "0"
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-source",
                                 "WITLY_LOOK": isOn, "WITLY_IDEA_CARD": isOn]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        
        let (source, newest) = (song(34, in: app), song(43, in: app))
        XCTAssertTrue(source.waitForExistence(timeout: 20))
        // Until the chat has come in.
        Thread.sleep(forTimeInterval: 1)
        let place = source.frame
        attach(app, "Source-Opened-\(hasNewLook ? "New" : "Today")")
        // What comes after it would be there after 1.3 seconds.
        Thread.sleep(forTimeInterval: 4)
        attach(app, "Source-Later-\(hasNewLook ? "New" : "Today")")
        XCTAssertTrue(source.exists, "The chat left the message")
        XCTAssertEqual(source.frame.midY, place.midY, accuracy: 2, "The message moved")
        XCTAssertFalse(newest.exists)
        
        // The user's own scrolling leads on to the newest message.
        for _ in 0..<5 where !(newest.exists && newest.isHittable) {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertTrue(newest.isHittable)
    }
    
    private func song(_ number: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Song \(number) for Friday")).firstMatch
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
