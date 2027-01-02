//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Videos in a chat on made-up data, with and without a preview: theirs without a length, as from Instagram, and the user's own with one.
/// Look at the pictures, also on an iPhone SE.
@MainActor
final class WitlyVideoUITests: XCTestCase {
    func testWithoutAPreview() {
        for kind in ["noSize", "size", "tall", "wide"] {
            check(kind)
        }
    }
    
    func testWithoutAPreviewInDark() {
        for kind in ["noSize", "size", "wide"] {
            check(kind, isDark: true)
        }
    }
    
    func testLargestText() {
        for kind in ["noSize", "tall", "wide"] {
            check(kind, textSize: "AccessibilityXXXL")
        }
    }
    
    func testCaptionAndPreview() {
        for kind in ["caption", "preview"] {
            check(kind)
        }
    }
    
    func testFirstPictureFromTheFile() {
        check("small")
        check("broken")
    }
    
    func testTodaysLook() {
        for kind in ["noSize", "small"] {
            check(kind, hasNewLook: false)
        }
    }
    
    // MARK: - Helpers
    
    private func check(_ kind: String, isDark: Bool = false, textSize: String = "L", hasNewLook: Bool = true) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "chatVideo", "WITLY_VIDEO": kind,
                                 "WITLY_LOOK": hasNewLook ? "1" : "0", "WITLY_IDEA_CARD": hasNewLook ? "1" : "0", "WITLY_DARK": isDark ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        
        let videos = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Video'"))
        XCTAssertTrue(videos.firstMatch.waitForExistence(timeout: 20), "\(kind) shows no video")
        // A small one is loaded after a moment.
        Thread.sleep(forTimeInterval: 2)
        
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Video-\(kind)-\(textSize)-\(isDark ? "Dark" : "Light")-\(hasNewLook ? "New" : "Today")"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
