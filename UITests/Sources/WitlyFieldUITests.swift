//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The x of a message that is edited or answered, in the message field. Its sign is small, and it can be tapped on 44 by 44.
@MainActor
final class WitlyFieldUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testTheXOfAnEditCanBeTappedAllOver() {
        checkClose("edit", orientation: .portrait)
    }
    
    func testTheXOfAnEditCanBeTappedAllOverOnItsSide() {
        checkClose("edit", orientation: .landscapeLeft)
    }
    
    func testTheXOfAReplyCanBeTappedAllOver() {
        checkClose("reply", orientation: .portrait)
    }
    
    func testTheXOfAReplyCanBeTappedAllOverOnItsSide() {
        checkClose("reply", orientation: .landscapeLeft)
    }
    
    // MARK: - Helpers
    
    /// Taps close to each corner of the area, each time in a new start of the app.
    private func checkClose(_ shown: String, orientation: UIDeviceOrientation) {
        for corner in [CGPoint(x: 2, y: 2), CGPoint(x: 42, y: 2), CGPoint(x: 2, y: 42), CGPoint(x: 42, y: 42)] {
            let app = XCUIApplication()
            app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-idea",
                                     "WITLY_IDEA": shown, "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
            app.launch()
            XCUIDevice.shared.orientation = orientation
            
            let close = app.buttons["Close"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 20))
            let isTurned = expectation(for: NSPredicate { _, _ in (app.frame.width > app.frame.height) == orientation.isLandscape }, evaluatedWith: nil)
            wait(for: [isTurned], timeout: 10)
            
            // The area ends at the trailing side of the button and starts at its top. That of an edit is 39 high and has the title in
            // its middle. The frame that iOS gives for the button may be the area, or only the sign.
            let title = app.staticTexts["Editing"].firstMatch
            let top = title.exists ? title.frame.midY - 19.5 : close.frame.minY
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: close.frame.maxX - corner.x, dy: top + corner.y))
                .tap()
            let isClosed = close.waitForNonExistence(timeout: 5)
            attach("\(shown)-\(orientation.isLandscape ? "side" : "upright")-\(Int(corner.x))-\(Int(corner.y))")
            XCTAssertTrue(isClosed, "\(corner.x) from the side and \(corner.y) from the top")
        }
    }
    
    /// Of the whole screen, as a picture of the app is cut while the phone is on its side.
    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
