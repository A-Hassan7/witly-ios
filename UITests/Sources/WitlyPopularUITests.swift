//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Popular memes and GIFs on made-up data: KLIPY itself is never asked. In it only "karaoke" finds something.
@MainActor
final class WitlyPopularUITests: XCTestCase {
    func testPreviewLeadsBackToTheSamePlace() {
        let app = open("popular")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        attach(app, "Popular-Memes")
        item.tap()
        
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertEqual(send.label, "Send to Priya")
        assertBecomesTrue { send.isEnabled }
        XCTAssertTrue(app.staticTexts["Just one song"].exists)
        XCTAssertTrue(app.staticTexts["Powered by KLIPY"].exists)
        attach(app, "Popular-Preview")
        
        app.buttons["Back to results"].tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        XCTAssertTrue(item.isHittable)
    }
    
    func testHoldingOneReportsIt() {
        let app = open("popular-gifs")
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.press(forDuration: 1.2)
        XCTAssertTrue(app.staticTexts["Report this GIF?"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["witly-popular-send"].exists)
        attach(app, "Popular-Report")
        app.buttons["Report to KLIPY"].tap()
        let notice = app.staticTexts["Reported to KLIPY"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertLessThan(notice.frame.maxY, app.staticTexts["Powered by KLIPY"].frame.minY)
        attach(app, "Popular-Reported")
        XCTAssertTrue(item.exists, "Results are never taken out.")
    }
    
    func testReportThatFails() {
        let app = open("popular-report-failed")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.press(forDuration: 1.2)
        let report = app.buttons["Report to KLIPY"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        report.tap()
        XCTAssertTrue(app.staticTexts["That didn’t work. Try again."].waitForExistence(timeout: 5))
        attach(app, "Popular-Report-Failed")
        XCTAssertFalse(app.staticTexts["Report this meme?"].exists, "The results are back.")
    }
    
    func testNothingIsSearchedBeforeSearchIsTapped() {
        let app = open("popular")
        let onlyPopular = app.buttons["Preview Nailed it"].firstMatch
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.waitForExistence(timeout: 10))
        let field = app.textFields["witly-popular-field"]
        let top = field.frame.minY
        field.tap()
        assertBecomesTrue { field.frame.minY < top }
        field.typeText("karaoke")
        assertBecomesTrue { app.buttons["Clear"].exists }
        XCTAssertTrue(onlyPopular.exists)
        
        app.buttons["witly-popular-search"].tap()
        XCTAssertTrue(onlyPopular.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.exists)
        attach(app, "Popular-Found")
        
        app.buttons["GIFs"].tap()
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "karaoke")
        
        app.buttons["Clear"].tap()
        XCTAssertTrue(app.buttons["Preview Good morning"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testScrollingAsksForMore() {
        let app = open("popular-more")
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.waitForExistence(timeout: 10))
        let more = app.staticTexts["Loading more…"]
        for _ in 0..<4 where !(more.exists && more.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        attach(app, "Popular-Loading-More")
    }
    
    func testWhatItSaysWithoutResults() {
        for (screen, title) in [("popular-searching", "Searching…"), ("popular-nothing", "Nothing found"), ("popular-limit", "Limit reached"),
                                ("popular-failed", "That didn’t work"), ("popular-offline", "No signal")] {
            let app = open(screen)
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10), title)
            XCTAssertTrue(app.staticTexts["Powered by KLIPY"].exists)
            XCTAssertEqual(app.buttons["Try again"].exists, ["popular-failed", "popular-offline"].contains(screen))
            attach(app, "State-\(screen)")
        }
    }
    
    /// Everything scrolls then, or the results would have no room.
    func testTheLargestText() {
        let app = open("popular", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        attach(app, "Popular-Largest-Text")
        XCTAssertLessThanOrEqual(app.staticTexts["Powered by KLIPY"].frame.maxY, item.frame.minY, "Above the results, which go on and on")
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.isHittable)
        // On a small phone it is below the edge.
        if !item.isHittable {
            app.swipeUp()
            attach(app, "Popular-Largest-Text-Results")
        }
        assertBecomesTrue { item.isHittable }
        item.tap()
        XCTAssertTrue(app.staticTexts["Powered by KLIPY"].waitForExistence(timeout: 5))
        attach(app, "Popular-Largest-Text-Preview")
    }
    
    func testTheLinkOnTheMakeSheet() {
        let app = open("make")
        let link = app.buttons["Popular memes and GIFs"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        attach(app, "Make-With-Popular")
        link.tap()
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 5))
        XCTAssertTrue(link.exists)
    }
    
    /// Sending one costs none.
    func testTheLinkWithoutCredits() {
        let app = open("make-credits")
        let link = app.buttons["Popular memes and GIFs"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["witly-make-price"].label.contains("Short by"))
        XCTAssertFalse(app.buttons["witly-make-order"].isEnabled)
        attach(app, "Make-Without-Credits")
        link.tap()
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.waitForExistence(timeout: 10))
    }
    
