//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Photos, videos and what was shared in Instagram, on made-up data and from both sides. Look at the pictures, also on an iPhone SE.
@MainActor
final class WitlyReelsUITests: XCTestCase {
    func testReels() {
        for kind in ["video", "cover", "text"] {
            check(kind, says: "Reel", size: CGSize(width: 180, height: 320))
        }
    }
    
    func testReelsInDark() {
        for kind in ["video", "cover", "text"] {
            check(kind, says: "Reel", isDark: true)
        }
    }
    
    func testReelsWithTheLargestText() {
        for kind in ["video", "cover", "text"] {
            check(kind, says: "Reel", textSize: "AccessibilityXXXL")
        }
    }
    
    func testTypedLink() {
        check("link", says: "Reel")
    }
    
    func testPostsAndStories() {
        check("post", says: "Post")
        check("story", says: "Story")
    }
    
    func testPhotosAndVideos() {
        for kind in ["wide", "square", "broken"] {
            check(kind, says: "Video")
        }
        check("caption", says: "Image")
    }
    
    func testPhotosAndVideosInDark() {
        for kind in ["wide", "square"] {
            check(kind, says: "Video", isDark: true)
        }
        check("caption", says: "Image", isDark: true)
    }
    
    func testPhotosAndVideosWithTheLargestText() {
        check("wide", says: "Video", textSize: "AccessibilityXXXL")
        check("caption", says: "Image", textSize: "AccessibilityXXXL")
    }
    
    func testTodaysLook() {
        for kind in ["video", "cover"] {
            check(kind, says: kind == "video" ? "Video" : "Image", hasNewLook: false)
        }
    }
    
    /// The address is made up, so the page that opens says that there is nothing.
    func testWhatOpensInstagram() {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        
        var app = launch("cover")
        newest("Your Reel", in: app).tap()
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20), "A tap on a cover opens it in Instagram")
        
        app = launch("video")
        newest("Your Reel", in: app).coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 30, dy: 24)).tap()
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20), "The button opens it in Instagram")
        
        app = launch("video")
        newest("Your Reel", in: app).tap()
        XCTAssertFalse(safari.wait(for: .runningForeground, timeout: 5), "A tap on a video plays it")
    }
    
    /// The menu shows the message as it stood in the chat, without the button. Look at the pictures.
    func testHeldMessage() {
        continueAfterFailure = true
        for kind in ["video", "cover", "text", "wide"] {
            let (word, width): (String, CGFloat) = kind == "wide" ? ("Video", 280) : ("Your Reel", 180)
            let app = launch(kind, holdsInChat: true)
            let message = newest(word, in: app)
            XCTAssertTrue(message.waitForExistence(timeout: 20), "\(kind) shows nothing")
            // Until the pictures are there.
            Thread.sleep(forTimeInterval: 2)
            message.press(forDuration: 1.2)
            
            let held = app.descendants(matching: .any)["witly-held_message"].firstMatch
            XCTAssertTrue(held.waitForExistence(timeout: 5), "\(kind) has no menu")
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(held.frame.width, width, accuracy: 1, kind)
            attach(app, "Reels-\(kind)-Held")
        }
    }
    
    // MARK: - Helpers
    
    /// - Parameters:
    ///   - word: What VoiceOver says for it.
    ///   - size: Of the picture, with the usual text size. Words come below it.
    private func check(_ kind: String, says word: String, size: CGSize? = nil, isDark: Bool = false, textSize: String = "L", hasNewLook: Bool = true) {
        continueAfterFailure = true
        let app = launch(kind, isDark: isDark, textSize: textSize, hasNewLook: hasNewLook)
        let message = newest(word, in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 20), "\(kind) shows nothing")
        // Until the pictures are there.
        Thread.sleep(forTimeInterval: 2)
        if let size {
            XCTAssertEqual(message.frame.width, size.width, accuracy: 1, kind)
            if kind == "text" {
                XCTAssertGreaterThan(message.frame.height, size.height + 20, kind)
            } else {
                XCTAssertEqual(message.frame.height, size.height, accuracy: 1, kind)
            }
        }
        
        let name = "Reels-\(kind)-\(textSize)-\(isDark ? "Dark" : "Light")-\(hasNewLook ? "New" : "Today")"
        attach(app, "\(name)-Own")
        // Two Reels don't fit on a small screen.
        app.swipeDown()
        Thread.sleep(forTimeInterval: 1)
        attach(app, "\(name)-Theirs")
    }
    
    private func newest(_ word: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", word)).firstMatch
    }
    
    private func launch(_ kind: String, isDark: Bool = false, textSize: String = "L", hasNewLook: Bool = true, holdsInChat: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "reels", "WITLY_REEL": kind,
                                 "WITLY_LOOK": hasNewLook ? "1" : "0", "WITLY_IDEA_CARD": hasNewLook ? "1" : "0", "WITLY_DARK": isDark ? "1" : "0",
                                 "WITLY_MESSAGE_MENU": holdsInChat ? "1" : "0", "WITLY_HELD_MESSAGE": holdsInChat ? "1" : "0"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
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
