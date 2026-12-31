//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Sheets that are as high as their content. **Run it on an iPhone SE (3rd generation) with iOS 27.3**: there the app stopped answering for good
/// when a finger pulled once, slowly, at a sheet with `.scrollBounceBehavior(.basedOnSize)` whose content just fitted: the menu of a message and a
/// creation. It then fails because the app says nothing any more. On iOS 27.0 and on a larger iPhone it passes without the fix too, and proves nothing.
/// The tests for an iPhone on its side are for any iPhone.
@MainActor
final class WitlySheetHeightUITests: XCTestCase {
    private enum Size: String {
        case usual = "UICTContentSizeCategoryL"
        case extraLarge = "UICTContentSizeCategoryXL"
        case extraExtraLarge = "UICTContentSizeCategoryXXL"
        /// The largest that isn't an accessibility size. Both sheets froze with it.
        case extraExtraExtraLarge = "UICTContentSizeCategoryXXXL"
        /// The largest there is.
        case largest = "UICTContentSizeCategoryAccessibilityXXXL"
    }
    
    private struct Sheet {
        let screen: String
        /// Closes the sheet, or opens another one over it.
        let button: String
        var environment = [String: String]()
        /// Pressed first, to open it.
        var opener: String?
    }
    
    private let messageMenu = Sheet(screen: "message", button: "Reply", environment: ["WITLY_MESSAGE": "own", "WITLY_MESSAGE_MENU": "1", "WITLY_MAKE": "1"])
    private let creation = Sheet(screen: "make-page", button: "Send to Priya", environment: ["WITLY_MAKE": "1", "WITLY_CREATIONS": "1"])
    // The three questions before a log-out are one page of Element's. From the top, each has less in it.
    private let onlyDevice = Sheet(screen: "logOutOnlyDevice", button: "Check my recovery code")
    private let noCode = Sheet(screen: "logOutNoCode", button: "Get a recovery code")
    private let removeDevice = Sheet(screen: "question-remove-device", button: "Cancel")
    
