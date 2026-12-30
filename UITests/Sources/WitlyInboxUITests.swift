//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The new inbox: "Show all chats" with the largest text, where it starts below the end of the screen, and the search tab.
@MainActor
final class WitlyInboxUITests: XCTestCase {
    func testShowAllChatsCanBeReachedAboveTheBar() {
        for screen in ["inbox_only_requests", "inbox_only_requests_muted"] {
            checkShowAll(in: launch(screen, hasBar: true), hasBar: true, name: "\(screen)-Bar")
        }
    }
    
    func testShowAllChatsCanBeReachedWithoutTheBar() {
        for screen in ["inbox_only_requests", "inbox_only_requests_muted"] {
            checkShowAll(in: launch(screen, hasBar: false), hasBar: false, name: screen)
        }
    }
    
    /// The same button in the whole app, where no chat is both a group and a favourite.
    func testShowAllChatsCanBeReachedInTheWholeApp() {
        let app = launch("app", hasBar: true)
        // Favourites or Favorites.
        for filter in ["Groups", "Favo"] {
            let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", filter)).firstMatch
            XCTAssertTrue(chip.waitForExistence(timeout: 20))
            chip.tap()
        }
        checkShowAll(in: app, hasBar: true, name: "app-Bar")
    }
    
    /// From iOS 26 search is a tab of its own. Before, the field is at the top of Chats.
    func testSearchTabFindsChatsByName() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("There is no search tab") }
        let app = launch("app", hasBar: true, hasLargeText: false)
        let tab = app.buttons["Search chats"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        attach(app, "Find-All")
        
        field.tap()
        field.typeText("karoke")
        XCTAssertTrue(app.staticTexts["No “karoke”"].waitForExistence(timeout: 10))
        attach(app, "Find-Nothing")
        app.buttons["witly-inbox-ask_instead"].firstMatch.tap()
        let isTyped = NSPredicate(format: "value == %@", "karoke")
        let question = app.textViews.matching(isTyped).firstMatch
        let isThere = question.waitForExistence(timeout: 10) || app.textFields.matching(isTyped).firstMatch.exists
        attach(app, "Find-Ask")
        XCTAssertTrue(isThere)
    }
    
    /// A chat that was found opens in Chats, and Back leads to all chats there.
    func testAChatThatWasFoundOpensInChats() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("There is no search tab") }
        let app = launch("app", hasBar: true, hasLargeText: false)
        let tab = app.buttons["Search chats"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("kofi")
        let kofi = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Kofi")).firstMatch
        XCTAssertTrue(kofi.waitForExistence(timeout: 10))
        attach(app, "Find-Kofi")
        kofi.tap()
        
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        attach(app, "Find-Chat")
        back.tap()
        XCTAssertTrue(app.buttons["Unread"].firstMatch.waitForExistence(timeout: 10))
        // Not only the one that was found.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Priya")).firstMatch.waitForExistence(timeout: 10))
        attach(app, "Find-Back")
    }
    
    // MARK: - Helpers
    
    private func launch(_ screen: String, hasBar: Bool, hasLargeText: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_BAR": hasBar ? "1" : "0"]
        if hasLargeText {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }
    
    private func checkShowAll(in app: XCUIApplication, hasBar: Bool, name: String) {
        let button = app.buttons["witly-inbox-show_all"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        let bar = app.tabBars.firstMatch
        XCTAssertEqual(bar.exists, hasBar)
        attach(app, "\(name)-Start")
        
        // To the end of the list.
        for _ in 0..<4 {
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)))
        }
        // It has to stay there once the finger is gone.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "\(name)-End")
        XCTAssertGreaterThanOrEqual(button.frame.minY, app.frame.minY)
        XCTAssertLessThanOrEqual(button.frame.maxY, hasBar ? bar.frame.minY : app.frame.maxY)
        
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
