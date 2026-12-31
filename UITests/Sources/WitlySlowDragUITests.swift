//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Small sheets that ask something, and the menu of a held chat, at sizes where nothing scrolls. A finger that slowly pulls at the sheet
/// is still over the button it started on when it lifts, and must not press it. `WitlySlowScrollUITests` has what scrolls with the
/// largest text. Run it on an iPhone.
@MainActor
final class WitlySlowDragUITests: XCTestCase {
    private enum Size: String {
        case usual = "UICTContentSizeCategoryL"
        /// The largest that isn't an accessibility size.
        case largest = "UICTContentSizeCategoryXXXL"
        /// The smallest accessibility size, where Element's question before a log-out has its buttons in what scrolls.
        case accessibility = "UICTContentSizeCategoryAccessibilityM"
    }
    
    /// Something with buttons that goes once one of them is pressed.
    private struct Sheet {
        let screen: String
        /// The start of a line that is only there.
        let title: String
        var environment = [String: String]()
        /// Pressed first, to open it.
        var opener: String?
        var size = Size.usual
        var distances: [CGFloat] = [40, -40]
        var isSideways = false
    }
    
    // MARK: - Requests and invitations
    
    func testJoin() {
        let sheet = Sheet(screen: "requests_join", title: "Join Park run?")
        checkSlowDrag(sheet, from: "Decline")
        checkSlowDrag(sheet, from: "Accept")
        checkSlowDrag(sheet, from: "Cancel")
    }
    
    func testJoinTap() {
        let sheet = Sheet(screen: "requests_join", title: "Join Park run?")
        checkTap(sheet, on: "Decline")
        checkTap(sheet, on: "Accept")
        checkTap(sheet, on: "Cancel")
    }
    
    func testChatWithSomebody() {
        let sheet = Sheet(screen: "requests_chat", title: "Chat with Nina?")
        checkSlowDrag(sheet, from: "Decline")
        checkSlowDrag(sheet, from: "Accept")
    }
    
    func testAnswer() {
        let sheet = Sheet(screen: "requests_answer", title: "Answer this request?")
        checkSlowDrag(sheet, from: "Answer")
        checkSlowDrag(sheet, from: "Cancel")
        checkTap(sheet, on: "Answer")
    }
    
    // MARK: - A device
    
    func testSignOutOfADevice() {
        let sheet = Sheet(screen: "devicesSignOut", title: "Sign out iPad Air?")
        checkSlowDrag(sheet, from: "Sign out")
        checkSlowDrag(sheet, from: "Cancel")
        checkTap(sheet, on: "Cancel")
    }
    
    /// The server gets the question, so the button says something else.
    func testSignOutOfADeviceTap() {
        let app = open(.init(screen: "devicesSignOut", title: "Sign out iPad Air?"))
        // Exactly this: a line of the page behind can end with the same words.
        let button = app.buttons["Sign out"].firstMatch
        XCTAssertTrue(button.isHittable)
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }
    
    // MARK: - Turn Witly off
    
    /// On made-up data, where nothing is deleted.
    func testTurnWitlyOff() {
        let sheet = Sheet(screen: "in-chat-turn-off", title: "Turn Witly off in this chat?")
        checkSlowDrag(sheet, from: "Turn off and delete")
        checkSlowDrag(sheet, from: "Keep Witly on")
    }
    
    func testTurnWitlyOffTap() {
        let sheet = Sheet(screen: "in-chat-turn-off", title: "Turn Witly off in this chat?")
        checkTap(sheet, on: "Keep Witly on")
        checkTap(sheet, on: "Turn off and delete")
    }
    
    // MARK: - A message
    
    /// The new menu asks in an alert, whose buttons are beside each other.
    func testDeleteForEveryone() {
        checkSlowDrag(Self.deletion, from: "Delete")
        checkSlowDrag(Self.deletion, from: "Cancel")
    }
    
    func testDeleteForEveryoneTap() {
        checkTap(Self.deletion, on: "Delete")
        checkTap(Self.deletion, on: "Cancel")
    }
    
    /// Today's menu keeps the page of Element's.
    func testRemoveMessage() {
        checkSlowDrag(Self.removal, from: "Remove")
        checkSlowDrag(Self.removal, from: "Cancel")
    }
    
    func testRemoveMessageTap() {
        checkTap(Self.removal, on: "Remove")
        checkTap(Self.removal, on: "Cancel")
    }
    
    // MARK: - Questions of Element's
    
    func testInvite() {
        let sheet = Sheet(screen: "question-invite", title: "Send invite?")
        checkSlowDrag(sheet, from: "Send invite")
        checkSlowDrag(sheet, from: "Cancel")
        checkTap(sheet, on: "Send invite")
    }
    
