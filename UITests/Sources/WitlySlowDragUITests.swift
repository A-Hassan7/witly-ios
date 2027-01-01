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
        case extraLarge = "UICTContentSizeCategoryXL"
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
        /// Scrolled to its end first. A button that is half under the fade can be found, but takes no tap.
        var isAtItsEnd = false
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
    
    // MARK: - What Witly knows
    
    /// It only unfolds the rest of the list, and is gone then.
    func testShowAllBeforeForget() {
        checkShowAll(isNewLook: true)
    }
    
    func testShowAllBeforeForgetInTodaysLook() {
        checkShowAll(isNewLook: false)
    }
    
    func testForgetChat() {
        let page = Sheet(screen: "knowsPerson", title: "Priya", environment: ["WITLY_SHEET": "1"])
        checkSlowDrag(page, from: "Forget everything from this chat", opens: "Forget everything from your chat")
        checkTap(page, on: "Forget everything from this chat", opens: "Forget everything from your chat")
    }
    
    // MARK: - A message
    
    /// Not Priya: the message comes from that chat, so the page leaves it out.
    func testChooseAChatToForwardTo() {
        let page = Sheet(screen: "message-forward", title: "Choose chats", environment: ["WITLY_SHEET": "1"])
        checkSlowDrag(page, from: "Mum", opens: "Send · 1")
        checkTap(page, on: "Mum", opens: "Send · 1")
    }
    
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
    
    /// At the usual size the buttons scroll only on an iPhone as small as the SE.
    func testLogOutAtUsualSizes() {
        for size in [Size.usual, .extraLarge] {
            checkSlowDrag(.init(screen: "logOutOnlyDevice", title: "Do you have your recovery code?", size: size), from: "Log out")
        }
    }
    
    /// It asks once more, over the page.
    func testResetOfTheEncryption() {
        for size in [Size.usual, .extraLarge] {
            checkSlowDrag(.init(screen: "encryptionReset", title: "Can't confirm?", size: size), from: "Continue")
        }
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
    
    // MARK: - Pages with their buttons at the lower edge, which scroll with large text
    
    func testStartOverWhileAnAppIsConnected() {
        let page = Sheet(screen: "connect", title: "Approve the login on Instagram", environment: ["WITLY_CONNECT": "instagramWaiting"], size: .largest)
        checkSlowDrag(page, from: "Start over")
    }
    
    /// At the usual size there is little or nothing to scroll, so only the finger moves.
    func testSaveANewRecoveryCode() {
        for size in [Size.usual, .largest] {
            var page = Self.newCode
            page.size = size
            checkSlowDrag(page, from: "Save recovery code")
        }
    }
    
    /// Also after a press of nearly a second, which a tap gesture wouldn't notice.
    func testContinueAfterANewRecoveryCodeWasSaved() {
        for duration in [0.1, 0.9] {
            let app = open(Self.newCode)
            let save = button("Save recovery code", in: app)
            let next = button("Continue", in: app)
            scrollTo(save, in: app)
            XCTAssertFalse(next.isEnabled)
            save.press(forDuration: duration)
            Thread.sleep(forTimeInterval: 3)
            attach(app, "newRecoveryCode-Share-\(duration)")
            XCTAssertFalse(save.exists && save.isHittable, "The page to share has to open")
            let close = app.buttons["Close"].firstMatch
            if close.exists, close.isHittable {
                close.tap()
            } else {
                app.swipeDown(velocity: .fast)
            }
            Thread.sleep(forTimeInterval: 2)
            attach(app, "newRecoveryCode-Saved-\(duration)")
            XCTAssertTrue(next.waitForExistence(timeout: 5) && next.isEnabled, "Continue stays grey")
        }
    }
    
    /// On an iPhone as small as the SE it takes a pull at the usual size too. It would confirm a device that nobody has compared.
    func testTheyMatch() {
        for size in [Size.usual, .largest] {
            let page = Sheet(screen: "compareEmojis", title: "Compare emojis", size: size, distances: [40, -40, 20, -20])
            checkSlowDrag(page, from: "They match")
        }
    }
    
    func testTheyMatchTap() {
        checkTap(.init(screen: "compareEmojis", title: "Compare emojis"), on: "They match")
    }
    
    /// It opens with the keyboard, right below the button.
    func testResetIdentity() {
        let page = Sheet(screen: "encryptionResetPassword", title: "Enter your account password", distances: [20, -20, -40])
        checkSlowDrag(page, from: "Reset identity")
        checkTap(page, on: "Reset identity")
    }
    
    func testNoteAboutCaptions() {
        let sheet = Sheet(screen: "question-captions", title: "Captions might not be visible")
        checkSlowDrag(sheet, from: "OK")
        checkTap(sheet, on: "OK")
    }
    
    func testPlusMenu() {
        let sheet = Sheet(screen: "plus-own", title: "Send to Flat 4")
        checkSlowDrag(sheet, from: "File")
        checkSlowDrag(sheet, from: "Camera")
        checkTap(sheet, on: "File")
    }
    
    // MARK: - Past questions of Ask Witly
    
    /// It is a page, and no sheet.
    func testPastQuestions() {
        let page = Sheet(screen: "ask-past", title: "Past questions")
        checkSlowDrag(page, from: "Delete question", opens: "Delete this question?")
        checkSlowDrag(page, from: "Delete all questions and answers", opens: "Delete all questions and answers?")
    }
    
    func testPastQuestionsTap() {
        let page = Sheet(screen: "ask-past", title: "Past questions")
        checkTap(page, on: "Delete question", opens: "Delete this question?")
        checkTap(page, on: "Delete all questions and answers", opens: "Delete all questions and answers?")
    }
    
    // MARK: - Today's look: the panel
    
    /// These make new replies at once, which costs credits.
    func testSuggestions() {
        checkSlowDrag(Self.panel, from: "Make new ones", opens: Self.nextRound)
        checkSlowDrag(Self.panel, from: "Back to suggestions for this chat", opens: Self.nextRound)
    }
    
    func testSuggestionsTap() {
        checkTap(Self.panel, on: "Make new ones", opens: Self.nextRound)
        checkTap(Self.panel, on: "Back to suggestions for this chat", opens: Self.nextRound)
    }
    
    /// It goes into the message field, and the panel closes.
    func testSuggestionToPick() {
        let reply = "six minutes. someone warn the neighbours"
        checkSlowDrag(Self.panel, from: reply)
        checkTap(Self.panel, on: reply)
    }
    
    // MARK: - Today's look: Ask Witly
    
    /// It asks at once, which costs credits.
    func testExampleQuestion() {
        let sheet = Sheet(screen: "today-ask", title: "Ask anything, your chats included", environment: Self.today)
        checkSlowDrag(sheet, from: Self.example)
        checkTap(sheet, on: Self.example)
    }
    
    func testReferencesOfAnAnswer() {
        checkAnswer(from: "Show references")
    }
    
    func testCopyAnAnswer() {
        checkAnswer(from: "Copy")
    }
    
    // MARK: - Today's look: making something
    
    /// Costs credits.
    func testMakeInTheTool() {
        checkSlowDrag(Self.tool, from: "Make video")
        checkTap(Self.tool, on: "Make video")
    }
    
    /// A tap gesture around the switch can keep it from taking taps.
    func testSwitchInTheToolTap() {
        checkTap(Self.tool, on: "Picture", opens: "Make picture")
    }
    
    func testSwitchInAConversationTap() {
        let sheet = Sheet(screen: "today-ask-tool", title: "Description", environment: Self.today, opener: Self.example)
        checkTap(sheet, on: "Video", opens: "Make video")
    }
    
    /// A video has one photo, so another one can be added once it is gone.
    func testRemovePhotoInTheTool() {
        var tool = Self.tool
        // The button is small.
        tool.distances = [20, -20]
        checkSlowDrag(tool, from: "Remove photo", opens: "Add photo")
        checkTap(tool, on: "Remove photo", opens: "Add photo")
    }
    
    /// Costs credits. "In space" fills in what to make.
    func testMakeFromAPhoto() {
        let sheet = Sheet(screen: "today-photo", title: "By making this you agree to", environment: Self.today, opener: "In space")
        checkSlowDrag(sheet, from: "Make picture")
        checkTap(sheet, on: "Make picture")
    }
    
    func testHowPhotosAreUsed() {
        let line = "By making this you agree to how this is used"
        checkSlowDrag(Self.tool, from: line, opens: "How this is used")
        checkTap(Self.tool, on: line, opens: "How this is used")
    }
    
    // MARK: - Today's look: a creation
    
    func testOpenACreation() {
        let sheet = Sheet(screen: "today-creations", title: "Kept for 7 days.", environment: Self.today)
        checkSlowDrag(sheet, from: "Picture", opens: "Gone in")
        checkTap(sheet, on: "Picture", opens: "Gone in")
    }
    
    func testSendACreation() {
        checkSlowDrag(Self.creation, from: "Send to Priya")
        checkTap(Self.creation, on: "Send to Priya")
    }
    
    func testDeleteACreation() {
        checkSlowDrag(Self.creation, from: "Delete", opens: "Delete this for good?")
        checkTap(Self.creation, on: "Delete", opens: "Delete this for good?")
    }
    
    /// It deletes what is being made at once.
    func testCancelACreation() {
        let sheet = Sheet(screen: "today-creation-making", title: "Usually about 3 minutes.", environment: Self.today)
        checkSlowDrag(sheet, from: "Cancel")
        checkTap(sheet, on: "Cancel")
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
                         distances: [20, -20])
        checkSlowDrag(pill, from: title)
        // The narrowest of them is as wide as it is high.
        pill.isSideways = true
        checkSlowDrag(pill, from: title)
    }
    
    /// At the accessibility sizes the buttons of Off are in what scrolls. Nothing real is turned off.
    func testTurningOffWithLargeText() {
        checkSlowDrag(Self.turningOff, from: "Turn off and delete")
        checkSlowDrag(Self.turningOff, from: "Keep Witly on")
    }
    
    func testTurningOffWithLargeTextTap() {
        checkTap(Self.turningOff, on: "Turn off and delete")
        checkTap(Self.turningOff, on: "Keep Witly on")
    }
    
    // MARK: - Helpers
    
    private static let turningOff = Sheet(screen: "knowsTurnOff", title: "Turn Witly off in this chat?", size: .accessibility, isAtItsEnd: true)
    private static let newCode = Sheet(screen: "newRecoveryCode", title: "Save your recovery code somewhere safe", size: .largest)
    private static let today = ["WITLY_REDESIGN": "0"]
    private static let panel = Sheet(screen: "today-panel", title: "Suggestions for", environment: today)
    /// The second round of the made-up panel always fails.
    private static let nextRound = "Couldn't get suggestions"
    private static let example = "What plans do I have this weekend?"
    private static let tool = Sheet(screen: "today-tool", title: "Description", environment: today)
    private static let creation = Sheet(screen: "today-creation", title: "Gone in", environment: today)
    private static let deletion = Sheet(screen: "message", title: "Delete for everyone?", environment: ["WITLY_MESSAGE": "own", "WITLY_MESSAGE_MENU": "1"],
                                        opener: "Delete for everyone")
    private static let removal = Sheet(screen: "message", title: "Remove message?", environment: ["WITLY_MESSAGE": "own", "WITLY_MESSAGE_MENU": "0"],
                                       opener: "Remove message")
    
    private func checkShowAll(isNewLook: Bool) {
        let sheet = Sheet(screen: "knowsForget", title: "Forget this?", environment: ["WITLY_KNOWS": isNewLook ? "1" : "0"])
        checkSlowDrag(sheet, from: "Show all 4", opens: "2 lines about you")
        checkTap(sheet, on: "Show all 4", opens: "2 lines about you")
    }
    
    /// The button has another name once it is pressed.
    private func checkAnswer(from title: String) {
        let sheet = Sheet(screen: "today-ask", title: title, environment: Self.today, opener: Self.example)
        checkSlowDrag(sheet, from: title)
        checkTap(sheet, on: title)
    }
    
    /// Every way takes a second. A tap gesture stops only those of half a second or less.
    /// - Parameters:
    ///   - sheet: Has the button.
    ///   - title: Of the button.
    ///   - result: The start of a line that is only there once the button was pressed, if the sheet stays open then.
    private func checkSlowDrag(_ sheet: Sheet, from title: String, opens result: String? = nil) {
        var app: XCUIApplication?
        for distance in sheet.distances {
            let current = app ?? open(sheet)
            app = current
            let button = button(title, in: current)
            scrollTo(button, by: distance, in: current)
            guard isOpen(sheet, in: current), hasRoom(for: distance, from: button, in: current) else {
                attach(current, "\(sheet.screen)-\(title)-Missing")
                XCTFail("\(title) can't be reached, or there is no room to move by \(Int(distance)) points from it")
                return
            }
            let start = button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(sheet.isSideways ? .init(dx: distance, dy: 0) : .init(dx: 0, dy: distance)), withVelocity: .init(abs(distance)),
                        thenHoldForDuration: 0)
            // What it does can come a moment after the sheet has gone.
            Thread.sleep(forTimeInterval: 1.5)
            attach(current, "\(sheet.screen)-\(title)-\(Int(distance))")
            if !isOpen(sheet, in: current) || !button.exists || !button.isHittable || result.map({ line($0, in: current).exists }) == true {
                XCTFail("Moving by \(Int(distance)) points pressed \(title) in \(sheet.screen)")
                // The next distance needs a new one.
                app = nil
            }
        }
    }
    
    private func checkTap(_ sheet: Sheet, on title: String, opens result: String? = nil) {
        let app = open(sheet)
        let button = button(title, in: app)
        scrollTo(button, in: app)
        guard isOpen(sheet, in: app), button.isHittable else {
            attach(app, "\(sheet.screen)-\(title)-Missing")
            XCTFail("\(title) can't be reached")
            return
        }
        button.tap()
        let hasWorked = if let result {
            line(result, in: app).waitForExistence(timeout: 5)
        } else {
            line(of: sheet, in: app).waitForNonExistence(timeout: 5)
        }
        XCTAssertTrue(hasWorked, "\(title) did nothing in \(sheet.screen)")
        attach(app, "\(sheet.screen)-\(title)-Tap")
    }
    
    private func isOpen(_ sheet: Sheet, in app: XCUIApplication) -> Bool {
        line(of: sheet, in: app).exists
    }
    
    /// A title is a text, or a part of a button.
    private func line(of sheet: Sheet, in app: XCUIApplication) -> XCUIElement {
        line(sheet.title, in: app)
    }
    
    private func line(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }
    
    /// Quickly, which presses nothing.
    /// - Parameter distance: How far a finger then moves from the middle of the button.
    private func scrollTo(_ button: XCUIElement, by distance: CGFloat = 0, in app: XCUIApplication) {
        for _ in 0..<4 where !hasRoom(for: distance, from: button, in: app) {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
        }
    }
    
    /// A button can be half below the lower edge. A finger that leaves the screen after a few points has hardly moved, and presses it.
    private func hasRoom(for distance: CGFloat, from button: XCUIElement, in app: XCUIApplication) -> Bool {
        guard button.isHittable else { return false }
        guard distance != 0 else { return true }
        let screen = app.windows.firstMatch.frame
        let start = button.frame.midY
        guard start > screen.minY, start < screen.maxY else { return false }
        let end = min(max(start + distance, screen.minY), screen.maxY)
        // Twice what a finger may move in a press.
        return abs(end - start) >= 20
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
        // Until the sheet stands and takes taps.
        Thread.sleep(forTimeInterval: 1.5)
        let question = app.alerts.firstMatch
        if question.exists {
            XCTAssertTrue(question.waitUntilItTakesAnswers())
        }
        if sheet.isAtItsEnd {
            for _ in 0..<2 {
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
            }
        }
        return app
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
