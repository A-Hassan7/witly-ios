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
    
    /// A tap on the mascot, "GIFs and memes", a picture, back to the list, back to the reply, and away.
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
        XCTAssertEqual(app.buttons["witly-popular-card-search"].label, "Search KLIPY")
        let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
        XCTAssertLessThanOrEqual(element("witly-popular-card", in: app).frame.maxY, field.frame.minY + 0.5)
        attach(app, "dubGifs-Card")
        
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
        XCTAssertFalse(app.buttons["witly-popular-card-search"].exists)
        back.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        assertIsInPlace(item)
        XCTAssertEqual(back.label, "Back to Make and Suggestions")
        back.tap()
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
    
    /// The quote stands right above the card, also with a picture open. Its × takes only the quote away.
    func testGIFsForAHeldMessage() {
        let app = open("dubGifsReply")
        let item = app.buttons["Preview On repeat"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 20))
        assertIsInPlace(item)
        let (quote, card) = (element("witly-popular-quote", in: app), element("witly-popular-card", in: app))
        XCTAssertTrue(quote.exists)
        XCTAssertLessThanOrEqual(quote.frame.maxY, card.frame.minY + 0.5)
        attach(app, "dubGifsReply-Card")
        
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
    
    /// 8 above the card. Its × is 44 by 44 with the smallest text too, where its sign is small. VoiceOver has all of a message that is cut.
    func testTheQuoteOfAHeldMessage() {
        executionTimeAllowance = 300
        for (name, textSize, isDark) in [("Largest-Text", "UICTContentSizeCategoryAccessibilityXXXL", false), ("Dark", "UICTContentSizeCategoryL", true),
                                         ("Smallest-Text", "UICTContentSizeCategoryXS", false)] {
            let app = open("dubGifsReply", isDark: isDark, textSize: textSize)
            XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 20), name)
            let (quote, card) = (element("witly-popular-quote", in: app), element("witly-popular-card", in: app))
            let remove = quote.buttons["Don’t reply to this message"]
            assertIsInPlace(remove)
            attach(app, "dubGifsReply-Quote-\(name)")
            XCTAssertEqual(card.frame.minY - quote.frame.maxY, 8, accuracy: 0.5, name)
            assertIsLargeEnough(remove, in: quote, name)
            XCTAssertTrue(quote.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "who's telling him")).firstMatch.exists, name)
            
            // Far from the sign, which is at the top right.
            remove.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)).tap()
            XCTAssertTrue(quote.waitForNonExistence(timeout: 5), name)
            XCTAssertTrue(card.exists, name)
        }
    }
    
    /// On its side the page opens, with the quote above Send. With the largest text it scrolls, so that Send can be reached.
    func testGIFsForAHeldMessageOnItsSide() {
        defer { XCUIDevice.shared.orientation = .portrait }
        executionTimeAllowance = 300
        for (name, textSize, isDark) in [("Usual", "UICTContentSizeCategoryL", false), ("Dark", "UICTContentSizeCategoryL", true),
                                         ("Largest-Text", "UICTContentSizeCategoryAccessibilityXXXL", false)] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = open("dubGifsReply", isDark: isDark, textSize: textSize)
            let item = app.buttons["Preview On repeat"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 20), name)
            item.tap()
            let send = app.buttons["witly-popular-send"]
            XCTAssertTrue(send.waitForExistence(timeout: 10), name)
            let quote = element("witly-popular-quote", in: app)
            XCTAssertTrue(quote.exists, name)
            Thread.sleep(forTimeInterval: 1)
            assertIsLargeEnough(quote.buttons["Don’t reply to this message"], in: quote, name)
            attach(app, "dubGifsReply-Side-\(name)")
            for _ in 0..<4 where !app.frame.contains(send.frame) {
                app.swipe(.up)
            }
            XCTAssertTrue(app.frame.contains(send.frame), name)
            XCTAssertTrue(send.isHittable, name)
            attach(app, "dubGifsReply-Side-Send-\(name)")
        }
    }
    
    /// In the real chat: hold a message, "GIFs & memes" in its menu, and the card comes up with that message as its quote.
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
        XCTAssertTrue(element("witly-popular-card", in: app).exists)
        XCTAssertFalse(menu.exists)
        attach(app, "Held-GIFs-And-Memes-Opened")
    }
    
    /// On its side the menu at the bottom opens, and from there the page: one sheet right after the other.
    func testAHeldMessageOpensGIFsOnItsSide() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "An iPad has room for the card")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = open("dubGifs", others: ["WITLY_MESSAGE_MENU": "1", "WITLY_HELD_MESSAGE": "1"])
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "who's telling him")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        // The reply comes in above the field first.
        Thread.sleep(forTimeInterval: 3)
        message.press(forDuration: 1.2)
        
        let menu = element(A11yIdentifiers.roomScreen.timelineItemActionMenu, in: app)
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
    
    /// One pill for both: it opens on the tab used last. Make and Suggestions still lead to their own rows, and Back from each to the same three.
    func testThePillOpensTheTabUsedLast() {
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
        let meme = app.buttons["Preview Just one song"].firstMatch
        assertIsInPlace(pill)
        pill.tap()
        XCTAssertTrue(gifs.waitForExistence(timeout: 5))
        XCTAssertTrue(gifs.isSelected, "At first GIFs")
        assertIsInPlace(memes)
        memes.tap()
        XCTAssertTrue(meme.waitForExistence(timeout: 10))
        XCTAssertTrue(memes.isSelected)
        app.buttons["witly-popular-back"].firstMatch.tap()
        
        assertIsInPlace(pill)
        pill.tap()
        XCTAssertTrue(meme.waitForExistence(timeout: 10))
        XCTAssertTrue(memes.isSelected)
        XCTAssertFalse(gifs.isSelected)
        attach(app, "dubGifs-Memes-Again")
    }
    
    /// The row and the card in dark and with the largest text, for pictures.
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
    
    func testBackOnTheCardLeadsToWhereTheListWasScrolled() throws {
        let app = open("dubGifsCard")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 20))
        assertIsInPlace(items.firstMatch)
        try WitlyPopularUITests.assertKeepsPlace(items, in: app, back: app.buttons["witly-popular-back"]) {
            let start = element("witly-popular-card", in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -90)), withVelocity: .default, thenHoldForDuration: 0.3)
        }
    }
    
    /// In columns of different shapes, at the edges of the card and right after a scroll. The card then fits the one that is open.
    func testATapOpensTheOneUnderTheFinger() {
        let app = open("dubGifsCard")
        let items = app.buttons.matching(identifier: "witly-popular-item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 20))
        assertIsInPlace(items.firstMatch)
        let card = element("witly-popular-card", in: app)
        let whole = card.frame
        let send = app.buttons["witly-popular-send"]
        for isScrolled in [false, true] {
            if isScrolled {
                let start = card.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -110)), withVelocity: .default, thenHoldForDuration: 0.3)
            }
            attach(app, "dubGifs-Shapes-\(isScrolled ? "Scrolled" : "Top")")
            let top = app.buttons["Memes"].frame.maxY + 8
            // The part of each that shows, which is cut off at the top and at the bottom.
            let part = CGRect(x: whole.minX, y: top, width: whole.width, height: whole.maxY - top)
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
                XCTAssertLessThanOrEqual(card.frame.height, whole.height + 0.5, label)
                XCTAssertEqual(card.frame.maxY, whole.maxY, accuracy: 1, label)
                // Nothing but the usual gap between the picture and Send.
                XCTAssertEqual(send.frame.minY - picture.frame.maxY, 8, accuracy: 1, label)
                if label == "Preview Encore", app.frame.height >= 800 {
                    XCTAssertEqual(picture.frame.width, whole.width - 16, accuracy: 1, "A wide one is as wide as the card")
                    XCTAssertLessThan(card.frame.height, whole.height - 2)
                    attach(app, "dubGifs-Wide")
                } else if label == "Preview Good morning" {
                    attach(app, "dubGifs-Tall")
                }
                app.buttons["witly-popular-back"].firstMatch.tap()
                XCTAssertTrue(send.waitForNonExistence(timeout: 5), label)
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
    }
    
    /// Beside the field on the card. A second tap brings back the popular ones, and the other kind keeps the word.
    func testAQuickWordOnTheCard() {
        let app = open("dubGifsCard")
        let popular = app.buttons["Preview Goal!"].firstMatch
        XCTAssertTrue(popular.waitForExistence(timeout: 20))
        assertIsInPlace(popular)
        let (field, word) = (app.buttons["witly-popular-card-search"], app.buttons["witly-popular-quick-haha"])
        XCTAssertEqual(word.label, "Haha")
        XCTAssertFalse(word.isSelected)
        XCTAssertEqual(word.frame.midY, field.frame.midY, accuracy: 1)
        XCTAssertGreaterThanOrEqual(word.frame.minX, field.frame.maxX - 0.5)
        XCTAssertLessThan(app.buttons["GIFs"].frame.maxY, field.frame.minY + 0.5)
        word.tap()
        XCTAssertTrue(popular.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Preview Good morning"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(word.isSelected)
        attach(app, "dubGifs-Quick-Word")
        app.buttons["Memes"].tap()
        XCTAssertTrue(app.buttons["Preview Nailed it"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Preview Plot twist"].exists)
        XCTAssertTrue(word.isSelected)
        app.buttons["GIFs"].tap()
        word.tap()
        XCTAssertTrue(popular.waitForExistence(timeout: 5))
        XCTAssertFalse(word.isSelected)
        // One that finds nothing says so, with the way back.
        app.buttons["witly-popular-quick-yes"].tap()
        XCTAssertTrue(app.staticTexts["Nothing found"].waitForExistence(timeout: 5))
        attach(app, "dubGifs-Quick-Word-Nothing")
        app.buttons["Clear search"].tap()
        XCTAssertTrue(popular.waitForExistence(timeout: 5))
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
        
        let card = element("witly-popular-card", in: app).frame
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
    
    /// The field on the card opens the page with the same tab and the keyboard, and closing that leads back to the card.
    func testSearchingFromTheCard() {
        let app = open("dubGifsCard")
        let search = app.buttons["witly-popular-card-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        assertIsInPlace(search)
        search.tap()
        let field = app.textFields["witly-popular-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Preview On repeat"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["GIFs"].firstMatch.isSelected)
        attach(app, "dubGifs-Search")
        app.buttons["witly-popular-close"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        assertIsInPlace(search)
    }
    
    /// It costs none, so it is there under the line about the credits, and back leads to that line.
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
        app.buttons["witly-popular-back"].firstMatch.tap()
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
            XCTAssertTrue(app.buttons["Popular memes and GIFs"].firstMatch.waitForExistence(timeout: 10), kind)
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
                XCTAssertTrue(app.buttons["Popular memes and GIFs"].firstMatch.waitForExistence(timeout: 10), kind)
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
    
    /// 44 by 44 for a finger, and no higher than the quote, or it would take taps beside it.
    private func assertIsLargeEnough(_ button: XCUIElement, in quote: XCUIElement, _ name: String, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(button.frame.width, 43.5, name, line: line)
        XCTAssertGreaterThanOrEqual(button.frame.height, 43.5, name, line: line)
        XCTAssertLessThanOrEqual(button.frame.maxY, quote.frame.maxY + 0.5, name, line: line)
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