    func testRemoveFile() {
        let sheet = Sheet(screen: "question-remove-file", title: "Delete file?")
        checkSlowDrag(sheet, from: "Remove")
        checkSlowDrag(sheet, from: "Cancel")
        checkTap(sheet, on: "Cancel")
    }
    
    func testMessageNotSent() {
        let sheet = Sheet(screen: "question-not-sent", title: "Your message was not sent")
        checkSlowDrag(sheet, from: "Cancel for now")
        checkTap(sheet, on: "Cancel for now")
    }
    
    func testLogOutWithLargeText() {
        let sheet = Sheet(screen: "logOutOnlyDevice", title: "Do you have your recovery code?", size: .accessibility)
        checkSlowDrag(sheet, from: "Log out")
        checkTap(sheet, on: "Log out")
    }
    
    // MARK: - Your creation
    
    /// This one sends to the chat at once. The page is as high as the screen, and it moves with the finger.
    func testYourCreation() {
        let sheet = Sheet(screen: "creation-page-sheet", title: "Your creation", environment: ["WITLY_MAKE": "1"])
        checkSlowDrag(sheet, from: "Send to Priya")
        checkTap(sheet, on: "Send to Priya")
    }
    
    // MARK: - The page Make
    
    func testMakePageReady() {
        let ready = Sheet(screen: "make-page", title: "Meme ready", environment: ["WITLY_MAKE": "1"])
        checkSlowDrag(ready, from: "Send to Priya")
        checkTap(ready, on: "Send to Priya")
    }
    
    func testMakePageMaking() {
        let making = Sheet(screen: "make-page-making", title: "Making your picture", environment: ["WITLY_MAKE": "1"])
        checkSlowDrag(making, from: "Stop making")
        checkTap(making, on: "Stop making")
    }
    
    // MARK: - Make
    
