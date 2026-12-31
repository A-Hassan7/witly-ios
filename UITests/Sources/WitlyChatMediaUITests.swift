//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// "Photos and files" of a chat on made-up data: a tap opens an item, and a hold only its details. `WitlySlowScrollUITests` scrolls
/// the page slowly from a photo and a file, and this from a voice message. Run it on an iPhone.
@MainActor
final class WitlyChatMediaUITests: XCTestCase {
    func testHoldingAPhoto() {
        checkHold("chatMedia", on: "Photo", for: 1)
    }
    
    /// However long, it doesn't open when the finger lifts.
    func testHoldingAPhotoForLong() {
        checkHold("chatMedia", on: "Photo", for: 2.5)
    }
    
    func testHoldingAFile() {
        checkHold("chatFiles", on: "Friday set list.pdf", for: 1)
    }
    
    func testHoldingAFileForLong() {
        checkHold("chatFiles", on: "Friday set list.pdf", for: 2.5)
    }
    
    func testTapping() {
        for (screen, title) in [("chatMedia", "Photo"), ("chatFiles", "Friday set list.pdf")] {
            let app = open(screen)
            let item = findItem(title, in: app)
            item.tap()
            XCTAssertTrue(infoButton(in: app).waitForExistence(timeout: 10), "\(title) did nothing")
            attach(app, "\(screen)-Tap")
            XCTAssertFalse(detailsBar(in: app).exists)
        }
    }
    
