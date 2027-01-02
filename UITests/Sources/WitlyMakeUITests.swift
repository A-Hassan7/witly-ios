//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import XCTest

/// The Make sheet on made-up data. With the largest text its fields are as high as their text, so they take most of the screen, and all of it
/// scrolls. At the usual sizes only what is between the title and the price does.
@MainActor
final class WitlyMakeUITests: XCTestCase {
    private let usual = "UICTContentSizeCategoryL"
    
    // MARK: - Writing
    
    /// With the largest text the empty note shows all of its hint. The field's own would stay on one line.
    func testTheHintIsNeverCutWithTheLargestText() throws {
        for kind in ["meme", "picture", "video"] {
            let app = open("make-empty")
            let other = kinds(in: app).buttons[kind.capitalized].firstMatch
            XCTAssertTrue(other.waitForExistence(timeout: 10), kind)
            if kind != "meme" {
                waitForRest()
                other.tap()
            }
            let scene = app.textFields["witly-make-prompt"].firstMatch
            assertBecomesTrue { scene.label == "Describe the \(kind)" }
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Largest-Hint-\(kind)")
            let below = app.descendants(matching: .any)[kind == "meme" ? "witly-make-lettering" : "witly-make-photo"].firstMatch.frame.minY
            let note = CGRect(x: scene.frame.minX, y: scene.frame.minY, width: scene.frame.width, height: min(below, app.frame.maxY) - scene.frame.minY)
            XCTAssertGreaterThanOrEqual(try text(in: note, of: app).lines, 2, "All of it has no room on one line: \(kind)")
        }
    }
    
    /// A meme from nothing: Make says what is missing and goes there, and one tap orders once everything is there.
    func testAMemeFromNothing() {
        let app = open("make-empty", textSize: usual)
        let make = app.buttons["witly-make-order"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 10))
        let line = app.staticTexts["witly-make-line"].firstMatch
        XCTAssertFalse(line.exists, "Nothing is missing before Make is tapped.")
        let empty = app.textFields["witly-make-prompt"].firstMatch
        XCTAssertEqual(empty.label, "Describe the meme")
        XCTAssertTrue([empty.placeholderValue, empty.value as? String].contains("Describe the meme…"), "\(empty.value ?? "")")
        attach(app, "Make-Empty")
        waitForRest()
        
        make.tap()
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertEqual(line.label, "Add a scene and the words for the meme.")
        let scene = app.textFields["witly-make-prompt"].firstMatch
        assertBecomesTrue { self.hasCursor(scene) }
        attach(app, "Make-Missing")
        scene.typeText("A cat on a stage")
        assertBecomesTrue { line.label == "Add the words for the meme." }
        
        make.tap()
        let words = app.textFields["witly-make-lettering"].firstMatch
        assertBecomesTrue { self.hasCursor(words) }
        words.typeText("ONE SONG")
        XCTAssertTrue(line.waitForNonExistence(timeout: 5))
        attach(app, "Make-Filled-In")
        