    /// Make stands below what scrolls, and the sheet follows the finger. The made-up server says no to every order, and the sheet stays and
    /// says so. That is how an order shows here.
    func testMake() {
        let app = open(.init(screen: "make", title: "Make a meme"))
        let make = app.buttons["witly-make-order"].firstMatch
        let answer = app.descendants(matching: .any)["witly-make-news"].firstMatch
        for distance in [20, -20, 40, -40] as [CGFloat] {
            XCTAssertTrue(make.isHittable)
            let start = make.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: distance)), withVelocity: .init(abs(distance)),
                        thenHoldForDuration: 0)
            let isOrdered = answer.waitForExistence(timeout: 2)
            attach(app, "make-Make-\(Int(distance))")
            // An answer from before would count for the next distance too.
            guard !isOrdered else { return XCTFail("Moving by \(Int(distance)) points ordered something") }
        }
        make.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "A tap still orders, or this proves nothing.")
        attach(app, "make-Make-Tap")
    }
    
    // MARK: - Other small sheets
    
    func testMenuOfAChat() {
        let menu = Sheet(screen: "chat-menu", title: "Photos and files", environment: ["WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"])
        checkSlowDrag(menu, from: "Chat info")
        checkSlowDrag(menu, from: "Photos and files")
        checkTap(menu, on: "Chat info")
    }
    
    /// It is no sheet, and stands above the message field.
    func testMenuOfAHeldMascot() {
        let menu = Sheet(screen: "chat-moods", title: "Witly in this chat", environment: ["WITLY_MOOD": "held", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"])
        checkSlowDrag(menu, from: "Witly in this chat")
        checkSlowDrag(menu, from: "Ask Witly")
        checkTap(menu, on: "Ask Witly")
    }
    
    /// These ask for ideas, which cost credits.
    func testMenuOfTheMascot() {
        let sheet = Sheet(screen: "chat-moods", title: "Only Witly sees your hint.", environment: ["WITLY_MOOD": "menu", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"])
        checkSlowDrag(sheet, from: "Refresh this idea")
        checkTap(sheet, on: "Refresh this idea")
    }
    
    func testAppsOfTheInbox() {
        let sheet = Sheet(screen: "inbox_apps", title: "Show chats from")
        checkSlowDrag(sheet, from: "WhatsApp")
        checkTap(sheet, on: "WhatsApp")
    }
    
    func testWhatNeedsTheUser() {
        let sheet = Sheet(screen: "boardNeedsSheet", title: "2 things need you")
        checkSlowDrag(sheet, from: "Save recovery code")
        checkTap(sheet, on: "Save recovery code")
    }
    
    func testNoteAboutTesting() {
        let sheet = Sheet(screen: "testingNote", title: "Testing version")
        checkSlowDrag(sheet, from: "Done")
        checkTap(sheet, on: "Done")
    }
    
    // MARK: - The menu of a held chat
    
    /// A line is so high that the finger is still over it, and nothing scrolls yet.
    func testHeldChatWithTheLargestTextThatDoesNotScroll() {
        let menu = Sheet(screen: "inbox_held", title: "Chat info", size: .largest, distances: [34, -34, 60, -60])
        checkSlowDrag(menu, from: "Mute")
        checkTap(menu, on: "Mute")
    }
    
    func testHeldChatAtTheUsualSize() {
        let menu = Sheet(screen: "inbox_held", title: "Chat info", distances: [20, -20])
        checkSlowDrag(menu, from: "Mute")
        checkSlowDrag(menu, from: "Mark as read")
        checkTap(menu, on: "Mark as read")
    }
    
    // MARK: - The pill about what is being made
    
    func testMakingPill() {
        checkPill("creation-making", says: "Making your picture, open in Make")
    }
    
    func testReadyPicture() {
        checkPill("creation-ready", says: "Meme ready, open in Make")
    }
    
    /// This one goes to Make.
    func testTryAgain() {
        checkPill("creation-not-made", says: "Nothing was made, try again in Make")
    }
    
    /// It is 44 high, and a finger that goes up by more than 32 puts it away.
    private func checkPill(_ screen: String, says title: String) {
        var pill = Sheet(screen: screen, title: title, environment: ["WITLY_CREATIONS": "1", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_MAKE": "1"],
                         distances: [18, -18])
        checkSlowDrag(pill, from: title)
        // The narrowest of them is as wide as it is high.
        pill.isSideways = true
        checkSlowDrag(pill, from: title)
    }
    
    // MARK: - Helpers
    
    private static let deletion = Sheet(screen: "message", title: "Delete for everyone?", environment: ["WITLY_MESSAGE": "own", "WITLY_MESSAGE_MENU": "1"],
                                        opener: "Delete for everyone")
    private static let removal = Sheet(screen: "message", title: "Remove message?", environment: ["WITLY_MESSAGE": "own", "WITLY_MESSAGE_MENU": "0"],
                                       opener: "Remove message")
    
    /// Every way takes a second. A tap gesture stops only those of half a second or less.
    private func checkSlowDrag(_ sheet: Sheet, from title: String) {
        var app: XCUIApplication?
        for distance in sheet.distances {
            let current = app ?? open(sheet)
            app = current
            let button = button(title, in: current)
            scrollTo(button, in: current)
            guard isOpen(sheet, in: current), button.isHittable else {
                attach(current, "\(sheet.screen)-\(title)-Missing")
                XCTFail("\(title) can't be reached")
                return
            }
            let start = button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(sheet.isSideways ? .init(dx: distance, dy: 0) : .init(dx: 0, dy: distance)), withVelocity: .init(abs(distance)),
                        thenHoldForDuration: 0)
            // What it does can come a moment after the sheet has gone.
            Thread.sleep(forTimeInterval: 1.5)
            attach(current, "\(sheet.screen)-\(title)-\(Int(distance))")
            if !isOpen(sheet, in: current) || !button.exists || !button.isHittable {
                XCTFail("Moving by \(Int(distance)) points pressed \(title) in \(sheet.screen)")
                // The next distance needs a new one.
                app = nil
            }
        }
    }
    
    private func checkTap(_ sheet: Sheet, on title: String) {
        let app = open(sheet)
        let button = button(title, in: app)
        scrollTo(button, in: app)
        guard isOpen(sheet, in: app), button.isHittable else {
            attach(app, "\(sheet.screen)-\(title)-Missing")
            XCTFail("\(title) can't be reached")
            return
        }
        button.tap()
        XCTAssertTrue(line(of: sheet, in: app).waitForNonExistence(timeout: 5), "\(title) did nothing in \(sheet.screen)")
        attach(app, "\(sheet.screen)-\(title)-Tap")
    }
    
    private func isOpen(_ sheet: Sheet, in app: XCUIApplication) -> Bool {
        line(of: sheet, in: app).exists
    }
    
    /// A title is a text, or a part of a button.
    private func line(of sheet: Sheet, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", sheet.title)).firstMatch
    }
    
    /// Quickly, which presses nothing.
    private func scrollTo(_ button: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !button.isHittable {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
        }
    }
    
    /// Exactly this one goes first, as a line of the page behind can end with the same words. Otherwise a second line of the button
    /// is read out after its title, and an icon can be before it.
    private func button(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let exact = app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        guard !exact.exists else { return exact }
        return app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@ OR label ENDSWITH %@", title, title + ", ", ", " + title)).firstMatch
    }
    
    private func open(_ sheet: Sheet) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": sheet.screen,
                                 "WITLY_INBOX": "1"].merging(sheet.environment) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", sheet.size.rawValue]
        app.launch()
        if let opener = sheet.opener {
            let button = button(opener, in: app)
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            // Until the menu stands.
            Thread.sleep(forTimeInterval: 1)
            if !button.isHittable {
                // Today's menu opens low.
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
            }
            button.tap()
        }
        XCTAssertTrue(line(of: sheet, in: app).waitForExistence(timeout: 20), "\(sheet.screen) didn't open")
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
