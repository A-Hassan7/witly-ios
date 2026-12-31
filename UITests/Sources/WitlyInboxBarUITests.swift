//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The top of Chats while the list scrolls: one slim bar, and the big title again at the top.
@MainActor
final class WitlyInboxBarUITests: XCTestCase {
    func testTheTitleAndTheFiltersBecomeOneBarAndComeBack() {
        for hasLargeText in [false, true] {
            let name = hasLargeText ? "-Large" : ""
            let app = launch("inbox_many_chats", hasBar: true, hasLargeText: hasLargeText)
            let (title, filter) = (app.staticTexts["Chats"].firstMatch, app.buttons["All"].firstMatch)
            XCTAssertTrue(filter.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            let before = (title.frame, filter.frame)
            XCTAssertGreaterThanOrEqual(before.1.minY + 0.5, before.0.maxY)
            
            app.swipeUp()
            Thread.sleep(forTimeInterval: 2)
            attach(app, "Slim\(name)")
            XCTAssertEqual(filter.frame.midY, title.frame.midY, accuracy: 1)
            XCTAssertGreaterThanOrEqual(filter.frame.minX + 0.5, title.frame.maxX)
            XCTAssertLessThan(title.frame.width, before.0.width * 0.7)
            XCTAssertEqual(title.frame.minX, before.0.minX, accuracy: 1)
            XCTAssertGreaterThanOrEqual(filter.frame.height + 0.5, 44)
            XCTAssertTrue(filter.isHittable)
            
            title.tap()
            Thread.sleep(forTimeInterval: 2)
            attach(app, "Slim-Back\(name)")
            checkSame(title.frame, before.0, "The title")
            checkSame(filter.frame, before.1, "The filter")
        }
    }
    
    func testChoosingAFilterGoesToTheTop() {
        let app = launch("inbox_many_chats", hasBar: true, hasLargeText: false)
        let filter = app.buttons["Unread"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        let before = filter.frame
        app.swipeUp()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertLessThan(filter.frame.minY + 20, before.minY + 0.5)
        filter.tap()
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Slim-Filter")
        XCTAssertTrue(filter.isSelected)
        XCTAssertEqual(filter.frame.minY, before.minY, accuracy: 1)
    }
    
    /// It stays where it is while the filters scroll. With large text, or the few chats of the whole app wouldn't scroll.
    func testTheSignOpensRequestsAndIsOnlyInTheSlimBar() {
        let app = launch("app_requests", hasBar: true)
        let (sign, waiting) = (app.buttons["witly-inbox-requests_sign"].firstMatch, app.buttons["witly-inbox-requests_waiting"].firstMatch)
        XCTAssertTrue(waiting.waitForExistence(timeout: 20))
        XCTAssertFalse(sign.exists)
        app.swipeUp()
        XCTAssertTrue(sign.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Slim-Requests")
        XCTAssertFalse(waiting.exists)
        XCTAssertEqual(sign.label, "1 request")
        XCTAssertGreaterThanOrEqual(sign.frame.height + 0.5, 44)
        XCTAssertEqual(sign.frame.maxX, app.frame.maxX - 16, accuracy: 1)
        
        let frame = sign.frame
        app.buttons["Unread"].firstMatch.swipeLeft()
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Slim-Requests-Filters")
        checkSame(sign.frame, frame, "The sign")
        
        sign.tap()
        let page = app.navigationBars.staticTexts["Requests"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        // The list is where it was.
        XCTAssertTrue(sign.waitForExistence(timeout: 5))
    }
    
    // MARK: - Pictures, in light and dark
    
    func testPicturesOfTheSlimBar() {
        takePictures(of: "inbox_scrolled")
    }
    
    func testPicturesOnTheWay() {
        takePictures(of: "inbox_scrolled_halfway")
    }
    
    func testPicturesWithRequests() {
        takePictures(of: "inbox_scrolled_requests")
    }
    
    func testPicturesWithoutASignal() {
        takePictures(of: "inbox_scrolled_offline")
    }
    
    func testPicturesOnTheNarrowestIPhone() {
        takePictures(of: "inbox_scrolled_app")
    }
    
    // MARK: - Helpers
    
    private func takePictures(of screen: String) {
        for isDark in [false, true] {
            let app = launch(screen, hasBar: true, hasLargeText: false, isDark: isDark)
            XCTAssertTrue(app.buttons["All"].firstMatch.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "\(screen)\(isDark ? "-Dark" : "")")
        }
    }
    
    private func checkSame(_ frame: CGRect, _ before: CGRect, _ name: String) {
        for side in [\CGRect.minX, \.minY, \.width, \.height] {
            XCTAssertEqual(frame[keyPath: side], before[keyPath: side], accuracy: 0.5, "\(name): \(before) is now \(frame)")
        }
    }
    
    private func launch(_ screen: String, hasBar: Bool, hasLargeText: Bool = true, isDark: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_BAR": hasBar ? "1" : "0", "WITLY_DARK": isDark ? "1" : "0"]
        if hasLargeText {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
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
