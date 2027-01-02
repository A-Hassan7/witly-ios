//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Popular memes and GIFs on made-up data: KLIPY itself is never asked. In it only "karaoke" finds something.
@MainActor
final class WitlyPopularUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testPreviewLeadsBackToTheSamePlace() {
        let app = open("popular")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        // The GIFs stand first, and the page still starts with the memes.
        XCTAssertLessThan(app.buttons["GIFs"].frame.maxX, app.buttons["Memes"].frame.minX)
        XCTAssertTrue(app.buttons["Memes"].isSelected)
        XCTAssertFalse(app.buttons["GIFs"].isSelected)
        attach(app, "Popular-Memes")
        item.tap()
        
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertEqual(send.label, "Send to Priya")
        assertBecomesTrue { send.isEnabled }
        XCTAssertTrue(app.staticTexts["Meme"].exists)
        XCTAssertTrue(app.images["Just one song"].exists)
        // Nothing of the list is there for VoiceOver.
        XCTAssertFalse(item.exists)
        XCTAssertFalse(app.textFields["witly-popular-field"].exists)
        attach(app, "Popular-Preview")
        
        app.buttons["Back"].tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        XCTAssertTrue(item.isHittable)
    }
    
    /// The list is gone while one is open.
    func testBackLeadsToWhereTheListWasScrolled() throws {
        let app = open("popular-gifs")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 10))
        try WitlyPopularUITests.assertKeepsPlace(items, in: app, back: app.buttons["Back"]) {
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -150)), withVelocity: .default, thenHoldForDuration: 0.3)
        }
    }
    
    /// Scrolls, opens one that can be seen and goes back, twice: the same one is at the same place.
    static func assertKeepsPlace(_ items: XCUIElementQuery, in app: XCUIApplication, back: XCUIElement, line: UInt = #line, scroll: () -> Void) throws {
        let first = (label: items.firstMatch.label, minY: items.firstMatch.frame.minY)
        scroll()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(items.allElementsBoundByIndex.contains { $0.label == first.label && abs($0.frame.minY - first.minY) < 2 }, "It has to scroll, or this proves nothing", line: line)
        let item = try XCTUnwrap(items.allElementsBoundByIndex.first { $0.isHittable && $0.frame.minY > first.minY }, line: line)
        let (label, frame) = (item.label, item.frame)
        let send = app.buttons["witly-popular-send"]
        var shown = item
        // The second time without a scroll between, which is the same place again.
        for time in 1...2 {
            shown.tap()
            XCTAssertTrue(send.waitForExistence(timeout: 5), line: line)
            XCTAssertEqual(items.count, 0, line: line)
            back.tap()
            XCTAssertTrue(send.waitForNonExistence(timeout: 5), line: line)
            Thread.sleep(forTimeInterval: 1)
            let same = items.allElementsBoundByIndex.first {
                $0.label == label && abs($0.frame.minY - frame.minY) <= 2 && abs($0.frame.minX - frame.minX) <= 2
            }
            shown = try XCTUnwrap(same, "\(label) isn't at \(frame) any more, time \(time)", line: line)
        }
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
        // A short phone has the sheet at its full height from the start.
        if app.frame.height >= 716 {
            assertBecomesTrue { field.frame.minY < top }
        }
        let arrow = app.buttons["witly-popular-search"]
        // While the sheet still goes up, the picture shows what is beside the arrow.
        assertRests(arrow)
        let empty = ground(of: arrow)
        XCTAssertEqual(empty.count, 3)
        field.typeText("karaoke")
        assertBecomesTrue { app.buttons["Clear"].exists }
        assertBecomesTrue { self.difference(self.ground(of: arrow), empty) > 150 }
        attach(app, "Popular-Typed")
        // Long enough for an answer, if typing did ask.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(onlyPopular.exists)
        
        app.buttons["witly-popular-search"].tap()
        XCTAssertTrue(onlyPopular.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.exists)
        attach(app, "Popular-Found")
        
        app.buttons["GIFs"].tap()
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "karaoke")
        
        // It is there while the cursor is in the field.
        XCTAssertFalse(app.buttons["Clear"].exists)
        field.tap()
        XCTAssertTrue(app.buttons["Clear"].waitForExistence(timeout: 5))
        app.buttons["Clear"].tap()
        XCTAssertTrue(app.buttons["Preview Good morning"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertNotEqual(field.value as? String, "karaoke")
        XCTAssertFalse(app.buttons["Clear"].exists)
        attach(app, "Popular-Cleared")
        assertBecomesTrue { self.difference(self.ground(of: arrow), empty) < 30 }
    }
    
    func testTheKeyOnTheKeyboardSearches() {
        let app = open("popular")
        let onlyPopular = app.buttons["Preview Nailed it"].firstMatch
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.waitForExistence(timeout: 10))
        let field = app.textFields["witly-popular-field"]
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        field.typeText("karaoke")
        let key = app.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'search'")).firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        XCTAssertTrue(onlyPopular.exists)
        attach(app, "Popular-Keyboard")
        key.tap()
        XCTAssertTrue(onlyPopular.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.exists)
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
            XCTAssertTrue(app.textFields["witly-popular-field"].exists)
            let tryAgain = app.buttons["Try again"]
            XCTAssertEqual(tryAgain.exists, ["popular-failed", "popular-offline"].contains(screen))
            if tryAgain.exists {
                XCTAssertEqual(tryAgain.frame.minY - app.staticTexts[title].frame.maxY, 16, accuracy: 1)
            }
            XCTAssertEqual(app.buttons["Clear search"].exists, screen == "popular-nothing")
            attach(app, "State-\(screen)")
        }
    }
    
    func testClearSearchBringsBackWhatIsPopular() {
        let app = open("popular-nothing")
        let clear = app.buttons["Clear search"]
        XCTAssertTrue(clear.waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["witly-popular-field"].value as? String, "jazz walrus")
        clear.tap()
        XCTAssertTrue(app.buttons["Preview Nailed it"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
    }
    
    /// Each in its own shape, 4 apart and 8 from the sides, and the fourth under the one that ends first.
    func testThreeAreBesideEachOther() {
        let app = open("popular")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.element(boundBy: 3).waitForExistence(timeout: 10))
        // The sheet has to come up first.
        Thread.sleep(forTimeInterval: 1)
        let titles = ["Just one song", "Plot twist", "Me at 6 am", "One last episode"]
        let frames = titles.map { app.buttons["Preview \($0)"].firstMatch.frame }
        for index in 1...2 {
            XCTAssertEqual(frames[index].minY, frames[0].minY, accuracy: 1)
            XCTAssertEqual(frames[index].minX - frames[index - 1].maxX, 4, accuracy: 1)
        }
        for (frame, ratio) in zip(frames, [4.0 / 3, 3.0 / 4, 1, 16.0 / 9]) {
            XCTAssertEqual(frame.width, frames[0].width, accuracy: 1)
            XCTAssertEqual(frame.height, frame.width / ratio, accuracy: 1)
        }
        // A low sheet doesn't reach the edges of the screen on iOS 27.
        let sheet = app.otherElements["Popular memes and GIFs"].firstMatch.frame
        XCTAssertGreaterThan(sheet.width, app.frame.width - 24)
        XCTAssertEqual(frames[0].minX, sheet.minX + 8, accuracy: 1)
        XCTAssertEqual(frames[2].maxX, sheet.maxX - 8, accuracy: 1)
        XCTAssertEqual(frames[3].minX, frames[0].minX, accuracy: 1)
        XCTAssertEqual(frames[3].minY - frames[0].maxY, 4, accuracy: 1)
        attach(app, "Popular-Columns")
    }
    
    /// Not wider ones. Upright there are three again.
    func testMoreAreBesideEachOtherOnItsSide() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "Three on an iPad")
        let app = open("popular")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.element(boundBy: 3).waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .landscapeLeft
        assertBecomesTrue { app.frame.width > app.frame.height && self.firstRow(of: items).count > 3 }
        // The turn has to end first.
        Thread.sleep(forTimeInterval: 1)
        // The app's own picture is half black with the iPhone on its side.
        attach(XCUIScreen.main, "Popular-On-Its-Side")
        
        let row = firstRow(of: items)
        XCTAssertGreaterThan(row.count, 3)
        for (one, next) in zip(row, row.dropFirst()) {
            XCTAssertEqual(next.minX - one.maxX, 4, accuracy: 1)
        }
        let whole = try XCTUnwrap(row.last).maxX - row[0].minX
        XCTAssertGreaterThanOrEqual(row[0].width, 104 - 0.5)
        XCTAssertLessThan((whole + 4) / CGFloat(row.count + 1) - 4, 104 + 0.5, "One more would fit")
        
        XCUIDevice.shared.orientation = .portrait
        assertBecomesTrue { app.frame.width < app.frame.height && self.firstRow(of: items).count == 3 }
    }
    
    /// It has the shape of its place, so there is no ground around it.
    func testAMemeAndAGIFFillTheirPlace() throws {
        for screen in ["popular", "popular-gifs"] {
            for isDark in [false, true] {
                let app = open(screen, settings: ["WITLY_DARK": isDark ? "1" : "0"])
                let item = app.buttons.matching(identifier: "witly-popular-item").firstMatch
                XCTAssertTrue(item.waitForExistence(timeout: 10))
                // The sheet has to come up, and its picture has to load.
                Thread.sleep(forTimeInterval: 2)
                attach(app, "\(screen)-\(isDark ? "Dark" : "Light")")
                let picture = app.screenshot()
                let frame = item.frame
                // Beside the emoji, and inside the round corners.
                let x = frame.minX + 14
                let middle = try color(of: picture, at: .init(x: x, y: frame.midY), in: app)
                let soft: [Int] = isDark ? [0x20, 0x21, 0x25] : [0xF3, 0xF4, 0xF6]
                XCTAssertFalse(isNear(middle, soft), "\(screen) has no picture: \(middle)")
                for y in [frame.minY + 5, frame.maxY - 5] {
                    let edge = try color(of: picture, at: .init(x: x, y: y), in: app)
                    XCTAssertTrue(isNear(edge, middle), "\(screen) at \(y): \(edge), in the middle \(middle)")
                }
            }
        }
    }
    
    /// Not on a short phone, where the sheet has only one height.
    func testTheHandle() throws {
        let app = open("popular")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        let handle = app.buttons["witly-popular-handle"]
        try XCTSkipUnless(app.frame.height >= 716, "A short phone")
        XCTAssertEqual(handle.label, "Expand")
        let low = item.frame.minY
        // Its upper end, as the field covers the lower one.
        let bar = handle.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.25))
        bar.tap()
        assertBecomesTrue { handle.label == "Collapse" && item.frame.minY < low - 40 }
        attach(app, "Popular-Expanded")
        bar.tap()
        assertBecomesTrue { handle.label == "Expand" && abs(item.frame.minY - low) < 2 }
    }
    
    /// Up by the field and down by the handle. At its full height what is around the field takes a pull, and the sheet still has to come down.
    func testPullingTheSheetUpAndDown() throws {
        let app = open("popular")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        try XCTSkipUnless(app.frame.height >= 716, "A short phone")
        let handle = app.buttons["witly-popular-handle"]
        let field = app.textFields["witly-popular-field"]
        let low = item.frame.minY
        let start = field.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -200)))
        assertBecomesTrue { handle.label == "Collapse" && item.frame.minY < low - 40 }
        // Its upper end, as the field covers the lower one. As far as the sheet went up.
        let bar = handle.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.25))
        bar.press(forDuration: 0.05, thenDragTo: bar.withOffset(.init(dx: 0, dy: low - item.frame.minY)), withVelocity: .init(150), thenHoldForDuration: 0.2)
        assertBecomesTrue { handle.label == "Expand" && abs(item.frame.minY - low) < 2 }
    }
    
    /// Beside the field, which has the whole width while somebody types.
    func testQuickWordsBesideTheField() {
        let app = open("popular")
        let popular = app.buttons["Preview Plot twist"].firstMatch
        XCTAssertTrue(popular.waitForExistence(timeout: 10))
        let (field, word) = (app.textFields["witly-popular-field"], app.buttons["witly-popular-quick-haha"])
        assertBecomesTrue { word.isHittable }
        XCTAssertEqual(word.frame.midY, field.frame.midY, accuracy: 1)
        XCTAssertGreaterThanOrEqual(word.frame.minX, field.frame.maxX - 0.5)
        XCTAssertGreaterThanOrEqual(field.frame.minY, app.buttons["Memes"].frame.maxY - 0.5)
        XCTAssertEqual(app.buttons["witly-popular-close"].frame.midY, app.buttons["Memes"].frame.midY, accuracy: 1)
        let narrow = field.frame.width
        word.tap()
        XCTAssertTrue(popular.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Preview Nailed it"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(word.isSelected)
        XCTAssertNotEqual(field.value as? String, "Haha")
        attach(app, "Popular-Quick-Word")
        
        field.tap()
        XCTAssertTrue(word.waitForNonExistence(timeout: 5))
        assertBecomesTrue { field.frame.width > narrow + 40 }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        field.typeText("k")
        // The results stay until the search.
        XCTAssertTrue(app.buttons["Preview Nailed it"].firstMatch.exists)
        attach(app, "Popular-Typing")
        app.buttons["Clear"].tap()
        XCTAssertTrue(popular.waitForExistence(timeout: 5))
        XCTAssertFalse(word.exists, "The cursor is still in the field")
        // A search for nothing closes the field.
        app.buttons["witly-popular-search"].tap()
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        XCTAssertFalse(word.isSelected)
    }
    
    /// The quick words have a row of their own then, under the field with the whole of "Search KLIPY", and "Memes" and "GIFs" are equally large.
    func testTheLargestText() {
        let app = open("popular", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        attach(app, "Popular-Largest-Text")
        XCTAssertFalse(app.buttons["witly-popular-handle"].exists, "It is at its full height at once")
        let field = app.textFields["witly-popular-field"].frame
        XCTAssertLessThanOrEqual(app.buttons["Memes"].frame.maxY, field.minY + 0.5)
        XCTAssertLessThanOrEqual(field.maxY, app.buttons["witly-popular-quick-haha"].frame.minY + 0.5)
        // Each is as high as its letters, so the same height is the same size.
        XCTAssertEqual(app.buttons["Memes"].frame.height, app.buttons["GIFs"].frame.height, accuracy: 0.5)
        XCTAssertEqual(app.buttons["Memes"].frame.width, app.buttons["GIFs"].frame.width, accuracy: 0.5)
        XCTAssertGreaterThan(app.buttons["GIFs"].frame.height, 44.5, "They still grow with the text")
        XCTAssertTrue(app.buttons["Close"].firstMatch.isHittable)
        assertBecomesTrue { item.isHittable }
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertTrue(send.isHittable)
        XCTAssertGreaterThan(app.images["Just one song"].frame.height, 100)
        attach(app, "Popular-Largest-Text-Preview")
    }
    
    func testTheLinkOnTheMakeSheet() {
        let app = open("make")
        let link = app.buttons["Popular memes and GIFs"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        attach(app, "Make-With-Popular")
        // The sheet takes no tap for 0.7 seconds once it opens.
        Thread.sleep(forTimeInterval: 0.8)
        link.tap()
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        app.buttons["witly-popular-close"].tap()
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
        // The sheet takes no tap for 0.7 seconds once it opens.
        Thread.sleep(forTimeInterval: 0.8)
        link.tap()
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.waitForExistence(timeout: 10))
    }
    
    /// Witly thought of a popular GIF as well, which shows nowhere. The page is over the Make sheet, and both have to go for the chat.
    func testSendingFromTheMakeSheet() {
        let app = open("stickers-popular", switches: ["WITLY_IDEA_CARD", "WITLY_MAKE"])
        XCTAssertTrue(app.buttons["witly-dub-gifs"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["witly-idea-peek"].exists, "With GIFs in the row there is no room beside it")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Popular GIF idea'")).firstMatch.exists)
        sendFromTheMakeSheet(app)
        WitlySendAtOnceUITests.assertIsSentOnce(in: app)
        attach(app, "Popular-Sent-From-Make")
    }
    
    /// From "GIFs" in the row under the reply: only Send sends, and then the card goes.
    func testSendingFromTheCard() {
        let app = open("stickers-popular", switches: ["WITLY_IDEA_CARD", "WITLY_MAKE"])
        let pill = app.buttons["witly-dub-gifs"]
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        assertBecomesTrue { pill.isHittable }
        pill.tap()
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        assertBecomesTrue { item.isHittable }
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        assertBecomesTrue { send.isEnabled }
        XCTAssertEqual(send.label, "Send to Priya")
        // It takes no tap for half a second once the picture is there.
        Thread.sleep(forTimeInterval: 0.7)
        // A second tap must not send it twice.
        send.doubleTap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
        WitlySendAtOnceUITests.assertIsSentOnce(in: app)
        XCTAssertFalse(app.buttons["witly-popular-card-search"].exists)
        attach(app, "Popular-Sent-From-Card")
    }
    
    /// The finger starts on Send, moves for a second and lifts while it is still over it. The tap at the end shows that Send worked all
    /// along, and the chat then has only what that tap sent.
    func testASlowDragOnSendSendsNothing() {
        let app = open("stickers-popular", switches: ["WITLY_IDEA_CARD", "WITLY_MAKE"])
        let send = openPreviewFromTheMakeSheet(app)
        for way in [CGVector(dx: 80, dy: 0), CGVector(dx: -80, dy: 0), CGVector(dx: 0, dy: 18), CGVector(dx: 0, dy: -18)] {
            let start = send.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(way), withVelocity: .init(max(abs(way.dx), abs(way.dy))), thenHoldForDuration: 0)
            // Sending closes the page, which can come a moment later.
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertTrue(send.exists && send.isHittable && send.isEnabled, "Moving by \(way) pressed Send")
            XCTAssertTrue(app.images["Just one song"].exists)
        }
        attach(app, "Popular-After-Slow-Drags")
        send.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
        WitlySendAtOnceUITests.assertIsSentOnce(in: app)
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
        // It takes no tap for half a second once the picture is there.
        Thread.sleep(forTimeInterval: 0.7)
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
        XCTAssertTrue(app.images["Just one song"].exists, "The same one is still open.")
        assertBecomesTrue { send.label == "Send to Priya" && send.isHittable }
        attach(app, "Popular-Chat-Chosen")
    }
    
    // MARK: - Helpers
    
    private func firstRow(of items: XCUIElementQuery) -> [CGRect] {
        let frames = items.allElementsBoundByIndex.map(\.frame)
        guard let first = frames.first else { return [] }
        return frames.filter { abs($0.minY - first.minY) < 1 }
    }
    
    private func color(of picture: XCUIScreenshot, at point: CGPoint, in app: XCUIApplication) throws -> [Int] {
        let image = try XCTUnwrap(picture.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        let pixel = try XCTUnwrap(image.cropping(to: .init(x: (point.x * scale).rounded(), y: (point.y * scale).rounded(), width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(pixel, in: .init(x: 0, y: 0, width: 1, height: 1))
        }
        return bytes.prefix(3).map(Int.init)
    }
    
    private func isNear(_ one: [Int], _ other: [Int]) -> Bool {
        zip(one, other).allSatisfy { abs($0 - $1) <= 4 }
    }
    
    private func sendFromTheMakeSheet(_ app: XCUIApplication) {
        let send = openPreviewFromTheMakeSheet(app)
        // A second tap must not send it twice.
        send.doubleTap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["witly-make-kind"].waitForNonExistence(timeout: 5), "The Make sheet goes too.")
    }
    
    /// From the idea for a meme to make.
    /// - Returns: Send, once it can be pressed.
    private func openPreviewFromTheMakeSheet(_ app: XCUIApplication) -> XCUIElement {
        for name in ["witly-dub-make", "witly-dub-make-meme"] {
            let button = app.buttons[name]
            XCTAssertTrue(button.waitForExistence(timeout: 20), name)
            assertBecomesTrue { button.isHittable }
            button.tap()
        }
        let title = app.buttons["witly-make-kind"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        // The sheet takes no tap for 0.7 seconds once it opens.
        Thread.sleep(forTimeInterval: 0.8)
        
        app.buttons["Popular memes and GIFs"].tap()
        let item = app.buttons["Preview Just one song"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        assertBecomesTrue { send.isEnabled }
        // It takes no tap for half a second once the picture is there.
        Thread.sleep(forTimeInterval: 0.7)
        return send
    }
    
    private func open(_ screen: String, textSize: String = "UICTContentSizeCategoryL", switches: [String] = [], settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        switches.forEach { app.launchEnvironment[$0] = "1" }
        app.launchEnvironment.merge(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// Red, green and blue beside the icon of a round button, each up to 255.
    private func ground(of button: XCUIElement) -> [Int] {
        guard let image = button.screenshot().image.cgImage,
              let point = image.cropping(to: CGRect(x: image.width * 9 / 44, y: image.height / 2, width: 1, height: 1)) else { return [] }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(point, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixel.prefix(3).map(Int.init)
    }
    
    /// Of all three together, so that it works with any accent.
    private func difference(_ one: [Int], _ other: [Int]) -> Int {
        zip(one, other).reduce(0) { $0 + abs($1.0 - $1.1) }
    }
    
    /// Waits until it has been at the same place for a moment.
    private func assertRests(_ element: XCUIElement, line: UInt = #line) {
        var last = CGRect.null
        for _ in 0..<20 where element.frame != last {
            last = element.frame
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertEqual(element.frame, last, line: line)
    }
    
    private func assertBecomesTrue(line: UInt = #line, _ condition: () -> Bool) {
        let end = Date.now.addingTimeInterval(5)
        while !condition(), Date.now < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        XCTAssertTrue(condition(), line: line)
    }
    
    private func attach(_ place: XCUIScreenshotProviding, _ name: String) {
        let attachment = XCTAttachment(screenshot: place.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
