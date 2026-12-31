//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The pill about what is being made, on made-up data: hiding it, its page, stopping it, several at once, and where it stands.
@MainActor
final class WitlyMakingUITests: XCTestCase {
    func testASwipeUpOnlyHidesIt() {
        let app = open("creation-making")
        let pill = pill(app, says: "Making your picture")
        // Down does nothing.
        swipe(pill, by: 60)
        XCTAssertTrue(pill.exists)
        swipe(pill, by: -60)
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.buttons["witly-creation-stop"].exists, "The swipe isn't a tap.")
    }
    
    /// It stands where the other one stood, and not where the finger left that.
    func testWhatWaitsBehindOneThatWasNotMadeTakesItsPlace() {
        let app = open("making-behind-not-made")
        let failed = app.buttons["witly-making-try-again"]
        XCTAssertTrue(failed.waitForExistence(timeout: 20))
        let place = failed.frame.minY
        swipe(failed, by: -60)
        XCTAssertTrue(failed.waitForNonExistence(timeout: 5))
        let pill = pill(app, says: "Making your picture")
        // Until it stands.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(pill.frame.minY, place, accuracy: 1)
        XCTAssertTrue(pill.isHittable)
        pill.tap()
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
        attach(app, "Making-Page")
        
        stop.tap()
        let question = question(in: app)
        XCTAssertTrue(app.staticTexts["Stop making this picture?"].exists)
        XCTAssertTrue(app.staticTexts["This attempt still counts towards the daily limit."].exists)
        attach(app, "Stop-Question")
        app.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists)
        
        // Beside it is the same as "Keep going".
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.3)).tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists)
        
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.buttons["Stop"].tap()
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
    
    /// On a hardware keyboard. The first key after the simulator's start does nothing, so it gets a second try.
    func testReturnGoesOnMakingIt() {
        let app = open("make-page-making")
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        stop.tap()
        let question = question(in: app)
        app.typeKey("\n", modifierFlags: [])
        if !question.waitForNonExistence(timeout: 2) {
            app.typeKey("\n", modifierFlags: [])
        }
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists, "It wasn't stopped.")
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
        let title = app.staticTexts["Making your picture"].firstMatch.frame.minY
        let below = another.frame.minY
        stop.tap()
        let question = question(in: app)
        attach(app, "Question-Before")
        
        XCTAssertTrue(question.waitForNonExistence(timeout: 60))
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(stop.exists)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Question-After")
        XCTAssertEqual(app.staticTexts["Picture ready"].firstMatch.frame.minY, title, accuracy: 1)
        XCTAssertEqual(another.frame.minY, below, accuracy: 1)
        // Nothing lies over the page any more, so it can be closed.
        app.navigationBars["Make"].buttons["Close"].firstMatch.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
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
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["witly-make-order"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(another.isHittable)
    }
    
    /// Both stand where "Stop making" was, and lead to Your creations.
    func testWhatCouldNotBeStopped() {
        for (screen, title) in [("make-page-not-stopped", "Couldn’t stop it"), ("make-page-already-made", "Already made")] {
            let app = open(screen)
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 20), title)
            XCTAssertFalse(app.buttons["witly-creation-stop"].exists)
            attach(app, screen)
            card.tap()
            XCTAssertTrue(app.navigationBars["Your creations"].waitForExistence(timeout: 10))
            app.navigationBars["Your creations"].buttons["Close"].firstMatch.tap()
            XCTAssertTrue(card.waitForExistence(timeout: 5))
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
    
    // MARK: - The pill
    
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
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 10))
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
        attach(app, "Chats-After-Swipe")
    }
    
    func testYou() {
        _ = pill(open("making-you", switches: ["WITLY_BAR", "WITLY_BOARD"]), says: "Making your picture")
    }
    
    func testAskWitly() {
        _ = pill(open("making-ask", switches: ["WITLY_BAR", "WITLY_ASK"]), says: "Making your picture")
    }
    
    // MARK: - Helpers
    
    private func pill(_ app: XCUIApplication, says title: String) -> XCUIElement {
        let pill = app.buttons.matching(identifier: "witly-making-open").matching(NSPredicate(format: "label == %@", "\(title), open in Make")).firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 20), title)
        attach(app, "Pill")
        return pill
    }
    
    private func question(in app: XCUIApplication) -> XCUIElement {
        let question = app.descendants(matching: .any)["witly-stop-question"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        return question
    }
    
    private func swipe(_ element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)))
    }
    
    private func open(_ screen: String, switches: [String] = [], textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
            .merging((["WITLY_CREATIONS", "WITLY_IDEA_CARD", "WITLY_LOOK"] + switches).map { ($0, "1") }) { $1 }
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
