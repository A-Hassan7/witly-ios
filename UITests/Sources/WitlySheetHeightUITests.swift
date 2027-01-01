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
        /// In the middle of the accessibility sizes.
        case accessibilityLarge = "UICTContentSizeCategoryAccessibilityL"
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
    private let popular = Sheet(screen: "popular", button: "Preview Just one song")
    // The three questions before a log-out are one page of Element's. From the top, each has less in it.
    private let onlyDevice = Sheet(screen: "logOutOnlyDevice", button: "Check my recovery code")
    private let noCode = Sheet(screen: "logOutNoCode", button: "Get a recovery code", environment: ["WITLY_LOG_OUT": "otherDevice"])
    private let lostAccount = Sheet(screen: "logOutNoCode", button: "Stay signed in")
    private let offline = Sheet(screen: "logOutOffline", button: "Stay signed in", environment: ["WITLY_LOG_OUT": "tapped"])
    private let slowBackup = Sheet(screen: "logOutSlow", button: "Stay signed in", environment: ["WITLY_LOG_OUT": "tapped"])
    private let noBackup = Sheet(screen: "logOutNoBackup", button: "Stay signed in")
    private let noBackupWithCode = Sheet(screen: "logOutNoBackup", button: "Stay signed in", environment: ["WITLY_LOG_OUT": "hasCode"])
    private let noBackupOffline = Sheet(screen: "logOutNoBackup", button: "Stay signed in", environment: ["WITLY_LOG_OUT": "offline"])
    private let removeDevice = Sheet(screen: "question-remove-device", button: "Cancel")
    private let deleteBackup = Sheet(screen: "deleteBackup", button: "Cancel")
    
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
    
    /// The field, the tabs and the handle aren't on the pictures, and one slow pull at the field stopped the app.
    func testSlowDragsInThePopularSheet() {
        executionTimeAllowance = 600
        for size in [Size.usual, .extraExtraExtraLarge] {
            let app = open(popular, size: size)
            let field = app.textFields["witly-popular-field"].firstMatch
            let item = app.buttons["Preview Just one song"].firstMatch
            // On a larger iPhone the first pull brings a low sheet to its full height.
            pullSlowly(at: field, in: app)
            checkAnswers(app, "\(size): the field")
            // Once the field has the finger, what scrolls around it doesn't get it back. A quick one can be too early for that.
            pullSlowly(at: field, after: 0.4, in: app)
            checkAnswers(app, "\(size): the field, after a rest")
            let places = [field.frame, item.frame]
            // The handle is no button on a small iPhone. It is just above the field.
            pullSlowly(at: field, above: 10, in: app)
            pullSlowly(at: app.buttons["GIFs"].firstMatch, in: app)
            checkAnswers(app, "\(size): the field, the handle and the tabs")
            XCTAssertEqual(field.frame.minY, places[0].minY, accuracy: 1)
            XCTAssertEqual(item.frame.minY, places[1].minY, accuracy: 1, "A pull at GIFs doesn't press it")
            attach(app, "Popular-Stays-\(size)")
            
            pullSlowly(at: item, in: app)
            checkAnswers(app, "\(size): the pictures")
            XCTAssertFalse(app.buttons["witly-popular-send"].exists, "A pull at a picture doesn't open it")
            attach(app, "Popular-Pictures-\(size)")
        }
    }
    
    /// Nothing scrolls on the page of one picture, and it is as high as the sheet.
    func testSlowDragsAtOnePopularPicture() {
        executionTimeAllowance = 600
        for size in [Size.usual, .extraExtraExtraLarge] {
            let app = open(popular, size: size)
            app.buttons["Preview Just one song"].firstMatch.tap()
            let send = app.buttons["witly-popular-send"].firstMatch
            XCTAssertTrue(send.waitForExistence(timeout: 10))
            let title = app.staticTexts["Meme"].firstMatch
            let picture = app.images["Just one song"].firstMatch
            pullSlowly(at: title, in: app)
            let places = [title, picture, send].map(\.frame)
            for part in [picture, title, send] {
                pullSlowly(at: part, in: app)
            }
            checkAnswers(app, "\(size): the page of one picture")
            for (part, place) in zip([title, picture, send], places) {
                XCTAssertEqual(part.frame.minY, place.minY, accuracy: 1)
            }
            attach(app, "Popular-One-\(size)")
        }
    }
    
    func testPullingDownTheFieldOfThePopularSheetClosesIt() {
        let app = open(popular, size: .usual)
        let field = app.textFields["witly-popular-field"].firstMatch
        let start = field.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 480)))
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "Pulling it down has to close it")
    }
    
    /// The field is in something that scrolls, and must not go with it when the keyboard opens.
    func testTheFieldOfThePopularSheetShowsAboveTheKeyboard() throws {
        let app = open(popular, size: .usual)
        let field = app.textFields["witly-popular-field"].firstMatch
        let keyboard = app.keyboards.firstMatch
        field.tap()
        try XCTSkipUnless(shows(keyboard, in: app), "The simulator has to show its own keyboard.")
        // Until a low sheet is at its full height.
        Thread.sleep(forTimeInterval: 1)
        let place = field.frame
        XCTAssertLessThanOrEqual(place.maxY, keyboard.frame.minY + 0.5)
        field.typeText("kara")
        pullSlowly(at: field, in: app)
        checkAnswers(app, "The field with the keyboard")
        XCTAssertTrue(shows(keyboard, in: app, within: 1), "A pull at the field doesn't put the keyboard away")
        XCTAssertEqual(field.frame.minY, place.minY, accuracy: 1)
        field.typeText("oke")
        XCTAssertEqual(field.value as? String, "karaoke")
        attach(app, "Popular-Keyboard")
    }
    
    // MARK: - What stays in the other sheets of full height
    
    // The first six have something beside what scrolls that takes no pull (`witlyTakesPulls`). The title of today's creations stopped the app.
    // `WitlySheetPull` keeps a finger there from pulling the sheet up.
    
    func testSlowDragsAtTheTitleOfTodaysCreations() {
        let sheet = Sheet(screen: "today-creations", button: "Close", environment: ["WITLY_REDESIGN": "0"])
        checkSlowDragsAtWhatStays(in: sheet) { [$0.staticTexts["Your creations"].firstMatch] }
    }
    
    func testSlowDragsAtTheBarOfYourCreations() {
        let sheet = Sheet(screen: "today-creations", button: "Close", environment: ["WITLY_CREATIONS": "1"])
        checkSlowDragsAtWhatStays(in: sheet) { [$0.navigationBars.firstMatch] }
    }
    
    func testSlowDragsAtTheTitleOfThePastQuestions() {
        let sheet = Sheet(screen: "today-questions", button: "Close", environment: ["WITLY_REDESIGN": "0"])
        checkSlowDragsAtWhatStays(in: sheet) { [$0.staticTexts["History"].firstMatch] }
    }
    
    /// It opens at half the height, and the first pull brings it up.
    func testSlowDragsAtTheTitleOfHowPhotosAreUsed() {
        let sheet = Sheet(screen: "today-tool", button: "Close", environment: ["WITLY_REDESIGN": "0"], opener: "By making this you agree to how this is used")
        checkSlowDragsAtWhatStays(in: sheet) { [$0.staticTexts["How this is used"].firstMatch] }
    }
    
    func testSlowDragsAtWhatStaysInAllPhotos() {
        checkSlowDragsAtWhatStays(in: .init(screen: "photos-off", button: "Close")) { [$0.staticTexts["Photos"].firstMatch, $0.buttons["Open iPhone Settings"].firstMatch] }
    }
    
    func testSlowDragsAtTheButtonsOfForget() {
        checkSlowDragsAtWhatStays(in: .init(screen: "knowsForget", button: "Keep"), isAtTheTop: false) {
            [$0.buttons["witly-forget-keep"].firstMatch, $0.buttons["witly-forget-confirm"].firstMatch]
        }
    }
    
    /// A pull that pressed the red one would close the sheet, and the other one would be gone.
    func testSlowDragsAtTheButtonsOfTurnOff() {
        checkSlowDragsAtWhatStays(in: .init(screen: "knowsTurnOff", button: "Keep Witly on"), isAtTheTop: false) {
            [$0.buttons["witly-off-confirm"].firstMatch, $0.buttons["witly-off-keep"].firstMatch]
        }
    }
    
    func testSlowDragsAtTheButtonOfAReport() {
        checkSlowDragsAtWhatStays(in: .init(screen: "requests_report", button: "Cancel", environment: ["WITLY_BLOCK": "1"]), isAtTheTop: false) {
            [$0.buttons["witly-requests-report_and_decline"].firstMatch, $0.navigationBars["Report invitation"].firstMatch]
        }
    }
    
    // Pages of Element's, whose buttons stay in place at the usual text size on every iPhone. With larger text they scroll. On a small iPhone
    // they take a pull: one at "Reset identity" stopped the app. The bar above is iOS's own and can't, and stopped it too (`WitlySheetPull`).
    
    func testSlowDragsAtTheButtonOfALogOut() {
        checkSlowDragsAtWhatStays(in: .init(screen: "logOutCodeChecked", button: "Log out"), sizes: [.usual], isAtTheTop: false) {
            [$0.buttons["Log out"].firstMatch, $0.navigationBars.firstMatch]
        }
    }
    
    func testSlowDragsAtTheButtonBelowACode() {
        checkSlowDragsAtWhatStays(in: .init(screen: "enterRecoveryCode", button: "Confirm"), sizes: [.usual], isAtTheTop: false) {
            [$0.buttons["Confirm"].firstMatch, $0.navigationBars.firstMatch]
        }
    }
    
    /// With the keyboard open, where it stopped. The button is above that, and the page has no bar.
    func testSlowDragsAtTheButtonBelowAPassword() throws {
        executionTimeAllowance = 600
        let app = open(.init(screen: "encryptionResetPassword", button: "Reset identity"), size: .usual)
        let field = app.secureTextFields.firstMatch
        let keyboard = app.keyboards.firstMatch
        if !shows(keyboard, in: app, within: 3) {
            field.tap()
        }
        let hasKeyboard = shows(keyboard, in: app)
        // Until the page has scrolled.
        Thread.sleep(forTimeInterval: 2)
        let button = app.buttons["Reset identity"].firstMatch
        if hasKeyboard {
            XCTAssertLessThanOrEqual(button.frame.maxY, keyboard.frame.minY + 0.5)
        }
        // Without the keyboard too: the field is in use, and a pull at it stopped the app there.
        for (name, part) in [("the button", button), ("the field", field)] {
            for pull in 1...3 {
                pullSlowly(at: part, in: app)
                checkAnswers(app, "\(name), pull \(pull)")
            }
        }
        attach(app, "encryptionResetPassword-Keyboard-Pulled")
        try XCTSkipUnless(hasKeyboard, "The pulls went through, but without the keyboard. The simulator has to show its own.")
    }
    
    /// While somebody types, a text field has a scroll view of its own, which hands a pull on to the sheet. With and without the keyboard.
    func testSlowDragsAtAFieldInUse() {
        executionTimeAllowance = 600
        for sheet in [popular, .init(screen: "enterRecoveryCode", button: "Confirm")] {
            let app = open(sheet, size: .usual)
            let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.secureTextFields.firstMatch
            field.tap()
            // Until a low sheet is at its full height, and the keyboard stands.
            Thread.sleep(forTimeInterval: 2)
            for pull in 1...3 {
                pullSlowly(at: field, in: app)
                checkAnswers(app, "\(sheet.screen), pull \(pull)")
            }
            attach(app, "\(sheet.screen)-In-Use-Pulled")
        }
    }
    
    func testSlowDragsAtTheBarsOfOtherPages() {
        for sheet in [Sheet(screen: "newRecoveryCode", button: "Continue"), .init(screen: "encryptionReset", button: "Continue")] {
            checkSlowDragsAtWhatStays(in: sheet, sizes: [.usual]) { [$0.navigationBars.firstMatch] }
        }
    }
    
    /// It opens at half the height. The finger goes on after the sheet has reached its full height, which is where the sheet has to stay.
    func testOneLongPullBringsALowSheetUpAndNoFurther() {
        let app = open(.init(screen: "today-panel", button: "Settings", environment: ["WITLY_REDESIGN": "0"]), size: .usual)
        let tab = app.buttons["Settings"].firstMatch
        let height = app.windows.firstMatch.frame.height
        XCTAssertGreaterThan(tab.frame.minY, height / 4, "The sheet has to be low at first, or this proves nothing")
        pullSlowly(at: tab, atMost: 600, in: app)
        checkAnswers(app, "one long pull")
        XCTAssertLessThan(tab.frame.minY, height / 4, "The sheet has to stay at its full height")
        attach(app, "today-panel-Long-Pull")
    }
    
    /// The same from what scrolls, which `WitlySheetPull` leaves alone: iOS brings the sheet up and then scrolls.
    func testOneLongPullAtWhatScrollsInALowSheet() {
        let app = open(.init(screen: "today-panel", button: "Settings", environment: ["WITLY_REDESIGN": "0"]), size: .usual)
        let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Suggestions for")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        pullSlowly(at: title, atMost: 600, in: app)
        checkAnswers(app, "one long pull at what scrolls")
        attach(app, "today-panel-Long-Scroll")
    }
    
    /// The grey handle is iOS's own and on no page of the app.
    func testSlowDragsAtTheHandleOfAFullSheet() {
        let app = open(.init(screen: "today-panel", button: "Settings", environment: ["WITLY_REDESIGN": "0"]), size: .usual)
        let tab = app.buttons["Settings"].firstMatch
        let handle = app.buttons["Sheet Grabber"].firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: 10))
        pullSlowly(at: tab, in: app)
        XCTAssertLessThan(tab.frame.minY, app.windows.firstMatch.frame.height / 4, "The sheet has to be at its full height, or this proves nothing")
        let place = tab.frame
        for pull in 1...3 {
            pullSlowly(at: handle, in: app)
            checkAnswers(app, "the handle, pull \(pull)")
        }
        XCTAssertEqual(tab.frame.minY, place.minY, accuracy: 1)
        attach(app, "today-panel-Handle")
    }
    
    /// The pull is held back, and a button of iOS's bar must not take it for a tap.
    func testASlowDragAtAButtonInABarDoesNotPressIt() {
        let app = open(.init(screen: "today-creations", button: "Close", environment: ["WITLY_CREATIONS": "1"]), size: .usual)
        let close = app.buttons["Close"].firstMatch
        for way in [26, 300] as [CGFloat] {
            pullSlowly(at: close, atMost: way, in: app)
            checkAnswers(app, "a pull by \(way)")
            XCTAssertTrue(close.exists, "A pull by \(way) pressed it")
        }
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "A tap still has to close it")
    }
    
    /// Only pulling it up is held back.
    func testPullingDownTheBarOfYourCreationsClosesIt() {
        let app = open(.init(screen: "today-creations", button: "Close", environment: ["WITLY_CREATIONS": "1"]), size: .usual)
        let bar = app.navigationBars.firstMatch
        pullSlowly(at: bar, in: app)
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: bar.frame.midX, dy: bar.frame.midY))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 480)))
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "Pulling it down has to close it, also after a pull up")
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
    
    func testSlowDragsOnTheLogOutWithoutAConnection() {
        checkItAnswersAfterSlowDrags([offline], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    func testSlowDragsOnTheLogOutWithASlowBackup() {
        checkItAnswersAfterSlowDrags([slowBackup], sizes: [.usual, .extraExtraExtraLarge, .largest])
    }
    
    func testSlowDragsOnTheLogOutWithoutABackup() {
        checkItAnswersAfterSlowDrags([noBackup], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
    }
    
    func testSlowDragsWhereTheBackupIsDeleted() {
        checkItAnswersAfterSlowDrags([deleteBackup], sizes: [.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .largest])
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
    
    // MARK: - A red button at the lower edge
    
    func testRemoveThisDeviceTakesNoTapBeforeItsWordShows() {
        checkThatItWaitsForItsWord("Remove", on: removeDevice)
    }
    
    /// With a short name all of it fits.
    func testSignOutOfAnotherDeviceTakesNoTapBeforeItsWordShows() {
        checkThatItWaitsForItsWord("Sign out", on: .init(screen: "devicesSignOut", button: "Cancel", environment: ["WITLY_DEVICE": "long"]))
    }
    
    func testTheResetOfTheEncryptionTakesNoTapBeforeItsWordShows() {
        checkThatItWaitsForItsWord("Continue", on: .init(screen: "encryptionReset", button: "Continue"),
                                   asking: "Are you sure you want to reset your digital identity?")
    }
    
    /// Nothing that is scrolled shows beside the X or "Cancel" or under it, in the middle of the page and at its end.
    func testTheWordsFadeOutBelowTheCloseButton() throws {
        for (screen, button) in [("logOutOnlyDevice", "Check my recovery code"), ("newRecoveryCode", "Continue"), ("encryptionReset", "Continue"), ("deleteBackup", "Cancel")] {
            for isDark in [false, true] {
                let app = open(.init(screen: screen, button: button, environment: ["WITLY_DARK": isDark ? "1" : "0"]), size: .largest)
                try checkNothingShowsInTheBar(app, "\(screen)-\(isDark ? "Dark" : "Light")")
            }
        }
    }
    
    /// Scrolled to the end on an iPhone SE, the X covered a corner of "Log out". At the usual size the reset is higher than any iPhone on its side,
    /// with a button that stays in place.
    func testNothingIsUnderTheCloseButtonOnItsSide() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        try checkNothingShowsInTheBar(open(.init(screen: "encryptionReset", button: "Continue"), size: .usual), "Side-encryptionReset", orientation: .landscapeLeft)
        
        let app = open(.init(screen: "logOutOffline", button: "Check my recovery code"), size: .largest)
        try checkNothingShowsInTheBar(app, "Side-logOutOffline", orientation: .landscapeLeft)
        // Its words show there, so it takes a tap.
        let logOut = app.buttons["Log out"].firstMatch.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: logOut.midX, dy: logOut.midY)).tap()
        XCTAssertTrue(app.buttons["Log out anyway"].firstMatch.waitForExistence(timeout: 10), "\"Log out\" can be read and does nothing")
    }
    
    /// The bar has to look as it did before the page was scrolled, and its button has to be inside it: the X before a log-out, "Cancel" on the others.
    private func checkNothingShowsInTheBar(_ app: XCUIApplication, _ name: String, orientation: UIDeviceOrientation = .portrait) throws {
        let bar = app.navigationBars.firstMatch
        let close = bar.buttons.firstMatch.frame
        XCTAssertGreaterThanOrEqual(bar.frame.maxY, close.maxY - 0.5, "\(name): the button is lower than the bar")
        let screen = app.windows.firstMatch.frame
        // Not the button itself, as its glass takes on a little of what is around it, and is wider than "Cancel".
        let (left, right) = close.midX < screen.midX ? (close.maxX + 24, screen.maxX - 20) : (20, close.minX - 24)
        let besideClose = CGRect(x: left, y: close.minY, width: right - left, height: close.height)
        let before = try WitlyScreenPicture.now(orientation)
        // On its side a swipe is short, so it takes more of them to the end.
        for (part, swipes) in [("Middle", 1), ("End", orientation.isLandscape ? 9 : 4)] {
            (0..<swipes).forEach { _ in app.swipe(.up, velocity: .slow) }
            Thread.sleep(forTimeInterval: 1)
            attachScreen("Below-The-Bar-\(name)-\(part)")
            XCTAssertLessThan(try WitlyScreenPicture.now(orientation).difference(to: before, in: besideClose), 0.01, "\(name), \(part): something shows beside the button")
        }
    }
    
    /// Its title has more than one line with the largest text, and the last one counts. That is about 45 above the lower edge of the button: 14 of
    /// space and half a line. The places leave room for 10 more or less.
    func testDeletingTheBackupTakesNoTapBeforeItsWordsShow() {
        let app = open(deleteBackup, size: .largest)
        let button = app.buttons["secure_backup_key_backup-delete_key_storage"].firstMatch
        let question = app.alerts["Are you sure you want to delete your encrypted backup?"].firstMatch
        let edge = app.windows.firstMatch.frame.maxY
        let height = button.frame.height
        XCTAssertGreaterThan(height, 84, "The finger has to go down above the fade, or this proves nothing")
        
        bring(button, to: edge + 40 - height, in: app)
        XCTAssertEqual(button.frame.maxY, edge + 40, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "deleteBackup-Without-The-Last-Line")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.minY + 4)).tap()
        XCTAssertFalse(question.waitForExistence(timeout: 2), "It was pressed before its words could be read")
        
        bring(button, to: edge + 8 - height, in: app)
        XCTAssertEqual(button.frame.maxY, edge + 8, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "deleteBackup-Words")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.minY + 4)).tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5), "It did nothing once its words could be read")
    }
    
    /// With the same places as above, as its button has the same space around its words.
    func testLogOutAnywayTakesNoTapBeforeItsWordsShow() {
        let app = open(offline, size: .largest)
        let button = app.buttons["Log out anyway"].firstMatch
        let edge = app.windows.firstMatch.frame.maxY
        let height = button.frame.height
        XCTAssertGreaterThan(height, 84, "The finger has to go down above the fade, or this proves nothing")
        
        bring(button, to: edge + 40 - height, in: app)
        XCTAssertEqual(button.frame.maxY, edge + 40, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "logOutOffline-Without-The-Last-Line")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.minY + 4)).tap()
        XCTAssertFalse(app.staticTexts["Logged out"].waitForExistence(timeout: 2), "It was pressed before its words could be read")
        
        bring(button, to: edge + 8 - height, in: app)
        XCTAssertEqual(button.frame.maxY, edge + 8, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "logOutOffline-Words")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.minY + 4)).tap()
        XCTAssertTrue(app.staticTexts["Logged out"].waitForExistence(timeout: 5), "It did nothing once its words could be read")
    }
    
    // MARK: - With the keyboard open
    
    /// Right above the keyboard only the upper edge of "Remove" shows, without a word.
    func testRemoveTakesNoTapWhileTheKeyboardCoversItsWords() {
        let app = open(.init(screen: "question-remove-file", button: "Remove"), size: .largest)
        let remove = button("Remove", in: app)
        let field = app.textFields.firstMatch
        for _ in 0..<4 where !field.isHittable {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
        }
        field.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(shows(keyboard, in: app), "Without the keyboard on the screen this proves nothing")
        // Until the page has scrolled.
        Thread.sleep(forTimeInterval: 2)
        
        let end = top(of: keyboard, in: app)
        let half = remove.frame.height / 2
        bring(remove, to: end + 12 - half, above: keyboard, in: app)
        XCTAssertEqual(remove.frame.midY, end + 12, accuracy: 4, "The button has to stand there, or this proves nothing")
        let edge = remove.frame.minY + 6
        // The keyboard can have an empty strip of about 15 points above its keys.
        XCTAssertLessThan(edge, end - 18, "The finger has to go down on the button, or this proves nothing")
        attach(app, "Remove-File-Without-Words")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: remove.frame.midX, dy: edge)).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(remove.exists, "It was pressed before its words could be read")
        XCTAssertTrue(shows(keyboard, in: app, within: 1))
        
        bring(remove, to: end - 24 - remove.frame.height, above: keyboard, in: app)
        attach(app, "Remove-File-With-Words")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: remove.frame.midX, dy: remove.frame.midY)).tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5), "A tap on its words still removes")
    }
    
    /// Where the keyboard was on the side is the middle of the page upright.
    func testTheButtonsWorkOnceTheKeyboardHasClosedAndTheIPhoneIsTurned() {
        for title in ["Cancel", "Remove"] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = open(.init(screen: "question-remove-file", button: title), size: .usual)
            let side = app.windows.firstMatch.frame.height
            let field = app.textFields.firstMatch
            for _ in 0..<4 where !field.isHittable {
                app.swipe(.up)
                Thread.sleep(forTimeInterval: 1)
            }
            field.tap()
            XCTAssertTrue(shows(app.keyboards.firstMatch, in: app), "Without the keyboard on the screen this proves nothing")
            field.typeText("A reason\n")
            Thread.sleep(forTimeInterval: 2)
            XCTAssertFalse(shows(app.keyboards.firstMatch, in: app, within: 0), "The keyboard has to close, or this proves nothing")
            
            XCUIDevice.shared.orientation = .portrait
            Thread.sleep(forTimeInterval: 2)
            attachScreen("Remove-File-Turned-\(title)")
            let button = button(title, in: app)
            XCTAssertGreaterThan(button.frame.minY, side, "The button has to stand lower than the screen was high, or this proves nothing")
            button.tap()
            XCTAssertTrue(button.waitForNonExistence(timeout: 5), "\(title) did nothing")
        }
    }
    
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
        for size in [Size.usual, .extraLarge, .extraExtraExtraLarge, .accessibilityLarge, .largest] {
            let app = open(.init(screen: "connect", button: "Log in", environment: ["WITLY_CONNECT": "instagramLogin"]), size: size)
            let field = app.textFields.firstMatch
            let password = app.secureTextFields.firstMatch
            let keyboard = app.keyboards.firstMatch
            for _ in 0..<4 where !field.isHittable {
                app.swipeUp()
                Thread.sleep(forTimeInterval: 1)
            }
            field.tap()
            try XCTSkipUnless(shows(keyboard, in: app), "The simulator has to show its own keyboard.")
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
            
            XCTAssertTrue(shows(keyboard, in: app, within: 1), "\(size): the keyboard has gone")
            let bar = app.navigationBars.firstMatch
            let button = button("Log in", in: app)
            // The text of the field has 11 points of its background above and below it.
            let whole = password.frame.insetBy(dx: 0, dy: -11)
            XCTAssertGreaterThanOrEqual(whole.minY, (bar.exists ? bar.frame.maxY : 20) - 0.5, "\(size): the password field is above what shows")
            let end = top(of: keyboard, in: app)
            XCTAssertLessThanOrEqual(whole.maxY, end + 0.5, "\(size): the keyboard covers the password field")
            XCTAssertLessThanOrEqual(whole.maxY, button.frame.minY + 0.5, "\(size): the button covers the password field")
            XCTAssertLessThanOrEqual(button.frame.maxY, end + 0.5, "\(size): the keyboard covers the button")
            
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
                app.swipe(.up)
                Thread.sleep(forTimeInterval: 1)
                if abs(cancel.frame.minY - before) < 1 { break }
            }
            attachScreen("Side-Log-Out-Question-\(size)-End")
            XCTAssertLessThanOrEqual(cancel.frame.maxY, app.windows.firstMatch.frame.maxY + 0.5, "Cancel has to be in view at the end")
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "Cancel has to close it")
        }
    }
    
    /// The same for the questions with an X, and for the page without a connection. Their buttons covered the warning.
    func testThePagesBeforeALogOutCanBeReadOnItsSide() {
        for isDark in [false, true] {
            for page in pagesBeforeALogOut {
                let app = openOnItsSide(page, size: .usual, isDark: isDark)
                let window = app.windows.firstMatch.frame
                let buttons = page.buttons.map { app.buttons[$0].firstMatch.frame }
                attachScreen("Side-\(page.sheet.screen)-\(isDark ? "Dark" : "Light")")
                checkTheWords(page.title, page.text, in: app, areAbove: buttons.map(\.minY).min() ?? 0)
                XCTAssertLessThanOrEqual(buttons.map(\.maxY).max() ?? .infinity, window.maxY + 0.5, "The buttons have to be in view")
                XCTAssertTrue(app.buttons["Close"].firstMatch.isHittable, "The X has to stay")
            }
        }
    }
    
    /// Here not all of it fits, so it scrolls, with the buttons below the words.
    func testThePagesBeforeALogOutScrollOnItsSideWithLargeText() throws {
        for page in pagesBeforeALogOut {
            let app = openOnItsSide(page, size: .largest, isDark: false)
            attachScreen("Side-\(page.sheet.screen)-Largest")
            let text = text(page.text, in: app)
            XCTAssertTrue(text.exists)
            let top = page.buttons.map { app.buttons[$0].firstMatch.frame.minY }.min() ?? 0
            XCTAssertLessThanOrEqual(text.frame.maxY, top + 0.5, "A button covers the text")
            let last = try app.buttons[XCTUnwrap(page.buttons.last)].firstMatch
            for _ in 0..<10 {
                let before = last.frame.minY
                app.swipe(.up)
                Thread.sleep(forTimeInterval: 1)
                if abs(last.frame.minY - before) < 1 { break }
            }
            attachScreen("Side-\(page.sheet.screen)-Largest-End")
            XCTAssertLessThanOrEqual(last.frame.maxY, app.windows.firstMatch.frame.maxY + 0.5, "The last button has to be in view at the end")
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
        if shows(keyboard, in: app, within: 1) {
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
    
    /// Pulls at each part three times, as the first one can bring a sheet of half the height up.
    /// - Parameter isAtTheTop: whether the first part is, which then shows that the sheet has its full height.
    private func checkSlowDragsAtWhatStays(in sheet: Sheet, sizes: [Size] = [.usual, .extraExtraExtraLarge], isAtTheTop: Bool = true,
                                           parts: (XCUIApplication) -> [XCUIElement]) {
        executionTimeAllowance = 600
        for size in sizes {
            let app = open(sheet, size: size)
            attach(app, "\(sheet.screen)-\(size)-Open")
            for (index, part) in parts(app).enumerated() {
                XCTAssertTrue(part.waitForExistence(timeout: 10), "\(sheet.screen), \(size): part \(index + 1) isn't there")
                for pull in 1...3 {
                    pullSlowly(at: part, in: app)
                    checkAnswers(app, "\(sheet.screen), \(size), part \(index + 1), pull \(pull)")
                }
                if isAtTheTop, index == 0 {
                    XCTAssertLessThan(part.frame.minY, app.windows.firstMatch.frame.height / 4, "The sheet has to be at its full height, or this proves nothing")
                }
            }
            attach(app, "\(sheet.screen)-\(size)-Pulled")
        }
    }
    
    /// Up, as slowly as `slowDrags`, by as much as there is room for.
    /// - Parameters:
    ///   - above: how far above the part the finger starts. Nil for its middle.
    ///   - rest: how long the finger is down before it moves.
    ///   - way: how far it goes, if there is room.
    private func pullSlowly(at part: XCUIElement, above: CGFloat? = nil, after rest: TimeInterval = 0.05, atMost way: CGFloat = 300, in app: XCUIApplication) {
        let place = part.frame
        let y = above.map { place.minY - $0 } ?? place.midY
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: place.midX, dy: y))
        start.press(forDuration: rest, thenDragTo: start.withOffset(.init(dx: 0, dy: -min(way, y - 2))), withVelocity: .init(150), thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)
    }
    
    /// It also exists below the screen, where a simulator with a keyboard of its own keeps it.
    private func shows(_ keyboard: XCUIElement, in app: XCUIApplication, within time: TimeInterval = 10) -> Bool {
        let end = Date.now.addingTimeInterval(time)
        repeat {
            if keyboard.exists, keyboard.frame.height > 100, keyboard.frame.maxY <= app.windows.firstMatch.frame.maxY + 0.5 { return true }
            Thread.sleep(forTimeInterval: 0.25)
        } while Date.now < end
        return false
    }
    
    private func checkAnswers(_ app: XCUIApplication, _ what: String) {
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(what): the app doesn't answer")
    }
    
    /// Where the keyboard begins, with the bar above the keys if there is one: words to choose from, or passwords. The frame of the keyboard can
    /// leave it out.
    private func top(of keyboard: XCUIElement, in app: XCUIApplication) -> CGFloat {
        let keys = keyboard.frame.minY
        let bars = [app.otherElements["SystemInputAssistantView"].firstMatch, app.buttons["Passwords"].firstMatch]
        return bars.filter(\.exists).map(\.frame).filter { $0.height > 0 && $0.minY < keys && $0.maxY > keys - 60 }.map(\.minY).min() ?? keys
    }
    
    /// The first text field has to show, all of it, and the button too if there is room for both. Else it can be reached by scrolling. A slow pull
    /// must not stop the app.
    private func checkTheKeyboard(_ sheet: Sheet) throws {
        executionTimeAllowance = 600
        var hasMovedThePage = false
        for size in [Size.usual, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .accessibilityLarge, .largest] {
            let app = open(sheet, size: size)
            let name = "\(sheet.screen)-\(size)"
            let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.secureTextFields.firstMatch
            let keyboard = app.keyboards.firstMatch
            if !shows(keyboard, in: app, within: 3) {
                for _ in 0..<4 where !field.isHittable {
                    app.swipeUp()
                    Thread.sleep(forTimeInterval: 1)
                }
                field.tap()
            }
            try XCTSkipUnless(shows(keyboard, in: app), "The simulator has to show its own keyboard.")
            // Until the page has scrolled.
            Thread.sleep(forTimeInterval: 2)
            attach(app, "\(name)-Keyboard")
            
            let bar = app.navigationBars.firstMatch
            let button = button(sheet.button, in: app)
            let edge = bar.exists ? bar.frame.maxY : 20
            let end = top(of: keyboard, in: app)
            // The text of the field has at least 11 points of its background above and below it.
            let whole = field.frame.insetBy(dx: 0, dy: -11)
            // The made-up app hides the clock, so without a bar the upper edge is the top of the screen on an iPhone SE. Only this page puts its field
            // there. That it stays below a clock is tested in `WitlyDialogButtonsTests.theFieldAtTheUpperEdge`.
            let isAtTheTop = sheet.environment["WITLY_CONNECT"] == "instagramLogin" && size == .largest
            XCTAssertGreaterThanOrEqual(whole.minY, (isAtTheTop ? 0 : edge) - 0.5, "\(name): the text field is above what shows")
            XCTAssertLessThanOrEqual(whole.maxY, end + 0.5, "\(name): the keyboard covers the text field")
            XCTAssertGreaterThanOrEqual(button.frame.minY, whole.maxY - 0.5, "\(name): the button covers the text field")
            // The page puts up to 12 points above the field, and what is below the button can go behind the keyboard.
            if button.frame.maxY - whole.minY + 24 <= end - edge {
                XCTAssertLessThanOrEqual(button.frame.maxY, end + 0.5, "\(name): the keyboard covers the button")
            }
            
            let low = lowOnThePage(above: keyboard, in: app)
            let high = low.withOffset(.init(dx: 0, dy: -200))
            for (start, end) in [(low, high), (low, high), (high, low)] {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .init(150), thenHoldForDuration: 0)
            }
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "\(name) doesn't answer")
            attach(app, "\(name)-Keyboard-Dragged")
            
            // To the end of the page, wherever that left it. While the button is behind the keyboard the page can go up, so a pull that moves
            // nothing wasn't on the page, and neither were the slow ones, which start at the same place.
            for _ in 0..<4 {
                let before = button.frame.maxY
                guard before > top(of: keyboard, in: app) + 0.5 else { break }
                let start = lowOnThePage(above: keyboard, in: app)
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -200)))
                Thread.sleep(forTimeInterval: 1)
                XCTAssertLessThan(button.frame.maxY, before - 1, "\(name): the pull didn't move the page")
                hasMovedThePage = true
            }
            XCTAssertLessThanOrEqual(button.frame.maxY, top(of: keyboard, in: app) + 0.5, "\(name): the button can't be reached")
            XCTAssertTrue(button.isHittable, "\(name): the button can't be pressed")
            attach(app, "\(name)-Keyboard-End")
        }
        XCTAssertTrue(hasMovedThePage, "\(sheet.screen): no pull had to move the page at any size, so nothing shows that they were on it")
    }
    
    /// With the largest text, where the page scrolls. The fade is 40 high, so the middle of the word has to be 20 above the edge.
    /// - Parameter question: the alert that the button opens, if it doesn't close the sheet.
    private func checkThatItWaitsForItsWord(_ title: String, on sheet: Sheet, asking question: String? = nil) {
        let app = open(sheet, size: .largest)
        // Exactly this: a line of the page behind can end with the same words.
        let button = app.buttons[title].firstMatch
        let edge = app.windows.firstMatch.frame.maxY
        let half = button.frame.height / 2
        XCTAssertGreaterThan(half, 30, "The finger has to go down above the fade, or this proves nothing")
        
        bring(button, to: edge - 8 - half, in: app)
        XCTAssertEqual(button.frame.midY, edge - 8, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "\(sheet.screen)-Half-A-Word")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.minY + 6)).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(button.exists && button.isEnabled && !app.alerts.firstMatch.exists, "\(title) was pressed before its word could be read")
        
        bring(button, to: edge - 32 - half, in: app)
        XCTAssertEqual(button.frame.midY, edge - 32, accuracy: 4, "The button has to stand there, or this proves nothing")
        attach(app, "\(sheet.screen)-Word")
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: button.frame.midX, dy: button.frame.midY)).tap()
        let hasWorked = question.map { app.alerts[$0].firstMatch.waitForExistence(timeout: 5) } ?? button.waitForNonExistence(timeout: 5)
        XCTAssertTrue(hasWorked, "\(title) did nothing once its word could be read")
    }
    
    /// Scrolls until the upper edge of the button is there. Slowly, and the finger rests at the end, so that nothing goes on by itself.
    private func bring(_ button: XCUIElement, to y: CGFloat, above keyboard: XCUIElement? = nil, in app: XCUIApplication) {
        for _ in 0..<30 {
            let way = button.frame.minY - y
            guard abs(way) > 3 else { return }
            // The first points of a drag don't scroll.
            let step = min(max(way, -150), 150) + (way > 0 ? 10 : -10)
            let low = keyboard.map { lowOnThePage(above: $0, in: app) }
                ?? app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 1)).withOffset(.init(dx: 8, dy: -60))
            let start = low.withOffset(.init(dx: 0, dy: min(step, 0)))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -step)), withVelocity: abs(way) < 50 ? 60 : 300, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.3)
        }
    }
    
    /// Where a finger that pulls goes down with the keyboard open. Without a bar the keyboard also has an empty strip of about 15 points above its
    /// keys, and a finger there moves nothing, so this is well above that. In the margin, as the text field and the buttons begin 16 points from
    /// the edge.
    private func lowOnThePage(above keyboard: XCUIElement, in app: XCUIApplication) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 8, dy: top(of: keyboard, in: app) - 60))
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
        // XCTest also calls a button hittable that the fade at the lower edge hides, and there it takes no tap.
        for attempt in 0..<8 where !button.isHittable || (attempt < 4 && button.frame.midY > app.frame.maxY - 60) {
            if attempt < 4 {
                app.swipe(.up)
            } else {
                app.swipe(.down)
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
            for _ in 0..<4 where !button.isHittable || button.frame.maxY > app.frame.maxY - 60 {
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

// MARK: - The pages before a log-out

extension WitlySheetHeightUITests {
    private struct PageBeforeALogOut {
        let sheet: Sheet
        let title: String
        let text: String
        /// As they are below each other.
        let buttons: [String]
    }
    
    private var pagesBeforeALogOut: [PageBeforeALogOut] {
        [.init(sheet: onlyDevice, title: "Do you have your recovery code?", text: "This is your only device",
               buttons: ["Log out", "Check my recovery code", "Get a new code"]),
         .init(sheet: noCode, title: "You’re about to lose access", text: "You don’t have a recovery code yet",
               buttons: ["Get a recovery code", "Log out anyway"]),
         .init(sheet: lostAccount, title: "You won’t be able to get back in", text: "This is your only device, and you don’t have a recovery code.",
               buttons: ["Stay signed in", "Get a recovery code", "Log out anyway"]),
         .init(sheet: offline, title: "Your backup isn’t finished", text: "Witly can’t connect right now, and",
               buttons: ["Stay signed in", "Log out anyway"]),
         .init(sheet: slowBackup, title: "Your backup isn’t finished", text: "Some of your messages aren’t backed up yet. This can",
               buttons: ["Stay signed in", "Log out anyway"]),
         .init(sheet: noBackup, title: "You won’t be able to get back in", text: "This is your only device, and you don’t have a recovery code.",
               buttons: ["Stay signed in", "Get a recovery code", "Log out anyway"]),
         .init(sheet: noBackupWithCode, title: "Your messages aren’t being backed up", text: "If you log out now, you may not be able to open some",
               buttons: ["Stay signed in", "Get a new code", "Log out anyway"]),
         .init(sheet: noBackupOffline, title: "You won’t be able to get back in", text: "This is your only device, and you don’t have a recovery code.",
               buttons: ["Stay signed in", "Log out anyway"])]
    }
    
    private func openOnItsSide(_ page: PageBeforeALogOut, size: Size, isDark: Bool) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        var sheet = page.sheet
        sheet.environment["WITLY_DARK"] = isDark ? "1" : "0"
        return open(sheet, size: size)
    }
    
    private func openRemoveDevice(size: Size, isDark: Bool) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        return open(.init(screen: "question-remove-device", button: "Cancel", environment: ["WITLY_DARK": isDark ? "1" : "0"]), size: size)
    }
    
    /// The title and, below it, the text are in the window and end above the buttons.
    private func checkTheQuestion(in app: XCUIApplication, isAbove buttons: CGFloat) {
        checkTheWords("Remove this device from your account?", "Make sure you always have access", in: app, areAbove: buttons)
    }
    
    private func text(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }
    
    private func checkTheWords(_ titleStart: String, _ textStart: String, in app: XCUIApplication, areAbove buttons: CGFloat) {
        let title = text(titleStart, in: app)
        let text = text(textStart, in: app)
        XCTAssertTrue(title.exists && text.exists)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(title.frame), "The title has to be in view")
        XCTAssertLessThanOrEqual(title.frame.maxY, text.frame.minY + 0.5)
        XCTAssertLessThanOrEqual(text.frame.maxY, buttons + 0.5, "A button covers the text")
    }
}
