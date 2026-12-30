//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The x of a message that is edited, in the message field. Its sign is small, and it can be tapped on 44 by 44.
@MainActor
final class WitlyFieldUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testTheXOfAnEditCanBeTappedAllOver() {
        checkClose(orientation: .portrait, name: "Upright")
    }
    
    func testTheXOfAnEditCanBeTappedAllOverOnItsSide() {
        checkClose(orientation: .landscapeLeft, name: "Side")
    }
    
    // MARK: - Helpers
    
    /// Taps close to each corner of the area, each time in a new start of the app.
    private func checkClose(orientation: UIDeviceOrientation, name: String) {
        for corner in [CGPoint(x: 2, y: 2), CGPoint(x: 42, y: 2), CGPoint(x: 2, y: 42), CGPoint(x: 42, y: 42)] {
            let app = XCUIApplication()
            app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chat-idea",
                                     "WITLY_IDEA": "edit", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
            app.launch()
            XCUIDevice.shared.orientation = orientation
            
            let title = app.staticTexts["Editing"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            let isTurned = expectation(for: NSPredicate { _, _ in (app.frame.width > app.frame.height) == orientation.isLandscape }, evaluatedWith: nil)
            wait(for: [isTurned], timeout: 10)
            
            // The area ends at the trailing side of the sign and starts at the top of the field, 19.5 above the middle of the title.
            // That of the button may be the middle of the area, which is lower.
            let sign = app.buttons["Close"].firstMatch.frame
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: sign.maxX - corner.x, dy: title.frame.midY - 19.5 + corner.y))
                .tap()
            let isClosed = title.waitForNonExistence(timeout: 5)
            attach(app, "\(name)-\(Int(corner.x))-\(Int(corner.y))")
            XCTAssertTrue(isClosed, "\(corner.x) from the side and \(corner.y) from the top")
        }
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
