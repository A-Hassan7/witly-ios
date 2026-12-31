//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// An open chat while something is wrong with the connection. With the new look the line under the name says it, and none of Element's
/// messages lies over the chat. Run it on an iPhone.
@MainActor
final class WitlyChatSignalUITests: XCTestCase {
    func testWithoutAConnectionInLightMode() {
        checkTrouble("chat_offline", spoken: "WhatsApp, No signal", message: "Offline", isDark: false)
    }
    
    func testWithoutAConnectionInDarkMode() {
        checkTrouble("chat_offline", spoken: "WhatsApp, No signal", message: "Offline", isDark: true)
    }
    
    func testAChatFromNoOtherApp() {
        let title = checkTrouble("chat_offline_no_app", spoken: "No signal", message: "Offline", isDark: false)
        XCTAssertFalse(title.label.contains("WhatsApp"))
    }
    
    func testTheAppComesBackWithTheConnection() {
        let app = open("chat_offline_back", later: 8)
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue { title.label.hasSuffix("WhatsApp, No signal") })
        XCTAssertTrue(becomesTrue(within: 20) { title.label.hasSuffix("WhatsApp") })
        attach(app, "Signal-Back")
    }
    
    // MARK: - Pages and sheets over the chat
    
    /// Chat info doesn't say it itself, so Element's message has to.
    func testAPageOverTheChatWithoutAConnection() {
        checkChatInfo("chat_offline", spoken: "WhatsApp, No signal", message: "No signal")
    }
    
    func testAPageOverTheChatWhileTheServerDoesNotAnswer() {
        checkChatInfo("chat_unreachable", spoken: "WhatsApp, Server unreachable", message: "Server unreachable")
    }
    
    /// Both pages make room for the message, so that it covers nothing they start with.
    func testTheNewChatInfoWithoutAConnection() {
        let (app, message) = openChatInfo("chat_offline", spoken: "WhatsApp, No signal", message: "No signal")
        checkIsBelow(app.navigationBars.firstMatch, message, in: app)
        checkStartsBelow(message, app.staticTexts["Priya"].firstMatch, name: "Signal-NewChatInfo", in: app)
    }
    
    func testPhotosAndFilesWithoutAConnection() {
        let (app, message) = openChatInfo("chat_offline", spoken: "WhatsApp, No signal", message: "No signal")
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Photos and files")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        let photos = app.buttons["Photos and videos"].firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 10))
        checkIsBelow(app.navigationBars.firstMatch, message, in: app)
        checkStartsBelow(message, photos, name: "Signal-Media", in: app)
        let files = app.buttons["Files"].firstMatch
        XCTAssertTrue(files.isHittable)
        files.tap()
        XCTAssertTrue(becomesTrue { files.isSelected })
    }
    
    func testASheetOverTheNameWithoutAConnection() {
        checkSheet("chat_offline", spoken: "WhatsApp, No signal", message: "No signal")
    }
    
    func testASheetOverTheNameWhileTheServerDoesNotAnswer() {
        checkSheet("chat_unreachable", spoken: "WhatsApp, Server unreachable", message: "Server unreachable")
    }
    
    /// A file opens in the same page as a photo, over everything.
    func testAPhotoOrFileInFullWithoutAConnection() {
        let app = open("chat_offline", chat: "files")
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue(within: 15) { title.label.hasSuffix("WhatsApp, No signal") }, title.label)
        let message = app.staticTexts["No signal"].firstMatch
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        // Element calls every file "File", without its name. This is the user's own, which stands at the right.
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Sam, File")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        file.coordinate(withNormalizedOffset: .init(dx: 1, dy: 0.5)).withOffset(.init(dx: -90, dy: 0)).tap()
        let info = app.buttons["Info"]
        XCTAssertTrue(info.waitForExistence(timeout: 10))
        checkIsBelow(info, message, in: app)
        attach(app, "Signal-File")
        
        // A low sheet, which the message stays above.
        let place = message.frame
        info.tap()
        let details = app.navigationBars["File info"]
        XCTAssertTrue(details.waitForExistence(timeout: 10))
        // Until the sheet stands, and the message has looked for its place again.
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Signal-File-Info")
        XCTAssertEqual(message.frame.minY, place.minY, accuracy: 2)
        XCTAssertLessThan(message.frame.maxY, details.frame.minY)
    }
    
    // MARK: - The server doesn't answer
    
    /// The chat has a pinned message, which nothing may lie over either.
    func testAServerThatDoesNotAnswerInLightMode() {
        checkTrouble("chat_unreachable", spoken: "WhatsApp, Server unreachable", message: "Server unreachable", isDark: false)
    }
    
    func testAServerThatDoesNotAnswerInDarkMode() {
        checkTrouble("chat_unreachable", spoken: "WhatsApp, Server unreachable", message: "Server unreachable", isDark: true)
    }
    
    /// At the largest text size that isn't one of those for accessibility.
    func testAServerThatDoesNotAnswerWithALongNameInLightMode() {
        checkTrouble("chat_unreachable_long_name", spoken: "WhatsApp, Server unreachable", message: "Server unreachable", isDark: false, textSize: "XXXL")
    }
    
    func testAServerThatDoesNotAnswerWithALongNameInDarkMode() {
        checkTrouble("chat_unreachable_long_name", spoken: "WhatsApp, Server unreachable", message: "Server unreachable", isDark: true, textSize: "XXXL")
    }
    
    // MARK: - Catching up
    
    func testCatchingUp() {
        checkTrouble("chat_syncing", spoken: "WhatsApp, Syncing", message: "Syncing", isDark: false)
    }
    
    // MARK: - Today's look
    
    /// Also shows that these tests can find Element's message where it is.
    func testTodaysLookKeepsElementsMessage() {
        let app = open("chat_offline", hasNewLook: false)
        XCTAssertTrue(app.staticTexts["Offline"].firstMatch.waitForExistence(timeout: 20))
        // Until the chat stands.
        Thread.sleep(forTimeInterval: 3)
        attach(app, "Signal-Today")
        XCTAssertTrue(app.staticTexts["Offline"].firstMatch.exists)
        XCTAssertFalse(findTitle(in: app).label.contains("No signal"))
    }
    
    // MARK: - Helpers
    
    /// Looks once all has settled, as Element's message may show for a moment while the app starts.
    @discardableResult
    private func checkTrouble(_ screen: String, spoken: String, message: String, isDark: Bool, textSize: String = "L") -> XCUIElement {
        let app = open(screen, isDark: isDark, textSize: textSize)
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue(within: 15) { title.label.hasSuffix(", \(spoken)") }, title.label)
        XCTAssertTrue(title.label.hasPrefix("Priya"), title.label)
        Thread.sleep(forTimeInterval: 3)
        attach(app, "Signal-\(screen)-\(isDark ? "Dark" : "Light")")
        XCTAssertTrue(title.label.hasSuffix(", \(spoken)"), title.label)
        XCTAssertFalse(app.staticTexts[message].firstMatch.exists)
        return title
    }
    
    private func checkChatInfo(_ screen: String, spoken: String, message: String) {
        let app = open(screen)
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue(within: 15) { title.label.hasSuffix(spoken) }, title.label)
        let message = app.staticTexts[message].firstMatch
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        title.tap()
        checkIsBelow(app.navigationBars.firstMatch, message, in: app)
        attach(app, "Signal-\(screen)-ChatInfo")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 10))
        XCTAssertTrue(findTitle(in: app).label.hasSuffix(spoken))
    }
    
    /// Chat info in the new look, opened from the chat.
    private func openChatInfo(_ screen: String, spoken: String, message: String) -> (app: XCUIApplication, message: XCUIElement) {
        let app = open(screen, hasNewChatInfo: true)
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue(within: 15) { title.label.hasSuffix(spoken) }, title.label)
        let message = app.staticTexts[message].firstMatch
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        title.tap()
        XCTAssertTrue(app.staticTexts["Chat info"].firstMatch.waitForExistence(timeout: 10))
        return (app, message)
    }
    
    /// What the page starts with stands below the message.
    private func checkStartsBelow(_ message: XCUIElement, _ first: XCUIElement, name: String, in app: XCUIApplication) {
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let isBelow = becomesTrue { first.frame.minY >= message.frame.maxY - 0.5 }
        attach(app, name)
        XCTAssertTrue(isBelow, "\(message.frame) is over \(first.frame)")
    }
    
    /// Ask Witly about the chat is a sheet over nearly all of the screen.
    private func checkSheet(_ screen: String, spoken: String, message: String) {
        let app = open(screen)
        let title = findTitle(in: app)
        XCTAssertTrue(becomesTrue(within: 15) { title.label.hasSuffix(spoken) }, title.label)
        let message = app.staticTexts[message].firstMatch
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        app.buttons["Chat options"].firstMatch.tap()
        let ask = app.buttons["Ask about this chat"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        ask.tap()
        // The buttons beside the title, which are as high as the sheet's own bar.
        checkIsBelow(app.buttons["New question"].firstMatch, message, in: app)
        attach(app, "Signal-\(screen)-Sheet")
        // The first thing on the page, which makes room for the message.
        let back = app.buttons["Back to Priya"].firstMatch
        XCTAssertTrue(becomesTrue { back.frame.minY >= message.frame.maxY - 0.5 }, "\(message.frame) is over \(back.frame)")
        XCTAssertTrue(back.isHittable)
        back.tap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 10))
    }
    
    /// The message covers no title, name or date, and stands in the middle.
    private func checkIsBelow(_ bar: XCUIElement, _ message: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertTrue(becomesTrue { message.frame.minY >= bar.frame.maxY }, "\(message.frame) is over \(bar.frame)")
        XCTAssertLessThan(message.frame.minY, bar.frame.maxY + 60)
        XCTAssertEqual(message.frame.midX, app.frame.midX, accuracy: 2)
    }
    
    /// The name with what stands under it, as VoiceOver reads it.
    private func findTitle(in app: XCUIApplication) -> XCUIElement {
        let title = app.descendants(matching: .any)[A11yIdentifiers.roomScreen.name].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        return title
    }
    
    private func open(_ screen: String, hasNewLook: Bool = true, hasNewChatInfo: Bool = false, isDark: Bool = false, textSize: String = "L", chat: String? = nil, later: TimeInterval? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": isDark ? "1" : "0"]
        if hasNewLook {
            for name in ["WITLY_LOOK", "WITLY_IDEA_CARD", "WITLY_INBOX", "WITLY_BAR", "WITLY_ASK"] {
                app.launchEnvironment[name] = "1"
            }
        }
        if hasNewChatInfo {
            app.launchEnvironment["WITLY_CHAT_INFO"] = "1"
        }
        if let chat {
            app.launchEnvironment["WITLY_CHAT"] = chat
        }
        if let later {
            app.launchEnvironment["WITLY_LATER"] = "\(later)"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(textSize)"]
        app.launch()
        return app
    }
    
    private func becomesTrue(within seconds: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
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
