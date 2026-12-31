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
        attach(app, "Making-Page")
        
        stop.tap()
        let question = app.alerts["Stop making this picture?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.staticTexts["This attempt still counts towards the daily limit."].exists)
        attach(app, "Stop-Question")
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.exists)
        
        stop.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Stop"].tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10))
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5), "The pill goes too.")
    }
    
    /// There is nothing left to stop then, and the page below is the finished one.
    func testTheQuestionGoesOnceItIsReady() {
        let app = open("creation-finishes")
        pill(app, says: "Making your picture").tap()
        let stop = app.buttons["witly-creation-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        let question = app.alerts["Stop making this picture?"]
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
    
    private func swipe(_ element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)))
    }
    
    private func open(_ screen: String, switches: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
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