    func testTheStickerSearchesForItsWords() {
        let app = open("stickers-popular", switches: ["WITLY_IDEA_CARD", "WITLY_MAKE"])
        let sticker = app.buttons["witly-idea-peek"]
        XCTAssertTrue(sticker.waitForExistence(timeout: 20))
        XCTAssertEqual(sticker.label, "Popular GIF idea. karaoke")
        attach(app, "Popular-Sticker")
        sticker.tap()
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["witly-popular-field"].value as? String, "karaoke")
        XCTAssertFalse(app.buttons["Preview Good morning"].exists)
        
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        assertBecomesTrue { send.isEnabled }
        send.doubleTap()
        WitlySendAtOnceUITests.assertIsSentOnce(in: app)
        attach(app, "Popular-Sent")
        
        // Two that were meant count as two, so one that was sent twice would as well.
        // Below a message of the user's own no idea shows by itself, so the mascot is asked.
        app.buttons["Dub, show reply ideas"].tap()
        XCTAssertTrue(sticker.waitForExistence(timeout: 10))
        sendFromTheMakeSheet(app)
        WitlySendAtOnceUITests.assertAreSent(2, in: app)
        attach(app, "Popular-Two-Sent")
    }
    
    /// The page is over the Make sheet then, and both have to go for the chat.
    func testSendingFromTheMakeSheet() {
        let app = open("stickers-popular", switches: ["WITLY_IDEA_CARD", "WITLY_MAKE"])
        let sticker = app.buttons["witly-idea-peek"]
        XCTAssertTrue(sticker.waitForExistence(timeout: 20))
        sticker.tap()
        XCTAssertTrue(app.textFields["witly-popular-field"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.textFields["witly-popular-field"].waitForNonExistence(timeout: 5))
        sendFromTheMakeSheet(app)
        WitlySendAtOnceUITests.assertIsSentOnce(in: app)
        attach(app, "Popular-Sent-From-Make")
    }
    
    /// The name comes from the picked chat, and only the second tap on Send sends.
    func testChoosingAChatFirst() {
        let app = open("popular-no-chat")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        assertBecomesTrue { send.isEnabled }
        XCTAssertEqual(send.label, "Send to a chat")
        send.tap()
        
        let chat = WitlySendAtOnceUITests.chatToPick("Priya", in: app)
        XCTAssertTrue(chat.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Send to"].exists)
        XCTAssertFalse(app.buttons[A11yIdentifiers.roomSelectionScreen.share].exists)
        // She is there twice, and each says its app.
        let both = app.descendants(matching: .any).matching(identifier: chat.identifier).allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(Set(both).isSuperset(of: ["Priya, WhatsApp", "Priya, Instagram"]), "\(both)")
        attach(app, "Popular-Choose-Chat")
        chat.tap()
        XCTAssertTrue(chat.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Just one song"].exists, "The same one is still open.")
        assertBecomesTrue { send.label == "Send to Priya" && send.isHittable }
        attach(app, "Popular-Chat-Chosen")
    }
    
    // MARK: - Helpers
    
    /// From the idea for a meme to make, once the one for a popular GIF is behind it or gone.
    private func sendFromTheMakeSheet(_ app: XCUIApplication) {
        let sticker = app.buttons["witly-idea-peek"]
        // The other idea comes to the front: a meme to make.
        assertBecomesTrue { sticker.label.hasPrefix("Meme idea") && sticker.isHittable }
        sticker.tap()
        let title = app.buttons["witly-make-kind"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        
        app.buttons["Popular memes and GIFs"].tap()
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        assertBecomesTrue { send.isEnabled }
        send.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "The Make sheet goes too.")
    }
    
    private func open(_ screen: String, textSize: String = "UICTContentSizeCategoryL", switches: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        switches.forEach { app.launchEnvironment[$0] = "1" }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    private func assertBecomesTrue(line: UInt = #line, _ condition: () -> Bool) {
        let end = Date.now.addingTimeInterval(5)
        while !condition(), Date.now < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        XCTAssertTrue(condition(), line: line)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
