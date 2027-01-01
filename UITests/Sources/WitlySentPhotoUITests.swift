//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What was just sent doesn't stay blurred in the chat, on made-up data. The picture is striped, and blurred it has none of its colours.
@MainActor
final class WitlySentPhotoUITests: XCTestCase {
    private struct RGB {
        let red: Int
        let green: Int
        let blue: Int
    }
    
    private let redAndBlue = [RGB(red: 255, green: 0, blue: 0), RGB(red: 0, green: 0, blue: 255)]
    private let greenAndMagenta = [RGB(red: 0, green: 255, blue: 0), RGB(red: 255, green: 0, blue: 255)]
    
    func testPhoto() throws {
        try checkIsSharp("photo", colors: redAndBlue)
    }
    
    func testPhotoInTodaysLook() throws {
        try checkIsSharp("photo", colors: redAndBlue, hasNewLook: false)
    }
    
    func testVideo() throws {
        try checkIsSharp("video", colors: redAndBlue)
    }
    
    func testGIF() throws {
        try checkIsSharp("gif", colors: redAndBlue)
    }
    
    /// Each of the two has its own colours.
    func testPhotosSentTogether() throws {
        try checkIsSharp("photos", colors: redAndBlue + greenAndMagenta)
    }
    
    // MARK: - Helpers
    
    private func checkIsSharp(_ kind: String, colors: [RGB], hasNewLook: Bool = true) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "sentPhoto", "WITLY_SENT": kind,
                                 "WITLY_LOOK": hasNewLook ? "1" : "0", "WITLY_IDEA_CARD": hasNewLook ? "1" : "0"]
        app.launch()
        
        // The message is sent about two seconds after the chat has opened.
        let end = Date.now.addingTimeInterval(30)
        var counts = [Int]()
        repeat {
            RunLoop.current.run(until: .now.addingTimeInterval(0.5))
            counts = try points(of: colors, in: app.screenshot().image)
        } while counts.min() ?? 0 < 1000 && Date.now < end
        
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Sent-\(kind)-\(hasNewLook ? "new" : "today")"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertGreaterThanOrEqual(counts.min() ?? 0, 1000, "\(kind) stayed blurred: \(counts) points have its colours")
    }
    
    /// How many points of the screen have each of these colours.
    private func points(of colors: [RGB], in screenshot: UIImage) throws -> [Int] {
        let (width, height) = (Int(screenshot.size.width), Int(screenshot.size.height))
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        try context.draw(XCTUnwrap(screenshot.cgImage), in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = try XCTUnwrap(context.data)
        
        var counts = colors.map { _ in 0 }
        // The bytes are the context's.
        withExtendedLifetime(context) {
            let bytes = UnsafeRawBufferPointer(start: data, count: width * height * 4)
            for start in stride(from: 0, to: bytes.count, by: 4) {
                for (index, color) in colors.enumerated()
                    where abs(Int(bytes[start]) - color.red) < 60 && abs(Int(bytes[start + 1]) - color.green) < 60 && abs(Int(bytes[start + 2]) - color.blue) < 60 {
                    counts[index] += 1
                }
            }
        }
        return counts
    }
}
