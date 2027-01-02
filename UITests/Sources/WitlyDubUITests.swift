//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// A tap on the mascot, and what each tap in the row under the reply leads to. Run it on the smallest iPhone too.
@MainActor
final class WitlyDubUITests: XCTestCase {
    /// Every state in light and dark, for pictures. The second is what has to be there.
    private static let states = [("dubReply", "witly-dub-suggestions"),
                                 ("dubArrived", "witly-dub-suggestions"),
                                 ("dubThinking", "witly-idea-thinking"),
                                 ("dubMoods", "witly-mood-dry"),
                                 ("dubOneMood", "witly-mood-dry"),
                                 ("dubNoMoods", "witly-dub-all"),
                                 ("dubNext", "witly-idea-2-of-5"),
                                 ("dubAgain", "witly-idea-thinking"),
                                 ("dubMake", "witly-dub-make-video"),
                                 ("dubHint", "witly-dub-hint_field"),
                                 ("dubGifs", "witly-dub-gifs"),
                                 ("dubLow", "witly-mood-dry"),
                                 ("dubSwipe", "witly-dub-suggestions"),
                                 ("dubSwipeStill", "witly-dub-suggestions")]
    
    func testEveryStateInLight() {
        checkEveryState(isDark: false)
    }
    
    func testEveryStateInDark() {
        checkEveryState(isDark: true)
    }
    
    func testEveryStateWithTheLargestText() {
        for (screen, identifier) in Self.states {
            let app = open(screen, textSize: "UICTContentSizeCategoryAccessibilityXXXL")
            // On a small phone the row gives way to the reply, and only the reply and the field have to be there.
            let isThere = element(identifier, in: app).waitForExistence(timeout: 10)
            Thread.sleep(forTimeInterval: screen.hasPrefix("dubSwipe") ? 3 : 1)
            XCTAssertTrue(isThere || card(in: app).exists, screen)
            checkRow(in: app, screen)
            attach(app, "\(screen)-Largest-Text")
        }
    }
    
    func testWithoutCredits() {
        for isDark in [false, true] {
            let app = open("dubOut", isDark: isDark)
            XCTAssertTrue(app.buttons["See credits"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["Out of AI credits"].exists)
            XCTAssertFalse(card(in: app).exists)
            XCTAssertFalse(app.buttons["witly-dub-suggestions"].exists)
            attach(app, "dubOut-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// The replies that are there stay, with the line right above them.
    func testWithoutCreditsButWithReplies() {
        for isDark in [false, true] {
            for textSize in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
                let app = open("dubOutReplies", isDark: isDark, textSize: textSize)
                let credits = app.buttons["See credits"]
                XCTAssertTrue(credits.waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 1)
                let isLarge = textSize.hasSuffix("AccessibilityXXXL")
                attach(app, "dubOutReplies-\(isDark ? "Dark" : "Light")\(isLarge ? "-Largest-Text" : "")")
                // With the largest text the card can give way to the line.
                guard !isLarge else { continue }
                XCTAssertTrue(idea(1, in: app).exists)
                XCTAssertLessThanOrEqual(credits.frame.maxY, idea(1, in: app).frame.minY + 0.5)
                idea(1, in: app).swipeLeft()
                XCTAssertTrue(idea(2, in: app).waitForExistence(timeout: 5))
                XCTAssertTrue(credits.exists)
            }
        }
    }
    
    func testNameOfTheMascot() {
        let app = open("dub", mascot: "mochi1")
        let mochi = app.buttons["Mochi, show reply ideas"]
        XCTAssertTrue(mochi.waitForExistence(timeout: 20))
        mochi.tap()
        XCTAssertTrue(app.buttons["Put Mochi away"].waitForExistence(timeout: 10))
    }
    
    func testPutAway() {
        let app = open("dub")
        let dub = app.buttons["Dub, show reply ideas"]
        XCTAssertTrue(dub.waitForExistence(timeout: 20))
        XCTAssertFalse(card(in: app).exists)
        dub.tap()
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(idea(1, in: app).label, "Use reply, six minutes. someone warn the neighbours")
        
        app.buttons["Put Dub away"].tap()
        XCTAssertTrue(card(in: app).waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["witly-dub-suggestions"].exists)
        attach(app, "dubAway-Light")
        dub.tap()
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 5))
        // As a thumb does it. On a card this low `swipeDown()` is 52 points in about three frames, which a busy Mac can miss.
        let start = idea(1, in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2))
        start.press(forDuration: 0.02, thenDragTo: start.withOffset(.init(dx: 0, dy: 120)), withVelocity: 500, thenHoldForDuration: 0)
        XCTAssertTrue(card(in: app).waitForNonExistence(timeout: 5))
    }
    
