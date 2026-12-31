//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The menus of the mascot in the message field, of ⋯ in a chat and of a held chat: a finger that holds and lifts, one that goes on to a row,
/// and pictures of every state. `WitlySlowDragUITests` has the slow drags on them. Run it on an iPhone, and on the smallest one too.
@MainActor
final class WitlyMenusUITests: XCTestCase {
    /// A made-up screen, and what shows that its menu is there.
    private struct Menu {
        let screen: String
        let id: String
        var environment = [String: String]()
        let name: String
    }
    
    private static let mascot = "witly-shortcuts"
    private static let chat = "witly-chat-menu-card"
    private static let held = "witly-inbox-held_chat"
    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"
    
    private static let menus = [
        Menu(screen: "chat-moods", id: mascot, environment: ["WITLY_MOOD": "held"], name: "Mascot"),
        Menu(screen: "chat-moods", id: mascot, environment: ["WITLY_MOOD": "heldSlide"], name: "Mascot-Slide"),
        Menu(screen: "chat-moods", id: mascot, environment: ["WITLY_MOOD": "heldHint"], name: "Mascot-Hint"),
        Menu(screen: "chat-menu", id: chat, name: "Chat"),
        Menu(screen: "chat-menu-slide", id: chat, name: "Chat-Slide"),
        Menu(screen: "inbox_held_whatsapp", id: held, name: "Held-WhatsApp"),
        Menu(screen: "inbox_held", id: held, name: "Held-Instagram"),
        Menu(screen: "inbox_held_last", id: held, name: "Held-Last")
    ]
    
    // MARK: - Pictures
    
    func testPicturesInLight() {
        takePictures(isDark: false)
    }
    
    func testPicturesInDark() {
        takePictures(isDark: true)
    }
    
    func testPicturesWithTheLargestText() {
        takePictures(isDark: false, textSize: Self.largestText)
    }
    
    // MARK: - The mascot
    
