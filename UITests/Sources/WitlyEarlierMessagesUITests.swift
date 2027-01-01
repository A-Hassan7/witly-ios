//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A chat has all its messages, also when the earlier ones load while its list is still being made. On made-up data, with the app's own list.
@MainActor
final class WitlyEarlierMessagesUITests: XCTestCase {
    func testAChatOpensWithItsEarlierMessages() {
        check(hasNewLook: true)
    }
    
    func testAChatOpensWithItsEarlierMessagesInTodaysLook() {
        check(hasNewLook: false)
    }
    
    // MARK: - Helpers
    
    private func check(hasNewLook: Bool) {
        continueAfterFailure = false
        let app = XCUIApplication()
        let isOn = hasNewLook ? "1" : "0"
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-earlier",
                                 "WITLY_LOOK": isOn, "WITLY_IDEA_CARD": isOn]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        
        XCTAssertTrue(message("ok but who's telling him", in: app).waitForExistence(timeout: 20), "the newest message")
        let earlier = message("of course he has", in: app)
        let isThere = earlier.waitForExistence(timeout: 5)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Earlier-Messages-\(hasNewLook ? "New" : "Today")"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(isThere, "Only the newest message is there")
        XCTAssertFalse(message("Catching up on older messages", in: app).exists, "The chat still says that it loads")
    }
    
    private func message(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
}
