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
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Making-Page")
        let button = stop.frame
        
        stop.tap()
        let question = app.otherElements["witly-stop-question"]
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
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists)
        
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Stop"].tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5), "The pill goes too.")
    }
    
    /// On a hardware keyboard, and with a finger beside the card. A question for each, as the first one after the simulator's start ignores
    /// every key. Escape can't be sent to the simulator.
    func testNothingButStopStopsIt() {
        let app = open("creation-making")
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let question = app.otherElements["witly-stop-question"]
        
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: .init(dx: 0.03, dy: 0.5)).tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        
        let keys: [(key: String, flags: XCUIElement.KeyModifierFlags)] = [("\n", []), (".", .command)]
        for (key, flags) in keys {
            stop.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            app.typeKey(key, modifierFlags: flags)
            if !question.waitForNonExistence(timeout: 2) {
                question.buttons["Keep going"].tap()
                XCTAssertTrue(question.waitForNonExistence(timeout: 5))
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
            let app = open("creation-page-stopping", settings: ["WITLY_DARK": isDark])
            XCTAssertTrue(app.otherElements["witly-stop-question"].waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Stop-Question-\(appearance)")
        }
    }
    
    /// It was done by then. The page closes, and the pill says that it is ready.
    func testStoppingTooLate() {
        let app = open("making-stopped-late")
        checkNotStopped(app, title: "Already made")
        XCTAssertTrue(app.buttons["witly-making-picture"].waitForExistence(timeout: 10))
        attach(app, "Already-Made")
        swipe(app.buttons["witly-making-picture"], by: -60)
        XCTAssertTrue(app.otherElements["witly-not-stopped"].waitForNonExistence(timeout: 5), "It goes with the pill.")
    }
    
    func testStoppingWithoutAnAnswer() {
        let app = open("making-not-stopped")
        checkNotStopped(app, title: "Couldn’t stop it")
        XCTAssertTrue(app.buttons["witly-making-open"].exists)
        XCTAssertEqual(mascot(app).value as? String, "Thinking")
        // The words lead to where it will be.
        app.otherElements["witly-not-stopped"].buttons.firstMatch.tap()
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
    
    /// There is nothing left to stop then, and the page below is the finished one.
    func testTheQuestionGoesOnceItIsReady() {
        let app = open("creation-finishes")
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        let question = app.otherElements["witly-stop-question"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        attach(app, "Question-Before")
        
        XCTAssertTrue(question.waitForNonExistence(timeout: 60))
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(stop.exists)
        attach(app, "Question-After")
        // Nothing lies over the page any more, so it can be closed.
        app.navigationBars["Your creation"].buttons.firstMatch.tap()
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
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
        
        // One goes, and the chat is back without the next one.
        pictures.element(boundBy: 0).tap()
        let send = app.buttons["witly-creation-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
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
        let words = app.buttons["2 ready · 1 making, open Your creations"]
        XCTAssertTrue(words.waitForExistence(timeout: 20))
        let pictures = app.buttons.matching(identifier: "witly-making-picture")
        XCTAssertEqual(pictures.count, 2)
        XCTAssertEqual(pictures.element(boundBy: 0).label, "Making your video, open in Make")
        attach(app, "Three-One-Being-Made")
        swipe(words, by: -60)
        XCTAssertTrue(words.waitForNonExistence(timeout: 5))
        XCTAssertEqual(pictures.count, 0)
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
    
    /// Taps "Stop" on its page, which closes. Why it wasn't stopped stands 6 below the pill then.
    private func checkNotStopped(_ app: XCUIApplication, title: String) {
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        let question = app.otherElements["witly-stop-question"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Stop"].tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        let notice = app.otherElements["witly-not-stopped"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertTrue(notice.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch.exists)
        // Until both stand.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Not-Stopped")
        XCTAssertEqual(notice.frame.minY - app.otherElements["witly-making"].frame.maxY, 6, accuracy: 1)
        XCTAssertFalse(app.buttons["witly-creation-card-open"].exists)
    }
    
    /// The one in the message field.
    private func mascot(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Reply ideas"].firstMatch
    }
    
    private func swipe(_ element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)))
    }
    
    private func open(_ screen: String, switches: [String] = [], settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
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
