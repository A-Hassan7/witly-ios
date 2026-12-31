//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A search for a chat: the page Find a chat from iOS 26, and the field in Chats before it. "Ask Witly instead" is always there, sends
/// nothing, and Back leads from Ask Witly to the search as it was.
@MainActor
final class WitlyChatSearchUITests: XCTestCase {
    func testFindAChatHasItsFieldAndAskWitlyInstead() throws {
        try skipBeforeIOS26()
        let app = launch("app")
        tapWhenThere(app.buttons["witly-tabs-search"].firstMatch)
        let (field, ask) = (field(in: app), app.buttons["witly-inbox-ask_instead"].firstMatch)
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Find a chat"].firstMatch.exists)
        XCTAssertTrue(ask.isHittable)
        XCTAssertFalse(app.buttons["Clear search"].exists)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        XCTAssertLessThanOrEqual(ask.frame.maxY, app.keyboards.firstMatch.frame.minY + 0.5)
        
        // One chat has it.
        field.typeText("Priya")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Priya")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(ask.isHittable)
        attach(app, "Find-One")
        
        // The cross takes the words and leaves the keyboard.
        app.buttons["Clear search"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        // An empty field in use says its grey words on some versions of iOS, and nothing on iOS 27.0.
        XCTAssertTrue(["", "Search chat names"].contains(field.value as? String), "The field still has \(String(describing: field.value))")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.buttons["Clear search"].exists)
        // So it is empty, and the cursor is still in it.
        field.typeText("Mum")
        XCTAssertEqual(field.value as? String, "Mum")
        app.buttons["Clear search"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Clear search"].waitForNonExistence(timeout: 5))
        
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Chats"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
    }
    
    func testAskWitlyInsteadSendsNothingAndLeadsBack() throws {
        try skipBeforeIOS26()
        let app = launch("app")
        tapWhenThere(app.buttons["witly-tabs-search"].firstMatch)
        checkAskAndBack(app)
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["All"].firstMatch.waitForExistence(timeout: 5), "Back leads to where the search was opened")
    }
    
