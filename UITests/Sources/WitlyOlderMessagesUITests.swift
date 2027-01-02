//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Older messages that are on their way show above the oldest message, and nothing stands under the title. On made-up data, with the
/// app's own list and pictures. Run it on an iPhone SE too.
@MainActor
final class WitlyOlderMessagesUITests: XCTestCase {
    private static let wheel = "Loading older messages"
    private static let line = "Older messages are on their way"
    
    private enum Look: String, CaseIterable {
        case light, dark, largestText
    }
    
    func testAChatThatIsBeingBroughtIn() {
        for look in Look.allCases {
            let app = open("chat-importing", look: look)
            let message = text("ok but who's telling him", in: app)
            XCTAssertTrue(message.waitForExistence(timeout: 20))
            let line = text(Self.line, in: app)
            XCTAssertTrue(line.waitForExistence(timeout: 5))
            attach(app, "Importing-\(look)")
            // 2.5 of the 16 are in the row of the message.
            XCTAssertGreaterThanOrEqual(message.frame.minY - line.frame.maxY, 13, "The line is too near to the message")
            checkIsThereOnce(Self.line, in: app)
            XCTAssertEqual(line.frame.midX, app.frame.midX, accuracy: 2)
            checkNothingElse(Self.wheel, in: app)
        }
    }
    
    /// What is being read stays where it is.
    func testOlderMessagesMoveNothing() {
        let app = open("chat-importing", look: .light, later: 6)
        let message = text("ok but who's telling him", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        XCTAssertTrue(text(Self.line, in: app).waitForExistence(timeout: 5))
        let place = message.frame
        XCTAssertTrue(text("of course he has", in: app).waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Importing-Arrived")
        XCTAssertEqual(message.frame.minY, place.minY, accuracy: 2)
    }
    
    func testAChatThatLoadsOlderMessages() {
        for look in Look.allCases {
            let app = open("chat-loading-older", look: look)
            XCTAssertTrue(text("Song 40 for Friday", in: app).waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            let wheel = text(Self.wheel, in: app)
            XCTAssertFalse(wheel.exists, "It shows at the newest messages")
            
            for _ in 0..<12 where !wheel.exists {
                app.swipe(.down, velocity: .fast)
            }
            XCTAssertTrue(wheel.waitForExistence(timeout: 5))
            // It comes above what can be seen, so that nothing moves.
            for _ in 0..<3 where wheel.frame.minY < app.navigationBars.firstMatch.frame.maxY {
                app.swipe(.down)
            }
            // Until the list stands.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Loading-\(look)")
            XCTAssertGreaterThanOrEqual(wheel.frame.minY, app.navigationBars.firstMatch.frame.maxY - 0.5, "The wheel can't be seen")
            XCTAssertGreaterThanOrEqual(text("Song 11 for Friday", in: app).frame.minY - wheel.frame.maxY, 13, "The wheel is too near to the oldest message")
            checkIsThereOnce(Self.wheel, in: app)
            checkNothingElse(Self.line, in: app)
        }
    }
    
    func testAnEmptyChatThatIsBeingBroughtIn() {
        for look in Look.allCases {
            let app = open("chat-importing-empty", look: look)
            XCTAssertTrue(text(Self.line, in: app).waitForExistence(timeout: 20))
            attach(app, "Empty-\(look)")
            checkIsThereOnce(Self.line, in: app)
            let line = text(Self.line, in: app)
            let (top, bottom) = (app.navigationBars.firstMatch.frame.maxY, app.frame.maxY)
            XCTAssertGreaterThan(line.frame.midY, top + (bottom - top) / 4, "It isn't in the middle")
            XCTAssertLessThan(line.frame.midY, bottom - (bottom - top) / 4, "It isn't in the middle")
            checkNothingElse(Self.wheel, in: app)
        }
    }
    
    // MARK: - Helpers
    
    private func open(_ screen: String, look: Look, later: TimeInterval? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_DARK": look == .dark ? "1" : "0"]
        if let later {
            app.launchEnvironment["WITLY_LATER"] = "\(later)"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(look == .largestText ? "AccessibilityXXXL" : "L")"]
        app.launch()
        return app
    }
    
    private func checkIsThereOnce(_ words: String, in app: XCUIApplication) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", words)).allElementsBoundByIndex
        XCTAssertEqual(found.count, 1, "\(found.map { "type \($0.elementType.rawValue) at \($0.frame)" })")
    }
    
    /// - Parameter other: the words that VoiceOver would have for it in the other case.
    private func checkNothingElse(_ other: String, in app: XCUIApplication) {
        XCTAssertFalse(text(other, in: app).exists)
        XCTAssertFalse(text("Catching up", in: app).exists, "The bar is there")
    }
    
    private func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Older-Messages-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
