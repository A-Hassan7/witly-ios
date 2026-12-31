//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Inviting people, and those who ask to join, in the new look on made-up data.
@MainActor
final class WitlyInviteUITests: XCTestCase {
    /// Look at the picture: both have the sign for a person, and not the "W" of an ID that nobody sees. A test can't see that, as the picture is
    /// no part of what the row says. `WitlyGroupTests` checks the rule. VoiceOver has to say the number or "Unknown person", and never the ID.
    func testSomebodyWithoutANameIsCalledByTheNumberOrUnknown() {
        let app = launch("invitePeople")
        for name in ["+44 7700 900142", "Unknown person"] {
            let person = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(person.waitForExistence(timeout: 20), name)
        }
        attach(app, "Invite-People")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'whatsapp_'")).firstMatch.exists)
    }
    
    /// Look at the picture: no hyphen may stand where the address under Ines goes on to the next line.
    func testTheAddressOfSomebodyChosenIsReadWhole() {
        let app = launch("invitePeopleChosen")
        let chip = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Ines' AND label CONTAINS '@ines:example.com'")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 20))
        attach(app, "Invite-People-Chosen")
    }
    
    func testTheBannerForThoseWhoAskToJoin() {
        let app = launch("chat-names-join")
        XCTAssertTrue(app.staticTexts["Unknown person and 1 other want to join this chat"].firstMatch.waitForExistence(timeout: 20))
        attach(app, "Join-Banner")
        XCTAssertTrue(app.staticTexts["I"].firstMatch.exists, "Ines has a letter")
        XCTAssertFalse(app.staticTexts["O"].exists, "Nothing says who Omar is, so neither does the picture")
    }
    
    // MARK: - Helpers
    
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_CHAT_INFO": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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