        // The made-up server says no to every order.
        let answer = app.descendants(matching: .any)["witly-make-news"].firstMatch
        XCTAssertFalse(answer.exists, "Nothing was ordered yet.")
        make.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertEqual(scene.value as? String, "A cat on a stage", "Everything is still there.")
        attach(app, "Make-Failed")
    }
    
    /// The keyboard takes the place of the pictures, and "Done" brings them back.
    func testTheKeyboardTakesThePlaceOfThePictures() throws {
        let app = open("make-empty", textSize: usual)
        let popular = app.buttons["Popular memes and GIFs"].firstMatch
        XCTAssertTrue(popular.waitForExistence(timeout: 10))
        waitForRest()
        let scene = app.textFields["witly-make-prompt"].firstMatch
        scene.tap()
        try skipWithoutKeyboard(app, in: scene)
        XCTAssertTrue(popular.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Close"].exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(popular.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Close"].exists)
    }
    
    // MARK: - Choosing
    
    func testAnIdeaFillsTheSheetInAndOrdersNothing() {
        let app = open("make-empty", textSize: usual)
        let cat = app.buttons["Not today"].firstMatch
        XCTAssertTrue(cat.waitForExistence(timeout: 10))
        waitForRest()
        cat.tap()
        let scene = app.textFields["witly-make-prompt"].firstMatch
        assertBecomesTrue { scene.value as? String == "A grumpy cat that refuses to leave the sofa." }
        XCTAssertEqual(app.textFields["witly-make-lettering"].firstMatch.value as? String, "Absolutely not")
        XCTAssertTrue(cat.isSelected)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["witly-make-news"].firstMatch.waitForExistence(timeout: 2), "Only Make orders.")
        attach(app, "Make-Idea-Chosen")
    }
    
    /// What was written for a meme is still there after a look at a picture, and the price is that of the kind after every change.
    func testChangingTheKindKeepsTheWords() {
        let app = open("make", textSize: usual)
        let kinds = kinds(in: app)
        let (meme, picture, video) = (kinds.buttons["Meme"].firstMatch, kinds.buttons["Picture"].firstMatch, kinds.buttons["Video"].firstMatch)
        XCTAssertTrue(meme.waitForExistence(timeout: 10))
        XCTAssertEqual(kinds.label, "What to make")
        XCTAssertTrue(meme.isSelected)
        XCTAssertFalse(picture.isSelected)
        XCTAssertLessThan(meme.frame.maxX, picture.frame.midX)
        XCTAssertLessThan(picture.frame.maxX, video.frame.midX)
        XCTAssertLessThanOrEqual(kinds.frame.maxX, app.buttons["witly-make-close"].frame.minX + 0.5)
        let words = app.textFields["witly-make-lettering"].firstMatch
        XCTAssertEqual(words.value as? String, "JUST ONE SONG…")
        let price = app.buttons["witly-make-price"].firstMatch
        let priceOfMeme = price.label
        attach(app, "Make-Kind-Meme")
        
        waitForRest()
        picture.tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["witly-make-photo"].exists)
        assertBecomesTrue { picture.isSelected && !meme.isSelected }
        attach(app, "Make-Kind-Picture")
        
        video.tap()
        assertBecomesTrue { video.isSelected && price.label != priceOfMeme }
        attach(app, "Make-Kind-Video")
        
        // A drag along it goes back, and moves nothing else.
        let close = app.buttons["witly-make-close"]
        let start = video.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: meme.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(words.waitForExistence(timeout: 5))
        XCTAssertTrue(meme.isSelected)
        XCTAssertEqual(words.value as? String, "JUST ONE SONG…")
        assertBecomesTrue { price.label == priceOfMeme }
        XCTAssertTrue(close.exists)
        XCTAssertFalse(app.descendants(matching: .any)["witly-make-news"].firstMatch.exists, "Nothing was ordered.")
    }
    
    /// Every change counts, not only the first: by quick taps, by taps that are held for a moment, and by drags. The page and the price go along.
    func testTheKindChangesManyTimesInARow() {
        let app = open("make", textSize: usual)
        let kinds = kinds(in: app)
        let (meme, picture, video) = (kinds.buttons["Meme"].firstMatch, kinds.buttons["Picture"].firstMatch, kinds.buttons["Video"].firstMatch)
        XCTAssertTrue(meme.waitForExistence(timeout: 10))
        let scene = app.textFields["witly-make-prompt"].firstMatch
        let price = app.buttons["witly-make-price"].firstMatch
        let priceOfMeme = price.label
        func check(_ kind: XCUIElement, _ name: String, _ step: String) {
            assertBecomesTrue { kind.isSelected && scene.label == "Describe the \(name)" && (price.label == priceOfMeme) == (name != "video") }
            XCTAssertEqual([meme, picture, video].filter(\.isSelected).count, 1, step)
        }
        func drag(from start: XCUIElement, to end: XCUIElement) {
            let middle = CGVector(dx: 0.5, dy: 0.5)
            start.coordinate(withNormalizedOffset: middle).press(forDuration: 0.1, thenDragTo: end.coordinate(withNormalizedOffset: middle),
                                                                 withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        
        waitForRest()
        for (kind, name) in [(picture, "picture"), (video, "video"), (meme, "meme"), (video, "video")] {
            kind.tap()
            check(kind, name, "a tap on \(name)")
        }
        for (kind, name, time) in [(picture, "picture", 0.1), (meme, "meme", 0.3), (video, "video", 0.5)] {
            kind.press(forDuration: time)
            check(kind, name, "a tap on \(name) for \(time) s")
        }
        for (start, end, name) in [(video, picture, "picture"), (picture, meme, "meme"), (meme, video, "video"), (video, meme, "meme")] {
            drag(from: start, to: end)
            check(end, name, "a drag to \(name)")
        }
        attach(app, "Make-Kind-Many-Times")
        XCTAssertFalse(app.descendants(matching: .any)["witly-make-news"].firstMatch.exists, "Nothing was ordered.")
    }
    
    /// A finger that stays at one height reaches every kind. The sheet of a picture was lower, so the next tap landed above it and closed it.
    func testTheKindsStayInTheirPlace() {
        for screen in ["make", "make-empty", "make-picture"] {
            let app = open(screen, textSize: usual)
            let kinds = kinds(in: app)
            let (meme, picture, video) = (kinds.buttons["Meme"].firstMatch, kinds.buttons["Picture"].firstMatch, kinds.buttons["Video"].firstMatch)
            XCTAssertTrue(meme.waitForExistence(timeout: 10), screen)
            waitForRest()
            // Until the sheet has come up and checked its height.
            Thread.sleep(forTimeInterval: 1)
            let (place, make) = (kinds.frame, app.buttons["witly-make-order"].firstMatch.frame)
            let spot = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: meme.frame.midX, dy: meme.frame.midY))
            for kind in [picture, video, meme, video, picture] {
                kind.tap()
                assertBecomesTrue { kind.isSelected }
                Thread.sleep(forTimeInterval: 0.6)
                XCTAssertEqual(kinds.frame.minY, place.minY, accuracy: 1, "\(screen): \(kind.label)")
                XCTAssertEqual(kinds.frame.height, place.height, accuracy: 1, "\(screen): \(kind.label)")
                XCTAssertEqual(app.buttons["witly-make-order"].firstMatch.frame.minY, make.minY, accuracy: 1, "\(screen): \(kind.label)")
            }
            attach(app, "\(screen)-Kinds-Stay")
            
            // Where Meme was before any change.
            spot.tap()
            assertBecomesTrue { meme.exists && meme.isSelected }
            XCTAssertTrue(app.buttons["witly-make-close"].exists, "\(screen): the sheet is still open")
        }
    }
    
    /// The note of a picture and of a video is as high as that of a meme. The free room is below the words and belongs to them.
    func testATapInTheFreeRoomOfTheNoteStartsTyping() {
        for name in ["Picture", "Video"] {
            let app = open("make", textSize: usual)
            let kinds = kinds(in: app)
            let photo = app.buttons["witly-make-photo"].firstMatch
            XCTAssertTrue(photo.waitForExistence(timeout: 10), name)
            waitForRest()
            Thread.sleep(forTimeInterval: 1)
            let lowest = photo.frame.maxY
            kinds.buttons[name].firstMatch.tap()
            assertBecomesTrue { kinds.buttons[name].firstMatch.isSelected }
            Thread.sleep(forTimeInterval: 0.6)
            attach(app, "Make-Free-Room-\(name)")
            let scene = app.textFields["witly-make-prompt"].firstMatch
            // An iPhone SE gives the sheet all of its height, and the note is no higher than its parts there.
            guard photo.frame.minY - scene.frame.maxY > 30 else {
                XCTAssertLessThan(app.frame.height, 716, "\(name): the note has to grow")
                continue
            }
            XCTAssertEqual(photo.frame.maxY, lowest, accuracy: 1, "\(name): the row with the photo stays at the bottom of the note")
            XCTAssertFalse(hasCursor(scene), name)
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(.init(dx: app.frame.midX, dy: (scene.frame.maxY + photo.frame.minY) / 2)).tap()
            assertBecomesTrue { self.hasCursor(scene) }
        }
    }
    
    /// The scene takes the free room of the note, and nothing of what the words need. They can't be scrolled.
    func testLongWordsOnAMemeAreNeverCut() {
        let app = open("make-long", textSize: usual)
        let words = app.textFields["witly-make-lettering"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        // On an iPhone SE the foot can lie over their end.
        for _ in 0..<4 where app.buttons["witly-make-photo"].firstMatch.frame.maxY > app.buttons["witly-make-price"].firstMatch.frame.minY {
            app.swipeUp(velocity: .slow)
        }
        attach(app, "Make-Long-Words")
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: .init(preferredContentSizeCategory: .large))
        // iOS can draw the sheet a little smaller, and then the field is wider than it looks.
        let needed = height(of: words.value as? String ?? "", with: font, width: words.frame.width * 1.06)
        XCTAssertGreaterThan(needed, font.lineHeight * 2.5, "With so few lines this proves nothing")
        XCTAssertGreaterThan(words.frame.height, needed - font.lineHeight / 2)
    }
    
    /// Below a short description the photo, the shape and the length need more than half of the note.
    func testTheRowsBelowAShortDescriptionAreNeverCutWithTheLargestText() {
        let app = open("make-brief")
        let scene = app.textFields["witly-make-prompt"].firstMatch
        let (photo, options) = (app.buttons["witly-make-photo"].firstMatch, app.buttons["witly-make-options"].firstMatch)
        XCTAssertTrue(options.waitForExistence(timeout: 10))
        for _ in 0..<6 where options.frame.maxY > app.frame.maxY - 60 {
            app.swipeUp(velocity: .slow)
        }
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Largest-Brief")
        let size = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: .init(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)).pointSize
        let font = UIFont.systemFont(ofSize: size, weight: .medium)
        // Each part has a line of its own.
        let parts = (options.value as? String ?? "").replacingOccurrences(of: " · ", with: "\n")
        XCTAssertTrue(parts.contains("\n"), parts)
        // Beside the words are the photo, or the picture of the slider, and the gap.
        for (button, title, beside) in [(photo, photo.label, CGFloat(44)), (options, parts, 24)] {
            let needed = height(of: title, with: font, width: scene.frame.width * 1.06 - beside)
            XCTAssertGreaterThan(button.frame.height, needed - font.lineHeight / 2, title)
        }
        XCTAssertGreaterThanOrEqual(photo.frame.minY, scene.frame.maxY - 0.5)
        XCTAssertGreaterThanOrEqual(options.frame.minY, photo.frame.maxY - 0.5)
    }
    
    /// With the largest text they stand below each other under the ×, each of them whole.
    func testTheKindsStandBelowEachOtherWithTheLargestText() {
        let app = open("make")
        let kinds = kinds(in: app)
        let buttons = ["Meme", "Picture", "Video"].map { kinds.buttons[$0].firstMatch }
        XCTAssertTrue(buttons[0].waitForExistence(timeout: 10))
        attach(app, "Largest-Kinds")
        XCTAssertGreaterThanOrEqual(buttons[0].frame.minY, app.buttons["witly-make-close"].frame.maxY - 0.5)
        for (upper, lower) in zip(buttons, buttons.dropFirst()) {
            XCTAssertGreaterThanOrEqual(lower.frame.minY, upper.frame.maxY - 0.5)
        }
        XCTAssertTrue(buttons[0].isSelected)
        waitForRest()
        buttons[2].tap()
        assertBecomesTrue { buttons[2].isSelected && !buttons[0].isSelected }
    }
    
    /// A picture has no words on it, so the cursor goes to the description, and the keyboard stays.
    func testChangingTheKindWhileTypingKeepsTheKeyboard() throws {
        let app = open("make", textSize: usual)
        let words = app.textFields["witly-make-lettering"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        waitForRest()
        words.tap()
        try skipWithoutKeyboard(app, in: words)
        assertBecomesTrue { self.hasCursor(words) }
        kinds(in: app).buttons["Picture"].firstMatch.tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 5))
        let scene = app.textFields["witly-make-prompt"].firstMatch
        assertBecomesTrue { self.hasCursor(scene) }
        let before = scene.value as? String ?? ""
        scene.typeText("Z")
        assertBecomesTrue { (scene.value as? String)?.count == before.count + 1 }
        XCTAssertTrue(app.keyboards.firstMatch.exists)
    }
    
    func testTheShapeIsChosenOnAPageOfTheSameSheet() {
        let app = open("make-picture", textSize: usual)
        let options = app.buttons["witly-make-options"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 10))
        XCTAssertEqual(options.value as? String, "Square")
        waitForRest()
        options.tap()
        let wide = app.buttons["Wide"].firstMatch
        XCTAssertTrue(wide.waitForExistence(timeout: 5))
        wide.tap()
        assertBecomesTrue { wide.isSelected }
        attach(app, "Make-Shape")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        XCTAssertEqual(options.value as? String, "Wide")
        XCTAssertEqual(app.textFields["witly-make-prompt"].firstMatch.value as? String, "Jonah on stage at karaoke, tiny crowd, huge red cape.")
    }
    
    /// With a photo there are four, and "Same as photo" is longer than a quarter of the row. Where they don't fit beside each other they stand
    /// below each other. Run it on an iPhone SE too, which has the least room.
    func testTheShapesAreNeverCut() {
        for (size, name) in [(UIContentSizeCategory.large, "Usual"), (.extraExtraExtraLarge, "Large"), (.accessibilityExtraExtraExtraLarge, "Largest")] {
            let app = open("make-options", textSize: size.rawValue)
            let titles = ["Same as photo", "Square", "Tall", "Wide"]
            XCTAssertTrue(app.buttons[titles[0]].firstMatch.waitForExistence(timeout: 10), name)
            // iOS draws a sheet that doesn't fill the screen a little smaller on some iPhones, with all that is in it. "Done" is as wide as the
            // sheet but for 20 at each side, so it tells by how much.
            let scale = app.buttons["Done"].firstMatch.frame.width / (app.frame.width - 40)
            XCTAssertTrue((0.9...1.005).contains(scale), "\(name): \(scale)")
            let frames = titles.map { app.buttons[$0].firstMatch.frame.applying(.init(scaleX: 1 / scale, y: 1 / scale)) }
            attach(app, "Make-Shapes-\(name)")
            let isRow = abs(frames[0].midY - frames[1].midY) < 1
            if size == .large {
                XCTAssertTrue(isRow, "All four fit beside each other at the usual size.")
            }
            
            let textSize = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: .init(preferredContentSizeCategory: size)).pointSize
            let font = UIFont.systemFont(ofSize: textSize, weight: .medium)
            for (title, frame) in zip(titles, frames) {
                let place = "\(name), \(title): \(frame), drawn at \(scale)"
                // 9 at each side.
                let room = CGSize(width: isRow ? .greatestFiniteMagnitude : frame.width - 18, height: .greatestFiniteMagnitude)
                let words = (title as NSString).boundingRect(with: room, options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
                XCTAssertGreaterThanOrEqual(frame.width - 18, words.width - 2, place)
                XCTAssertGreaterThanOrEqual(frame.height, words.height - 2, place)
                XCTAssertGreaterThanOrEqual(frame.minX, -0.5, place)
                XCTAssertLessThanOrEqual(frame.maxX * scale, app.frame.maxX + 0.5, place)
            }
            for (frame, next) in zip(frames, frames.dropFirst()) {
                XCTAssertGreaterThanOrEqual(isRow ? next.minX - frame.maxX : next.minY - frame.maxY, 6, name)
            }
        }
    }
    
    func testThePriceOpensWhatItIsMadeOf() {
        let app = open("make-short", textSize: usual)
        let price = app.buttons["witly-make-price"].firstMatch
        XCTAssertTrue(price.waitForExistence(timeout: 10))
        XCTAssertTrue(price.label.contains("Short by"), price.label)
        XCTAssertFalse(app.buttons["witly-make-order"].isEnabled)
        waitForRest()
        price.tap()
        XCTAssertTrue(app.staticTexts["AI credits"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["You need more credits to make this."].exists)
        attach(app, "Make-Credits")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(price.waitForExistence(timeout: 5))
    }
    
    /// With the largest text each row of the page behind the price has the credits below what they are for, and no number breaks.
    func testNoNumberBreaksWithTheLargestText() throws {
        for (screen, rows) in [("make-bill", [("You have", 2), ("One meme", 2), ("Left after", 2)]),
                               ("make-bill-short", [("You have", 2), ("5 seconds", 3), ("Short by", 2)])] {
            let app = open(screen)
            XCTAssertTrue(app.staticTexts["AI credits"].firstMatch.waitForExistence(timeout: 10), screen)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Largest-\(screen)")
            for (title, most) in rows {
                let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: 5), "\(screen) \(title)")
                while row.frame.maxY > app.frame.maxY {
                    let before = row.frame.minY
                    app.swipeUp(velocity: .slow)
                    guard row.frame.minY < before - 1 else { break }
                }
                let text = try text(in: row.frame, of: app)
                XCTAssertLessThanOrEqual(text.lines, most, "\(row.label) breaks.")
                // Between two columns it is twice as wide as between two words.
                XCTAssertLessThan(text.widestGap, 30, "\(row.label) has the number beside it.")
            }
        }
    }
    
    func testWithTwoBeingMadeMakeDoesNothingAndViewOpensThem() {
        let app = open("make-busy", textSize: usual)
        let news = app.descendants(matching: .any)["witly-make-news"].firstMatch
        XCTAssertTrue(news.waitForExistence(timeout: 10))
        XCTAssertEqual(news.label, "Two are already being made")
        XCTAssertFalse(app.buttons["witly-make-order"].isEnabled)
        attach(app, "Make-Busy")
        waitForRest()
        app.buttons["View"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Make"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "witly-make-tab").count, 2)
        XCTAssertFalse(app.buttons["witly-make-another"].isEnabled)
        attach(app, "Make-Busy-View")
        app.navigationBars["Make"].buttons["Close"].firstMatch.tap()
        XCTAssertTrue(news.waitForExistence(timeout: 5), "The sheet is still there.")
    }
    
    /// The sheet was closed while it was ordered, and it was done by then. Its page says so, and closes the sheet with it.
    func testWhatWasAlreadyMadeOpensThePageMake() {
        let app = open("make-made", textSize: usual)
        let send = app.buttons["witly-creation-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Already made"].exists)
        attach(app, "Make-Already-Made")
        app.navigationBars["Make"].buttons["Close"].firstMatch.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["witly-make-order"].waitForNonExistence(timeout: 5))
    }
    
    /// Nobody knows whether there is one, so the sheet says it, without a way to Your creations.
    func testAnOrderThatCannotBeStoppedIsSaidInTheSheet() {
        let app = open("make-cancel", textSize: usual)
        XCTAssertTrue(app.staticTexts["Couldn’t stop it"].waitForExistence(timeout: 20))
        attach(app, "Make-Not-Stopped")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Your creations'")).firstMatch.exists)
    }
    
    /// The reason stands there too, not only that it's over for today.
    func testARefusalStandsAboveThePrice() {
        let app = open("make-limit", textSize: usual)
        let news = app.descendants(matching: .any)["witly-make-news"].firstMatch
        let price = app.buttons["witly-make-price"].firstMatch
        XCTAssertTrue(news.waitForExistence(timeout: 10))
        XCTAssertTrue(news.label.hasPrefix("That’s all for today"), news.label)
        XCTAssertGreaterThan(news.label.count, "That’s all for today".count + 5)
        assertBecomesTrue { news.frame.maxY <= price.frame.minY + 0.5 && price.frame.minY - news.frame.maxY < 20 }
        XCTAssertFalse(app.buttons["witly-make-order"].isEnabled)
        attach(app, "Make-Limit")
    }
    
    /// The photo goes first, so nothing was ordered. It isn't the locked sheet of an order that may have gone through.
    func testWithoutASignalEverythingCanBeChanged() {
        let app = open("make-no-signal", textSize: usual)
        let news = app.descendants(matching: .any)["witly-make-news"].firstMatch
        XCTAssertTrue(news.waitForExistence(timeout: 10))
        XCTAssertEqual(news.label, "No signal")
        XCTAssertEqual(app.buttons["witly-make-order"].label, "Try again")
        XCTAssertTrue(app.buttons["witly-make-order"].isEnabled)
        XCTAssertTrue(app.textFields["witly-make-prompt"].isEnabled)
        XCTAssertTrue(kinds(in: app).buttons["Picture"].firstMatch.isEnabled)
        attach(app, "Make-No-Signal")
    }
    
    /// What Change opens when a photo is gone: one line where the photo would be, and everything works without it.
    func testAMissingPhotoIsSaidUnderTheNote() {
        for (screen, words) in [("make-photo-missing", "Your photo didn’t load. Add it again to use it."),
                                ("make-photos-missing", "Some photos didn’t load. Add them again to use them."),
                                ("make-photos-replaced", "Your own photos didn’t load. This starts from the finished picture."),
                                ("make-picture-missing", "Your picture didn’t load. This starts from your words."),
                                ("make-meme-missing", "Your meme didn’t load.")] {
            let app = open(screen, textSize: usual)
            let line = app.staticTexts["witly-make-missing-photos"].firstMatch
            XCTAssertTrue(line.waitForExistence(timeout: 10), screen)
            Thread.sleep(forTimeInterval: 1)
            attach(app, screen)
            XCTAssertEqual(line.label, words)
            let photo = app.buttons["witly-make-photo"].firstMatch
            XCTAssertGreaterThan(line.frame.minY, photo.frame.maxY, screen)
            XCTAssertLessThan(line.frame.minY - photo.frame.maxY, 40, screen)
            XCTAssertTrue(app.buttons["witly-make-order"].isEnabled, screen)
            
            guard screen == "make-photo-missing" else { continue }
            kinds(in: app).buttons["Meme"].firstMatch.tap()
            XCTAssertTrue(app.textFields["witly-make-lettering"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertEqual(line.label, words, "A meme takes a photo too.")
        }
    }
    
    /// Without a scene the photo itself becomes the meme, and with one the page is the same.
    func testAMemeFromAPhoto() {
        for (screen, scene) in [("make-meme-photo", nil), ("make-meme-photo-scene", "On stage at karaoke, in a huge red cape")] as [(String, String?)] {
            for size in [usual, "UICTContentSizeCategoryAccessibilityXXXL"] {
                let app = open(screen, textSize: size)
                let field = app.textFields["witly-make-prompt"].firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 10), screen)
                Thread.sleep(forTimeInterval: 1)
                attach(app, "\(screen)-\(size)")
                if let scene {
                    XCTAssertEqual(field.value as? String, scene)
                } else {
                    XCTAssertTrue([field.placeholderValue, field.value as? String].contains("Add a scene, or keep the photo as it is…"), "\(field.value ?? "")")
                }
                guard size == usual else { continue }
                let photo = app.buttons["witly-make-photo"].firstMatch
                XCTAssertGreaterThanOrEqual(photo.frame.minY, app.textFields["witly-make-lettering"].firstMatch.frame.maxY - 0.5)
                // Only the people are missing.
                waitForRest()
                app.buttons["witly-make-order"].firstMatch.tap()
                let line = app.staticTexts["witly-make-line"].firstMatch
                XCTAssertTrue(line.waitForExistence(timeout: 5), screen)
                XCTAssertEqual(line.label, "Confirm that everyone in the photo agrees.")
            }
        }
    }
    
    /// Without a scroll, or nobody knows why the photo isn't there.
    func testTheLineAboutMissingPhotosIsInSightAsMakeOpens() {
        for size in ["UICTContentSizeCategoryAccessibilityXXXL", "UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryXXXL"] {
            // The longest one.
            let app = open("make-photos-replaced", textSize: size)
            let line = app.staticTexts["witly-make-missing-photos"].firstMatch
            XCTAssertTrue(line.waitForExistence(timeout: 10), size)
            // Until the sheet stands, and has scrolled.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Make-Missing-Photos-Opened-\(size)")
            XCTAssertGreaterThanOrEqual(line.frame.minY, app.buttons["witly-make-close"].firstMatch.frame.maxY - 0.5, size)
            XCTAssertLessThanOrEqual(line.frame.maxY, app.frame.maxY + 0.5, size)
            XCTAssertLessThanOrEqual(line.frame.maxY, app.buttons["witly-make-order"].firstMatch.frame.minY + 0.5, size)
        }
    }
    
    /// Under the title everything starts on the left. Under the note the line is in the middle.
    func testTheLineAboutMissingPhotosStartsWhereItsNeighboursDo() throws {
        for size in ["UICTContentSizeCategoryAccessibilityXXXL", "UICTContentSizeCategoryAccessibilityM", usual] {
            let app = open("make-photos-replaced", textSize: size)
            let line = app.staticTexts["witly-make-missing-photos"].firstMatch
            XCTAssertTrue(line.waitForExistence(timeout: 10), size)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Make-Missing-Photos-Side-\(size)")
            let sides = try edges(in: line.frame, of: app)
            XCTAssertFalse(sides.isEmpty, size)
            for edge in sides {
                if size == usual {
                    XCTAssertEqual(edge.left, edge.right, accuracy: 6, "In the middle")
                } else {
                    // A letter can begin a little further in.
                    XCTAssertLessThan(edge.left, 12, "On the left: \(size)")
                }
            }
        }
    }
    
    /// The next photo moves into the place of the one that was tapped, and a second quick tap took that one out too.
    func testASecondQuickTapTakesOutNoOtherPhoto() throws {
        executionTimeAllowance = 600
        for (screen, settings) in [("make-options", [:]), ("today-tool-photos", ["WITLY_REDESIGN": "0", "WITLY_MAKE": "0"])] as [(String, [String: String])] {
            for gap in [0.3, 0.45, 0.6] {
                let name = "\(screen), \(gap) s apart"
                let app = open(screen, textSize: usual, settings: settings)
                // On the options of Make one more button has that name once a single photo is left, and only a photo is selected.
                let photos = app.buttons.matching(NSPredicate(format: screen == "make-options" ? "label == 'Remove photo' AND isSelected == YES" : "label == 'Remove photo'"))
                XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 10), name)
                Thread.sleep(forTimeInterval: 1.5)
                let count = photos.count
                XCTAssertGreaterThan(count, 1, name)
                let first = photos.firstMatch.frame
                let point = CGPoint(x: first.midX, y: first.midY)
                try WitlyFingers.play([.tap(point, at: 0), .tap(point, at: gap)])
                Thread.sleep(forTimeInterval: 2)
                attach(app, "Photos-Tapped-Twice-\(name)")
                XCTAssertEqual(photos.count, count - 1, "One goes, and nothing else: \(name)")
                // Or that tap had nothing to press.
                app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: point.x, dy: point.y)).tap()
                assertBecomesTrue { photos.count == count - 2 }
            }
        }
    }
    
    func testTheLineAboutMissingPhotosIsNeverCut() throws {
        // The longest one.
        let app = open("make-photos-replaced")
        let line = app.staticTexts["witly-make-missing-photos"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        for _ in 0..<6 where line.frame.maxY > app.frame.maxY - 60 {
            app.swipeUp()
        }
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Make-Missing-Photos-Largest")
        XCTAssertGreaterThanOrEqual(line.frame.minX, app.frame.minX - 0.5)
        XCTAssertLessThanOrEqual(line.frame.maxX, app.frame.maxX + 0.5)
        XCTAssertGreaterThanOrEqual(try text(in: line.frame, of: app).lines, 2, "All of it has no room on one line.")
    }
    
    func testMakeWaitsForAPhotoThatIsRead() {
        let app = open("make-reading", textSize: usual)
        let make = app.buttons["witly-make-order"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 10))
        XCTAssertFalse(make.isEnabled)
        XCTAssertEqual(app.buttons["witly-make-photo"].value as? String, "Loading…")
        attach(app, "Make-Reading")
    }
    
    // MARK: - Room
    
    /// With the largest text all of the sheet scrolls, also with a finger that starts on a field.
    func testTheSheetScrollsFromItsFields() {
        let app = open("make")
        for (id, name) in [("witly-make-prompt", "Scene"), ("witly-make-lettering", "Words")] {
            let field = app.textFields[id].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10), name)
            for _ in 0..<5 where field.frame.midY > app.frame.maxY - 150 {
                app.swipeUp(velocity: .slow)
            }
            // The swipes and the first drag can have reached the end, where only a drag down moves anything.
            let isNearEnd = app.staticTexts["Your words go to the provider."].firstMatch.frame.maxY < app.frame.maxY + 60
            assertScrolls(app, from: field, by: isNearEnd ? 120 : -120, seenOn: app.buttons["witly-make-price"].firstMatch)
        }
        attach(app, "Make-Scrolled-From-Fields")
    }
    
    /// With the keys of a hardware keyboard, which move the cursor without typing.
    func testThePageFollowsTheCursor() {
        let app = open("make-typing")
        let scene = app.textFields["witly-make-prompt"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 10))
        let isTyped = XCTNSPredicateExpectation(predicate: .init(format: "value ENDSWITH 'at the door.'"), object: scene)
        XCTAssertEqual(XCTWaiter.wait(for: [isTyped], timeout: 30), .completed)
        let top = max(app.scrollViews.containing(.textField, identifier: "witly-make-prompt").firstMatch.frame.minY, 0)
        XCTAssertLessThan(scene.frame.minY, top, "It is higher than the room, with its end in sight.")
        
        // A field that goes past the edge of the screen can be cut there for a test, and on an iPhone SE that is just above the form. So what moves
        // is seen on the price below the field and on the title above it, which scroll with it.
        let price = app.buttons["witly-make-price"].firstMatch
        let title = kinds(in: app)
        // The first key only puts the simulator's own keyboard away, in Apple's apps too. There is no line below for the cursor.
        scene.typeKey(.downArrow, modifierFlags: [])
        _ = becomesTrue { !app.keyboards.firstMatch.exists }
        Thread.sleep(forTimeInterval: 1)
        let end = price.frame.minY
        let belowField = end - scene.frame.maxY
        
        for _ in 0..<3 where price.frame.minY < end + 100 {
            scene.typeKey(.upArrow, modifierFlags: .command)
            _ = becomesTrue { price.frame.minY >= end + 100 }
        }
        // Until the scrolling ends.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Make-Cursor-Start")
        let start = price.frame.minY
        XCTAssertGreaterThan(start, end + 100, "The form has to follow the cursor to the start")
        XCTAssertGreaterThanOrEqual(scene.frame.minY, top - 20)
        XCTAssertGreaterThan(title.frame.maxY, top - 80, "The first line, right below the title, has to be in sight")
        
        for _ in 0..<14 {
            scene.typeKey(.downArrow, modifierFlags: [])
        }
        assertBecomesTrue { price.frame.minY < start - 50 }
        attach(app, "Make-Cursor-Down")
        
        scene.typeKey(.downArrow, modifierFlags: .command)
        assertBecomesTrue { price.frame.minY - belowField <= app.frame.maxY }
        attach(app, "Make-Cursor-End")
    }
    
    /// Below the accessibility sizes the price, Make and who gets the words stand on the keyboard, all of them whole, with the field in sight.
    /// Run it on an iPhone SE too, which has the least room.
    func testThePriceStandsWholeOnTheKeyboard() throws {
        // Eight starts take longer than the two minutes of the test plan.
        executionTimeAllowance = 600
        for (size, name) in [("UICTContentSizeCategoryL", "Usual"), ("UICTContentSizeCategoryXXXL", "Large")] {
            for (screen, field) in [("make-large", "witly-make-prompt"), ("make-scene", "witly-make-prompt"), ("make-scene", "witly-make-lettering"),
                                    ("make-message", "witly-make-prompt")] {
                let place = "\(name), \(screen), \(field)"
                let app = open(screen, textSize: size)
                let text = app.textFields[field].firstMatch
                XCTAssertTrue(text.waitForExistence(timeout: 10), place)
                waitForRest()
                text.tap()
                try skipWithoutKeyboard(app, in: text)
                // The sheet moves with the keyboard.
                Thread.sleep(forTimeInterval: 1.5)
                attach(app, "Make-Keyboard-\(place)")
                
                let price = app.buttons["witly-make-price"].firstMatch
                let make = app.buttons["witly-make-order"].firstMatch
                let words = app.staticTexts["Your words go to the provider."].firstMatch
                XCTAssertTrue(price.isHittable && make.isHittable && words.exists, place)
                XCTAssertGreaterThanOrEqual(text.frame.minY, -0.5, place)
                XCTAssertLessThanOrEqual(text.frame.maxY, price.frame.minY + 1, "\(place): the field \(text.frame), the price \(price.frame)")
                XCTAssertLessThanOrEqual(price.frame.maxY, make.frame.minY + 1, place)
                XCTAssertLessThanOrEqual(make.frame.maxY, words.frame.minY + 1, place)
                XCTAssertLessThanOrEqual(words.frame.maxY, keyboardTop(app) + 1, "\(place): the words \(words.frame), the keyboard from \(keyboardTop(app))")
            }
        }
    }
    
    /// At the accessibility sizes all of the sheet scrolls. The keyboard may hide the price then, but it never cuts it, and there is a place
    /// where all of it is in sight.
    func testTheKeyboardNeverCutsThePriceOfLargeText() throws {
        // Four starts with up to seven drags each.
        executionTimeAllowance = 600
        for (size, name) in [("UICTContentSizeCategoryAccessibilityM", "AX1"), ("UICTContentSizeCategoryAccessibilityXXXL", "Largest")] {
            for field in ["witly-make-prompt", "witly-make-lettering"] {
                let place = "\(name), \(field)"
                let app = open("make", textSize: size)
                let text = app.textFields[field].firstMatch
                XCTAssertTrue(text.waitForExistence(timeout: 10), place)
                waitForRest()
                for _ in 0..<5 where text.frame.midY > app.frame.maxY - 60 {
                    app.swipeUp(velocity: .slow)
                }
                text.tap()
                try skipWithoutKeyboard(app, in: text)
                // The form scrolls once the keyboard is up.
                Thread.sleep(forTimeInterval: 1.5)
                attach(app, "Make-Keyboard-\(place)")
                let price = app.buttons["witly-make-price"].firstMatch
                XCTAssertTrue(price.exists, place)
                XCTAssertTrue(price.frame.maxY <= keyboardTop(app) + 1 || price.frame.minY >= keyboardTop(app) - 1,
                              "\(place): the price \(price.frame), the keyboard from \(keyboardTop(app))")
                XCTAssertLessThan(text.frame.minY, keyboardTop(app), place)
                checkWholePriceFits(app, place)
            }
        }
    }
    
    // MARK: - Helpers
    
    /// There has to be a place where all of the price is in sight.
    private func checkWholePriceFits(_ app: XCUIApplication, _ place: String, line: UInt = #line) {
        let price = app.buttons["witly-make-price"].firstMatch
        let form = app.scrollViews.containing(.button, identifier: "witly-make-price").firstMatch
        guard form.exists else { return XCTFail("\(place): the form is missing", line: line) }
        let bottom = keyboardTop(app)
        // Below the fade at the top of the sheet.
        let top = max(form.frame.minY, 0) + 20
        func isWhole() -> Bool {
            price.frame.minY >= top && price.frame.maxY <= bottom + 1
        }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<6 where !isWhole() {
            // To the middle of the room. The first points of a drag don't scroll yet.
            let way = (top + bottom) / 2 - price.frame.midY
            let finger = min(abs(way) + 10, bottom - top - 60) * (way < 0 ? -1 : 1)
            let start = origin.withOffset(.init(dx: 8, dy: way < 0 ? bottom - 20 : top + 30))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: finger)), withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        attach(app, "Make-Keyboard-\(place)-Whole-Price")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "\(place): the keyboard stays", line: line)
        XCTAssertTrue(isWhole(), "\(place): the price \(price.frame), the room from \(top) to \(bottom)", line: line)
    }
    
    /// With the row of words above the keys, which isn't a part of the keyboard for a test.
    private func keyboardTop(_ app: XCUIApplication) -> CGFloat {
        let words = app.otherElements["SystemInputAssistantView"].firstMatch
        let keys = app.keyboards.firstMatch.frame.minY
        return words.exists && words.frame.height > 0 ? min(words.frame.minY, keys) : keys
    }
    
    private func hasCursor(_ field: XCUIElement) -> Bool {
        field.value(forKey: "hasKeyboardFocus") as? Bool == true
    }
    
    /// The sheet takes no tap for 0.7 seconds once it opens (`WitlyRestTime.makeSheet`).
    private func waitForRest() {
        Thread.sleep(forTimeInterval: 0.8)
    }
    
    /// - Parameter field: the one that was tapped. Without the cursor in it the tap did nothing, which is a failure and no reason to skip.
    private func skipWithoutKeyboard(_ app: XCUIApplication, in field: XCUIElement, line: UInt = #line) throws {
        guard !app.keyboards.firstMatch.waitForExistence(timeout: 10) else { return }
        XCTAssertTrue(hasCursor(field), "The tap on the field did nothing.", line: line)
        throw XCTSkip("The simulator has to show its own keyboard.")
    }
    
    /// The slider, and with the largest text the kinds below each other.
    private func kinds(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-make-kind"].firstMatch
    }
    
    private func open(_ screen: String, textSize: String = "UICTContentSizeCategoryAccessibilityXXXL", settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_MAKE": "1"]
            .merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// Drags with a finger that starts on the field, and that rests at the end so that the sheet hardly glides on.
    /// - Parameters:
    ///   - distance: up is below 0.
    ///   - mark: what has to move and is still in sight afterwards.
    private func assertScrolls(_ app: XCUIApplication, from field: XCUIElement, by distance: CGFloat, seenOn mark: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(mark.exists, line: line)
        let before = mark.frame.minY
        let visible = field.frame.intersection(app.frame)
        XCTAssertGreaterThan(visible.height, 20, "The field has to be in sight.", line: line)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: visible.midX, dy: visible.midY))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: .default, thenHoldForDuration: 0.2)
        XCTAssertTrue(mark.exists, line: line)
        XCTAssertGreaterThan((mark.frame.minY - before) * (distance < 0 ? -1 : 1), 50, line: line)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "A drag isn't a tap.", line: line)
    }
    
    private func height(of text: String, with font: UIFont, width: CGFloat) -> CGFloat {
        (text as NSString).boundingRect(with: .init(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                                        attributes: [.font: font], context: nil).height
    }
    
    private func assertBecomesTrue(line: UInt = #line, _ condition: () -> Bool) {
        XCTAssertTrue(becomesTrue(condition), line: line)
    }
    
    private func becomesTrue(_ condition: () -> Bool) -> Bool {
        let end = Date.now.addingTimeInterval(5)
        while !condition(), Date.now < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        return condition()
    }
    
    /// What is written in a part of the screen that has one colour behind it: how many lines there are, and the widest gap from left to right
    /// that no line has anything in.
    private func text(in frame: CGRect, of app: XCUIApplication) throws -> (lines: Int, widestGap: CGFloat) {
        let ink = try writing(in: frame, of: app)
        let columns = (0..<ink.width).filter { x in (0..<ink.height).contains { ink.has(x, $0) } }
        let gaps = zip(columns, columns.dropFirst()).map { $1 - $0 }
        return (ink.lines.count, CGFloat(gaps.max() ?? 0) / ink.scale)
    }
    
    /// How far each line of a text is from the left and from the right of its part of the screen.
    private func edges(in frame: CGRect, of app: XCUIApplication) throws -> [(left: CGFloat, right: CGFloat)] {
        let ink = try writing(in: frame, of: app)
        return ink.lines.map { rows in
            let columns = (0..<ink.width).filter { x in rows.contains { ink.has(x, $0) } }
            return (CGFloat(columns.first ?? 0) / ink.scale, CGFloat(ink.width - 1 - (columns.last ?? 0)) / ink.scale)
        }
    }
    
    private struct Writing {
        let width: Int
        let height: Int
        let scale: CGFloat
        let bytes: [UInt8]
        
        /// The rows of each line.
        var lines: [Range<Int>] {
            var lines: [Range<Int>] = []
            for y in 0..<height where (0..<width).contains(where: { has($0, y) }) {
                if let last = lines.last, last.upperBound == y {
                    lines[lines.count - 1] = last.lowerBound..<(y + 1)
                } else {
                    lines.append(y..<(y + 1))
                }
            }
            return lines
        }
        
        func has(_ x: Int, _ y: Int) -> Bool {
            abs(Int(bytes[y * width + x]) - Int(bytes[0])) > 60
        }
    }
    
    private func writing(in frame: CGRect, of app: XCUIApplication) throws -> Writing {
        let screen = try XCTUnwrap(app.screenshot().image.cgImage)
        let scale = CGFloat(screen.width) / app.frame.width
        let part = frame.applying(.init(scaleX: scale, y: scale)).integral
        let image = try XCTUnwrap(screen.cropping(to: part))
        let (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(image, in: .init(x: 0, y: 0, width: width, height: height))
        }
        return .init(width: width, height: height, scale: scale, bytes: bytes)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
