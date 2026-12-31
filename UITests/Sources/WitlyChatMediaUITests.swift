//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "Photos and files" of a chat on made-up data: a tap opens an item, and a hold only its details. `WitlySlowScrollUITests` scrolls
/// the page slowly. Run it on an iPhone.
@MainActor
final class WitlyChatMediaUITests: XCTestCase {
    func testHoldingAPhoto() {
        checkHold("chatMedia", on: "Image", for: 1)
    }
    
    /// However long, it doesn't open when the finger lifts.
    func testHoldingAPhotoForLong() {
        checkHold("chatMedia", on: "Image", for: 2.5)
    }
    
    func testHoldingAFile() {
        checkHold("chatFiles", on: "Friday set list.pdf", for: 1)
    }
    
    func testHoldingAFileForLong() {
        checkHold("chatFiles", on: "Friday set list.pdf", for: 2.5)
    }
    
    func testTapping() {
        for (screen, title) in [("chatMedia", "Image"), ("chatFiles", "Friday set list.pdf")] {
            let app = open(screen)
            let item = findItem(title, in: app)
            item.tap()
            XCTAssertTrue(becomesTrue { !(item.exists && item.isHittable) }, "\(title) did nothing")
            attach(app, "\(screen)-Tap")
            XCTAssertFalse(detailsBar(in: app).exists)
        }
    }
    
    // MARK: - Helpers
    
    private func checkHold(_ screen: String, on title: String, for duration: TimeInterval) {
        let app = open(screen)
        let item = findItem(title, in: app)
        item.press(forDuration: duration)
        let details = detailsBar(in: app)
        XCTAssertTrue(details.waitForExistence(timeout: 5), "Holding \(title) for \(duration) seconds didn't open its details")
        // It would open by now if the lifted finger had counted as a tap.
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "\(screen)-Hold-\(duration)")
        XCTAssertTrue(details.exists)
        
        details.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(details.waitForNonExistence(timeout: 5))
        XCTAssertTrue(becomesTrue { item.isHittable }, "The page has to be there again, and not \(title) in full")
        
        // The next finger counts again.
        item.tap()
        XCTAssertTrue(becomesTrue { !(item.exists && item.isHittable) }, "\(title) did nothing after it was held")
        XCTAssertFalse(details.exists)
    }
    
    private func detailsBar(in app: XCUIApplication) -> XCUIElement {
        app.navigationBars["File info"]
    }
    
    /// VoiceOver reads the size of a file after its name.
    private func findItem(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let item = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, title + ", ")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 20))
        XCTAssertTrue(becomesTrue { item.isHittable })
        // Until the page stands.
        Thread.sleep(forTimeInterval: 1)
        return item
    }
    
    private func open(_ screen: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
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