    /// The row stays at the same place through every tap.
    func testTheRow() {
        let app = open("dub")
        let dub = app.buttons["Dub, show reply ideas"]
        XCTAssertTrue(dub.waitForExistence(timeout: 20))
        dub.tap()
        let suggestions = app.buttons["witly-dub-suggestions"]
        XCTAssertTrue(suggestions.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(suggestions.label, "Suggestions")
        XCTAssertEqual(app.buttons["witly-dub-make"].label, "Make")
        let middle = suggestions.frame.midY
        
        suggestions.tap()
        let mood = app.buttons["witly-mood-dry"].firstMatch
        XCTAssertTrue(mood.waitForExistence(timeout: 5))
        XCTAssertTrue(idea(1, in: app).exists, "the reply stays")
        XCTAssertEqual(mood.label, "Dry, one more in this mood")
        XCTAssertEqual(app.buttons["witly-dub-all"].label, "New ideas in all moods")
        XCTAssertEqual(app.buttons["witly-dub-hint"].label, "Give Witly a hint")
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(mood.frame.midY, middle, accuracy: 1.5)
        XCTAssertEqual(app.buttons["witly-dub-all"].frame.midY, middle, accuracy: 1.5)
        
        idea(1, in: app).swipeLeft()
        XCTAssertTrue(idea(2, in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["witly-mood-kind"].firstMatch.isSelected)
        idea(2, in: app).swipeRight()
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 5))
        
        let back = app.buttons["witly-dub-back"]
        XCTAssertEqual(back.label, "Back to Make and Suggestions")
        back.tap()
        let make = app.buttons["witly-dub-make"]
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        make.tap()
        for (kind, title) in [("meme", "Meme"), ("image", "Picture"), ("video", "Video")] {
            let button = app.buttons["witly-dub-make-\(kind)"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), kind)
            XCTAssertEqual(button.label, title)
            Thread.sleep(forTimeInterval: 0.5)
            XCTAssertEqual(button.frame.midY, middle, accuracy: 1.5)
        }
        XCTAssertTrue(idea(1, in: app).exists, "the reply stays")
    }
    
    /// A tap on the mascot, "GIFs and memes", a picture, back to the list, × back to the reply, and away.
    func testGIFs() {
        let app = open("dubGifs")
        let pill = app.buttons["witly-dub-gifs"]
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        assertIsInPlace(pill)
        XCTAssertEqual(pill.label, "GIFs and memes")
        XCTAssertEqual(pill.frame.width, app.frame.width <= 355 ? 62 : 68, accuracy: 0.5)
        let (make, suggestions) = (app.buttons["witly-dub-make"].frame, app.buttons["witly-dub-suggestions"].frame)
        XCTAssertLessThan(make.maxX, pill.frame.minX + 0.5)
        XCTAssertLessThan(pill.frame.maxX, suggestions.minX + 0.5)
        XCTAssertEqual(pill.frame.midY, suggestions.midY, accuracy: 1)
        attach(app, "dubGifs-Row")
        
        pill.tap()
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        assertIsInPlace(item)
        XCTAssertFalse(card(in: app).exists)
        XCTAssertTrue(app.buttons["GIFs"].isSelected)
        XCTAssertLessThan(app.buttons["GIFs"].frame.maxX, app.buttons["Memes"].frame.minX)
        let search = app.textFields["witly-popular-field"]
        XCTAssertEqual(search.placeholderValue, "Search KLIPY")
        let sheet = element("witly-popular-sheet", in: app)
        XCTAssertEqual(sheet.frame.minX, 8, accuracy: 1)
        XCTAssertEqual(sheet.frame.maxX, app.frame.width - 8, accuracy: 1)
        XCTAssertLessThan(sheet.frame.maxY, messageField(in: app).frame.minY)
        XCTAssertGreaterThanOrEqual(sheet.frame.minY, app.navigationBars.firstMatch.frame.maxY + 79)
        attach(app, "dubGifs-Sheet")
        
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertEqual(send.label, "Send to Priya")
        XCTAssertTrue(app.staticTexts["GIF"].exists)
        XCTAssertTrue(app.images["On repeat"].exists)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "dubGifs-Opened")
        
        let back = app.buttons["witly-popular-back"].firstMatch
        XCTAssertEqual(back.label, "Back")
        // Nothing of the list is there for VoiceOver.
        XCTAssertEqual(app.buttons.matching(identifier: "witly-popular-back").count, 1)
        XCTAssertFalse(item.exists)
        XCTAssertFalse(search.exists)
        back.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        assertIsInPlace(item)
        XCTAssertFalse(back.exists)
        app.buttons["witly-popular-close"].tap()
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 5), "The same reply")
        XCTAssertFalse(item.exists)
        
        assertIsInPlace(pill)
        pill.tap()
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        app.buttons["Put Dub away"].tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 5))
        XCTAssertFalse(pill.exists)
        XCTAssertFalse(card(in: app).exists)
    }
    
    /// The quote stands at the top of the sheet, also with a picture open. Its × takes only the quote away.
    func testGIFsForAHeldMessage() {
        let app = open("dubGifsReply")
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 20))
        assertIsInPlace(item)
        let (quote, sheet) = (element("witly-popular-quote", in: app), element("witly-popular-sheet", in: app))
        XCTAssertTrue(quote.exists)
        XCTAssertEqual(quote.frame.minY, sheet.frame.minY + 20, accuracy: 1)
        XCTAssertEqual(quote.frame.minX, sheet.frame.minX + 12, accuracy: 1)
        XCTAssertLessThanOrEqual(quote.frame.maxY, app.textFields["witly-popular-field"].frame.minY + 0.5)
        attach(app, "dubGifsReply-Sheet")
        
        item.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertTrue(quote.exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "witly-popular-quote").count, 1)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "dubGifsReply-Opened")
        
        quote.buttons["Don’t reply to this message"].tap()
        XCTAssertTrue(quote.waitForNonExistence(timeout: 5))
        XCTAssertTrue(send.exists)
        attach(app, "dubGifsReply-Without-Quote")
    }
    
    /// On its side it is the full page. With the largest text a picture scrolls, so that Send can be reached.
    func testGIFsForAHeldMessageOnItsSide() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for (name, textSize) in [("Usual", "UICTContentSizeCategoryL"), ("Largest-Text", "UICTContentSizeCategoryAccessibilityXXXL")] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = open("dubGifsReply", textSize: textSize)
            let item = app.buttons["Preview On repeat"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 20), name)
            item.tap()
            let send = app.buttons["witly-popular-send"]
            XCTAssertTrue(send.waitForExistence(timeout: 10), name)
            XCTAssertTrue(element("witly-popular-quote", in: app).exists, name)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "dubGifsReply-Side-\(name)")
            for _ in 0..<4 where !app.frame.contains(send.frame) {
                app.swipe(.up)
            }
            XCTAssertTrue(app.frame.contains(send.frame), name)
            XCTAssertTrue(send.isHittable, name)
            attach(app, "dubGifsReply-Side-Send-\(name)")
        }
    }
    
    /// In the real chat: hold a message, "GIFs & memes" in its menu, and the sheet comes up with that message as its quote.
    func testAHeldMessageOpensGIFs() {
        let app = open("dubGifs", others: ["WITLY_MESSAGE_MENU": "1", "WITLY_HELD_MESSAGE": "1"])
        assertIsInPlace(app.buttons["witly-dub-gifs"])
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "the WHOLE thing")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.press(forDuration: 1.2)
        
        let menu = element(A11yIdentifiers.roomScreen.timelineItemActionMenu, in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        let tile = menu.buttons["GIFs and memes"]
        assertIsInPlace(tile)
        attach(app, "Held-GIFs-And-Memes")
        tile.tap()
        
        XCTAssertTrue(element("witly-popular-quote", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("witly-popular-sheet", in: app).exists)
        XCTAssertFalse(menu.exists)
        attach(app, "Held-GIFs-And-Memes-Opened")
    }
    
    /// On its side the menu at the bottom opens, and from there the full page.
    func testAHeldMessageOpensGIFsOnItsSide() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "An iPad has room for it to float")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = open("dubGifs", others: ["WITLY_MESSAGE_MENU": "1", "WITLY_HELD_MESSAGE": "1"])
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "who's telling him")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        // The reply comes in above the field first.
        Thread.sleep(forTimeInterval: 3)
        message.press(forDuration: 1.2)
        
        // Two empty elements have the identifier as well, and come first.
        let menu = app.scrollViews[A11yIdentifiers.roomScreen.timelineItemActionMenu].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        let row = menu.buttons["GIFs and memes"]
        for _ in 0..<6 where !(row.exists && row.isHittable) {
            menu.swipeUp()
        }
        assertIsInPlace(row)
        attach(app, "Held-GIFs-And-Memes-Side")
        row.tap()
        
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        XCTAssertFalse(menu.exists)
        item.tap()
        XCTAssertTrue(element("witly-popular-quote", in: app).waitForExistence(timeout: 10))
        attach(app, "Held-GIFs-And-Memes-Side-Opened")
    }
    
    /// One pill for both, which always opens GIFs. Make and Suggestions still lead to their own rows, and Back from each to the same three.
    func testThePillAlwaysOpensGIFs() {
        let app = open("dubGifs")
        let pill = app.buttons["witly-dub-gifs"]
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        for (button, next) in [("witly-dub-make", "witly-dub-make-meme"), ("witly-dub-suggestions", "witly-mood-dry")] {
            assertIsInPlace(app.buttons[button])
            app.buttons[button].tap()
            XCTAssertTrue(app.buttons[next].firstMatch.waitForExistence(timeout: 5), button)
            XCTAssertFalse(pill.exists, button)
            assertIsInPlace(app.buttons["witly-dub-back"])
            app.buttons["witly-dub-back"].tap()
            XCTAssertTrue(pill.waitForExistence(timeout: 5), button)
        }
        
        let (gifs, memes) = (app.buttons["GIFs"], app.buttons["Memes"])
        assertIsInPlace(pill)
        pill.tap()
        XCTAssertTrue(gifs.waitForExistence(timeout: 5))
        XCTAssertTrue(gifs.isSelected)
        assertIsInPlace(memes)
        memes.tap()
        XCTAssertTrue(app.buttons["Preview Just one song"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(memes.isSelected)
        attach(app, "dubGifs-Memes")
        app.buttons["witly-popular-close"].tap()
        
        assertIsInPlace(pill)
        pill.tap()
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(gifs.isSelected)
    }
    
    /// Hold the mascot, "GIFs and memes". What was typed stays, and a tap in the message field closes the sheet and brings the keyboard.
    func testGIFsFromTheMascotKeepTheDraft() {
        let app = open("dubGifs")
        assertIsInPlace(app.buttons["witly-dub-gifs"])
        let field = messageField(in: app)
        field.tap()
        field.typeText("My own words")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show Dub' OR label BEGINSWITH 'Put Dub away'")).firstMatch.press(forDuration: 1)
        // The row under a reply has a button of that name too.
        let row = element("witly-shortcuts", in: app).buttons["GIFs and memes"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        assertIsInPlace(row)
        row.tap()
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        assertIsInPlace(item)
        XCTAssertTrue((field.value as? String ?? "").contains("My own words"))
        attach(app, "dubGifs-Draft")
        
        field.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 5))
        let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [hasCursor], timeout: 5), .completed)
        XCTAssertTrue((field.value as? String ?? "").contains("My own words"))
    }
    
    /// Up by the results, which don't scroll before it is the full page. Down they scroll to their start first, then it floats, then it goes.
    func testPullingTheSheet() {
        let app = open("dubGifsCard")
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 20))
        assertIsInPlace(item)
        let (sheet, handle) = (element("witly-popular-sheet", in: app), app.buttons["witly-popular-handle"])
        let floating = sheet.frame
        XCTAssertEqual(handle.label, "Show more")
        func pull(_ way: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: sheet.frame.midX, dy: floating.minY + 150))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: way)), withVelocity: .default, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.8)
        }
        
        pull(-150)
        XCTAssertEqual(handle.label, "Show less")
        XCTAssertEqual(sheet.frame.minX, 0, accuracy: 1)
        XCTAssertEqual(sheet.frame.width, app.frame.width, accuracy: 1)
        XCTAssertLessThan(sheet.frame.minY, floating.minY - 60)
        XCTAssertFalse(messageField(in: app).exists, "Nothing of the chat is there for VoiceOver")
        let start = app.buttons["GIFs"].frame.maxY + 8
        XCTAssertEqual(item.frame.minY, start, accuracy: 2, "The results are still at their start")
        attach(app, "dubGifs-Full")
        
        pull(-150)
        XCTAssertLessThan(item.frame.minY, start - 60, "Now they scroll")
        pull(60)
        XCTAssertEqual(handle.label, "Show less", "Down they scroll first")
        pull(250)
        XCTAssertEqual(handle.label, "Show less", "Not past their start in the same pull")
        XCTAssertEqual(item.frame.minY, start, accuracy: 2)
        pull(200)
        XCTAssertEqual(handle.label, "Show more")
        XCTAssertEqual(sheet.frame.minY, floating.minY, accuracy: 1)
        XCTAssertEqual(sheet.frame.maxY, floating.maxY, accuracy: 1)
        pull(200)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["witly-dub-gifs"].waitForExistence(timeout: 5), "The row is back")
    }
    
    /// The grip by a tap, as VoiceOver does it, and by a pull.
    func testTheGrip() {
        let app = open("dubGifsCard")
        let handle = app.buttons["witly-popular-handle"]
        XCTAssertTrue(handle.waitForExistence(timeout: 20))
        assertIsInPlace(app.buttons["Preview On repeat"].firstMatch)
        let sheet = element("witly-popular-sheet", in: app)
        let floating = sheet.frame
        // Its upper end, as the field covers the lower one.
        let bar = handle.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.25))
        bar.tap()
        XCTAssertTrue(handle.wait(for: \.label, toEqual: "Show less", timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        bar.press(forDuration: 0.05, thenDragTo: bar.withOffset(.init(dx: 0, dy: 200)), withVelocity: .default, thenHoldForDuration: 0.2)
        XCTAssertTrue(handle.wait(for: \.label, toEqual: "Show more", timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(sheet.frame.minY, floating.minY, accuracy: 1)
        bar.press(forDuration: 0.05, thenDragTo: bar.withOffset(.init(dx: 0, dy: 200)), withVelocity: .default, thenHoldForDuration: 0.2)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
    }
    
    /// A tap in the field opens the full page with the keyboard, and it stays full without that. Then a search that finds nothing.
    func testSearchingInTheSheet() {
        let app = open("dubGifsCard")
        let field = app.textFields["witly-popular-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        assertIsInPlace(field)
        XCTAssertFalse(app.buttons["witly-popular-search"].exists, "There is nothing to search for yet")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        let handle = app.buttons["witly-popular-handle"]
        XCTAssertTrue(handle.wait(for: \.label, toEqual: "Show less", timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "dubGifs-Keyboard")
        field.typeText("jazz walrus")
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.exists, "Typing searches nothing")
        app.buttons["witly-popular-search"].tap()
        XCTAssertTrue(app.staticTexts["Nothing found"].waitForExistence(timeout: 5))
        XCTAssertEqual(handle.label, "Show less")
        attach(app, "dubGifs-Nothing")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(app.buttons["Clear search"].frame.maxY, app.keyboards.firstMatch.frame.minY + 0.5, "The words stand above the keyboard")
        attach(app, "dubGifs-Nothing-Keyboard")
        app.buttons["Clear search"].tap()
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["witly-popular-close"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["witly-dub-gifs"].waitForExistence(timeout: 5))
    }
    
    /// The chat behind it can be scrolled.
    func testTheChatScrollsAboveTheSheet() {
        let app = open("dubGifsCard")
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 20))
        assertIsInPlace(item)
        let sheet = element("witly-popular-sheet", in: app).frame
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "who's telling him")).firstMatch
        XCTAssertTrue(message.exists)
        let before = message.frame.minY
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: sheet.midX, dy: sheet.minY - 50))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 120)), withVelocity: .default, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertGreaterThan(message.frame.minY, before + 40)
        XCTAssertTrue(item.isHittable, "The sheet stays")
    }
    
    /// The row and the sheet in dark and with the largest text, for pictures.
    func testGIFsInDarkAndWithTheLargestText() {
        for (screen, identifier) in [("dubGifs", "witly-dub-gifs"), ("dubGifsCard", "witly-popular-item"), ("dubGifsReply", "witly-popular-item")] {
            for (name, isDark, textSize) in [("Dark", true, "UICTContentSizeCategoryL"), ("Largest-Text", false, "UICTContentSizeCategoryAccessibilityXXXL")] {
                let app = open(screen, isDark: isDark, textSize: textSize)
                XCTAssertTrue(element(identifier, in: app).waitForExistence(timeout: 20), "\(screen), \(name)")
                Thread.sleep(forTimeInterval: 1)
                attach(app, "\(screen)-\(name)-For-UX")
            }
        }
    }
    
    /// The pull that makes it the full page scrolls nothing, the next one does.
    func testBackInTheSheetLeadsToWhereTheListWasScrolled() throws {
        let app = open("dubGifsCard")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 20))
        assertIsInPlace(items.firstMatch)
        showMore(in: app)
        try WitlyPopularUITests.assertKeepsPlace(items, in: app, back: app.buttons["witly-popular-back"]) {
            let start = element("witly-popular-sheet", in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -90)), withVelocity: .default, thenHoldForDuration: 0.3)
        }
    }
    
    /// In columns of different shapes, at the edges of the sheet, floating and as the full page after a scroll. The one that is open leaves the
    /// sheet as high as it was.
    func testATapOpensTheOneUnderTheFinger() {
        executionTimeAllowance = 300 // Two heights with every result that shows.
        let app = open("dubGifsCard")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 20))
        assertIsInPlace(items.firstMatch)
        let sheet = element("witly-popular-sheet", in: app)
        let send = app.buttons["witly-popular-send"]
        for isScrolled in [false, true] {
            if isScrolled {
                showMore(in: app)
                let start = sheet.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -110)), withVelocity: .default, thenHoldForDuration: 0.3)
            }
            let whole = sheet.frame
            attach(app, "dubGifs-Shapes-\(isScrolled ? "Scrolled" : "Top")")
            let top = app.buttons["Memes"].frame.maxY + 8
            // The part of each that shows, which is cut off at the top and at the bottom. Not behind the home indicator.
            let part = CGRect(x: whole.minX, y: top, width: whole.width, height: min(whole.maxY, app.frame.maxY - 34) - top)
            let shown = items.allElementsBoundByIndex.map { (label: $0.label, frame: $0.frame.intersection(part)) }
                .filter { $0.frame.height > 16 }
            XCTAssertGreaterThanOrEqual(shown.count, 5)
            XCTAssertEqual(Set(shown.map { Int($0.frame.minX.rounded()) }).count, 3)
            for (label, frame) in shown {
                // Near its lower corner, where one beside or below it would be hit by mistake.
                app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: frame.minX + 14, dy: frame.maxY - 6)).tap()
                XCTAssertTrue(send.waitForExistence(timeout: 5), label)
                let picture = app.images[label.replacingOccurrences(of: "Preview ", with: "")]
                XCTAssertTrue(picture.exists, label)
                XCTAssertEqual(sheet.frame.minY, whole.minY, accuracy: 1, label)
                XCTAssertEqual(sheet.frame.maxY, whole.maxY, accuracy: 1, label)
                XCTAssertLessThanOrEqual(picture.frame.maxY, send.frame.minY + 0.5, label)
                if label == "Preview Good morning" {
                    attach(app, "dubGifs-Tall-\(isScrolled ? "Full" : "Floating")")
                }
                app.buttons["witly-popular-back"].firstMatch.tap()
                XCTAssertTrue(send.waitForNonExistence(timeout: 5), label)
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
    }
    
    /// Send comes up where the second row was, so the second of two quick taps on a picture there would send it.
    func testASecondQuickTapOnAPictureSendsNothing() throws {
        let app = open("dubGifsCardSlow")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 20))
        assertIsInPlace(items.firstMatch)
        // First only where Send is.
        items.firstMatch.tap()
        let send = app.buttons["witly-popular-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        let button = send.frame
        app.buttons["witly-popular-back"].firstMatch.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        assertIsInPlace(items.firstMatch)
        
        let card = element("witly-popular-sheet", in: app).frame
        let shared = items.allElementsBoundByIndex.map { $0.frame.intersection(button).intersection(card) }.first { $0.width > 20 && $0.height > 10 }
        let place = try XCTUnwrap(shared, "There has to be a picture where Send comes up, or this proves nothing")
        let point = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: place.midX, dy: place.midY))
        // `doubleTap()` proves nothing: its second tap never reaches what the first one brought.
        point.tap()
        point.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        // One that counted would keep it busy, and so inactive.
        XCTAssertTrue(send.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        // And one that surely comes after the picture.
        point.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(send.exists && send.isEnabled, "The second tap sent it")
        attach(app, "dubGifs-Tapped-Twice")
        
        // Each tap started the twelve seconds again.
        Thread.sleep(forTimeInterval: 13)
        point.tap()
        XCTAssertTrue(send.wait(for: \.isEnabled, toEqual: false, timeout: 5), "A tap there has to count in the end")
    }
    
    /// It costs none, so it is there under the line about the credits, and × leads to that line.
    func testGIFsWithoutCredits() {
        let app = open("dubGifsOut")
        let pill = app.buttons["witly-dub-gifs"]
        XCTAssertTrue(pill.waitForExistence(timeout: 20))
        assertIsInPlace(pill)
        XCTAssertTrue(app.staticTexts["Out of AI credits"].exists)
        XCTAssertFalse(app.buttons["witly-dub-suggestions"].exists)
        XCTAssertGreaterThan(pill.frame.minY, app.buttons["See credits"].frame.maxY - 0.5)
        attach(app, "dubGifs-Without-Credits")
        pill.tap()
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Out of AI credits"].exists)
        app.buttons["witly-popular-close"].tap()
        XCTAssertTrue(app.staticTexts["Out of AI credits"].waitForExistence(timeout: 5))
        XCTAssertTrue(pill.exists)
    }
    
    func testMakeOpensTheSheet() {
        for kind in ["meme", "image", "video"] {
            let app = open("dubMake")
            let button = app.buttons["witly-dub-make-\(kind)"]
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            button.tap()
            let title = app.descendants(matching: .any)["witly-make-kind"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10), kind)
            XCTAssertTrue(app.buttons["GIFs and memes"].firstMatch.waitForExistence(timeout: 10), kind)
            attach(app, "dubMake-Sheet-\(kind)")
            // It takes no tap for 0.7 seconds once it opens.
            Thread.sleep(forTimeInterval: 0.8)
            app.buttons["witly-make-close"].tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5), kind)
        }
    }
    
    /// Witly's ideas wait there for the Make sheet: the one for the kind is filled in, for a picture the best one, as none is for that, and the
    /// menu opens it empty.
    func testMakeHasTheIdeas() {
        for isDark in [false, true] {
            let app = open("dubMakeIdeas", isDark: isDark)
            let (meme, video) = (app.buttons["JUST ONE SONG…"].firstMatch, app.buttons["Jonah's red cape flies up in the spotlight"].firstMatch)
            let scene = app.textFields["witly-make-prompt"].firstMatch
            for kind in ["meme", "video", "image"] {
                let button = app.buttons["witly-dub-make-\(kind)"]
                XCTAssertTrue(button.waitForExistence(timeout: 20), kind)
                Thread.sleep(forTimeInterval: 1)
                button.tap()
                XCTAssertTrue(meme.waitForExistence(timeout: 10), kind)
                XCTAssertTrue(video.exists, kind)
                XCTAssertTrue(app.buttons["GIFs and memes"].firstMatch.waitForExistence(timeout: 10), kind)
                XCTAssertEqual(meme.isSelected, kind != "video", kind)
                XCTAssertEqual(video.isSelected, kind == "video", kind)
                let words = scene.value as? String ?? ""
                XCTAssertEqual(words.hasPrefix("Jonah taking the stage."), kind != "video", "\(kind): \(words)")
                XCTAssertEqual(words.hasPrefix("The spotlight swings"), kind == "video", "\(kind): \(words)")
                attach(app, "dubMakeIdeas-\(kind)-\(isDark ? "Dark" : "Light")")
                Thread.sleep(forTimeInterval: 0.8)
                app.buttons["witly-make-close"].tap()
                XCTAssertTrue(meme.waitForNonExistence(timeout: 5), kind)
            }
            
            app.buttons["Put Dub away"].firstMatch.press(forDuration: 1)
            let make = app.buttons["Make something"].firstMatch
            XCTAssertTrue(make.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            make.tap()
            XCTAssertTrue(meme.waitForExistence(timeout: 10))
            XCTAssertTrue(video.exists)
            XCTAssertFalse(meme.isSelected || video.isSelected)
            XCTAssertFalse((scene.value as? String ?? "").hasPrefix("Jonah"))
            attach(app, "dubMakeIdeas-Menu-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// They come after 25 seconds. The sheet has said after 10 that there is none, so nothing is filled in any more.
    func testLateIdeas() {
        let app = openMakeSheetBeforeItsIdeas()
        attach(app, "dubMakeLate-Before")
        let scene = app.textFields["witly-make-prompt"].firstMatch
        XCTAssertTrue(app.buttons["Not today"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(element("witly-make-looking", in: app).exists)
        XCTAssertEqual(scene.label, "Describe the meme", "The field keeps its name")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "dubMakeLate-Nothing")
        let meme = app.buttons["JUST ONE SONG…"].firstMatch
        XCTAssertTrue(meme.waitForExistence(timeout: 40))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(meme.isSelected)
        XCTAssertFalse((scene.value as? String ?? "").hasPrefix("Jonah"))
        attach(app, "dubMakeLate-After")
        meme.tap()
        expectation(for: .init { _, _ in (scene.value as? String ?? "").hasPrefix("Jonah taking the stage.") }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(app.textFields["witly-make-lettering"].firstMatch.value as? String, "JUST ONE SONG…")
    }
    
    /// Only the row under a reply asks for an idea in the field.
    func testLateIdeasFromTheMenu() {
        let app = open("dubMakeLate")
        XCTAssertTrue(app.buttons["witly-dub-make-meme"].waitForExistence(timeout: 20))
        app.buttons["Put Dub away"].firstMatch.press(forDuration: 1)
        let make = app.buttons["Make something"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        make.tap()
        XCTAssertTrue(app.buttons["Not today"].firstMatch.waitForExistence(timeout: 10), "Before they are there")
        let meme = app.buttons["JUST ONE SONG…"].firstMatch
        XCTAssertTrue(meme.waitForExistence(timeout: 40))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(meme.isSelected)
        XCTAssertFalse((app.textFields["witly-make-prompt"].firstMatch.value as? String ?? "").hasPrefix("Jonah"))
        attach(app, "dubMakeLate-Menu")
    }
    
    /// With the cursor in the field nothing changes, though it is empty.
    func testLateIdeasWithTheCursorInTheField() {
        let app = openMakeSheetBeforeItsIdeas()
        let scene = app.textFields["witly-make-prompt"].firstMatch
        scene.tap()
        // Longer than they take.
        Thread.sleep(forTimeInterval: 30)
        XCTAssertFalse((scene.value as? String ?? "").hasPrefix("Jonah"))
    }
    
    /// The first one still comes to the place that waits for it, and nothing else changes.
    func testLateIdeasAfterATap() {
        let app = open("dubMakeLook")
        openMakeSheet("meme", in: app)
        let snail = app.buttons["On my way"].firstMatch
        snail.tap()
        XCTAssertTrue(element("witly-make-looking", in: app).exists)
        let meme = app.buttons["JUST ONE SONG…"].firstMatch
        XCTAssertTrue(meme.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(snail.isSelected)
        XCTAssertFalse(meme.isSelected)
        XCTAssertEqual(app.textFields["witly-make-prompt"].firstMatch.value as? String, "A snail racing down an empty motorway.")
    }
    
    /// Without an idea Witly looks for one, and the empty field takes it.
    func testMakeLooksForAnIdea() {
        for isDark in [false, true] {
            let app = open("dubMakeLook", isDark: isDark)
            openMakeSheet("meme", in: app)
            attach(app, "dubMakeLook-Looking-\(isDark ? "Dark" : "Light")")
            let looking = element("witly-make-looking", in: app)
            let top = app.buttons["witly-make-close"].frame.minY
            XCTAssertFalse(app.buttons["Looking…"].exists, "Nothing to tap")
            let meme = app.buttons["JUST ONE SONG…"].firstMatch
            XCTAssertTrue(meme.waitForExistence(timeout: 20))
            XCTAssertTrue(looking.waitForNonExistence(timeout: 5))
            let words = app.textFields["witly-make-prompt"].firstMatch
            expectation(for: .init { _, _ in (words.value as? String ?? "").hasPrefix("Jonah taking the stage.") }, evaluatedWith: nil)
            waitForExpectations(timeout: 5)
            XCTAssertTrue(meme.isSelected)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(app.buttons["witly-make-close"].frame.minY, top, accuracy: 1.5, "The sheet keeps its height")
            attach(app, "dubMakeLook-Found-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// With the largest text the note is as high as the longer hint while Witly looks. It keeps that room while the field is in use.
    func testTheNoteHasRoomForTheHintThatWaits() {
        let app = open("dubMakeLook", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        openMakeSheet("meme", in: app)
        let (scene, words) = (app.textFields["witly-make-prompt"].firstMatch, app.textFields["witly-make-lettering"].firstMatch)
        func room() -> CGFloat {
            words.frame.minY - scene.frame.minY
        }
        let waiting = room()
        attach(app, "Largest-Hint-Waiting")
        scene.tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(room(), waiting, accuracy: 2, "It doesn't get lower while it is in use.")
        app.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Largest-Hint-Short")
        // "Describe the meme, or wait for an idea…" has at least a line more than "Describe the meme…".
        XCTAssertGreaterThan(waiting - room(), 50)
    }
    
    /// When there is none the empty note says so, and the next sheet is as always and doesn't look again.
    func testMakeFindsNoIdea() {
        let app = open("dubMakeLook")
        openMakeSheet("video", in: app)
        XCTAssertTrue(app.buttons["Not today"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(element("witly-make-looking", in: app).exists)
        XCTAssertFalse(app.buttons["Not today"].firstMatch.isSelected)
        XCTAssertEqual(app.textFields["witly-make-prompt"].firstMatch.label, "Describe the video", "The field keeps its name")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "dubMakeLook-Nothing")
        app.buttons["witly-make-close"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["witly-make-kind"].firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["witly-dub-make-video"].tap()
        XCTAssertTrue(app.buttons["Not today"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(element("witly-make-looking", in: app).exists)
    }
    
    /// All in the row makes a new round, and the row stays open.
    func testAll() {
        let app = open("dubMoods")
        let all = app.buttons["witly-dub-all"]
        XCTAssertTrue(all.waitForExistence(timeout: 20))
        idea(1, in: app).swipeLeft()
        XCTAssertTrue(idea(2, in: app).waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        all.tap()
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 10), "the first reply of the new round")
        XCTAssertTrue(app.buttons["witly-mood-dry"].firstMatch.exists)
    }
    
    func testHint() {
        let app = open("dubMoods")
        let hint = app.buttons["witly-dub-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 20))
        hint.tap()
        let field = app.textFields["witly-dub-hint_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        XCTAssertEqual(app.buttons["witly-dub-back"].label, "Back to moods")
        let send = app.buttons["witly-dub-hint_send"]
        XCTAssertEqual(send.label, "Get ideas with this hint")
        XCTAssertFalse(send.isEnabled)
        field.typeText("say yes")
        XCTAssertLessThanOrEqual(field.frame.maxY, app.keyboards.firstMatch.frame.minY + 0.5)
        attach(app, "dubHint-Typed")
        send.tap()
        XCTAssertTrue(app.buttons["witly-mood-dry"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 10))
    }
    
    /// The card and the field for the hint keep their place above the keyboard.
    func testWhatIsTypedForAHintGrowsWithTheText() {
        var heights: [CGFloat] = []
        for textSize in ["UICTContentSizeCategoryXXXL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = open("dubHint", textSize: textSize)
            let field = app.textFields["witly-dub-hint_field"]
            XCTAssertTrue(field.waitForExistence(timeout: 20))
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            field.typeText("say yes, but only if he brings the cape back on Friday")
            Thread.sleep(forTimeInterval: 1)
            attach(app, "dubHint-Typed-\(textSize.contains("Accessibility") ? "Largest-Text" : "Large-Text")")
            // On a small phone the keyboard can leave no room for the card.
            if app.frame.height > 800 {
                XCTAssertTrue(card(in: app).exists)
                XCTAssertLessThanOrEqual(card(in: app).frame.maxY, field.frame.minY + 0.5)
            }
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 0.5)
            heights.append(field.frame.height)
        }
        // A line of 28 points instead of 23, and still one.
        XCTAssertGreaterThan(heights[1], heights[0] + 3)
        XCTAssertLessThan(heights[1], heights[0] * 1.5)
    }
    
    /// The arrow has the full colour only while the field is in use. A tap on the background of the chat puts the keyboard away.
    func testTheArrowOfAHintIsSoftWhileTheFieldIsNotInUse() {
        for isDark in [false, true] {
            let app = open("dubMoods", isDark: isDark)
            let hint = app.buttons["witly-dub-hint"]
            XCTAssertTrue(hint.waitForExistence(timeout: 20))
            hint.tap()
            let field = app.textFields["witly-dub-hint_field"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            field.typeText("say yes")
            Thread.sleep(forTimeInterval: 1)
            let send = app.buttons["witly-dub-hint_send"]
            let inUse = fill(of: send)
            XCTAssertEqual(inUse.count, 3)
            
            // At the very edge, which no message reaches.
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 2, dy: app.navigationBars.firstMatch.frame.maxY + 40)).tap()
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "dubHint-Not-In-Use-\(isDark ? "Dark" : "Light")")
            XCTAssertTrue(send.isEnabled, "It still sends.")
            XCTAssertEqual(field.value as? String, "say yes")
            let resting = fill(of: send)
            XCTAssertGreaterThan(zip(inUse, resting).map { abs($0 - $1) }.reduce(0, +), 60, "\(inUse) \(resting)")
            
            field.tap()
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            for (one, other) in zip(inUse, fill(of: send)) {
                XCTAssertEqual(one, other, accuracy: 12)
            }
        }
    }
    
    /// The field is only as high as its text, and the room above and below it has to work too.
    func testATapAtTheEdgesOfTheHintPutsTheCursorIn() {
        let app = open("dubHint")
        let field = app.textFields["witly-dub-hint_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        // Of the 44 points around the middle.
        for distance in [CGFloat(-21), 21] {
            // Without words it sends nothing, and only the keyboard goes.
            field.typeText("\n")
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            let frame = field.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: frame.midX, dy: frame.midY + distance)).tap()
            let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: field)
            XCTAssertEqual(XCTWaiter.wait(for: [hasCursor], timeout: 5), .completed, "\(Int(distance)) points from the middle")
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        }
    }
    
    /// While replies are being made a hint can be written and not sent, and it stays when the row changes.
    func testHintWhileThinking() {
        let app = open("dubAgain")
        let hint = app.buttons["witly-dub-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 20))
        hint.tap()
        let field = app.textFields["witly-dub-hint_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        field.typeText("say yes")
        XCTAssertFalse(app.buttons["witly-dub-hint_send"].isEnabled)
        app.buttons["witly-dub-back"].tap()
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        hint.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "say yes")
    }
    
    // MARK: - A finger that slowly moves over a button
    
    /// It would cost credits. The second reply is on the card, and a new round would start with the first.
    func testSlowDragOnAll() {
        let app = open("dubMoods")
        let all = app.buttons["witly-dub-all"]
        XCTAssertTrue(all.waitForExistence(timeout: 20))
        idea(1, in: app).swipeLeft()
        XCTAssertTrue(idea(2, in: app).waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        for distance in [CGFloat(20), -20, 40, -40, 60, -60] {
            slowDrag(all, by: distance)
            XCTAssertTrue(idea(2, in: app).exists, "Moving by \(Int(distance)) points pressed All")
        }
        attach(app, "slowDrag-All")
    }
    
    func testSlowDragOnSend() {
        let app = open("dubMoods")
        let hint = app.buttons["witly-dub-hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 20))
        slowDrag(hint, by: -40)
        XCTAssertTrue(hint.exists, "Moving pressed Hint")
        hint.tap()
        let field = app.textFields["witly-dub-hint_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        field.typeText("say yes")
        for distance in [CGFloat(20), -20, 40, -40, -60] {
            slowDrag(app.buttons["witly-dub-hint_send"], by: distance)
            XCTAssertTrue(field.exists, "Moving by \(Int(distance)) points pressed Send")
        }
        attach(app, "slowDrag-Send")
    }
    
    /// The mascot has a tap of its own and isn't a button. The first tap costs credits too. A finger that hardly moves at first holds it,
    /// which may open its menu, but never asks for a reply.
    func testSlowDragOnTheMascot() {
        let app = open("dub")
        let dub = app.buttons["Dub, show reply ideas"]
        XCTAssertTrue(dub.waitForExistence(timeout: 20))
        let menu = element("witly-shortcuts", in: app)
        for distance in [CGFloat(20), -20, 40, -40, 60, -60] {
            slowDrag(dub, by: distance)
            XCTAssertFalse(card(in: app).exists, "Moving by \(Int(distance)) points tapped the mascot")
            if menu.exists {
                // Up in the chat.
                app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)).tap()
                XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 1)
                // It would have hidden a reply.
                XCTAssertFalse(card(in: app).exists, "Moving by \(Int(distance)) points asked for a reply behind the menu")
            }
            XCTAssertTrue(dub.exists, "Moving by \(Int(distance)) points left something open")
        }
        attach(app, "slowDrag-Mascot")
    }
    
    func testWithoutSeveralMoods() {
        var app = open("dubOneMood")
        XCTAssertTrue(app.buttons["witly-mood-dry"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["witly-dub-back"].exists)
        let all = app.buttons["witly-dub-all"]
        XCTAssertEqual(all.label, "New ideas in all moods")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(all.frame.maxX, app.frame.maxX - 12, accuracy: 1.5)
        let back = app.buttons["witly-dub-back"].frame
        XCTAssertGreaterThan(back.minX, app.frame.minX + 30, "the three stand together at the end")
        XCTAssertEqual(back.maxX, app.buttons["witly-mood-dry"].firstMatch.frame.minX, accuracy: 12)
        
        app = open("dubNoMoods")
        XCTAssertTrue(app.buttons["witly-dub-all"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["witly-dub-back"].exists)
        XCTAssertEqual(app.buttons["witly-dub-all"].label, "More suggestions")
        XCTAssertFalse(app.buttons["witly-mood-dry"].exists)
    }
    
    /// The card stands aside, the row stays, and any touch ends it.
    func testSwipeHint() {
        var app = open("dubSwipe")
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 3)
        let end = app.frame.maxX - 12
        XCTAssertEqual(idea(1, in: app).frame.maxX, end - 21, accuracy: 1.5)
        XCTAssertEqual(app.buttons["witly-dub-suggestions"].frame.maxX, end, accuracy: 1.5)
        // On the chat, where nothing else happens.
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.3)).tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(idea(1, in: app).frame.maxX, end, accuracy: 1.5)
        
        app = open("dubSwipeStill")
        XCTAssertTrue(idea(1, in: app).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 3)
        XCTAssertEqual(idea(1, in: app).frame.maxX, end, accuracy: 1.5)
        idea(1, in: app).swipeLeft()
        XCTAssertTrue(idea(2, in: app).waitForExistence(timeout: 5))
        attach(app, "dubSwipeStill-Swiped")
    }
    
    // MARK: - Helpers
    
    private func openMakeSheetBeforeItsIdeas() -> XCUIApplication {
        let app = open("dubMakeLate")
        openMakeSheet("meme", in: app)
        return app
    }
    
    /// Witly still looks for its idea then.
    private func openMakeSheet(_ kind: String, in app: XCUIApplication) {
        let button = app.buttons["witly-dub-make-\(kind)"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        button.tap()
        XCTAssertTrue(element("witly-make-looking", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["On my way"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Not today"].firstMatch.exists)
        // It takes no tap for 0.7 seconds once it opens.
        Thread.sleep(forTimeInterval: 0.8)
    }
    
    /// Nothing in the row or on the card leaves the screen, and it all stands above the message field.
    private func checkRow(in app: XCUIApplication, _ place: String) {
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch.frame
        let names = ["witly-dub-back", "witly-dub-make", "witly-dub-gifs", "witly-dub-suggestions", "witly-dub-all", "witly-dub-hint", "witly-dub-hint_field",
                     "witly-dub-hint_send", "witly-dub-make-meme", "witly-dub-make-image", "witly-dub-make-video"]
        for name in names {
            let part = element(name, in: app)
            guard part.exists else { continue }
            XCTAssertGreaterThanOrEqual(part.frame.minX, app.frame.minX - 0.5, "\(name), \(place)")
            XCTAssertLessThanOrEqual(part.frame.maxX, app.frame.maxX + 0.5, "\(name), \(place)")
            XCTAssertLessThanOrEqual(part.frame.maxY, field.minY + 0.5, "\(name), \(place)")
            // Its frame is that of the text. `testATapAtTheEdgesOfTheHintPutsTheCursorIn` taps around it.
            guard name != "witly-dub-hint_field" else { continue }
            XCTAssertGreaterThanOrEqual(part.frame.height, 43.5, "\(name), \(place)")
        }
        let card = card(in: app)
        if card.exists {
            XCTAssertGreaterThanOrEqual(card.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, place)
            XCTAssertLessThanOrEqual(card.frame.maxY, field.minY + 0.5, place)
        }
    }
    
    /// It takes a second, and what it does can come a moment later.
    private func slowDrag(_ button: XCUIElement, by distance: CGFloat) {
        let start = button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: .init(abs(distance)),
                    thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1.5)
    }
    
    /// It comes up with a movement, which has to end before a tap.
    private func assertIsInPlace(_ button: XCUIElement, line: UInt = #line) {
        var last = CGRect.null
        for _ in 0..<25 where !(button.isHittable && button.frame == last) {
            last = button.exists ? button.frame : .null
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(button.isHittable, line: line)
    }
    
    private func messageField(in app: XCUIApplication) -> XCUIElement {
        app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
    }
    
    /// The sheet with GIFs and memes becomes the full page.
    private func showMore(in app: XCUIApplication) {
        let handle = app.buttons["witly-popular-handle"]
        // Its upper end, as the field covers the lower one.
        handle.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(handle.wait(for: \.label, toEqual: "Show less", timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
    }
    
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
    
    private func idea(_ number: Int, of count: Int = 5, in app: XCUIApplication) -> XCUIElement {
        element("witly-idea-\(number)-of-\(count)", in: app)
    }
    
    /// In a test for each appearance, as both together take nearly five minutes.
    private func checkEveryState(isDark: Bool) {
        executionTimeAllowance = 300
        for (screen, identifier) in Self.states {
            let app = open(screen, isDark: isDark)
            XCTAssertTrue(element(identifier, in: app).waitForExistence(timeout: 20), screen)
            Thread.sleep(forTimeInterval: screen.hasPrefix("dubSwipe") ? 3 : 1)
            checkRow(in: app, screen)
            attach(app, "\(screen)-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// Any reply, also while it is being made.
    private func card(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'witly-idea-' AND identifier != 'witly-idea-peek'")).firstMatch
    }
    
    private func open(_ screen: String, isDark: Bool = false, textSize: String = "UICTContentSizeCategoryL", mascot: String = "dubB",
                      others: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_MAKE": "1", "WITLY_MASCOT": mascot, "WITLY_DARK": isDark ? "1" : "0"]
            .merging(others) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// Red, green and blue at the left edge of a round button, each up to 255.
    private func fill(of button: XCUIElement) -> [Int] {
        guard let image = button.screenshot().image.cgImage,
              let point = image.cropping(to: CGRect(x: image.width / 8, y: image.height / 2, width: 1, height: 1)) else { return [] }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(point, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixel.prefix(3).map(Int.init)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension WitlyDubUITests {
    /// The sheet in all its states in light and dark, and on its side, for pictures.
    func testPicturesOfTheSheet() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for isDark in [false, true] {
            let look = isDark ? "Dark" : "Light"
            let app = open("dubGifsCard", isDark: isDark)
            let item = app.buttons["witly-popular-item"].firstMatch
            func picture(_ name: String) {
                Thread.sleep(forTimeInterval: 1)
                attach(app, "Sheet-\(name)-\(look)-For-UX")
            }
            XCTAssertTrue(item.waitForExistence(timeout: 20), look)
            picture("Open")
            item.tap()
            XCTAssertTrue(app.buttons["witly-popular-send"].waitForExistence(timeout: 5), look)
            picture("GIF")
            app.buttons["witly-popular-back"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Memes"].waitForExistence(timeout: 5), look)
            app.buttons["Memes"].tap()
            XCTAssertTrue(item.waitForExistence(timeout: 5), look)
            picture("Memes")
            app.buttons["witly-popular-handle"].coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.25)).tap()
            picture("Full")
            let field = app.textFields["witly-popular-field"]
            field.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), look)
            picture("Keyboard")
            field.typeText("jazz walrus\n")
            XCTAssertTrue(app.staticTexts["Nothing found"].waitForExistence(timeout: 5), look)
            picture("Nothing")
            app.buttons["Clear search"].tap()
            XCTAssertTrue(item.waitForExistence(timeout: 5), look)
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(item.waitForExistence(timeout: 5), look)
            Thread.sleep(forTimeInterval: 1.5)
            attachUpright("Sheet-On-Its-Side-\(look)-For-UX")
            XCUIDevice.shared.orientation = .portrait
        }
    }
    
    /// The screen of an iPhone on its left side. The app's own picture is half black then, and both are turned.
    private func attachUpright(_ name: String) {
        guard let picture = XCUIScreen.main.screenshot().image.cgImage else { return XCTFail("No picture of \(name)") }
        let turned = UIImage(cgImage: picture, scale: 1, orientation: picture.width < picture.height ? .left : .up)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Drawn anew, as not everything that shows a picture turns it.
        let upright = UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in turned.draw(at: .zero) }
        let attachment = XCTAttachment(image: upright)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    /// "GIFs and memes" in a Make sheet of the chat leads to the sheet that floats there, and that back to the chat. With something written the Make
    /// sheet stays below, and the page opens over it.
    func testGIFsFromMake() {
        for isWritten in [false, true] {
            let app = open("dubMake")
            assertIsInPlace(app.buttons["witly-dub-make-meme"])
            app.buttons["witly-dub-make-meme"].tap()
            let make = app.descendants(matching: .any)["witly-make-kind"].firstMatch
            XCTAssertTrue(make.waitForExistence(timeout: 10))
            let popular = app.buttons["GIFs and memes"].firstMatch
            XCTAssertTrue(popular.waitForExistence(timeout: 10))
            // It takes no tap for 0.7 seconds once it opens.
            Thread.sleep(forTimeInterval: 0.8)
            let prompt = app.textFields["witly-make-prompt"].firstMatch
            if isWritten {
                prompt.tap()
                prompt.typeText("My own words")
                // The pictures come back once the keyboard is gone.
                app.buttons["Done"].firstMatch.tap()
                XCTAssertTrue(popular.waitForExistence(timeout: 5))
            }
            assertIsInPlace(popular)
            popular.tap()
            let item = app.buttons["Preview On repeat"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10))
            assertIsInPlace(item)
            XCTAssertEqual(app.buttons["witly-popular-handle"].exists, !isWritten, "Only the floating one can be pulled up")
            attach(app, "dubMake-GIFs-\(isWritten ? "Page" : "Floating")")
            app.buttons["witly-popular-close"].tap()
            XCTAssertTrue(item.waitForNonExistence(timeout: 5))
            if isWritten {
                XCTAssertTrue((prompt.value as? String ?? "").contains("My own words"))
            } else {
                XCTAssertFalse(make.exists)
                XCTAssertTrue(messageField(in: app).isHittable)
            }
        }
    }
    
    /// A swipe back that is let go halfway leaves the sheet as it was, and after a whole one nothing of it is left.
    func testTheSheetGoesWithItsChat() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "There a chat has no way back")
        let app = open("dubGifsCard")
        let sheet = element("witly-popular-sheet", in: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        assertIsInPlace(item)
        let frame = sheet.frame
        // Above the sheet, in the chat.
        let edge = app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.2))
        func swipe(to end: CGFloat) {
            // Resting at the end, or it would count as a quick one.
            edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: end, dy: 0.2)), withVelocity: .slow, thenHoldForDuration: 0.5)
            Thread.sleep(forTimeInterval: 1)
        }
        
        swipe(to: 0.25)
        XCTAssertTrue(messageField(in: app).exists, "The chat is still there")
        XCTAssertTrue(item.isHittable)
        XCTAssertEqual(sheet.frame.minY, frame.minY, accuracy: 1)
        attach(app, "dubGifs-Swiped-Halfway")
        
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        
        swipe(to: 0.85)
        XCTAssertFalse(messageField(in: app).exists)
        XCTAssertFalse(sheet.exists)
        XCTAssertFalse(item.exists)
        attach(app, "dubGifs-Swiped-Back")
    }
}
