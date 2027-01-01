//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The chat's wallpaper goes to both sides of an iPhone on its side, also behind the camera.
@MainActor
final class WitlyWallpaperUITests: XCTestCase {
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    func testTheWallpaperGoesToBothSides() throws {
        // Twelve starts take longer than the two minutes of the test plan.
        executionTimeAllowance = 600
        for (dark, look) in [("0", "Light"), ("1", "Dark")] {
            for (screen, name) in [("chat-moods", "Idea"), ("chat-look", "Chat"), ("chatPins", "Pins")] {
                for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight] {
                    let place = "\(name)-\(look)-\(orientation == .landscapeLeft ? "Left" : "Right")"
                    let app = launch(screen, dark: dark)
                    XCUIDevice.shared.orientation = orientation
                    let isTurned = expectation(for: NSPredicate { _, _ in app.frame.width > app.frame.height }, evaluatedWith: nil)
                    wait(for: [isTurned], timeout: 10)
                    // While the phone turns, and the ideas come.
                    Thread.sleep(forTimeInterval: 3)
                    // Of the whole screen, as a picture of the app is cut while the phone is on its side.
                    let screenshot = XCUIScreen.main.screenshot()
                    attach(screenshot, "Wallpaper-\(place)")
                    
                    let image = try XCTUnwrap(WitlyScreenPicture(screenshot.image, orientation: orientation))
                    XCTAssertGreaterThan(image.width, image.height, place)
                    // Before the button for back.
                    let top = image.mostCommon(x: 20, y: 0.02...0.06)
                    let left = image.mostCommon(x: 4, y: 0.4...0.5)
                    let right = image.mostCommon(x: image.width - 5, y: 0.4...0.5)
                    XCTAssertEqual(left, right, place)
                    XCTAssertNotEqual(left, top, "\(place): the page is behind the bar, and the wallpaper below it")
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func launch(_ screen: String, dark: String) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_DARK": dark]
        app.launch()
        return app
    }
    
    private func attach(_ screenshot: XCUIScreenshot, _ name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