    /// In the whole app, where there are pages to lose.
    func testClosingAPhoto() {
        let app = open("chatInfoApp", settings: ["WITLY_REDESIGN": "1"])
        let tile = app.buttons["witly-chat_info-media"].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        tile.tap()
        let page = app.navigationBars["Photos and files"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        let photo = findItem("Photo", in: app)
        photo.tap()
        let info = infoButton(in: app)
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        // Until the photo stands.
        Thread.sleep(forTimeInterval: 1)
        
        let cross = closeButton(in: app)
        XCTAssertTrue(cross.waitForExistence(timeout: 5), "No cross among \(app.buttons.allElementsBoundByIndex.map { [$0.identifier, $0.label] })")
        cross.tap()
        XCTAssertTrue(info.waitForNonExistence(timeout: 5))
        // The app would have started anew by now.
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Photo-Closed")
        XCTAssertTrue(page.exists, "Closing the photo has to lead back to the page it was opened from")
        XCTAssertTrue(becomesTrue { photo.isHittable })
    }
    
    /// The finger lifts on the same photo, on the next one, and on the same file.
    func testDrawingAFingerSideways() {
        checkSideways("chatMedia", from: "Photo", by: 45)
        checkSideways("chatMedia", from: "Photo", by: 140)
        checkSideways("chatFiles", from: "Friday set list.pdf", by: 80)
    }
    
    // MARK: - File info
    
    /// The name alone, else the number, else "Unknown person".
    func testFileInfo() {
        for (sender, name) in [("name", "Sally Sanderson"), ("number", "+44 7700 900123"), ("unknown", "Unknown person")] {
            let app = open("iconNames", settings: ["WITLY_ICON": "photo", "WITLY_SENDER": sender])
            XCTAssertTrue(infoButton(in: app).waitForExistence(timeout: 20))
            // The bar above the photo.
            attach(app, "Photo-Bar-\(sender)")
            XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5), name)
            infoButton(in: app).tap()
            XCTAssertTrue(detailsBar(in: app).waitForExistence(timeout: 10))
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "File-Info-\(sender)")
            for words in ["Sent by", name, "Sent on"] {
                XCTAssertTrue(app.staticTexts[words].firstMatch.exists, words)
            }
            XCTAssertTrue(app.buttons["Show in chat"].firstMatch.exists)
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '@'")).firstMatch.exists)
        }
    }
    
    // MARK: - A voice message
    
    /// The parts of Element's player. VoiceOver has it as one, so they are found by their place.
    private enum Part: String, CaseIterable {
        case play, speed, length, wave
        
        @MainActor func place(on voice: XCUIElement) -> XCUICoordinate {
            let (x, y): (CGFloat, CGFloat) = switch self {
            case .play: (20, 0.5)
            case .speed: (67, 0.25)
            case .length: (67, 0.8)
            case .wave: (180, 0.5)
            }
            return voice.coordinate(withNormalizedOffset: .init(dx: 0, dy: y)).withOffset(.init(dx: x, dy: 0))
        }
    }
    
    func testHoldingAVoiceMessage() {
        checkHoldingAVoiceMessage(for: 1)
    }
    
    /// A test of its own, as one may only take two minutes.
    func testHoldingAVoiceMessageForLong() {
        checkHoldingAVoiceMessage(for: 2.5)
    }
    
    /// Four taps, so that it ends with the speed from before.
    func testTappingTheSpeed() {
        let app = open("chatFiles")
        let voice = findVoiceMessage(in: app)
        let first = speed(of: voice)
        XCTAssertTrue(first.contains("×"), "The voice message has to say its speed, not \(first)")
        var last = first
        for _ in 0..<4 {
            Part.speed.place(on: voice).tap()
            XCTAssertTrue(becomesTrue { self.speed(of: voice) != last }, "A tap has to change the speed")
            last = speed(of: voice)
        }
        attach(app, "Voice-Speed")
        XCTAssertEqual(last, first)
        XCTAssertFalse(detailsBar(in: app).exists)
    }
    
    /// The made-up message never comes, so its button shows that it loads, after two seconds.
    func testTappingPlay() {
        let app = open("chatFiles")
        let voice = findVoiceMessage(in: app)
        let before = look(of: voice)
        Part.play.place(on: voice).tap()
        // Until then it only looks pressed.
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(becomesTrue { self.look(of: voice) != before }, "A tap has to play it")
        attach(app, "Voice-Play")
        XCTAssertFalse(detailsBar(in: app).exists)
    }
    
    /// Longer than it takes to hold it. The page is short here and bounces back.
    func testScrollingSlowlyFromAVoiceMessage() {
        for part in Part.allCases {
            let app = open("chatFiles")
            let voice = findVoiceMessage(in: app)
            let before = look(of: voice)
            let start = part.place(on: voice)
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -60)), withVelocity: 40, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 3)
            attach(app, "Voice-Scroll-\(part)")
            XCTAssertFalse(detailsBar(in: app).exists, "Scrolling from the \(part) opened the details")
            XCTAssertTrue(becomesTrue { self.look(of: voice) == before }, "Scrolling from the \(part) also tapped it")
        }
    }
    
    /// The finger lifts still close to the button it started on, which would count that as a tap.
    func testDrawingAFingerSidewaysFromAVoiceMessage() {
        for part in [Part.play, .speed] {
            let app = open("chatFiles")
            let voice = findVoiceMessage(in: app)
            let before = look(of: voice)
            drawSideways(from: part.place(on: voice), by: 30)
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Voice-Sideways-\(part)")
            XCTAssertFalse(detailsBar(in: app).exists, "Going sideways from the \(part) opened the details")
            XCTAssertTrue(becomesTrue { self.look(of: voice) == before }, "Going sideways from the \(part) also tapped it")
        }
    }
    
    /// Its details open, and it looks as before: no other speed, no other place in it, and it doesn't play.
    private func checkHoldingAVoiceMessage(for duration: TimeInterval) {
        for part in Part.allCases {
            let app = open("chatFiles")
            let voice = findVoiceMessage(in: app)
            let before = look(of: voice)
            part.place(on: voice).press(forDuration: duration)
            let details = detailsBar(in: app)
            XCTAssertTrue(details.waitForExistence(timeout: 5), "Holding the \(part) for \(duration) seconds didn't open the details")
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Voice-Hold-\(part)-\(duration)")
            close(details, in: app)
            XCTAssertTrue(becomesTrue { voice.isHittable })
            // A message that loads shows it after two seconds.
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(becomesTrue { self.look(of: voice) == before }, "Holding the \(part) for \(duration) seconds also tapped it")
        }
    }
    
    private func findVoiceMessage(in app: XCUIApplication) -> XCUIElement {
        let voice = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Voice message")).firstMatch
        XCTAssertTrue(voice.waitForExistence(timeout: 20))
        // Until the page stands.
        Thread.sleep(forTimeInterval: 1.5)
        return voice
    }
    
    /// VoiceOver reads it after the name, such as "1.5×".
    private func speed(of voice: XCUIElement) -> String {
        voice.value as? String ?? ""
    }
    
    private func look(of voice: XCUIElement) -> Data {
        voice.screenshot().pngRepresentation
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
        
        close(details, in: app)
        XCTAssertTrue(becomesTrue { item.isHittable }, "The page has to be there again, and not \(title) in full")
        
        // The next finger counts again.
        item.tap()
        XCTAssertTrue(infoButton(in: app).waitForExistence(timeout: 10), "\(title) did nothing after it was held")
        XCTAssertFalse(details.exists)
    }
    
    private func checkSideways(_ screen: String, from title: String, by distance: CGFloat) {
        let app = open(screen)
        let item = findItem(title, in: app)
        // From the left, so that there is room for it.
        drawSideways(from: item.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.5)), by: distance)
        attach(app, "\(screen)-Sideways-\(Int(distance))")
        XCTAssertFalse(detailsBar(in: app).exists, "Going \(Int(distance)) points sideways from \(title) opened the details")
        XCTAssertFalse(infoButton(in: app).exists, "Going \(Int(distance)) points sideways from \(title) opened it")
    }
    
    /// Slowly, longer than it takes to hold something.
    private func drawSideways(from start: XCUICoordinate, by distance: CGFloat) {
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: distance, dy: 0)), withVelocity: .init(max(40, distance / 1.5)), thenHoldForDuration: 0)
        // It would open by now.
        Thread.sleep(forTimeInterval: 1.5)
    }
    
    private func close(_ details: XCUIElement, in app: XCUIApplication) {
        details.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(details.waitForNonExistence(timeout: 5))
    }
    
    private func detailsBar(in app: XCUIApplication) -> XCUIElement {
        app.navigationBars["File info"]
    }
    
    /// Only there while a photo or file is open in full. Whether the page can still be tapped has no answer while one is opening.
    private func infoButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Info"]
    }
    
    /// The cross belongs to iOS, which names it differently from version to version.
    private func closeButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@", "QLOverlayDoneButtonAccessibilityIdentifier", ["Done", "Close"])).firstMatch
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
    
    private func open(_ screen: String, settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = settings.merging(["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]) { $1 }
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
