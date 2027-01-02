//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A person learns once that there is a recovery code to keep, in today's look and in the redesign. Run it on an iPhone SE too.
@MainActor
final class WitlyKeepCodeUITests: XCTestCase {
    private enum Look: String, CaseIterable {
        case today, redesign
    }
    
    private static let sizes = ["UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL", "UICTContentSizeCategoryAccessibilityXXXL"]
    
    private static let cardTitle = "Keep your recovery code safe"
    private static let pageTitle = "Keep your code safe"
    private static let cardButton = "home_screen-recovery_key_confirmation_continue"
    private static let show = "witlyShowRecoveryCode"
    private static let copy = "witlyCopyRecoveryCode"
    private static let kept = "witlyKeptRecoveryCode"
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }
    
    /// From the card to the page, and back in Chats there is no card any more.
    func testTheCardLeadsToTheCodeOnce() {
        for look in Look.allCases {
            let app = launch("keepCode", look)
            XCTAssertTrue(app.staticTexts[Self.cardTitle].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["If you lose this phone, it opens your old messages on a new one."].firstMatch.exists)
            attach("card-\(look)")
            let button = app.buttons[Self.cardButton].firstMatch
            XCTAssertEqual(button.label, "Show my code")
            button.tap()
            
            XCTAssertTrue(app.staticTexts[Self.pageTitle].firstMatch.waitForExistence(timeout: 10))
            attach("page-from-card-\(look)")
            // The code itself waits for its own button.
            XCTAssertFalse(text(containing: "MADE UPMA", in: app).exists)
            XCTAssertFalse(app.buttons[Self.kept].exists)
            
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            if look == .redesign {
                back.tap()
                XCTAssertTrue(text(containing: "Priya", in: app).waitForExistence(timeout: 10))
                attach("chats-after")
                XCTAssertFalse(app.staticTexts[Self.cardTitle].exists)
            }
        }
    }
    
    func testClosingTheCardKeepsTheRowInYou() {
        let app = launch("keepCode", .redesign)
        XCTAssertTrue(app.staticTexts[Self.cardTitle].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts[Self.cardTitle].firstMatch.waitForNonExistence(timeout: 5))
        
        app.tabBars.buttons["You"].firstMatch.tap()
        let row = text(containing: "Save recovery code", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let privacy = app.buttons["witly-board-privacy"].firstMatch
        XCTAssertTrue(privacy.exists)
        XCTAssertFalse(privacy.label.contains("Code"))
        attach("you")
        
        row.tap()
        XCTAssertTrue(app.staticTexts[Self.pageTitle].firstMatch.waitForExistence(timeout: 10))
        app.buttons[Self.show].firstMatch.tap()
        let kept = app.buttons[Self.kept].firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 5))
        kept.tap()
        XCTAssertTrue(app.staticTexts["Code saved"].firstMatch.waitForExistence(timeout: 5))
        
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(privacy.waitForExistence(timeout: 10))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        attach("you-after")
    }
    
    /// Looking and copying aren't enough: the copy is gone after two minutes. What was written down can be said after the code is hidden again.
    func testOnlySayingSoEndsIt() {
        for look in Look.allCases {
            let app = launch(look == .today ? "recoveryNotKeptToday" : "recoveryNotKept", look)
            // In today's look the title and the text are one element.
            let title = look == .today ? text(containing: Self.pageTitle, in: app) : app.staticTexts[Self.pageTitle].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            let show = app.buttons[Self.show].firstMatch
            reach(show, in: app)
            show.tap()
            let copy = app.buttons[Self.copy].firstMatch
            reach(copy, in: app)
            XCTAssertEqual(copy.label, "Copy")
            copy.tap()
            XCTAssertTrue(copy.wait(for: \.label, toEqual: "Copied to clipboard", timeout: 5))
            // It would be over by now.
            Thread.sleep(forTimeInterval: 1)
            let kept = app.buttons[Self.kept].firstMatch
            reach(title, in: app, .down)
            reach(kept, in: app)
            attach("copied-\(look)")
            
            let hide = app.buttons[look == .today ? "Hide recovery code" : "Hide code"].firstMatch
            reach(hide, in: app, look == .today ? .down : .up)
            hide.tap()
            XCTAssertTrue(copy.waitForNonExistence(timeout: 5))
            reach(title, in: app, .down)
            reach(kept, in: app)
            kept.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertFalse(kept.exists)
            attach("done-\(look)")
        }
    }
    
    /// The code from before has stopped working, so this can't wait, and the words say why.
    func testANewCodeThatNobodyHasSeenIsSaidInChatsInYouAndOnThePage() {
        for look in Look.allCases {
            let app = launch("keepCode", look, code: "unseen")
            XCTAssertTrue(app.staticTexts["You have a new recovery code"].firstMatch.waitForExistence(timeout: 20))
            attach("unseen-card-\(look)")
            XCTAssertTrue(text(containing: "The one you saved before no longer works. Save the new one, so you can still open your old messages on a new phone.",
                               in: app).exists)
            XCTAssertFalse(app.staticTexts[Self.cardTitle].exists)
            XCTAssertEqual(app.buttons[Self.cardButton].firstMatch.label, "Show my code")
            
            if look == .redesign {
                app.buttons["Close"].firstMatch.tap()
                XCTAssertTrue(app.staticTexts["You have a new recovery code"].firstMatch.waitForNonExistence(timeout: 5))
                app.tabBars.buttons["You"].firstMatch.tap()
                let row = text(containing: "Save your new recovery code", in: app)
                XCTAssertTrue(row.waitForExistence(timeout: 10))
                XCTAssertTrue(text(containing: "Your old one no longer works.", in: app).exists)
                attach("unseen-you")
                row.tap()
            } else {
                app.buttons[Self.cardButton].firstMatch.tap()
            }
            
            XCTAssertTrue(text(containing: "Save your new code", in: app).waitForExistence(timeout: 10))
            XCTAssertTrue(text(containing: "Your new recovery code is ready, and the old one no longer works. Write the new one down or put it in a password "
                    + "manager, so it isn’t only on this phone.", in: app).exists)
            attach("unseen-page-\(look)")
            XCTAssertFalse(app.buttons[Self.kept].exists)
            let show = app.buttons[Self.show].firstMatch
            reach(show, in: app)
            show.tap()
            let kept = app.buttons[Self.kept].firstMatch
            reach(kept, in: app)
            kept.tap()
            XCTAssertTrue(text(containing: "Save your new code", in: app).waitForNonExistence(timeout: 5))
        }
    }
    
    func testEverythingFitsAtEachTextSize() {
        for look in Look.allCases {
            for size in Self.sizes {
                let name = "\(look)-\(size.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))"
                var app = launch("keepCode", look, size: size)
                XCTAssertTrue(app.buttons[Self.cardButton].firstMatch.waitForExistence(timeout: 20))
                attach("card-\(name)")
                
                app = launch(look == .today ? "recoveryNotKeptToday" : "recoveryNotKept", look, size: size)
                let show = app.buttons[Self.show].firstMatch
                // With large text the button is below the screen, and the list doesn't have it until it is scrolled to.
                XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 20))
                attach("page-\(name)")
                reach(show, in: app)
                show.tap()
                let copy = app.buttons[Self.copy].firstMatch
                reach(copy, in: app)
                attach("code-\(name)")
                let kept = app.buttons[Self.kept].firstMatch
                reach(kept, in: app)
                attach("kept-\(name)")
                kept.tap()
                XCTAssertTrue(kept.waitForNonExistence(timeout: 5))
            }
        }
    }
    
    // MARK: - Helpers
    
    /// A list doesn't have the rows below the screen yet, and no longer has those above it.
    private func reach(_ element: XCUIElement, in app: XCUIApplication, _ direction: WitlySwipe = .up) {
        _ = element.waitForExistence(timeout: 2)
        for _ in 0..<20 where !isAllInside(element, app) {
            app.swipe(direction, velocity: .slow)
        }
        XCTAssertTrue(isAllInside(element, app))
    }
    
    private func isAllInside(_ element: XCUIElement, _ app: XCUIApplication) -> Bool {
        let window = app.windows.firstMatch.frame
        return element.exists && element.isHittable && element.frame.maxY <= window.maxY + 0.5
    }
    
    private func text(containing words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
    
    private func launch(_ screen: String, _ look: Look, size: String = "UICTContentSizeCategoryL", code: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": "0"]
        app.launchEnvironment["WITLY_CODE"] = code
        for name in ["LOOK", "BAR", "BOARD", "INBOX"] {
            app.launchEnvironment["WITLY_\(name)"] = look == .redesign ? "1" : "0"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
        app.launch()
        return app
    }
    
    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
