//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The Make sheet on made-up data. With the largest text its fields are as high as their text, so they take most of the screen.
@MainActor
final class WitlyMakeUITests: XCTestCase {
    func testTheSheetScrollsFromItsFields() {
        let app = open("make")
        let scene = app.textFields["Meme scene"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 10))
        assertScrolls(app, from: scene)
        let words = app.textFields["Words on the meme"].firstMatch
        // The words can leave the screen with it.
        assertScrolls(app, from: words, seenOn: app.buttons["Picture"].firstMatch)
        attach(app, "Make-Scrolled-From-Fields")
    }
    
    func testThePageWithPhotosScrollsFromItsDescription() {
        let app = open("make-options")
        let description = app.textFields["Description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10))
        assertScrolls(app, from: description)
    }
    
    /// There is little to scroll then, and only while the keyboard is up.
    func testTheSheetScrollsFromTheWordsAtTheUsualSize() throws {
        let app = open("make", textSize: "UICTContentSizeCategoryL")
        let words = app.textFields["Words on the meme"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.tap()
        try XCTSkipUnless(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
        let before = words.frame.minY
        // Away from the cursor, which a drag beside it would move.
        let start = words.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -150)))
        XCTAssertLessThan(words.frame.minY, before - 10)
        attach(app, "Make-Usual-Size")
    }
    
    /// With the keys of a hardware keyboard, which move the cursor without typing.
    func testThePageFollowsTheCursor() {
        let app = open("make-typing")
        let description = app.textFields["Description"].firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 10))
        let isTyped = XCTNSPredicateExpectation(predicate: .init(format: "value ENDSWITH 'at the door.'"), object: description)
        XCTAssertEqual(XCTWaiter.wait(for: [isTyped], timeout: 30), .completed)
        let bar = app.navigationBars.firstMatch.frame.maxY
        XCTAssertLessThan(description.frame.minY, bar, "It is higher than the room, with its end in sight.")
        
        // The first key only puts the simulator's own keyboard away, in Apple's apps too.
        for _ in 0..<3 where description.frame.minY < bar - 20 {
            description.typeKey(.upArrow, modifierFlags: .command)
            _ = becomesTrue { description.frame.minY >= bar - 20 }
        }
        XCTAssertGreaterThanOrEqual(description.frame.minY, bar - 20)
        attach(app, "Make-Cursor-Start")
        
        let start = description.frame.minY
        for _ in 0..<14 {
            description.typeKey(.downArrow, modifierFlags: [])
        }
        assertBecomesTrue { description.frame.minY < start - 50 }
        attach(app, "Make-Cursor-Down")
        
        description.typeKey(.downArrow, modifierFlags: .command)
        assertBecomesTrue { description.frame.maxY <= app.frame.maxY }
        attach(app, "Make-Cursor-End")
    }
    
    /// The price is never half behind the keyboard: it comes into view with the field, or it is one scroll away. At the largest text size on
    /// a small iPhone it takes a scroll or two, and three at most. For an iPhone SE.
    func testTheKeyboardNeverCutsThePrice() throws {
        // Twelve starts take longer than the two minutes of the test plan.
        executionTimeAllowance = 900
        // At the largest text size there is no room for both on any iPhone.
        for (size, name) in [("UICTContentSizeCategoryL", "Usual"), ("UICTContentSizeCategoryXXXL", "Large"),
                             ("UICTContentSizeCategoryAccessibilityM", "AX1"), ("UICTContentSizeCategoryAccessibilityXXXL", "Largest")] {
            for (screen, label) in [("make-large", "Description"), ("make", "Meme scene"), ("make", "Words on the meme")] {
                let place = "\(name), \(label)"
                let app = open(screen, textSize: size)
                let field = app.textFields[label].firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 10), place)
                for _ in 0..<3 where field.frame.midY > app.frame.maxY - 20 {
                    app.swipeUp(velocity: .slow)
                }
                field.tap()
                try XCTSkipUnless(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
                // The form scrolls once the keyboard is up.
                Thread.sleep(forTimeInterval: 1.5)
                attach(app, "Make-Keyboard-\(place)")
                let price = app.buttons["witly-make-price"].firstMatch
                XCTAssertTrue(price.exists, place)
                XCTAssertTrue(price.frame.maxY <= keyboardTop(app) + 1 || price.frame.minY >= keyboardTop(app) - 1,
                              "\(place): the price \(price.frame), the keyboard from \(keyboardTop(app))")
                XCTAssertLessThan(field.frame.minY, keyboardTop(app), place)
                
                if price.frame.maxY > keyboardTop(app) {
                    app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 12, dy: keyboardTop(app) - 20))
                        .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 12, dy: 60)),
                               withVelocity: .fast, thenHoldForDuration: 0)
                    Thread.sleep(forTimeInterval: 1.5)
                    // The rest of the way, without a glide, so that the start of the price stays in sight.
                    let more = name == "Largest" && isSmall(app) ? 2 : 0
                    for _ in 0..<more where price.frame.maxY > keyboardTop(app) + 1 {
                        let top = keyboardTop(app)
                        // The first points of a drag don't scroll yet.
                        let way = min(price.frame.maxY - top + 20, top - 80)
                        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 12, dy: top - 20))
                        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -way)), withVelocity: .default, thenHoldForDuration: 0.3)
                        Thread.sleep(forTimeInterval: 1)
                    }
                    attach(app, "Make-Keyboard-\(place)-Scrolled")
                    XCTAssertLessThanOrEqual(price.frame.maxY, keyboardTop(app) + 1, "\(place): \(more == 0 ? "one scroll" : "at most three scrolls") away")
                    checkWholePriceFits(app, place)
                }
            }
        }
    }
    
    /// A scene of several lines and a price that takes several too, just below the accessibility sizes. For an iPhone SE.
    func testMakeIsNeverWholeWhileThePriceIsCut() throws {
        // Four starts with eight drags each, as above.
        executionTimeAllowance = 600
        for (size, name) in [("UICTContentSizeCategoryL", "L"), ("UICTContentSizeCategoryXL", "XL"), ("UICTContentSizeCategoryXXL", "XXL"),
                             ("UICTContentSizeCategoryXXXL", "XXXL")] {
            let app = open("make-scene", textSize: size)
            let scene = app.textFields["Meme scene"].firstMatch
            XCTAssertTrue(scene.waitForExistence(timeout: 10), name)
            scene.tap()
            try XCTSkipUnless(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
            scene.typeText("a")
            Thread.sleep(forTimeInterval: 1.5)
            checkPrice(app, "\(name)-Typed")
            attach(app, "Make-Scene-\(name)-Typed")
            
            // By hand, a little at a time, through every place where the keyboard could cut it.
            for step in 1...8 {
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 8, dy: keyboardTop(app) - 30))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -35)), withVelocity: .slow, thenHoldForDuration: 0.3)
                checkPrice(app, "\(name), step \(step)")
            }
            attach(app, "Make-Scene-\(name)-Scrolled")
            
            let picture = app.buttons["Picture"].firstMatch
            guard picture.exists, picture.frame.midY < keyboardTop(app) - 10, picture.isHittable else { continue }
            picture.tap()
            Thread.sleep(forTimeInterval: 1.5)
            checkPrice(app, "\(name)-Picture")
            attach(app, "Make-Scene-\(name)-Picture")
        }
    }
    
    /// Beside the price a part of Make can be in sight while the end of the price isn't. Then a tap only puts the keyboard away. At which text
    /// size that happens depends on the iPhone, so it looks for one. On an iPhone SE there has to be one.
    func testATapOnMakeOrdersNothingWhileThePriceIsCut() throws {
        // Up to four starts, each with up to twenty small steps.
        executionTimeAllowance = 600
        // On an iPhone SE it was XL. From XXL on Make stands below the price.
        for size in ["XL", "L", "M", "S"] {
            let app = open("make-scene", textSize: "UICTContentSizeCategory\(size)")
            let scene = app.textFields["Meme scene"].firstMatch
            XCTAssertTrue(scene.waitForExistence(timeout: 10), size)
            scene.tap()
            try XCTSkipUnless(app.keyboards.firstMatch.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
            Thread.sleep(forTimeInterval: 1.5)
            if scrollsUntilThePriceIsCut(app) {
                checkTapOnMakeWhileThePriceIsCut(app, size: size)
                return
            }
            attach(app, "Make-Not-Cut-\(size)")
            XCTAssertTrue(app.keyboards.firstMatch.exists, "\(size): the keyboard has to stay while it scrolls")
            if size == "S", isSmall(app) {
                XCTFail("The price has to be cut at one of these sizes on an iPhone SE, or this tests nothing.")
            }
        }
        throw XCTSkip("There is room for the price at every size on this iPhone. Run it on an iPhone SE.")
    }
    
    /// So far that some of Make is in sight, but not the end of the price.
    /// - Returns: false if there is no such place.
    private func scrollsUntilThePriceIsCut(_ app: XCUIApplication) -> Bool {
        let make = app.buttons["Make"].firstMatch
        let price = app.buttons["witly-make-price"].firstMatch
        let top = keyboardTop(app)
        func isCut() -> Bool {
            make.frame.minY + 14 < top && price.frame.maxY > top + 4
        }
        for _ in 0..<20 where !isCut() {
            let before = make.frame.minY
            let goesDown = before + 14 >= top
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 8, dy: top - 80))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: goesDown ? -22 : 22)), withVelocity: .slow, thenHoldForDuration: 0.3)
            // An end of the form.
            if abs(make.frame.minY - before) < 1 {
                break
            }
        }
        return isCut() && app.keyboards.firstMatch.exists
    }
    
    private func checkTapOnMakeWhileThePriceIsCut(_ app: XCUIApplication, size: String) {
        let make = app.buttons["Make"].firstMatch
        let price = app.buttons["witly-make-price"].firstMatch
        attach(app, "Make-Cut-Before-\(size)")
        
        // What it says when an order fails, as every one does on this made-up data.
        let answer = app.descendants(matching: .any)["witly-make-problem"].firstMatch
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: make.frame.midX, dy: make.frame.minY + 8)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard goes.")
        XCTAssertFalse(answer.waitForExistence(timeout: 2), "Nothing is ordered.")
        XCTAssertTrue(price.isHittable)
        attach(app, "Make-Cut-After-\(size)")
        
        make.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "The next tap orders.")
    }
    
    /// For a film: nothing here can say where the words of a button are drawn, only where the button is. The tapped one has to change its
    /// colour in its place. Its icon and words must not slide in from where it was before the words on the meme came or went.
    func testTheKindButtonsStayWhole() {
        let app = open("make", textSize: "UICTContentSizeCategoryL")
        let words = app.textFields["Words on the meme"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        for _ in 0..<3 {
            Thread.sleep(forTimeInterval: 1)
            app.buttons["Picture"].firstMatch.tap()
            XCTAssertTrue(words.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            app.buttons["Meme"].firstMatch.tap()
            XCTAssertTrue(words.waitForExistence(timeout: 5))
        }
    }
    
    // MARK: - Helpers
    
    /// One scroll can go too far, and the sum is out at the top then. There has to be a place where all of the price is in sight.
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
        for _ in 0..<4 where !isWhole() {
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
    
    private func checkPrice(_ app: XCUIApplication, _ place: String, line: UInt = #line) {
        let price = app.buttons["witly-make-price"].firstMatch
        let make = app.buttons["Make"].firstMatch
        guard price.exists, make.exists, app.keyboards.firstMatch.exists else { return XCTFail("\(place): something is missing", line: line) }
        let top = keyboardTop(app)
        XCTAssertFalse(make.frame.maxY <= top && price.frame.maxY > top + 1, "\(place): the price \(price.frame), Make \(make.frame), the keyboard from \(top)", line: line)
    }
    
    /// An iPhone SE, on which the Make sheet has the least room.
    private func isSmall(_ app: XCUIApplication) -> Bool {
        app.frame.height < 700
    }
    
    /// With the row of words above the keys, which isn't a part of the keyboard for a test.
    private func keyboardTop(_ app: XCUIApplication) -> CGFloat {
        let words = app.otherElements["SystemInputAssistantView"].firstMatch
        let keys = app.keyboards.firstMatch.frame.minY
        return words.exists && words.frame.height > 0 ? min(words.frame.minY, keys) : keys
    }
    
    private func open(_ screen: String, textSize: String = "UICTContentSizeCategoryAccessibilityXXXL") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        return app
    }
    
    /// Drags up with a finger that starts on the field, and that rests at the end so that the sheet hardly glides on.
    /// - Parameter mark: what has to move and is still in sight afterwards. Without it the field itself.
    private func assertScrolls(_ app: XCUIApplication, from field: XCUIElement, seenOn mark: XCUIElement? = nil, line: UInt = #line) {
        let mark = mark ?? field
        XCTAssertTrue(mark.exists, line: line)
        let before = mark.frame.minY
        let visible = field.frame.intersection(app.frame)
        XCTAssertGreaterThan(visible.height, 20, "The field has to be in sight.", line: line)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: visible.midX, dy: visible.midY))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -120)), withVelocity: .default, thenHoldForDuration: 0.2)
        XCTAssertTrue(mark.exists, line: line)
        XCTAssertLessThan(mark.frame.minY, before - 50, line: line)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "A drag isn't a tap.", line: line)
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
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
