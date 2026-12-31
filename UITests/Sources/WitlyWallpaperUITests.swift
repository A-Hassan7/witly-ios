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
                    let screenshot = app.screenshot()
                    attach(screenshot, "Wallpaper-\(place)")
                    
                    let image = try XCTUnwrap(Picture(screenshot.image))
                    let top = image.mostCommon(x: 4, y: 0.02...0.06)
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

/// The pixels of a screenshot, one for each point.
private struct Picture {
    let width: Int
    let height: Int
    private let pixels: [UInt32]
    
    init?(_ image: UIImage) {
        let width = Int(image.size.width)
        let height = Int(image.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // It may be stored as the phone is held.
        let upright = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
        guard let cgImage = upright.cgImage else { return nil }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cgImage, in: .init(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }
        self.width = width
        self.height = height
        self.pixels = pixels
    }
    
    /// In a column, as a drawing can be at one of its places.
    /// - Parameter range: parts of the height.
    func mostCommon(x: Int, y range: ClosedRange<Double>) -> UInt32? {
        let rows = Int(range.lowerBound * Double(height))...Int(range.upperBound * Double(height))
        return Dictionary(grouping: rows.map { pixels[$0 * width + x] }) { $0 }.max { $0.value.count < $1.value.count }?.key
    }
}
