//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Pages over the app that scroll with the largest text. A finger that scrolls slowly is still over the button it started on when it
/// lifts, and must not press it. `WitlyMessageMenuUITests` has the same for the menu of a held message, and `WitlySlowDragUITests` for small sheets,
/// where nothing scrolls. Run it on an iPhone.
@MainActor
final class WitlySlowScrollUITests: XCTestCase {
    private enum Start {
        case top
        /// Scrolled to the end, so the finger goes down.
        case end
    }
    
    // MARK: - The + menu
    
    func testPlusMenuFromAChoice() {
        checkScroll("plus-own", from: "File")
    }
    
    func testPlusMenuFromTheCamera() {
        checkScroll("plus-own", from: "Camera")
    }
    
    /// The photos go sideways in a list of their own.
    func testPlusMenuSideways() {
        checkScroll("plus-own", from: "Camera", isSideways: true)
    }
    
    func testPlusMenuTap() {
        checkTap("plus-own", on: "File")
        checkTap("plus-own", on: "Camera")
    }
    
    // MARK: - The Make sheet
    
    func testMakeSheetFromPopular() {
        checkScroll("make-picture", from: "Popular memes and GIFs")
    }
    
    /// This one costs credits.
    func testMakeSheetFromMake() {
        checkScroll("make-picture", from: "Make", start: .end)
    }
    
    func testMakeSheetFromWhoGetsMyPhotos() {
        checkScroll("make-photo", from: whoGetsMyPhotos, start: .end)
    }
    
    func testMakeOptionsFromDone() {
        checkScroll("make-options", from: "Done", start: .end)
    }
    
    func testMakeSheetTap() {
        checkTap("make-picture", on: "Popular memes and GIFs")
        checkTap("make-picture", on: "Make", start: .end)
        checkTap("make-photo", on: whoGetsMyPhotos, start: .end)
        checkTap("make-options", on: "Done", start: .end)
    }
    
    /// All of the line is the button.
    private let whoGetsMyPhotos = "Your photo and words go to the provider. Who gets my photos?"
    
    func testATapStillPutsTheCursorIntoTheMakeSheet() {
        let app = launch("make-picture")
        let isField = NSPredicate(format: "elementType == %d OR elementType == %d", XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)
        let field = app.descendants(matching: .any).matching(isField).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        field.tap()
        let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [hasCursor], timeout: 5), .completed)
    }
    
    // MARK: - Popular memes and GIFs
    
    /// Longer than it takes to hold one, which would open the report.
    func testPopularFromAMeme() {
        checkScroll("popular", from: "Preview Just one song")
    }
    
    func testPopularTap() {
        checkTap("popular", on: "Preview Just one song")
    }
    
    // MARK: - A finished creation
    
    /// On the page Make. This one goes on to sending it to its chat.
    func testFinishedCreationFromSend() {
        checkScroll("make-page", from: "Send to Priya", start: .end)
    }
    
    func testFinishedCreationTap() {
        checkTap("make-page", on: "Send to Priya", start: .end)
    }
    
    // MARK: - Your creations
    
    func testYourCreationsFromOneBeingMade() {
        checkScroll("creations", from: "Still making your picture")
    }
    
    func testYourCreationsTap() {
        checkTap("creations", on: "Still making your picture")
    }
    
    // MARK: - The menu of a held chat
    
    /// `WitlySlowDragUITests` has the sizes where it doesn't scroll.
    func testHeldChatFromMute() {
        checkScroll("inbox_held", from: "Mute")
    }
    
    func testHeldChatTap() {
        checkTap("inbox_held", on: "Mute")
    }
    
    // MARK: - Photos and files of a chat
    
    /// It isn't in a sheet, but a finger that rests there opens the details.
    func testPhotosAndFilesFromAPhoto() {
        checkScroll("chatMedia", from: "Photo")
    }
    
    func testPhotosAndFilesFromAFile() {
        checkScroll("chatFiles", from: lastFile, start: .end)
    }
    
    func testPhotosAndFilesTap() {
        checkTap("chatMedia", on: "Photo")
        checkTap("chatFiles", on: lastFile, start: .end)
    }
    
    /// VoiceOver reads the size after the name.
    private var lastFile: String {
        "Rehearsal notes.txt, " + Int64(4000).formatted(.byteCount(style: .file))
    }
    
    // MARK: - What can be held
    
    /// A usual scroll starts long before the 0.45 seconds of a hold. The finger then rests for longer than that, and still holds nothing.
    /// `WitlyAskUITests` has the same for a past question.
    func testScrollingComesBeforeHolding() {
        checkScroll("popular", from: "Preview Just one song", seconds: 0.15, rest: 1)
        checkScroll("chatMedia", from: "Photo", seconds: 0.15, rest: 1)
    }
    
    // MARK: - Helpers
    
    /// Moves the finger by less than the height of a button, slowly unless `seconds` says otherwise.
    private func checkScroll(_ screen: String, from title: String, start place: Start = .top, isSideways: Bool = false,
                             seconds: CGFloat = 1.5, rest: TimeInterval = 0) {
        // Each distance is tried, also after one that failed.
        for distance in [34, 60] as [CGFloat] {
            let app = launch(screen)
            guard let button = button(title, in: app, at: place) else { continue }
            let before = button.frame.origin
            let start = button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            let way = place == .end ? distance : -distance
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(isSideways ? .init(dx: way, dy: 0) : .init(dx: 0, dy: way)),
                        withVelocity: .init(distance / seconds), thenHoldForDuration: rest)
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "\(screen)-\(title)-\(Int(distance))\(rest > 0 ? "-Rest" : "")")
            // Each of these buttons closes the page or opens another one over it.
            guard button.exists, button.isHittable else {
                XCTFail("Scrolling by \(Int(distance)) points pressed \(title)")
                continue
            }
            let after = button.frame.origin
            XCTAssertGreaterThan(isSideways ? abs(after.x - before.x) : abs(after.y - before.y), 5, "It has to scroll, or this proves nothing")
        }
    }
    
    private func checkTap(_ screen: String, on title: String, start place: Start = .top) {
        let app = launch(screen)
        guard let button = button(title, in: app, at: place) else { return }
        button.tap()
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "\(screen)-\(title)-Tap")
        XCTAssertFalse(button.exists && button.isHittable, "\(title) did nothing")
    }
    
    private func button(_ title: String, in app: XCUIApplication, at place: Start) -> XCUIElement? {
        // An icon in the button can be read out before its title.
        let button = app.buttons.matching(NSPredicate(format: "label == %@ OR label ENDSWITH %@", title, ", " + title)).firstMatch
        let isThere = button.waitForExistence(timeout: 20)
        // Until the page stands.
        Thread.sleep(forTimeInterval: 1)
        if place == .end {
            // Quickly, which presses nothing.
            for _ in 0..<4 {
                app.swipeUp()
            }
            Thread.sleep(forTimeInterval: 1)
        }
        guard isThere, button.exists, button.isHittable else {
            attach(app, "\(title)-Missing")
            XCTFail("\(title) can't be reached")
            return nil
        }
        return button
    }
    
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_PLUS": "1", "WITLY_MAKE": "1", "WITLY_INBOX": "1"]
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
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