    func testHoldingTheMascot() {
        let app = launch("chat-moods")
        XCTAssertTrue(card(in: app).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        // "Put Dub away" while the card is there.
        app.buttons["Put Dub away"].firstMatch.press(forDuration: 1)
        let menu = app.descendants(matching: .any)[Self.mascot].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "it stays when the finger lifts")
        XCTAssertFalse(card(in: app).exists, "the menu takes the place of the card")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(menu.exists)
        let ask = center(of: app.buttons["Ask Witly"].firstMatch, in: app)
        
        // Up in the chat.
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)).tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
        
        let mascot = app.buttons["Dub, show reply ideas"].firstMatch
        XCTAssertTrue(mascot.waitForExistence(timeout: 5))
        let start = mascot.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        // Only a finger that is over a row chooses one.
        start.press(forDuration: 0.8, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.3)), withVelocity: 400, thenHoldForDuration: 0.3)
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "beside the rows it stays")
        app.buttons["Put Dub away"].firstMatch.tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "a tap on the mascot closes it")
        
        start.press(forDuration: 0.8, thenDragTo: ask, withVelocity: 200, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Mascot-Chosen")
        XCTAssertFalse(menu.exists, "it goes once a row was chosen")
    }
    
    func testAHintWithoutWordsOpensTheField() {
        let app = launch("chat-moods", environment: ["WITLY_MOOD": "held"])
        let send = app.buttons["Get ideas with this hint"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        // Without words it is grey, and still opens the field.
        attach(app, "Mascot-Hint-Empty")
        let empty = fill(of: send)
        XCTAssertEqual(empty.count, 3)
        XCTAssertLessThan((empty.max() ?? 255) - (empty.min() ?? 0), 40, "\(empty)")
        send.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Mascot-Keyboard")
        XCTAssertTrue(send.isHittable)
        app.textFields["witly-shortcuts-hint"].firstMatch.typeText("Keep it kind")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Mascot-Hint-Written")
        let written = fill(of: send)
        XCTAssertGreaterThan((written.max() ?? 0) - (written.min() ?? 0), 60, "\(written)")
        send.tap()
        XCTAssertTrue(card(in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(send.exists)
    }
    
    /// The field is only as high as its text, and the room above and below it has to work too.
    func testATapAtTheEdgesOfTheHintPutsTheCursorIn() {
        // Of the 44 points around the middle. Each time anew, as nothing but the menu puts this keyboard away.
        for distance in [CGFloat(-21), 21] {
            let app = launch("chat-moods", environment: ["WITLY_MOOD": "held"])
            let field = app.textFields["witly-shortcuts-hint"].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            let keyboard = app.keyboards.firstMatch
            XCTAssertFalse(keyboard.exists)
            let frame = field.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: frame.midX, dy: frame.midY + distance)).tap()
            let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: field)
            XCTAssertEqual(XCTWaiter.wait(for: [hasCursor], timeout: 5), .completed, "\(Int(distance)) points from the middle")
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        }
    }
    
    // MARK: - ⋯
    
    func testTheThreeDots() {
        let app = launch("chat-menu")
        let menu = app.descendants(matching: .any)[Self.chat].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        let media = center(of: app.buttons["Photos and files"].firstMatch, in: app)
        let dots = app.buttons["Chat options"].firstMatch
        dots.tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "a tap on ⋯ closes it")
        dots.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.7)).tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "so does one on the chat")
        
        dots.press(forDuration: 1)
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(menu.exists, "lifting is no tap on ⋯")
        dots.tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
        
        dots.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.8, thenDragTo: media, withVelocity: 200, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Chat-Chosen")
        XCTAssertFalse(menu.exists, "it goes once a row was chosen")
    }
    
    // MARK: - A chat in the inbox
    
    func testSlidingToARowOfAHeldChat() {
        let app = launch("inbox_held")
        let menu = app.descendants(matching: .any)[Self.held].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        let mute = center(of: app.buttons["Mute"].firstMatch, in: app)
        // The edge of the screen, which neither the chat nor its menu reaches.
        app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.5)).withOffset(.init(dx: 5, dy: 0)).tap()
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
        
        let kofi = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kofi'")).firstMatch
        XCTAssertTrue(kofi.waitForExistence(timeout: 5))
        kofi.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.8, thenDragTo: mute, withVelocity: 200, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.staticTexts["Muted in Witly"].firstMatch.waitForExistence(timeout: 5))
        attach(app, "Held-Chosen")
        XCTAssertFalse(menu.exists)
    }
    
    // MARK: - Helpers
    
    private func takePictures(isDark: Bool, textSize: String? = nil) {
        for menu in Self.menus {
            let app = launch(menu.screen, environment: menu.environment.merging(["WITLY_DARK": isDark ? "1" : "0"]) { $1 }, textSize: textSize)
            let card = app.descendants(matching: .any)[menu.id].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 20), menu.name)
            // Until it stands.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "\(menu.name)-\(isDark ? "Dark" : "Light")\(textSize == nil ? "" : "-Large")")
            XCTAssertTrue(app.frame.insetBy(dx: -0.5, dy: -0.5).contains(card.frame), "\(menu.name) is on the screen")
            
            let row = app.descendants(matching: .any)["witly-inbox-held_row"].firstMatch
            if menu.id == Self.held {
                XCTAssertTrue(row.exists)
                XCTAssertTrue(app.frame.insetBy(dx: -0.5, dy: -0.5).contains(row.frame), "the chat of \(menu.name) is on the screen")
                XCTAssertTrue(row.frame.maxY <= card.frame.minY + 0.5 || card.frame.maxY <= row.frame.minY + 0.5, "\(menu.name) covers its chat")
            } else if menu.id == Self.mascot {
                let field = app.textViews.matching(identifier: A11yIdentifiers.roomScreen.messageComposer).firstMatch
                XCTAssertLessThanOrEqual(card.frame.maxY, field.frame.minY + 0.5, "\(menu.name) covers the message field")
            }
        }
    }
    
    /// Any reply, also while it is being made.
    private func card(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'witly-idea-' AND identifier != 'witly-idea-peek'")).firstMatch
    }
    
    /// A place on the screen, for when the element isn't there yet.
    private func center(of element: XCUIElement, in app: XCUIApplication) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: element.frame.midX, dy: element.frame.midY))
    }
    
    private func launch(_ screen: String, environment: [String: String] = [:], textSize: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_IN_CHAT": "1",
                                 "WITLY_MAKE": "1"].merging(environment) { $1 }
        if let textSize {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        }
        app.launch()
        return app
    }
    
    /// Red, green and blue at the left edge of a round button, each up to 255.
    private func fill(of button: XCUIElement) -> [Int] {
        guard let image = button.screenshot().image.cgImage,
              let point = image.cropping(to: CGRect(x: image.width / 8, y: image.height / 2, width: 1, height: 1)) else { return [] }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(point, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixel.prefix(3).map(Int.init)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
