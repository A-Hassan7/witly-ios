//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The pill about what is being made, on made-up data: hiding it, its page, stopping it, several at once, and where it stands.
@MainActor
final class WitlyMakingUITests: XCTestCase {
    /// It becomes the small sign in the title line, which opens the same. Not Chat info, which is right beside it.
    func testASwipeUpOnlyMakesItSmall() {
        let app = open("creation-making")
        let pill = pill(app, says: "Making your picture")
        // Down does nothing.
        swipe(pill, by: 60)
        XCTAssertTrue(pill.exists)
        swipe(pill, by: -60)
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.buttons["witly-creation-stop"].exists, "The swipe isn't a tap.")
        
        let small = small(app, says: "Making your picture, open in Make")
        XCTAssertEqual(app.buttons.matching(identifier: "witly-making-small").count, 1)
        let menu = app.buttons["witly-chat-menu"].firstMatch
        XCTAssertTrue(menu.exists)
        XCTAssertLessThanOrEqual(small.frame.maxX, menu.frame.minX + 1)
        XCTAssertTrue(menu.isHittable)
        small.tap()
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 10), "It is still being made.")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(small.waitForExistence(timeout: 5), "It stays small.")
        XCTAssertFalse(pill.exists)
    }
    
    /// It gets ready after 40 seconds.
    func testItGetsReadyWhileItIsSmall() {
        let app = open("creation-finishes")
        swipe(pill(app, says: "Making your picture"), by: -60)
        let small = small(app, says: "Picture ready, open in Make", timeout: 70)
        XCTAssertFalse(app.buttons["witly-making-open"].exists)
        small.tap()
        XCTAssertTrue(app.buttons["witly-creation-send"].waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(small.waitForNonExistence(timeout: 5), "It was opened.")
    }
    
    /// Full and small, on each page, for a look at where it stands. In Chats also over the slim bar.
    func testPicturesOfThePlaces() {
        let screens: [(name: String, switches: [String])] = [
            ("creation-making", []), ("creation-ready", []), ("creation-not-made", ["WITLY_MAKE"]), ("making-pinned", []),
            ("making-chats", ["WITLY_INBOX"]),
            ("making-chats-ready", ["WITLY_INBOX"]), ("making-chats-offline", ["WITLY_INBOX"]), ("making-you", ["WITLY_BAR", "WITLY_BOARD"]),
            ("making-ask", ["WITLY_BAR", "WITLY_ASK"])
        ]
        for (screen, switches) in screens {
            for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
                let isLarge = size != "UICTContentSizeCategoryL"
                var app = open(screen, switches: switches, textSize: size)
                XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'witly-making-'")).firstMatch.waitForExistence(timeout: 20), screen)
                attach(app, "Full-\(screen)\(isLarge ? "-Large" : "")")
                app = open(screen, switches: switches + ["WITLY_SMALL"], textSize: size)
                let small = app.buttons["witly-making-small"].firstMatch
                XCTAssertTrue(small.waitForExistence(timeout: 20), screen)
                XCTAssertGreaterThanOrEqual(small.frame.width, 44 - 0.5)
                XCTAssertGreaterThanOrEqual(small.frame.height, 44 - 0.5)
                XCTAssertTrue(small.isHittable, screen)
                attach(app, "Small-\(screen)\(isLarge ? "-Large" : "")")
            }
        }
    }
    
    /// Swiped away with the other one. Once that was seen in the Make sheet, the sign is for this one.
    func testWhatWaitsBehindOneThatWasNotMadeTakesItsPlace() {
        let app = open("making-behind-not-made", switches: ["WITLY_MAKE"])
        let failed = app.buttons["witly-making-try-again"]
        XCTAssertTrue(failed.waitForExistence(timeout: 20))
        swipe(failed, by: -60)
        XCTAssertTrue(failed.waitForNonExistence(timeout: 5))
        small(app, says: "Nothing was made, try again in Make").tap()
        let close = app.buttons["witly-make-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        small(app, says: "Making your picture, open in Make").tap()
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 10))
    }
    
    func testStoppingAsksFirst() {
        let app = open("creation-making")
        let pill = pill(app, says: "Making your picture")
        pill.tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        XCTAssertEqual(stop.label, "Stop making")
        XCTAssertTrue(app.staticTexts["Usually under a minute. You can come back later."].exists)
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Making-Page")
        let button = stop.frame
        
        stop.tap()
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.staticTexts["This attempt still counts towards the daily limit."].exists)
        attach(app, "Stop-Question")
        XCTAssertTrue(question.staticTexts["Stop making this picture?"].exists)
        // Beside the button, and never on it.
        let gap = question.frame.minY >= button.maxY ? question.frame.minY - button.maxY : button.minY - question.frame.maxY
        XCTAssertEqual(gap, 6, accuracy: 1)
        XCTAssertLessThanOrEqual(question.frame.width, 288.5)
        let answers = ["Keep going", "Stop"].map { question.buttons[$0].frame }
        XCTAssertEqual(answers[0].width, answers[1].width, accuracy: 1)
        XCTAssertGreaterThanOrEqual(answers[0].height, 44 - 0.5)
        waitForRest()
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists)
        
        waitForRest()
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        waitForRest()
        question.buttons["Stop"].tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5), "The pill goes too.")
    }
    
    /// It stands beside the button, and never over it or off the page.
    func testTheQuestionStandsBesideTheButton() {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityM"] {
            let app = open("make-page-making", textSize: size)
            let stop = app.buttons["witly-creation-stop"]
            XCTAssertTrue(stop.waitForExistence(timeout: 20))
            for _ in 0..<3 where !stop.isHittable {
                app.swipeUp()
            }
            Thread.sleep(forTimeInterval: 1)
            let button = stop.frame
            stop.tap()
            let (keep, end) = (app.buttons["Keep going"], app.buttons["Stop"])
            XCTAssertTrue(keep.waitForExistence(timeout: 5))
            attach(app, "Stop-Question-\(size)")
            let window = app.windows.firstMatch.frame
            for choice in [keep, end] {
                XCTAssertTrue(choice.isHittable)
                XCTAssertGreaterThanOrEqual(choice.frame.height, 44 - 0.5)
                XCTAssertTrue(window.contains(choice.frame), "\(choice.frame)")
                XCTAssertFalse(choice.frame.intersects(button.insetBy(dx: 0, dy: 2)), "\(choice.frame) \(button)")
            }
        }
    }
    
    /// On a hardware keyboard, and with a finger beside the card. A question for each, as the first one after the simulator's start ignores
    /// every key. Escape can't be sent to the simulator.
    func testNothingButStopStopsIt() {
        let app = open("creation-making")
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let question = question(in: app)
        
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        // At the height of the card, so that it is surely on the page and not above it, where a tap would close that.
        waitForRest()
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 12, dy: question.frame.midY)).tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        waitForRest()
        
        let keys: [(key: String, flags: XCUIElement.KeyModifierFlags)] = [("\n", []), (".", .command)]
        for (key, flags) in keys {
            stop.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            app.typeKey(key, modifierFlags: flags)
            if !question.waitForNonExistence(timeout: 2) {
                waitForRest()
                question.buttons["Keep going"].tap()
                XCTAssertTrue(question.waitForNonExistence(timeout: 5))
                waitForRest()
                stop.tap()
                XCTAssertTrue(question.waitForExistence(timeout: 5))
                app.typeKey(key, modifierFlags: flags)
            }
            XCTAssertTrue(question.waitForNonExistence(timeout: 5), "\(flags == .command ? "Command and full stop" : "Return") closes it.")
        }
        // For what "Stop" would do.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(stop.exists)
    }
    
    func testTheQuestionInLightAndDark() {
        for (isDark, appearance) in [("0", "Light"), ("1", "Dark")] {
            let app = open("make-page-making", settings: ["WITLY_DARK": isDark])
            let stop = app.buttons["witly-creation-stop"]
            XCTAssertTrue(stop.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            stop.tap()
            XCTAssertTrue(question(in: app).waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Stop-Question-\(appearance)")
        }
    }
    
    /// It was done by then. The page stays, and has the finished one.
    func testStoppingTooLate() {
        let app = open("making-stopped-late")
        _ = notice(app, title: "Already made")
        XCTAssertTrue(app.buttons["witly-creation-send"].exists)
        XCTAssertFalse(app.buttons["witly-creation-stop"].exists)
    }
    
    func testStoppingWithoutAnAnswer() {
        let app = open("making-not-stopped")
        let notice = notice(app, title: "Couldn’t stop it")
        // It is still being made, so it can be tried again. That asks first too, and says the same if it fails.
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.isHittable)
        XCTAssertGreaterThanOrEqual(stop.frame.minY, notice.frame.maxY - 0.5)
        stop.tap()
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        // The page can't be read while it asks.
        waitForRest()
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        waitForRest()
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        waitForRest()
        question.buttons["Stop"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        // The notice from before goes only once it is stopped.
        waitForRest()
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        // Until it stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Not-Stopped-Again")
        // The words lead to where it will be.
        notice.tap()
        XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
    }
    
    /// Until what is being made is over, also once the pill was put away.
    func testTheMascotThinksAsLongAsSomethingIsMade() {
        var app = open("creation-making")
        let pill = pill(app, says: "Making your picture")
        XCTAssertEqual(mascot(app).value as? String, "Thinking")
        swipe(pill, by: -60)
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        XCTAssertEqual(mascot(app).value as? String, "Thinking")
        attach(app, "Mascot-After-Swipe")
        
        app = open("creation-not-made")
        XCTAssertTrue(app.buttons["witly-making-try-again"].waitForExistence(timeout: 20))
        XCTAssertNotEqual(mascot(app).value as? String, "Thinking")
        attach(app, "Mascot-After-Nothing-Was-Made")
    }
    
    /// There is nothing left to stop then. The page becomes the finished one, and nothing on it moves.
    func testTheQuestionGoesOnceItIsReady() {
        let app = open("creation-finishes", switches: ["WITLY_MAKE"])
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let another = app.buttons["witly-make-another"]
        // By its identifier, as the pill behind the page says the same.
        let title = app.staticTexts["witly-make-page-title"].firstMatch
        XCTAssertEqual(title.label, "Making your picture")
        let top = title.frame.minY
        let below = another.frame.minY
        stop.tap()
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        attach(app, "Question-Before")
        
        XCTAssertTrue(question.waitForNonExistence(timeout: 60))
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(stop.exists)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Question-After")
        XCTAssertEqual(title.label, "Picture ready")
        XCTAssertEqual(title.frame.minY, top, accuracy: 1)
        XCTAssertEqual(another.frame.minY, below, accuracy: 1)
        // Nothing lies over the page any more, so it can be closed.
        app.navigationBars["Make"].buttons["Close"].firstMatch.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
    }
    
    /// A tap that was meant for "Stop making" must not send the picture. Send rests for twelve seconds here, and for one in the app.
    func testSendTakesNoTapThatWasMeantForStop() {
        let app = open("make-page-finishes")
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 15))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let place = CGVector(dx: stop.frame.midX, dy: stop.frame.midY)
        let send = app.buttons["witly-creation-send"]
        XCTAssertFalse(send.exists)
        XCTAssertTrue(send.waitForExistence(timeout: 40))
        app.coordinate(withNormalizedOffset: .zero).withOffset(place).tap()
        XCTAssertTrue(send.frame.contains(CGPoint(x: place.dx, y: place.dy)), "Send is where the other button was.")
        checkOnlyALaterTapSends(send, in: app, "Make")
    }
    
    /// Somebody who taps again and again without a long pause still gets to send: here after 36 seconds, and after three in the app.
    func testSomebodyWhoKeepsTappingGetsToSend() {
        let app = open("make-page-finishes")
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 60))
        let start = Date()
        var lastTap = start
        // A pause of twelve seconds would open it as well, so the time between two taps is watched.
        while send.exists, Date().timeIntervalSince(start) < 70 {
            send.tap()
            let pause = Date().timeIntervalSince(lastTap)
            XCTAssertLessThan(pause, 11, "This Mac is too slow for the test.")
            lastTap = Date()
            if send.waitForNonExistence(timeout: 4) {
                break
            }
        }
        XCTAssertFalse(send.exists, "It never sends.")
        XCTAssertGreaterThan(Date().timeIntervalSince(start), 30, "It was sent too early.")
    }
    
    /// The card in Ask Witly has Send as soon as it is ready, where something else was.
    func testSendInAskWitlyTakesNoTapAtOnce() {
        let app = open("creation-ask-finishes")
        XCTAssertTrue(app.buttons["witly-creation-card-open"].waitForExistence(timeout: 15))
        let send = app.buttons["witly-creation-card-send"]
        XCTAssertFalse(send.exists)
        XCTAssertTrue(send.waitForExistence(timeout: 40))
        send.tap()
        checkOnlyALaterTapSends(send, in: app, "Ask")
    }
    
    // MARK: - The page Make
    
    /// One is being made and one is ready. Neither moves anything when it is chosen.
    func testTabs() {
        let app = open("make-page-two", switches: ["WITLY_MAKE"])
        let tabs = app.buttons.matching(identifier: "witly-make-tab")
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(Set(tabs.allElementsBoundByIndex.map(\.label)), ["Video, Making", "Meme, Ready"])
        for tab in tabs.allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(tab.frame.height, 54 - 0.5)
        }
        let making = app.buttons["Video, Making"]
        let ready = app.buttons["Meme, Ready"]
        XCTAssertTrue(making.isSelected)
        XCTAssertFalse(ready.isSelected)
        let another = app.buttons["witly-make-another"]
        XCTAssertTrue(another.isEnabled)
        let place = another.frame.minY
        attach(app, "Tab-Making")
        
        ready.tap()
        XCTAssertTrue(app.buttons["witly-creation-send"].waitForExistence(timeout: 5))
        XCTAssertTrue(ready.isSelected)
        XCTAssertFalse(stop.exists)
        XCTAssertEqual(another.frame.minY, place, accuracy: 1)
        attach(app, "Tab-Ready")
        
        making.tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertEqual(another.frame.minY, place, accuracy: 1)
    }
    
    /// A second tap takes it back, and only one counts.
    func testGoodAndNotFunny() {
        let app = open("make-page")
        let (good, notFunny) = (app.buttons["Good"], app.buttons["Not funny"])
        XCTAssertTrue(good.waitForExistence(timeout: 20))
        good.tap()
        XCTAssertTrue(good.isSelected)
        notFunny.tap()
        XCTAssertTrue(notFunny.isSelected)
        XCTAssertFalse(good.isSelected)
        attach(app, "Not-Funny")
        notFunny.tap()
        XCTAssertFalse(notFunny.isSelected)
    }
    
    /// It opens an empty meme, and closing that leads back.
    func testMakeAnother() {
        let app = open("make-page", switches: ["WITLY_MAKE"])
        let another = app.buttons["witly-make-another"]
        XCTAssertTrue(another.waitForExistence(timeout: 20))
        another.tap()
        XCTAssertTrue(app.buttons["witly-make-order"].waitForExistence(timeout: 10))
        attach(app, "Make-Another")
        waitForRest()
        // By its identifier, as the page below has a cross with the same name.
        let close = app.buttons["witly-make-close"]
        XCTAssertEqual(close.label, "Close")
        close.tap()
        XCTAssertTrue(app.buttons["witly-make-order"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(another.isHittable)
    }
    
    /// The second tap hit what is above the sheet while that was still coming up, and closed it again.
    func testTwoQuickTapsLeaveTheMakeSheetOpen() throws {
        executionTimeAllowance = 600
        for (screen, button) in [("make-page", "witly-make-another"), ("make-page-not-made", "witly-make-page-try-again"),
                                 ("creation-not-made", "witly-making-try-again")] {
            // Nil is a double tap, which is quicker. Its time isn't known.
            for gap in [nil, 0.3, 0.45, 0.6] as [Double?] {
                let name = "\(button), \(gap.map { "\($0) s apart" } ?? "a double tap")"
                let app = open(screen, switches: ["WITLY_MAKE"])
                // All that is wrong, and not only the first.
                continueAfterFailure = true
                let opener = app.buttons[button].firstMatch
                XCTAssertTrue(opener.waitForExistence(timeout: 20), name)
                // Until the page stands.
                Thread.sleep(forTimeInterval: 1)
                if let gap {
                    let point = CGPoint(x: opener.frame.midX, y: opener.frame.midY)
                    try WitlyFingers.play([.tap(point, at: 0), .tap(point, at: gap)])
                } else {
                    opener.doubleTap()
                }
                let make = app.buttons["witly-make-order"].firstMatch
                XCTAssertTrue(make.waitForExistence(timeout: 10), name)
                // Longer than it takes to close.
                Thread.sleep(forTimeInterval: 2)
                attach(app, "Two-Taps-\(name)")
                guard make.exists else {
                    XCTFail("The second tap closed it: \(name)")
                    continue
                }
                XCTAssertFalse(app.descendants(matching: .any)["witly-make-news"].firstMatch.exists, "The second tap ordered: \(name)")
                // Now a tap counts.
                app.buttons["witly-make-close"].firstMatch.tap()
                XCTAssertTrue(make.waitForNonExistence(timeout: 5), name)
            }
        }
    }
    
    /// With very large text Send is right under the picture and in sight, and no empty space stands above the other buttons.
    func testSendIsUnderThePictureOnThePageMakeWithVeryLargeText() {
        for size in ["UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL", "UICTContentSizeCategoryXXXL"] {
            let isLarge = size != "UICTContentSizeCategoryXXXL"
            let app = open("make-page", switches: ["WITLY_MAKE"], textSize: size)
            let (picture, send) = creation(in: app)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Make-Ready-\(size)")
            let title = app.staticTexts["witly-make-page-title"].firstMatch
            let another = app.buttons["witly-make-another"].firstMatch
            let words = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Gone in")).firstMatch
            XCTAssertTrue(another.waitForExistence(timeout: 5), size)
            XCTAssertTrue(words.exists, size)
            XCTAssertGreaterThan(another.frame.minY, words.frame.maxY - 0.5, size)
            guard isLarge else {
                XCTAssertGreaterThan(send.frame.minY, another.frame.maxY - 0.5, "At the other sizes nothing moves.")
                continue
            }
            XCTAssertGreaterThan(send.frame.minY, picture.frame.maxY - 0.5, size)
            XCTAssertLessThan(send.frame.minY - picture.frame.maxY, 40, size)
            XCTAssertTrue(send.isHittable, size)
            XCTAssertLessThanOrEqual(send.frame.maxY, app.frame.maxY + 0.5, size)
            XCTAssertGreaterThan(title.frame.minY, send.frame.maxY - 0.5, size)
            XCTAssertLessThan(another.frame.minY - words.frame.maxY, 40, "Nothing is kept free: \(size)")
            let good = app.buttons["Good"].firstMatch
            XCTAssertGreaterThan(good.frame.minY, another.frame.maxY - 0.5, size)
        }
    }
    
    func testAFailedSendOnThePageMakeIsSaidUnderSendWithVeryLargeText() {
        let app = open("make-page-not-sent", switches: ["WITLY_MAKE"], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let (send, note) = (app.buttons["witly-creation-send"].firstMatch, app.staticTexts[didNotWork].firstMatch)
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        send.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Make-Not-Sent")
        XCTAssertEqual(note.frame.minY - send.frame.maxY, 12, accuracy: 1)
        checkIsInSight(note, in: app, "Make")
    }
    
    /// Both lead to Your creations. Only what is still being made can be stopped again.
    func testWhatCouldNotBeStopped() {
        for (screen, title) in [("make-page-not-stopped", "Couldn’t stop it"), ("make-page-already-made", "Already made")] {
            let app = open(screen)
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 20), title)
            let stop = app.buttons["witly-creation-stop"]
            XCTAssertEqual(stop.exists, screen == "make-page-not-stopped")
            if stop.exists {
                XCTAssertGreaterThanOrEqual(stop.frame.minY, card.frame.maxY - 0.5)
            }
            attach(app, screen)
            card.tap()
            XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
            app.navigationBars["Your creations"].buttons["Close"].firstMatch.tap()
            XCTAssertTrue(card.waitForExistence(timeout: 5))
        }
    }
    
    /// Now the server knows nothing of it any more, so it is stopped, and the page closes.
    func testStoppingAgain() {
        let app = open("make-page-not-stopped")
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        stop.tap()
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        attach(app, "Stop-Question-Below-Note")
        waitForRest()
        question.buttons["Stop"].tap()
        XCTAssertTrue(app.navigationBars["Make"].waitForNonExistence(timeout: 10))
    }
    
    /// Only pictures of what is behind Dub: the colours, and the photo it is made from.
    func testPicturesOfTheColours() {
        for (isDark, appearance) in [("0", "Light"), ("1", "Dark")] {
            for screen in ["make-page-making", "make-page-photo"] {
                let app = open(screen, settings: ["WITLY_DARK": isDark])
                XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 2)
                attach(app, "\(screen)-\(appearance)")
            }
        }
    }
    
    /// Nothing is ordered before the user has seen the price.
    func testTryAgainOnThePage() {
        let app = open("make-page-not-made", switches: ["WITLY_MAKE"])
        let again = app.buttons["witly-make-page-try-again"]
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Nothing was made"].exists)
        attach(app, "Page-Not-Made")
        again.tap()
        XCTAssertTrue(app.buttons["witly-make-order"].waitForExistence(timeout: 10))
        attach(app, "Page-Try-Again")
    }
    
    /// Its photo is gone, so the same again would be another picture.
    func testTryAgainSaysThatThePhotoIsMissing() {
        let app = open("make-page-not-made-no-photo", switches: ["WITLY_MAKE"])
        let again = app.buttons["witly-make-page-try-again"]
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        again.tap()
        let line = app.staticTexts["witly-make-missing-photos"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertEqual(line.label, "Your photo didn’t load. Add it again to use it.")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.buttons["witly-make-order"].isEnabled, "It still waits for a tap on Make.")
        attach(app, "Page-Try-Again-No-Photo")
    }
    
    /// "Your creations" has a page before this one, so it has both ways out.
    func testFromYourCreations() {
        let app = open("creation-page-making")
        let bar = app.navigationBars["Make"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["witly-creation-stop"].exists)
        XCTAssertTrue(bar.buttons["Close"].firstMatch.exists)
        attach(app, "Make-From-Your-Creations")
        bar.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 5))
    }
    
    /// Only pictures: large text, a long description, and what was turned down.
    func testPictures() {
        executionTimeAllowance = 300
        for (screen, size) in [("make-page-busy", "UICTContentSizeCategoryL"), ("make-page-tall", "UICTContentSizeCategoryL"),
                               ("make-page-refused", "UICTContentSizeCategoryL"), ("make-page-two", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let app = open(screen, switches: ["WITLY_MAKE"], textSize: size)
            XCTAssertTrue(app.navigationBars["Make"].waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 2)
            attach(app, screen)
        }
    }
    
    // MARK: - Your creation
    
    /// With very large text Send is right under the picture, and nothing else moves.
    func testSendIsUnderThePictureWithVeryLargeText() {
        for size in ["UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = open("creation-page", switches: ["WITLY_MAKE"], textSize: size)
            let (picture, send) = creation(in: app)
            attach(app, "Your-Creation-\(size)")
            XCTAssertEqual(send.frame.minY - picture.frame.maxY, 12, accuracy: 1, size)
            XCTAssertTrue(send.isHittable, size)
            XCTAssertLessThanOrEqual(send.frame.maxY, app.frame.maxY + 0.5, size)
            
            let (good, notFunny, save, change) = (app.buttons["Good"].firstMatch, app.buttons["Not funny"].firstMatch,
                                                  app.buttons["Save"].firstMatch, app.buttons["Change"].firstMatch)
            for button in [good, notFunny, save, change] {
                XCTAssertTrue(button.waitForExistence(timeout: 5), "\(button) \(size)")
            }
            XCTAssertGreaterThan(good.frame.minY, send.frame.maxY, size)
            XCTAssertGreaterThan(save.frame.minY, max(good.frame.maxY, notFunny.frame.maxY), size)
            XCTAssertGreaterThan(change.frame.minY, save.frame.maxY, size)
            XCTAssertEqual(app.buttons.matching(identifier: "witly-creation-send").count, 1, size)
        }
    }
    
    /// Only the full screen is dark. On a dark phone nobody would see it.
    func testThePageIsStillLightAfterTheFullScreen() throws {
        let app = open("creation-page-sheet", settings: ["WITLY_DARK": "0"])
        let (picture, _) = creation(in: app)
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        let middle = picture.frame.midY
        // At the left edge.
        func color(at height: CGFloat, _ name: String) throws -> [Int] {
            attach(app, name)
            return try column(of: XCUIScreen.main.screenshot(), x: 4, in: app)[Int(height)].map(Int.init)
        }
        let before = try color(at: middle, "Before-Full-Screen")
        XCTAssertTrue(before.allSatisfy { $0 > 200 }, "\(before)")
        
        picture.tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        // Below the picture, which is as wide as the screen.
        let fullScreen = try color(at: app.frame.maxY - 40, "Full-Screen")
        XCTAssertTrue(fullScreen.allSatisfy { $0 < 10 }, "\(fullScreen)")
        
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        // It stays as it is then, so a moment more changes nothing.
        Thread.sleep(forTimeInterval: 2)
        let after = try color(at: middle, "After-Full-Screen")
        XCTAssertTrue(zip(before, after).allSatisfy { abs($0 - $1) <= 3 }, "It was \(before) and is \(after).")
    }
    
    func testSendIsBesideSaveWithOtherText() {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL"] {
            let app = open("creation-page", switches: ["WITLY_MAKE"], textSize: size)
            let (_, send) = creation(in: app)
            attach(app, "Your-Creation-\(size)")
            let (notFunny, save, change) = (app.buttons["Not funny"].firstMatch, app.buttons["Save"].firstMatch, app.buttons["Change"].firstMatch)
            XCTAssertGreaterThan(send.frame.minY, notFunny.frame.maxY, size)
            XCTAssertEqual(send.frame.minY, save.frame.minY, accuracy: 1, size)
            XCTAssertEqual(send.frame.minY, change.frame.minY, accuracy: 1, size)
            XCTAssertLessThan(send.frame.maxX, save.frame.minX, size)
            XCTAssertLessThan(save.frame.maxX, change.frame.minX, size)
        }
    }
    
    /// With very large text what went wrong with Send is right under it, and the page scrolls only as far as that needs.
    func testAFailedSendIsSaidUnderSendWithVeryLargeText() {
        for (screen, size) in [("creation-page-not-sent", "UICTContentSizeCategoryAccessibilityM"),
                               ("creation-page-not-sent", "UICTContentSizeCategoryAccessibilityXXXL"),
                               // Send is so high here that it has to scroll.
                               ("creation-page-long-name-not-sent", "UICTContentSizeCategoryAccessibilityXXXL")] {
            let name = "\(screen) \(size)"
            let app = open(screen, switches: ["WITLY_MAKE"], textSize: size)
            let (send, note) = (app.buttons["witly-creation-send"].firstMatch, app.staticTexts[didNotWork].firstMatch)
            XCTAssertTrue(send.waitForExistence(timeout: 20), name)
            Thread.sleep(forTimeInterval: 1)
            let before = send.frame
            send.tap()
            XCTAssertTrue(note.waitForExistence(timeout: 10), name)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Not-Sent-\(name)")
            
            XCTAssertEqual(note.frame.minY - send.frame.maxY, 12, accuracy: 1, name)
            XCTAssertLessThanOrEqual(note.frame.maxY, app.frame.maxY + 0.5, name)
            XCTAssertTrue(send.isHittable, name)
            XCTAssertEqual(app.staticTexts.matching(identifier: didNotWork).count, 1, name)
            let scrolled = before.minY - send.frame.minY
            XCTAssertGreaterThanOrEqual(scrolled, -1, name)
            if scrolled > 1 {
                // Only the home indicator can be below it.
                XCTAssertGreaterThan(note.frame.maxY, app.frame.maxY - 60, "Further than it needs: \(name)")
            }
            let good = app.buttons["Good"].firstMatch
            XCTAssertTrue(good.waitForExistence(timeout: 5), name)
            XCTAssertGreaterThan(good.frame.minY, note.frame.maxY, name)
        }
    }
    
    /// With very large text what went wrong with Save and Delete is right under that button too, and the page scrolls to it.
    func testAFailedSaveOrDeleteIsSaidUnderItsButtonWithVeryLargeText() {
        for size in ["UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = open("creation-page-not-sent", switches: ["WITLY_MAKE"], textSize: size)
            let note = app.staticTexts[didNotWork].firstMatch
            let (save, change, delete) = (app.buttons["Save"].firstMatch, app.buttons["Change"].firstMatch, app.buttons["Delete"].firstMatch)
            XCTAssertTrue(save.waitForExistence(timeout: 20), size)
            save.tap()
            XCTAssertTrue(note.waitForExistence(timeout: 10), size)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Not-Saved-\(size)")
            XCTAssertEqual(note.frame.minY - save.frame.maxY, 12, accuracy: 1, size)
            XCTAssertEqual(change.frame.minY - note.frame.maxY, 12, accuracy: 1, size)
            checkIsInSight(note, in: app, size)
            
            // At its end, so that there is no room below Delete before the words come.
            for _ in 0..<4 {
                app.swipeUp()
            }
            fail(delete, in: app)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Not-Deleted-\(size)")
            XCTAssertEqual(app.staticTexts.matching(identifier: didNotWork).count, 1, size)
            XCTAssertGreaterThan(note.frame.minY, delete.frame.maxY, size)
            XCTAssertLessThan(note.frame.minY - delete.frame.maxY, 30, size)
            checkIsInSight(note, in: app, size)
        }
    }
    
    /// It was deleted on another phone: the page says so, and nothing offers to try again. Delete closes it as if it had deleted it.
    func testOneThatIsGoneIsNotTriedAgain() {
        for button in ["Send", "Delete"] {
            let app = open("creation-page-gone", switches: ["WITLY_MAKE"])
            let send = app.buttons["witly-creation-send"].firstMatch
            XCTAssertTrue(send.waitForExistence(timeout: 20), button)
            Thread.sleep(forTimeInterval: 1)
            if button == "Send" {
                send.tap()
                XCTAssertTrue(app.staticTexts[gone].firstMatch.waitForExistence(timeout: 10))
                XCTAssertTrue(app.navigationBars["Your creation"].exists)
                XCTAssertFalse(app.buttons["Try again"].exists)
                XCTAssertFalse(app.buttons["Delete"].exists)
            } else {
                confirmDelete(app.buttons["Delete"].firstMatch, in: app)
                XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
                XCTAssertFalse(app.staticTexts[gone].exists)
            }
            XCTAssertTrue(send.waitForNonExistence(timeout: 5), button)
            attach(app, "Gone-\(button)")
            XCTAssertFalse(app.staticTexts[didNotWork].exists, button)
        }
    }
    
    /// The page Make closes once something is sent, so it must not close here.
    func testThePageMakeStaysForOneThatIsGone() {
        let app = open("make-page-gone", switches: ["WITLY_MAKE"])
        let send = app.buttons["witly-creation-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        send.tap()
        XCTAssertTrue(app.staticTexts[gone].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Gone-Make")
        XCTAssertTrue(app.staticTexts[gone].firstMatch.exists)
        XCTAssertTrue(app.navigationBars["Make"].exists)
        XCTAssertFalse(send.exists)
        XCTAssertFalse(app.buttons["witly-make-another"].exists)
        XCTAssertFalse(app.staticTexts[didNotWork].exists)
        // A swipe over the bar alone is too short to move the sheet.
        let start = app.navigationBars["Make"].coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 480)))
        XCTAssertTrue(app.navigationBars["Make"].waitForNonExistence(timeout: 5))
    }
    
    /// Without its picture it would be a video of something else, so the Make sheet doesn't open.
    func testMakeAVideoWithoutThePicture() {
        for (screen, words) in [("creation-page-not-sent", didNotWork), ("creation-page-offline", noSignal), ("creation-page-gone", gone)] {
            let app = open(screen, switches: ["WITLY_MAKE"])
            let video = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Make a video")).firstMatch
            XCTAssertTrue(video.waitForExistence(timeout: 20), screen)
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            video.tap()
            let note = app.staticTexts[words].firstMatch
            XCTAssertTrue(note.waitForExistence(timeout: 10), screen)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "No-Video-\(screen)")
            XCTAssertFalse(app.buttons["witly-make-order"].exists, screen)
            if words == gone {
                XCTAssertFalse(video.exists, screen)
            } else {
                XCTAssertGreaterThan(note.frame.minY, video.frame.maxY - 1, screen)
                XCTAssertLessThan(note.frame.minY - video.frame.maxY, 20, screen)
                XCTAssertGreaterThan(app.buttons["Delete"].firstMatch.frame.minY, note.frame.maxY, screen)
                checkIsInSight(note, in: app, screen)
            }
        }
    }
    
    /// In the same places as everything else that can go wrong.
    func testWithoutAConnectionItSaysSo() {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = open("creation-page-offline", switches: ["WITLY_MAKE"], textSize: size)
            let note = app.staticTexts[noSignal].firstMatch
            let (save, change, delete) = (app.buttons["Save"].firstMatch, app.buttons["Change"].firstMatch, app.buttons["Delete"].firstMatch)
            XCTAssertTrue(save.waitForExistence(timeout: 20), size)
            Thread.sleep(forTimeInterval: 1)
            save.tap()
            XCTAssertTrue(note.waitForExistence(timeout: 10), size)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "No-Signal-Save-\(size)")
            let above = size == "UICTContentSizeCategoryL" ? change : save
            XCTAssertEqual(note.frame.minY - above.frame.maxY, 12, accuracy: 1, size)
            checkIsInSight(note, in: app, size)
            
            for _ in 0..<(size == "UICTContentSizeCategoryL" ? 1 : 4) {
                app.swipeUp()
            }
            fail(delete, in: app, says: noSignal)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "No-Signal-Delete-\(size)")
            checkIsInSight(note, in: app, size)
            XCTAssertEqual(app.staticTexts.matching(identifier: noSignal).count, 1, size)
            XCTAssertFalse(app.staticTexts[didNotWork].exists, size)
        }
    }
    
    /// At the other sizes it is below the three buttons, whichever failed.
    func testOtherwiseAFailedSendIsSaidBelowTheButtons() {
        checkIsSaidBelowTheButtons("Send")
    }
    
    func testOtherwiseAFailedSaveIsSaidBelowTheButtons() {
        checkIsSaidBelowTheButtons("Save")
    }
    
    func testOtherwiseAFailedDeleteIsSaidBelowTheButtons() {
        checkIsSaidBelowTheButtons("Delete")
    }
    
    // MARK: - The pill
    
    /// As fast as in the app, for a film. A tap on it works at once.
    func testAfterMakeItCanBeOpened() {
        let app = open("stickers", switches: ["WITLY_MAKE"])
        openMakeFromASticker(app).tap()
        let pill = pill(app, says: "Making your meme")
        XCTAssertEqual(app.buttons.matching(identifier: "witly-making-open").count, 1)
        pill.tap()
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 10))
    }
    
    func testEachOfTwoOpensItsOwn() {
        let app = open("creationsReady")
        let pill = pill(app, says: "1 ready · 1 making")
        let pictures = app.buttons.matching(identifier: "witly-making-picture")
        XCTAssertEqual(pictures.allElementsBoundByIndex.map(\.label), ["Meme ready, open in Make", "Making your video, open in Make"])
        for picture in pictures.allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(picture.frame.width, 44 - 0.5)
            XCTAssertGreaterThanOrEqual(picture.frame.height, 44 - 0.5)
        }
        
        // The words open the one that is being made.
        pill.tap()
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForNonExistence(timeout: 5))
        
        // Once the other one was opened, only this one is left.
        pictures.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["witly-creation-send"].waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(self.pill(app, says: "Making your video").exists)
    }
    
    func testThreeWait() {
        let app = open("making-three-ready")
        let words = app.buttons["3 ready, open Your creations"]
        XCTAssertTrue(words.waitForExistence(timeout: 20))
        let pictures = app.buttons.matching(identifier: "witly-making-picture")
        XCTAssertEqual(pictures.count, 2)
        // Longer than words stay otherwise.
        Thread.sleep(forTimeInterval: 4)
        XCTAssertTrue(words.exists)
        attach(app, "Three-Ready")
        
        words.tap()
        XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Just made"].exists)
        attach(app, "Three-Your-Creations")
        app.navigationBars["Your creations"].buttons.firstMatch.tap()
        XCTAssertTrue(words.waitForExistence(timeout: 5), "Nothing was opened yet.")
        
        // One opens on the page Make. It goes, and the chat is back without the next one.
        let label = pictures.element(boundBy: 0).label
        pictures.element(boundBy: 0).tap()
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Make"].exists)
        XCTAssertEqual("\(app.staticTexts["witly-make-page-title"].firstMatch.label), open in Make", label)
        XCTAssertEqual(app.buttons.matching(identifier: "witly-make-tab").count, 2, "What the pill showed.")
        attach(app, "Three-Page")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(send.exists)
        XCTAssertFalse(words.exists)
        XCTAssertEqual(pictures.count, 2)
        attach(app, "Three-One-Opened")
    }
    
    func testThreeWithOneBeingMade() {
        let app = open("making-three")
        // The small sign says the same.
        let words = app.buttons.matching(identifier: "witly-making-open").matching(NSPredicate(format: "label == %@", "2 ready · 1 making, open Your creations")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 20))
        let pictures = app.buttons.matching(identifier: "witly-making-picture")
        XCTAssertEqual(pictures.count, 2)
        XCTAssertEqual(pictures.element(boundBy: 0).label, "Making your video, open in Make")
        attach(app, "Three-One-Being-Made")
        
        pictures.element(boundBy: 0).tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Make"].exists)
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(stop.waitForNonExistence(timeout: 5))
        XCTAssertTrue(words.waitForExistence(timeout: 5), "It is still being made.")
        XCTAssertFalse(app.buttons["witly-creation-send"].exists)
        
        swipe(words, by: -60)
        XCTAssertTrue(words.waitForNonExistence(timeout: 5))
        XCTAssertEqual(pictures.count, 0)
        small(app, says: "2 ready · 1 making, open Your creations").tap()
        XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
    }
    
    /// Deleted on another phone while its page is open. The page says so until it is closed, and doesn't go to the other one, which stays in the
    /// pill.
    func testThePageSaysThatItsCreationIsGone() {
        let app = open("making-gone")
        pill(app, says: "1 ready · 1 making").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "witly-make-tab").count, 2)
        XCTAssertTrue(stop.waitForNonExistence(timeout: 50))
        XCTAssertTrue(app.staticTexts[gone].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["witly-creation-send"].exists)
        XCTAssertFalse(app.buttons["witly-make-another"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "witly-make-tab").count, 1, "The other one can still be opened.")
        attach(app, "Page-Gone-Open")
        app.navigationBars["Make"].buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Make"].waitForNonExistence(timeout: 5))
        let picture = app.buttons["Meme ready, open in Make"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 5), "Nobody has seen it yet.")
        XCTAssertFalse(app.buttons["witly-creation-send"].exists)
        attach(app, "Page-Gone")
    }
    
    func testTwoAtOnce() {
        _ = pill(open("creationsMaking"), says: "Making 2")
    }
    
    func testReadySaysSoAndThenOnlyItsPictureStays() {
        let app = open("making-finish")
        let pill = pill(app, says: "Picture ready")
        XCTAssertTrue(pill.waitForNonExistence(timeout: 6))
        let picture = app.buttons["witly-making-picture"]
        XCTAssertTrue(picture.exists)
        XCTAssertEqual(picture.label, "Picture ready, open in Make")
        attach(app, "Only-The-Picture")
        picture.tap()
        XCTAssertTrue(app.buttons["witly-creation-send"].waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(picture.waitForNonExistence(timeout: 5), "It was opened.")
    }
    
    /// Nothing is ordered before the user has seen the price and taps Make.
    func testTryAgain() {
        let app = open("creation-not-made", switches: ["WITLY_MAKE"])
        let again = app.buttons["witly-making-try-again"]
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        XCTAssertEqual(again.label, "Nothing was made, try again in Make")
        attach(app, "Nothing-Was-Made")
        again.tap()
        XCTAssertTrue(app.buttons["witly-make-order"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["witly-make-close"].exists)
        attach(app, "Try-Again")
    }
    
    func testChats() {
        let app = open("making-chats", switches: ["WITLY_INBOX"])
        let pill = pill(app, says: "Making your picture")
        pill.tap()
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        // The list doesn't take the swipe.
        swipe(pill, by: -60)
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        _ = small(app, says: "Making your picture, open in Make")
        attach(app, "Chats-After-Swipe")
    }
    
    func testAskWitly() {
        _ = pill(open("making-ask", switches: ["WITLY_BAR", "WITLY_ASK"]), says: "Making your picture")
    }
    
    // MARK: - Helpers
    
    /// What Send, Save and Delete say when they fail.
    private let didNotWork = "That didn’t work. Try again."
    private let noSignal = "No signal. Try again."
    private let gone = "No longer here"
    
    /// Taps Delete and says yes, which the made-up server doesn't do.
    private func fail(_ delete: XCUIElement, in app: XCUIApplication, says words: String? = nil) {
        confirmDelete(delete, in: app)
        XCTAssertTrue(app.staticTexts[words ?? didNotWork].firstMatch.waitForExistence(timeout: 10))
    }
    
    private func confirmDelete(_ delete: XCUIElement, in app: XCUIApplication) {
        delete.tap()
        let question = app.alerts.firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers())
        question.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }
    
    private func checkIsSaidBelowTheButtons(_ button: String) {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL"] {
            let name = "\(button) \(size)"
            let app = open("creation-page-not-sent", switches: ["WITLY_MAKE"], textSize: size)
            let (send, note) = (app.buttons["witly-creation-send"].firstMatch, app.staticTexts[didNotWork].firstMatch)
            XCTAssertTrue(send.waitForExistence(timeout: 20), name)
            Thread.sleep(forTimeInterval: 1)
            let before = send.frame
            switch button {
            case "Send": send.tap()
            case "Save": app.buttons["Save"].firstMatch.tap()
            default: fail(app.buttons["Delete"].firstMatch, in: app)
            }
            XCTAssertTrue(note.waitForExistence(timeout: 10), name)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Went-Wrong-\(name)")
            XCTAssertEqual(note.frame.minY - app.buttons["Change"].firstMatch.frame.maxY, 12, accuracy: 1, name)
            if button == "Send" {
                XCTAssertEqual(send.frame.minY, before.minY, accuracy: 1, "It doesn't scroll.")
            } else {
                checkIsInSight(note, in: app, name)
            }
        }
    }
    
    /// Right after a tap on Send while it rests. Sending takes it away on these screens.
    private func checkOnlyALaterTapSends(_ send: XCUIElement, in app: XCUIApplication, _ name: String) {
        XCTAssertFalse(send.waitForNonExistence(timeout: 3), "The tap has sent it.")
        XCTAssertTrue(send.isEnabled, "It looks as always.")
        attach(app, "Send-Rests-\(name)")
        Thread.sleep(forTimeInterval: 2)
        send.tap()
        // More than twelve seconds after it came up, and less than twelve after the last tap.
        Thread.sleep(forTimeInterval: 7)
        send.tap()
        XCTAssertFalse(send.waitForNonExistence(timeout: 3), "Somebody who keeps tapping has sent it.")
        Thread.sleep(forTimeInterval: 12)
        send.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
    }
    
    private func checkIsInSight(_ note: XCUIElement, in app: XCUIApplication, _ name: String) {
        XCTAssertGreaterThanOrEqual(note.frame.minY, app.navigationBars.firstMatch.frame.maxY - 0.5, name)
        XCTAssertLessThanOrEqual(note.frame.maxY, app.frame.maxY + 0.5, name)
    }
    
    /// The picture on "Your creation", once it has loaded, and Send.
    private func creation(in app: XCUIApplication) -> (picture: XCUIElement, send: XCUIElement) {
        let picture = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Jonah taking the stage")).firstMatch
        let send = app.buttons["witly-creation-send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        XCTAssertTrue(picture.waitForExistence(timeout: 5))
        return (picture, send)
    }
    
    private func pill(_ app: XCUIApplication, says title: String) -> XCUIElement {
        let pill = app.buttons.matching(identifier: "witly-making-open").matching(NSPredicate(format: "label == %@", "\(title), open in Make")).firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 20), title)
        attach(app, "Pill")
        return pill
    }
    
    private func small(_ app: XCUIApplication, says title: String, timeout: TimeInterval = 10) -> XCUIElement {
        let small = app.buttons.matching(identifier: "witly-making-small").matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(small.waitForExistence(timeout: timeout), title)
        attach(app, "Small")
        return small
    }
    
    /// - Returns: the button Make, once its sheet stands.
    private func openMakeFromASticker(_ app: XCUIApplication) -> XCUIElement {
        let sticker = app.buttons["witly-idea-peek"]
        XCTAssertTrue(sticker.waitForExistence(timeout: 20))
        sticker.tap()
        let make = app.buttons["witly-make-order"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        return make
    }
    
    /// The colours from top to bottom, one for each point.
    private func column(of picture: XCUIScreenshot, x: CGFloat, in app: XCUIApplication) throws -> [[UInt8]] {
        let image = try XCTUnwrap(picture.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        let strip = try XCTUnwrap(image.cropping(to: .init(x: (x * scale).rounded(), y: 0, width: 1, height: CGFloat(image.height))))
        var bytes = [UInt8](repeating: 0, count: strip.height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 1, height: strip.height, bitsPerComponent: 8, bytesPerRow: 4,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(strip, in: .init(x: 0, y: 0, width: 1, height: strip.height))
        }
        return (0..<Int(CGFloat(strip.height) / scale)).map { point in
            let start = Int(CGFloat(point) * scale) * 4
            return Array(bytes[start..<start + 3])
        }
    }
    
    /// The question takes no tap at first, and its place none for as long after an answer (`WitlyRestTime.question`). Nor does the Make sheet
    /// once it opens (`makeSheet`).
    private func waitForRest() {
        Thread.sleep(forTimeInterval: 0.8)
    }
    
    /// The card. It is modal, so for a test it is an alert.
    private func question(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-stop-question"].firstMatch
    }
    
    /// Taps "Stop" on its page.
    /// - Returns: what the page says then.
    private func notice(_ app: XCUIApplication, title: String) -> XCUIElement {
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        waitForRest()
        question.buttons["Stop"].tap()
        let notice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        // Until it stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Not-Stopped")
        return notice
    }
    
    /// The one in the message field.
    private func mascot(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Dub, show reply ideas"].firstMatch
    }
    
    private func swipe(_ element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)))
    }
    
    private func open(_ screen: String, switches: [String] = [], settings: [String: String] = [:],
                      textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
            .merging((["WITLY_CREATIONS", "WITLY_IDEA_CARD", "WITLY_LOOK"] + switches).map { ($0, "1") }) { $1 }
            .merging(settings) { $1 }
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

// MARK: - What it leaves free

extension WitlyMakingUITests {
    /// The pill would cover the name there, so You has the small sign from the start, left of Find a setting. It opens the same.
    func testYou() {
        let app = open("making-you", switches: ["WITLY_BAR", "WITLY_BOARD"])
        let small = small(app, says: "Making your picture, open in Make", timeout: 20)
        XCTAssertEqual(app.buttons.matching(identifier: "witly-making-small").count, 1)
        XCTAssertFalse(app.buttons["witly-making-open"].exists)
        let find = app.buttons["witly-board-find"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: 10))
        waitForRest()
        XCTAssertLessThanOrEqual(small.frame.maxX, find.frame.minX + 0.5)
        XCTAssertEqual(small.frame.midY, find.frame.midY, accuracy: 2)
        XCTAssertTrue(find.isHittable)
        small.tap()
        XCTAssertTrue(app.buttons["witly-creation-stop"].waitForExistence(timeout: 10))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(small.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["witly-making-open"].exists)
    }
    
    func testItLeavesThePinnedMessageFree() {
        let app = open("making-pinned")
        let pill = pill(app, says: "Making your picture")
        let all = app.buttons["View All"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        waitForRest()
        attach(app, "Pinned")
        XCTAssertGreaterThanOrEqual(pill.frame.minY, all.frame.maxY - 0.5)
        XCTAssertTrue(all.isHittable)
        XCTAssertTrue(pill.isHittable)
    }
}

/// How the pill comes up after a slow answer.
extension WitlyMakingUITests {
    /// The server takes five seconds, and the sheet stays as long. All of the movement is still to be seen then: the pill waits in the full accent
    /// above the row of buttons over the message field, and rises from there. Slowly, for the pictures.
    func testAfterASlowAnswerItRisesFromAboveTheMessageField() throws {
        let app = open("stickers-slow", switches: ["WITLY_MAKE"], settings: ["WITLY_TRAVEL": "10", "WITLY_DARK": "0"])
        openMakeFromASticker(app).tap()
        let standing = try checkItRises(in: app, "Start-In-A-Chat")
        let suggestions = app.buttons["witly-dub-suggestions"].firstMatch
        XCTAssertTrue(suggestions.exists)
        // 12 between them, and half of its height while it waits.
        XCTAssertEqual(standing, suggestions.frame.minY - 12 - 44 * 1.15 / 2, accuracy: 6)
    }
    
    /// That page is a sheet itself, and has its own message field and its own pill.
    func testInAskWitlyOverAChatItRisesToo() throws {
        let app = open("ask-chat-slow", switches: ["WITLY_MAKE", "WITLY_BAR", "WITLY_ASK"], settings: ["WITLY_TRAVEL": "10", "WITLY_DARK": "0"])
        let plus = app.buttons["Make and photos"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 20))
        // The sheet has to stand.
        Thread.sleep(forTimeInterval: 1)
        plus.tap()
        let something = app.buttons["Make something"].firstMatch
        XCTAssertTrue(something.waitForExistence(timeout: 10))
        something.tap()
        // One of the two ideas that are the same for everybody. It fills in all that Make needs.
        let idea = app.buttons["Not today"].firstMatch
        XCTAssertTrue(idea.waitForExistence(timeout: 10))
        waitForRest()
        idea.tap()
        app.buttons["witly-make-order"].firstMatch.tap()
        let standing = try checkItRises(in: app, "Start-In-Ask-Witly")
        XCTAssertLessThan(standing, plus.frame.minY - 12, "It starts above the field: \(plus.frame)")
        XCTAssertGreaterThan(standing, plus.frame.minY - 80, "It starts right above the field: \(plus.frame)")
    }
    
    // MARK: - Helpers
    
    /// Right after the tap on Make. It keeps a picture of the start, and some of the way.
    /// - Returns: the height at which it waits.
    private func checkItRises(in app: XCUIApplication, _ name: String) throws -> CGFloat {
        // Nothing is looked up meanwhile, as a test would first wait until all stands still.
        var pictures: [(time: Date, screen: XCUIScreenshot)] = []
        let end = Date.now + 18
        while Date.now < end {
            pictures.append((.now, XCUIScreen.main.screenshot()))
            Thread.sleep(forTimeInterval: 0.2)
        }
        _ = pill(app, says: "Making your meme")
        // The page under a sheet has one too.
        let pills = app.buttons.matching(identifier: "witly-making-open").allElementsBoundByIndex
        let place = try XCTUnwrap(pills.first(where: \.isHittable)).frame
        
        var heights: [CGFloat] = []
        var times: [Date] = []
        var screens: [XCUIScreenshot] = []
        for picture in pictures {
            let found = try fullPills(in: picture.screen, between: place.minX, and: place.maxX, of: app)
            if found.count > 1 {
                attach(picture.screen, "\(name)-Two-Places")
            }
            XCTAssertLessThanOrEqual(found.count, 1, "It is in two places: \(found)")
            guard let height = found.first else { continue }
            if let last = heights.last, last - height > 60 {
                attach(picture.screen, "\(name)-On-Its-Way-\(Int(height))")
            }
            heights.append(height)
            times.append(picture.time)
            screens.append(picture.screen)
        }
        // It waits for 1.4 seconds at this pace. Without the wait it stays at one height for less than half a second there.
        let start = try XCTUnwrap(heights.indices.first { index in
            let stay = heights[index...].prefix { abs($0 - heights[index]) <= 2 }
            return times[stay.endIndex - 1].timeIntervalSince(times[index]) >= 0.7
        }, "It stands nowhere: \(heights)")
        let standing = heights[start]
        attach(screens[start], name)
        XCTAssertGreaterThan(standing, app.frame.height * 0.6, "It waits far below: \(heights)")
        // While it still fades in, only a part of it may have the full colour.
        XCTAssertTrue(heights[..<start].allSatisfy { abs($0 - standing) < 25 }, "It appears where it waits: \(heights)")
        XCTAssertGreaterThan(heights.count { $0 < standing - 20 && $0 > place.midY + 20 }, 2, "It can be seen on its way: \(heights)")
        let way = heights[start...]
        XCTAssertTrue(zip(way, way.dropFirst()).allSatisfy { $0 >= $1 - 5 }, "It only goes up: \(heights)")
        XCTAssertEqual(heights.last ?? 0, place.midY, accuracy: 5)
        return standing
    }
    
    private func attach(_ screen: XCUIScreenshot, _ name: String) {
        let attachment = XCTAttachment(screenshot: screen)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    /// The middle of each stretch from top to bottom that is mostly in the full accent, and as high as a pill at least is. In the middle of the
    /// larger pill the mascot and the words together can take most of a few rows, which still belong to it. What is higher than one pill is two.
    private func fullPills(in picture: XCUIScreenshot, between left: CGFloat, and right: CGFloat, of app: XCUIApplication) throws -> [CGFloat] {
        let coral = [0xFF, 0x6B, 0x4A]
        let image = try XCTUnwrap(picture.image.cgImage)
        let scale = CGFloat(image.width) / app.frame.width
        let strip = try XCTUnwrap(image.cropping(to: .init(x: (left * scale).rounded(), y: 0, width: ((right - left) * scale).rounded(), height: CGFloat(image.height))))
        let (width, height) = (strip.width, strip.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(strip, in: .init(x: 0, y: 0, width: width, height: height))
        }
        var found: [CGFloat] = []
        var rows: [Int] = []
        func endStretch() {
            if let first = rows.first, let last = rows.last, rows.count >= 24 {
                let middle = CGFloat(first + last + 1) / 2
                found += last - first + 1 > 60 ? [middle, middle] : [middle]
            }
            rows = []
        }
        for y in 0..<Int(CGFloat(height) / scale) {
            let row = Int(CGFloat(y) * scale)
            let columns = Array(stride(from: 0, to: width, by: 4))
            let matches = columns.count { column in
                let start = (row * width + column) * 4
                return (0..<3).allSatisfy { abs(Int(bytes[start + $0]) - coral[$0]) <= 14 }
            }
            guard matches * 5 > columns.count * 2 else { continue }
            if let last = rows.last, y - last > 5 {
                endStretch()
            }
            rows.append(y)
        }
        endStretch()
        return found
    }
}

/// What goes on while something loads or is sent.
extension WitlyMakingUITests {
    /// The photo of the first takes 20 seconds. Only its own tab waits for that, and its sheet never comes up over the other one. The tabs are on all
    /// the while, so nothing here goes by the time of a finger.
    func testAnotherTabCanBeUsedWhileTryAgainLoads() {
        executionTimeAllowance = 300
        for comesBack in [true, false] {
            let app = open("make-page-not-made-slow-photo", switches: ["WITLY_MAKE"])
            let again = app.buttons["witly-make-page-try-again"]
            XCTAssertTrue(again.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            let (failed, ready) = (app.buttons.matching(NSPredicate(format: "identifier == 'witly-make-tab' AND label BEGINSWITH 'Picture'")).firstMatch,
                                   app.buttons["Meme, Ready"])
            again.tap()
            let isBusy = XCTNSPredicateExpectation(predicate: .init(format: "isEnabled == NO"), object: again)
            XCTAssertEqual(XCTWaiter.wait(for: [isBusy], timeout: 5), .completed, "It looks busy after half a second.")
            XCTAssertTrue(ready.isEnabled, "The tabs stay on.")
            attach(app, "Try-Again-Busy")
            ready.tap()
            let send = app.buttons["witly-creation-send"].firstMatch
            XCTAssertTrue(send.waitForExistence(timeout: 5), "The other tab opens.")
            attach(app, "Try-Again-Other-Tab")
            XCTAssertTrue(send.isEnabled, "It has nothing to wait for.")
            XCTAssertTrue(failed.isEnabled)
            let order = app.buttons["witly-make-order"].firstMatch
            
            if comesBack {
                failed.tap()
                XCTAssertTrue(again.waitForExistence(timeout: 5))
                XCTAssertFalse(again.isEnabled, "It still loads.")
                attach(app, "Try-Again-Back")
                XCTAssertTrue(order.waitForExistence(timeout: 30), "The sheet comes up over its own tab.")
            } else {
                XCTAssertFalse(order.waitForExistence(timeout: 23), "The sheet came up over the other tab.")
                XCTAssertTrue(send.isEnabled)
                failed.tap()
                XCTAssertTrue(again.waitForExistence(timeout: 5))
                XCTAssertTrue(again.isEnabled, "It can be tapped again.")
                XCTAssertFalse(order.exists)
            }
        }
    }
    
    /// Its chat takes six seconds to open here. After half a second the page looks busy. Before that only its taps are off.
    func testNothingCanBeTappedWhileItSends() {
        executionTimeAllowance = 300
        for screen in ["make-page", "creation-page-sheet"] {
            let app = open(screen, switches: ["WITLY_MAKE"], settings: ["WITLY_SEND": "slow"])
            let send = app.buttons["witly-creation-send"].firstMatch
            XCTAssertTrue(send.waitForExistence(timeout: 20), screen)
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Sends-Before-\(screen)")
            let other = (screen == "make-page" ? app.buttons["witly-make-another"] : app.buttons["Change"].firstMatch)
                .coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            send.tap()
            other.tap()
            let isOff = XCTNSPredicateExpectation(predicate: .init(format: "isEnabled == NO"), object: send)
            XCTAssertEqual(XCTWaiter.wait(for: [isOff], timeout: 4), .completed, screen)
            Thread.sleep(forTimeInterval: 0.7)
            attach(app, "Sends-\(screen)")
            XCTAssertFalse(app.buttons["Good"].firstMatch.isEnabled, screen)
            other.tap()
            XCTAssertFalse(app.buttons["witly-make-order"].waitForExistence(timeout: 0.5), "Nothing else can be made meanwhile: \(screen)")
            XCTAssertTrue(send.waitForNonExistence(timeout: 15), "It closes once its chat opens: \(screen)")
        }
    }
}