    /// After a chat that was found, the search is as it was: the field in its place, with its words and what was found.
    func testBackFromAFoundChatTheSearchIsAsBefore() throws {
        try skipBeforeIOS26()
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "The keyboard and the bar are elsewhere on an iPad")
        let app = launch("app")
        tapWhenThere(app.buttons["witly-tabs-search"].firstMatch)
        checkFoundChatAndBack(app)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }
    
    func testBackFromAFoundChatTheSearchInChatsIsAsBefore() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "On an iPad the chat stands beside the list")
        // Without the bar the field is in Chats on every iOS.
        let app = launch("app", hasBar: false)
        tapWhenThere(field(in: app))
        checkFoundChatAndBack(app)
    }
    
    /// Before iOS 26 the field is in Chats, with "Cancel" beside the title.
    func testTheSearchInChatsHasCancel() throws {
        if #available(iOS 26, *) {
            throw XCTSkip("Chats has no field from iOS 26")
        }
        let app = launch("app")
        tapWhenThere(field(in: app))
        checkAskAndBack(app)
        let cancel = app.buttons["witly-inbox-cancel_search"].firstMatch
        XCTAssertTrue(cancel.isHittable)
        XCTAssertEqual(cancel.label, "Cancel")
        cancel.tap()
        XCTAssertTrue(app.buttons["All"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(cancel.exists)
        XCTAssertFalse(app.buttons["witly-inbox-ask_instead"].exists)
        XCTAssertEqual(field(in: app).value as? String, "Search chats")
    }
    
    /// As before iOS 26, but it can be seen on any iOS, as without the bar Chats has the field too.
    func testTheFieldInChatsStaysWhileTheResultsScroll() {
        let app = launch("inbox_many_chats", hasBar: false)
        let field = field(in: app)
        tapWhenThere(field)
        field.typeText("a")
        let ask = app.buttons["witly-inbox-ask_instead"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        let before = field.frame
        app.swipeUp()
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Search-Scrolled")
        XCTAssertTrue(field.isHittable)
        XCTAssertEqual(field.frame.minY, before.minY, accuracy: 1)
        XCTAssertTrue(ask.isHittable)
        XCTAssertTrue(app.buttons["witly-inbox-cancel_search"].firstMatch.isHittable)
        
        // The same field goes on, with the first of what is found then.
        field.tap()
        field.typeText("b")
        XCTAssertEqual(field.value as? String, "ab")
    }
    
    // MARK: - Pictures, in light and dark
    
    func testPicturesWithManyMatches() throws {
        try takePictures(of: "searchTabMany")
    }
    
    func testPicturesWithOneMatch() throws {
        try takePictures(of: "searchTabOne")
    }
    
    func testPicturesWithoutAMatch() throws {
        try takePictures(of: "searchTabNoHits")
    }
    
    func testPicturesOfAskWitly() throws {
        try takePictures(of: "askTabInstead")
    }
    
    func testPicturesOfAReplacedDraft() throws {
        try takePictures(of: "askTabInsteadDraft")
    }
    
    /// As it is before iOS 26, on any iOS.
    func testPicturesInChats() throws {
        try takePictures(of: "inbox_no_hits", needsIOS26: false)
    }
    
    func testPicturesInChatsScrolled() throws {
        try takePictures(of: "inbox_scrolled_search", needsIOS26: false)
    }
    
    // MARK: - Helpers
    
    private func checkFoundChatAndBack(_ app: XCUIApplication) {
        let field = field(in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        field.typeText("Leila")
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Leila")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Kofi")).firstMatch.waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let (fieldFrame, foundFrame) = (field.frame, found.frame)
        attach(app, "Found-Before")
        
        found.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Found-Back")
        XCTAssertEqual(field.value as? String, "Leila")
        XCTAssertEqual(field.frame.minY, fieldFrame.minY, accuracy: 1)
        XCTAssertEqual(field.frame.minX, fieldFrame.minX, accuracy: 1)
        XCTAssertEqual(found.frame.minY, foundFrame.minY, accuracy: 1)
    }
    
    private func checkAskAndBack(_ app: XCUIApplication) {
        let field = field(in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        field.typeText("Karaoke")
        XCTAssertTrue(app.staticTexts["No “Karaoke”"].firstMatch.waitForExistence(timeout: 10))
        attach(app, "Search-Nothing")
        
        app.buttons["witly-inbox-ask_instead"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Ask Witly"].firstMatch.waitForExistence(timeout: 5))
        let isAsked = NSPredicate(format: "value == %@ AND identifier != %@", "Karaoke", "witly-inbox-search")
        let question = app.descendants(matching: .any).matching(isAsked).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Search-Asked")
        // Still in the field, so it wasn't sent.
        XCTAssertTrue(question.exists)
        XCTAssertTrue(app.buttons["Send question"].firstMatch.isEnabled)
        
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No “Karaoke”"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Karaoke")
        attach(app, "Search-Back")
    }
    
    private func field(in app: XCUIApplication) -> XCUIElement {
        app.textFields["witly-inbox-search"].firstMatch
    }
    
    private func tapWhenThere(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 20))
        element.tap()
    }
    
    private func skipBeforeIOS26() throws {
        guard #available(iOS 26, *) else {
            throw XCTSkip("The bar has no search before iOS 26")
        }
    }
    
    private func takePictures(of screen: String, needsIOS26: Bool = true) throws {
        if needsIOS26 {
            try skipBeforeIOS26()
        }
        for isDark in [false, true] {
            let app = launch(screen, isDark: isDark)
            XCTAssertTrue(app.staticTexts[screen.hasPrefix("ask") ? "Ask Witly" : screen.hasPrefix("inbox") ? "Chats" : "Find a chat"].firstMatch
                .waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "\(screen)\(isDark ? "-Dark" : "")")
        }
    }
    
    private func launch(_ screen: String, isDark: Bool = false, hasBar: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_BAR": hasBar ? "1" : "0", "WITLY_ASK": "1", "WITLY_DARK": isDark ? "1" : "0"]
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