    override func setUp() async throws {
        continueAfterFailure = false
        // An app that has stopped can hold up each step for a minute.
        executionTimeAllowance = 300
        XCUIDevice.shared.orientation = .portrait
    }
    
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }
    
    // MARK: - Up and down
    
    func testMessageMenuWithTheLargestText() {
        checkSwipes(messageMenu, size: .largest)
    }
    
    func testMessageMenuWithLargeText() {
        checkSwipes(messageMenu, size: .extraExtraExtraLarge)
    }
    
    func testCreationWithTheLargestText() {
        checkSwipes(creation, size: .largest)
    }
    
    func testCreationWithLargeText() {
        checkSwipes(creation, size: .extraExtraExtraLarge)
    }
    
    /// The menu of the user's own message has other rows, and so another height.
    func testSlowDragsInTheMenuOfAnOwnMessage() {
        checkSlowDrags(messageMenu, size: .extraExtraExtraLarge)
    }
    
    func testSlowDragsInTheMenuOfSomebodysMessage() {
        var menu = messageMenu
        menu.environment["WITLY_MESSAGE"] = "theirs"
        checkSlowDrags(menu, size: .extraExtraExtraLarge)
    }
    
    func testSlowDragsInTheMessageMenuWithTheLargestText() {
        checkSlowDrags(messageMenu, size: .largest)
    }
    
    func testSlowDragsInACreation() {
        checkSlowDrags(creation, size: .extraExtraLarge)
    }
    
    func testSlowDragsInACreationWithLargerText() {
        checkSlowDrags(creation, size: .extraExtraExtraLarge)
    }
    
    /// The Make sheet stopped here at the usual size, as the drag starts on its foot. Nobody saw the others stop, but each had what stopped the
    /// menu of a message and a creation. The size at which the content just fits differs, so each has two.
    func testSlowDragsInOurOtherSheets() {
        checkItAnswersAfterSlowDrags([.init(screen: "make-picture", button: "Popular memes and GIFs", environment: ["WITLY_MAKE": "1"]),
                                      .init(screen: "plus-own", button: "File"),
                                      .init(screen: "chat-menu", button: "Chat info"),
                                      .init(screen: "inbox_apps", button: "WhatsApp")])
    }
    
    /// A finger on the title, on the foot or on the menu over them isn't on the form, and pulled at the sheet itself. That stopped it.
    func testSlowDragsAtWhatStaysInTheMakeSheet() {
        executionTimeAllowance = 600
        let sheet = Sheet(screen: "make-picture", button: "Popular memes and GIFs", environment: ["WITLY_MAKE": "1"])
        for size in [Size.usual, .extraExtraExtraLarge] {
            let app = open(sheet, size: size)
            let title = app.buttons["witly-make-kind"].firstMatch
            let make = app.buttons["witly-make-order"].firstMatch
            let places = [title.frame, make.frame]
            for part in [make, title] {
                let start = part.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                // From the title there is less room above.
                let way = min(300, part.frame.midY - 2)
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -way)), withVelocity: .init(150), thenHoldForDuration: 0)
                Thread.sleep(forTimeInterval: 1)
                XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(size): the sheet doesn't answer")
            }
            XCTAssertEqual(title.frame.minY, places[0].minY, accuracy: 1)
            XCTAssertEqual(make.frame.minY, places[1].minY, accuracy: 1)
            attach(app, "Make-Stays-\(size)")
            
            title.tap()
            let kind = app.buttons["Video"].firstMatch
            XCTAssertTrue(kind.waitForExistence(timeout: 5), "A pull at the title doesn't press it, and a tap does")
            slowDrags(in: app).prefix(2).forEach { $0() }
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(size): the menu doesn't answer")
            XCTAssertTrue(kind.exists, "A pull beside the menu isn't a tap")
            attach(app, "Make-Kinds-\(size)")
        }
    }
    
    /// What stays in its place scrolls for iOS, and a pull down at it still closes the sheet.
    func testPullingDownTheTitleOfTheMakeSheetClosesIt() {
        let app = open(.init(screen: "make-picture", button: "Popular memes and GIFs", environment: ["WITLY_MAKE": "1"]), size: .usual)
        let title = app.buttons["witly-make-kind"].firstMatch
        let start = title.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        // Far enough for a sheet of full height.
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 480)))
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "Pulling it down has to close it")
    }
    
    func testSlowDragsInOurQuestions() {
        checkItAnswersAfterSlowDrags([.init(screen: "requests_join", button: "Accept"),
                                      .init(screen: "boardNeedsSheet", button: "Save recovery code"),
                                      .init(screen: "testingNote", button: "Done"),
                                      .init(screen: "devicesSignOut", button: "Cancel")])
    }
    
    func testSlowDragsInQuestionsOfElements() {
        checkItAnswersAfterSlowDrags([.init(screen: "question-invite", button: "Cancel"),
                                      .init(screen: "question-remove-file", button: "Cancel"),
                                      .init(screen: "question-not-sent", button: "Cancel for now")])
    }
    
    // One page of Element's in three modes, with a navigation bar and buttons at the lower edge. It stopped the app at large text sizes while its
    // buttons stayed in place, the sooner the more is in it. Now they scroll with the rest (`WitlyDialogButtons`), so each mode has all sizes.
    
    func testSlowDragsInTheLogOutFromTheOnlyDevice() {
        checkItAnswersAfterSlowDrags([onlyDevice], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    func testSlowDragsInTheLogOutWithoutACode() {
        checkItAnswersAfterSlowDrags([noCode], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    func testSlowDragsInRemoveThisDevice() {
        checkItAnswersAfterSlowDrags([removeDevice], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    /// The same layout in large sheets without `witlySheetHeight`. Nobody saw one of these stop, and only the first was tried before.
    func testSlowDragsInALargeSheetOfElements() {
        checkItAnswersAfterSlowDrags([.init(screen: "logOutCodeChecked", button: "Log out")], sizes: [.usual, .extraExtraLarge, .largest])
    }
    
    func testSlowDragsInANewRecoveryCode() {
        checkItAnswersAfterSlowDrags([.init(screen: "newRecoveryCode", button: "Continue")], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    func testSlowDragsInTheResetOfTheEncryption() {
        checkItAnswersAfterSlowDrags([.init(screen: "encryptionReset", button: "Continue")], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    /// Where a code is typed in, before the keyboard is open.
    func testSlowDragsWhereACodeIsEntered() {
        checkItAnswersAfterSlowDrags([.init(screen: "enterRecoveryCode", button: "Confirm")], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    /// Its button stays in place at every size but the accessibility ones. It is a full page, where nobody saw the app stop.
    func testSlowDragsInTheLockPage() {
        checkItAnswersAfterSlowDrags([.init(screen: "enterPIN", button: "Forgot PIN?")], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    // MARK: - With the keyboard open
    
    func testTheRecoveryCodeAndItsButtonShowAboveTheKeyboard() throws {
        try checkTheKeyboard(.init(screen: "enterRecoveryCode", button: "Confirm"))
    }
    
    func testThePasswordAndItsButtonShowAboveTheKeyboard() throws {
        try checkTheKeyboard(.init(screen: "encryptionResetPassword", button: "Reset identity"))
    }
    
    func testTheNumberAndItsButtonShowAboveTheKeyboard() throws {
        try checkTheKeyboard(.init(screen: "connect", button: "Send me a code", environment: ["WITLY_CONNECT": "whatsAppNumber"]))
    }
    
    /// The first of its two fields.
    func testTheNameAndTheButtonShowAboveTheKeyboard() throws {
        try checkTheKeyboard(.init(screen: "connect", button: "Log in", environment: ["WITLY_CONNECT": "instagramLogin"]))
    }
    
    /// "Next" on the keyboard moves the cursor to the second field, and all of that shows with the button below it.
    func testNextGoesToThePasswordWhichShowsAboveTheKeyboard() throws {
        executionTimeAllowance = 600
        for size in [Size.usual, .extraLarge, .extraExtraExtraLarge, .largest] {
            let app = open(.init(screen: "connect", button: "Log in", environment: ["WITLY_CONNECT": "instagramLogin"]), size: size)
            let field = app.textFields.firstMatch
            let password = app.secureTextFields.firstMatch
            let keyboard = app.keyboards.firstMatch
            for _ in 0..<4 where !field.isHittable {
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
            }
            field.tap()
            try XCTSkipUnless(keyboard.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
            field.typeText("nina")
            // Until the page has scrolled.
            Thread.sleep(forTimeInterval: 1)
            
            // On some iPhones the key only has a sign on it. A new line does the same.
            let next = app.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'next' OR identifier ==[c] 'next'")).firstMatch
            if next.exists, next.isHittable {
                next.tap()
            } else {
                field.typeText("\n")
            }
            let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: password)
            XCTAssertEqual(XCTWaiter().wait(for: [hasCursor], timeout: 5), .completed, "\(size): the cursor isn't in the password field")
            Thread.sleep(forTimeInterval: 2)
            attach(app, "connect-\(size)-Next")
            
            XCTAssertTrue(keyboard.exists, "\(size): the keyboard has gone")
            let bar = app.navigationBars.firstMatch
            let button = button("Log in", in: app)
            // The text of the field has 11 points of its background above and below it.
            let whole = password.frame.insetBy(dx: 0, dy: -11)
            XCTAssertGreaterThanOrEqual(whole.minY, (bar.exists ? bar.frame.maxY : 20) - 0.5, "\(size): the password field is above what shows")
            XCTAssertLessThanOrEqual(whole.maxY, keyboard.frame.minY + 0.5, "\(size): the keyboard covers the password field")
            XCTAssertLessThanOrEqual(whole.maxY, button.frame.minY + 0.5, "\(size): the button covers the password field")
            XCTAssertLessThanOrEqual(button.frame.maxY, keyboard.frame.minY + 0.5, "\(size): the keyboard covers the button")
            
            app.typeText("abc")
            XCTAssertEqual((password.value as? String)?.count, 3, "\(size): what is typed doesn't go to the password field")
        }
    }
    
    /// What is in a low sheet bounces, and pulling at it still closes the sheet.
    func testPullingDownWhatIsInALowSheetClosesIt() {
        let sheet = Sheet(screen: "plus-own", button: "File")
        let app = open(sheet, size: .usual)
        checkPullingDownCloses(button(sheet.button, in: app), in: app)
    }
    
    func testMakeSheet() {
        checkSwipes(.init(screen: "make-picture", button: "Popular memes and GIFs", environment: ["WITLY_MAKE": "1"]), size: .largest)
    }
    
    func testPlusMenu() {
        checkSwipes(.init(screen: "plus-own", button: "File"), size: .largest)
    }
    
    func testMascotMenu() {
        checkSwipes(.init(screen: "chat-moods", button: "Refresh this idea", environment: ["WITLY_MOOD": "menu", "WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"]),
                    size: .largest)
    }
    
    func testMenuOfAChat() {
        checkSwipes(.init(screen: "chat-menu", button: "Chat info"), size: .largest)
    }
    
    func testAppsOfTheInbox() {
        checkSwipes(.init(screen: "inbox_apps", button: "WhatsApp"), size: .largest)
    }
    
    func testRequest() {
        checkSwipes(.init(screen: "requests_join", button: "Accept"), size: .largest)
    }
    
    func testWhatNeedsTheUser() {
        checkSwipes(.init(screen: "boardNeedsSheet", button: "Save recovery code"), size: .largest)
    }
    
    func testNoteAboutTesting() {
        checkSwipes(.init(screen: "testingNote", button: "Done"), size: .largest)
    }
    
    func testSignOutOfADevice() {
        checkSwipes(.init(screen: "devicesSignOut", button: "Cancel"), size: .largest)
    }
    
    /// Pages of Element's.
    func testRemoveMessage() {
        var sheet = messageMenu
        sheet.opener = "Delete for everyone"
        checkSwipes(.init(screen: sheet.screen, button: "Cancel", environment: sheet.environment, opener: sheet.opener), size: .largest)
    }
    
    func testQuestionsOfElements() {
        checkSwipes(.init(screen: "question-invite", button: "Cancel"), size: .largest)
        checkSwipes(.init(screen: "question-remove-file", button: "Cancel"), size: .largest)
        checkSwipes(.init(screen: "question-not-sent", button: "Cancel for now"), size: .largest)
    }
    
    // MARK: - On its side
    
    func testMessageMenuOnItsSide() {
        for isDark in [false, true] {
            checkOnItsSide(isDark: isDark, size: .usual)
        }
    }
    
    func testMessageMenuOnItsSideWithTheLargestText() {
        checkOnItsSide(isDark: false, size: .largest)
    }
    
    /// Turned while the menu is open, and back.
    func testTurningWithTheMessageMenuOpen() {
        let app = open(messageMenu, size: .usual)
        let upright = menu(in: app).frame.minY
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        XCTAssertGreaterThan(menu(in: app).frame.minY, 40, "Something of the chat has to show above it")
        attachScreen("Turned")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(menu(in: app).frame.minY, upright, accuracy: 2)
        attachScreen("Turned-Back")
    }
    
    /// Element's questions without a close button, whose "Cancel" is below the screen there. A page doesn't go when it is pulled down.
    func testQuestionsOnTheirSide() {
        for (screen, button, title) in [("question-invite", "Cancel", "Send invite?"), ("question-remove-file", "Cancel", "Delete file?"),
                                        ("question-not-sent", "Cancel for now", "Your message was not sent"),
                                        ("question-remove-device", "Cancel", "Remove this device from your account?"),
                                        ("question-captions", "OK", "Captions might not be visible")] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = open(.init(screen: screen, button: button), size: .usual)
            let line = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            attachScreen("Side-\(screen)")
            checkPullingDownCloses(line, in: app)
        }
    }
    
    /// Where not all of it fits, "OK" has to be reached by scrolling.
    func testTheNoteAboutCaptionsOnItsSideWithTheLargestText() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let note = Sheet(screen: "question-captions", button: "OK")
        let app = open(note, size: .largest)
        attachScreen("Side-question-captions-Largest")
        checkAnswer(of: app, to: note, size: .largest)
    }
    
    /// Its two buttons stay in place upright, and covered the title and the text here.
    func testTheQuestionBeforeALogOutCanBeReadOnItsSide() {
        for isDark in [false, true] {
            let app = openRemoveDevice(size: .usual, isDark: isDark)
            let window = app.windows.firstMatch.frame
            let remove = app.buttons["Remove"].firstMatch
            let cancel = app.buttons["Cancel"].firstMatch
            checkTheQuestion(in: app, isAbove: min(remove.frame.minY, cancel.frame.minY))
            XCTAssertLessThanOrEqual(max(remove.frame.maxY, cancel.frame.maxY), window.maxY + 0.5, "The buttons have to be in view")
            XCTAssertGreaterThan(app.staticTexts["Remove this device from your account?"].frame.minY, 40, "Something of what is behind has to show above it")
            attachScreen("Side-Log-Out-Question-\(isDark ? "Dark" : "Light")")
        }
    }
    
    /// Here not all of it fits, so it scrolls.
    func testTheQuestionBeforeALogOutCanBeReadOnItsSideWithLargeText() {
        for size in [Size.extraExtraExtraLarge, .largest] {
            let app = openRemoveDevice(size: size, isDark: false)
            attachScreen("Side-Log-Out-Question-\(size)")
            checkTheQuestion(in: app, isAbove: app.buttons["Remove"].firstMatch.frame.minY)
            let cancel = app.buttons["Cancel"].firstMatch
            // To the end. A half visible button can be pressed already.
            for _ in 0..<6 {
                let before = cancel.frame.minY
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
                if abs(cancel.frame.minY - before) < 1 { break }
            }
            attachScreen("Side-Log-Out-Question-\(size)-End")
            XCTAssertLessThanOrEqual(cancel.frame.maxY, app.windows.firstMatch.frame.maxY + 0.5, "Cancel has to be in view at the end")
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "Cancel has to close it")
        }
    }
    
    /// Turned while it is open, it is the page with the buttons in place, and back.
    func testTurningWithTheQuestionBeforeALogOutOpen() {
        let app = openRemoveDevice(size: .usual, isDark: false)
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        attachScreen("Log-Out-Question-Turned")
        checkTheQuestion(in: app, isAbove: app.buttons["Remove"].firstMatch.frame.minY)
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        attachScreen("Log-Out-Question-Turned-Back")
        checkTheQuestion(in: app, isAbove: app.buttons["Remove"].firstMatch.frame.minY)
    }
    
    /// For its picture, with the keyboard open. The address has to be in view above it.
    func testJoinByAddressOnItsSide() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = open(.init(screen: "question-join-address", button: "Continue"), size: .usual)
        attachScreen("Side-Join-By-Address")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.isHittable)
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 0.5)
        }
    }
    
    /// Over the list of photos, where SwiftUI presents them, and over an open photo, where UIKit does.
    func testDetailsOfAPhotoOnTheirSide() {
        for isOpened in [false, true] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = open(.init(screen: "chatMedia", button: "Photo"), size: .usual)
            let photo = button("Photo", in: app)
            if isOpened {
                photo.tap()
                let info = app.buttons["Info"]
                XCTAssertTrue(info.waitForExistence(timeout: 10))
                Thread.sleep(forTimeInterval: 1)
                info.tap()
            } else {
                photo.press(forDuration: 1)
            }
            let bar = app.navigationBars["File info"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertGreaterThan(bar.frame.minY, 30, "Something of what is behind has to show above it")
            attachScreen("Side-Details-\(isOpened ? "Opened" : "List")")
            checkPullingDownCloses(bar, in: app)
        }
    }
    
    // MARK: - Helpers
    
    private func openRemoveDevice(size: Size, isDark: Bool) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        return open(.init(screen: "question-remove-device", button: "Cancel", environment: ["WITLY_DARK": isDark ? "1" : "0"]), size: size)
    }
    
    /// The title and, below it, the text are in the window and end above the buttons.
    private func checkTheQuestion(in app: XCUIApplication, isAbove buttons: CGFloat) {
        let title = app.staticTexts["Remove this device from your account?"].firstMatch
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Make sure you always have access")).firstMatch
        XCTAssertTrue(title.exists && text.exists)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(title.frame), "The title has to be in view")
        XCTAssertLessThanOrEqual(title.frame.maxY, text.frame.minY + 0.5)
        XCTAssertLessThanOrEqual(text.frame.maxY, buttons + 0.5, "A button covers the text")
    }
    
    private func checkPullingDownCloses(_ element: XCUIElement, in app: XCUIApplication) {
        guard element.waitForExistence(timeout: 5) else {
            XCTFail("There is nothing to pull at")
            return
        }
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: element.frame.midX, dy: element.frame.midY))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 280)))
        XCTAssertTrue(element.waitForNonExistence(timeout: 5), "Pulling it down has to close it")
    }
    
    /// As fast as a finger flicks, which presses nothing.
    private func checkSwipes(_ sheet: Sheet, size: Size) {
        let app = open(sheet, size: size)
        for _ in 0..<3 {
            app.swipeUp()
            app.swipeUp()
            // Where little scrolls this can close it, which is an answer too.
            guard button(sheet.button, in: app).exists else { return }
            app.swipeDown()
        }
        checkAnswer(of: app, to: sheet, size: size)
    }
    
    private func checkSlowDrags(_ sheet: Sheet, size: Size) {
        let app = open(sheet, size: size)
        dragSlowly(in: app, sheet, size: size)
        checkAnswer(of: app, to: sheet, size: size)
    }
    
    /// Presses nothing afterwards, as the last finger that goes down closes a low sheet.
    private func checkItAnswersAfterSlowDrags(_ sheets: [Sheet], sizes: [Size] = [.usual, .extraExtraExtraLarge]) {
        executionTimeAllowance = 600
        for sheet in sheets {
            for size in sizes {
                let app = open(sheet, size: size)
                dragSlowly(in: app, sheet, size: size)
                Thread.sleep(forTimeInterval: 1)
                XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(sheet.screen) doesn't answer")
                attach(app, "\(sheet.screen)-\(size)-Dragged")
            }
        }
    }
    
    /// The first text field and the button have to show, and a slow pull must not stop the app. With the largest text there isn't room for both.
    private func checkTheKeyboard(_ sheet: Sheet) throws {
        executionTimeAllowance = 600
        for size in [Size.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest] {
            let app = open(sheet, size: size)
            let name = "\(sheet.screen)-\(size)"
            let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.secureTextFields.firstMatch
            let keyboard = app.keyboards.firstMatch
            if !keyboard.waitForExistence(timeout: 3) {
                for _ in 0..<4 where !field.isHittable {
                    app.swipeUp()
                    Thread.sleep(forTimeInterval: 1)
                }
                field.tap()
            }
            try XCTSkipUnless(keyboard.waitForExistence(timeout: 10), "The simulator has to show its own keyboard.")
            // Until the page has scrolled.
            Thread.sleep(forTimeInterval: 2)
            attach(app, "\(name)-Keyboard")
            
            let bar = app.navigationBars.firstMatch
            let button = button(sheet.button, in: app)
            XCTAssertGreaterThanOrEqual(field.frame.minY, (bar.exists ? bar.frame.maxY : 20) - 0.5, "\(name): the text field is above what shows")
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 0.5, "\(name): the keyboard covers the text field")
            if size != .largest {
                XCTAssertGreaterThanOrEqual(button.frame.minY, field.frame.maxY - 0.5, "\(name): the button covers the text field")
                XCTAssertLessThanOrEqual(button.frame.maxY, keyboard.frame.minY + 0.5, "\(name): the keyboard covers the button")
            }
            
            let low = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: app.windows.firstMatch.frame.midX, dy: keyboard.frame.minY - 12))
            let high = low.withOffset(.init(dx: 0, dy: -200))
            for (start, end) in [(low, high), (low, high), (high, low)] {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .init(150), thenHoldForDuration: 0)
            }
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(name) doesn't answer")
            attach(app, "\(name)-Keyboard-Dragged")
        }
    }
    
    /// 300 points up in two seconds, twice, as that was enough. Then back down.
    private func dragSlowly(in app: XCUIApplication, _ sheet: Sheet, size: Size) {
        attach(app, "\(sheet.screen)-\(size)-Open")
        slowDrags(in: app).forEach { $0() }
    }
    
    private func slowDrags(in app: XCUIApplication) -> [() -> Void] {
        let low = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.8))
        let high = low.withOffset(.init(dx: 0, dy: -300))
        return [(low, high), (low, high), (high, low)].map { start, end in
            { start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .init(150), thenHoldForDuration: 0) }
        }
    }
    
    /// An app that hangs doesn't say what is on its screen, so this fails after a while.
    private func checkAnswer(of app: XCUIApplication, to sheet: Sheet, size: Size) {
        Thread.sleep(forTimeInterval: 1)
        attach(app, "\(sheet.screen)-\(size)-Swiped")
        let button = button(sheet.button, in: app)
        guard button.waitForExistence(timeout: 10) else {
            // Closed by the last finger that went down. The page behind is there, or the app has stopped.
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(sheet.screen) doesn't answer")
            return
        }
        for swipe in 0..<8 where !button.isHittable {
            if swipe < 4 {
                app.swipeUp()
            } else {
                app.swipeDown()
            }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(button.isHittable, "\(sheet.button) can't be reached in \(sheet.screen)")
        button.tap()
        let isGone = XCTNSPredicateExpectation(predicate: .init(format: "exists == false OR isHittable == false"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [isGone], timeout: 10), .completed, "\(sheet.button) did nothing in \(sheet.screen)")
    }
    
    private func checkOnItsSide(isDark: Bool, size: Size) {
        XCUIDevice.shared.orientation = .landscapeLeft
        var sheet = messageMenu
        sheet.environment["WITLY_DARK"] = isDark ? "1" : "0"
        let app = open(sheet, size: size)
        let menu = menu(in: app)
        XCTAssertGreaterThan(menu.frame.minY, 40, "Something of the chat has to show above it")
        attachScreen("Side-\(size)-\(isDark ? "Dark" : "Light")")
        // By the grabber.
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: menu.frame.midX, dy: menu.frame.minY - 6))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 280)))
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5), "Pulling the grabber down has to close it")
        attachScreen("Side-\(size)-\(isDark ? "Dark" : "Light")-Closed")
    }
    
    /// What scrolls in the menu, 16 below the top of the sheet.
    private func menu(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[A11yIdentifiers.roomScreen.timelineItemActionMenu].firstMatch
    }
    
    /// A second line of a button is read out after its title, and an icon can be before it.
    private func button(_ title: String, in app: XCUIApplication) -> XCUIElement {
        // One search, as it runs again while a test waits. The button may not be there yet.
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@ OR label ENDSWITH %@", title, title + ", ", ", " + title)).firstMatch
    }
    
    private func open(_ sheet: Sheet, size: Size) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": sheet.screen,
                                 "WITLY_INBOX": "1"].merging(sheet.environment) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size.rawValue]
        app.launch()
        if let opener = sheet.opener {
            let button = button(opener, in: app)
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            // Until the menu stands.
            Thread.sleep(forTimeInterval: 1)
            for _ in 0..<4 where !button.isHittable {
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
            }
            button.tap()
        }
        XCTAssertTrue(button(sheet.button, in: app).waitForExistence(timeout: 20), "\(sheet.screen) didn't open")
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        return app
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        keep(.init(screenshot: app.screenshot()), name)
    }
    
    /// A picture of the app is cut while the iPhone is on its side.
    private func attachScreen(_ name: String) {
        keep(.init(screenshot: XCUIScreen.main.screenshot()), name)
    }
    
    private func keep(_ attachment: XCTAttachment, _ name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
