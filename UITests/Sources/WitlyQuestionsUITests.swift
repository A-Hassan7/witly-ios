//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Every question that deletes, removes or logs out is an alert with a safe way out that can be seen. A few questions are a card of our
/// own: those about a message that didn't go out are here, "Save changes?" is in `WitlyKnowsLockUITests` and "Stop making" in
/// `WitlyMakingUITests`. On made-up data. Run it on iOS 26 or newer, where a `confirmationDialog` leaves its Cancel out.
@MainActor
final class WitlyQuestionsUITests: XCTestCase {
    func testDeletingACreation() {
        let app = launch("creation-page", settings: ["WITLY_END": "1"])
        checkCancel(in: app, after: "Delete", question: "Delete this for good?", confirm: "Delete")
    }
    
    func testStartingOverOnSlack() {
        let app = launch("slackStartOver")
        checkCancel(in: app, after: "Start over", question: "Start over?", confirm: "Start over")
        
        app.buttons["Start over"].firstMatch.tap()
        let question = app.alerts["Start over?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.staticTexts["We’ll email a new code."].exists)
        // Nothing is dangerous here, so neither button is filled.
        Thread.sleep(forTimeInterval: 1)
        let (cancel, startOver) = (fill(of: question.buttons["Cancel"].firstMatch), fill(of: question.buttons["Start over"].firstMatch))
        XCTAssertEqual(cancel.count, 3)
        for (one, other) in zip(cancel, startOver) {
            XCTAssertEqual(one, other, accuracy: 12, "\(cancel) \(startOver)")
        }
        // We give Return no button here. What iOS does with it is only in the picture. On a second question, as the first one after the
        // simulator's start ignores every key.
        app.typeKey("\n", modifierFlags: [])
        if !question.waitForNonExistence(timeout: 2) {
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            question.buttons["Cancel"].firstMatch.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 5))
            app.buttons["Start over"].firstMatch.tap()
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            app.typeKey("\n", modifierFlags: [])
        }
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Start-Over-After-Return")
    }
    
    /// Return takes it, and iOS fills the button for Return. The first question is in the redesign's colour, the second in today's violet.
    func testCancelBesideARedButtonIsGrey() {
        for (isDark, appearance) in [("0", "Light"), ("1", "Dark")] {
            var app = openLogOutQuestion(settings: ["WITLY_DARK": isDark])
            checkGrey(app.alerts.firstMatch, in: app, name: "Cancel-Log-Out-\(appearance)")
            
            app = launch("chatInfoEnd", settings: ["WITLY_CHAT_INFO": "1", "WITLY_DARK": isDark])
            checkCancel(in: app, after: "Remove from Chats", question: "Remove this chat?", confirm: "Remove", closes: false)
            checkGrey(app.alerts.firstMatch, in: app, name: "Cancel-Remove-This-Chat-\(appearance)")
        }
    }
    
    /// Without a recovery code. Settings is there too, and doesn't take the place of Cancel.
    func testLoggingOutWithoutARecoveryCode() {
        let app = openLogOutQuestion()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        let question = app.alerts.firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers())
        attach(app, "Log-Out-Without-Code")
        XCTAssertTrue(question.buttons["Get a recovery code"].exists)
        XCTAssertTrue(question.buttons["Log out"].exists)
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(logOut.exists)
    }
    
    /// Everything that logs out from the page of the only device is on it, and the X is the way out. Run it on an iPhone SE too, which has the least room.
    func testThePageOfTheOnlyDevice() {
        let app = launch("logOutOnlyDevice")
        let logOut = app.buttons["Log out"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 20))
        // Until the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Only-Device")
        XCTAssertTrue(app.buttons["Close"].firstMatch.isHittable)
        XCTAssertFalse(app.buttons["Cancel"].exists)
        // The box around the name has 20 points below it.
        XCTAssertLessThanOrEqual(app.descendants(matching: .any)["Sam"].firstMatch.frame.maxY + 20, logOut.frame.minY)
    }
    
    /// On a hardware keyboard. By itself iOS presses the red button for Return. Escape is not checked: a test can't send it to the simulator.
    func testReturnAndCommandFullStopTakeTheWayOut() {
        // Three starts of the app take longer than the two minutes of the test plan.
        executionTimeAllowance = 300
        var app = launch("creation-page", settings: ["WITLY_END": "1"])
        checkKeys(in: app, after: "Delete", question: "Delete this for good?")
        
        app = launch("iconNames", settings: ["WITLY_ICON": "ownPhoto", "WITLY_MESSAGE_MENU": "1"])
        let info = app.buttons["Info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 20))
        info.tap()
        checkKeys(in: app, after: "Delete file", question: "Delete for everyone?")
        
        app = launch("chatInfoGroupEnd", settings: ["WITLY_CHAT_INFO": "1"])
        checkKeys(in: app, after: "Remove from Chats", question: "Remove this group from Chats?")
    }
    
    /// Three buttons, and a group whose removal can be seen as it never ends.
    func testReturnAndCommandFullStopNeitherLogOutNorRemove() {
        var app = openLogOutQuestion()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        for key in Self.keys {
            press(key, on: app.alerts.firstMatch, in: app) {
                // It is open already the first time.
                if !app.alerts.firstMatch.exists {
                    logOut.tap()
                }
            }
            XCTAssertTrue(logOut.exists)
        }
        
        app = launch("appLeaving", settings: ["WITLY_INBOX": "1"])
        for key in Self.keys {
            press(key, on: app.alerts["Remove this group from Chats?"].firstMatch, in: app) {
                hold("Flat 4", in: app)
                app.buttons["Remove from Chats"].firstMatch.tap()
            }
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Removing group'")).firstMatch.exists)
        }
    }
    
    /// Slack may not let the user delete.
    func testDeletingAMessageOnSlack() {
        let app = launch("message", settings: ["WITLY_MESSAGE": "slack", "WITLY_MESSAGE_MENU": "1"])
        let question = checkCancel(in: app, after: "Delete for everyone", question: "Delete for everyone?", confirm: "Delete", closes: false)
        XCTAssertTrue(question.staticTexts["Workspace rules apply."].exists)
        XCTAssertFalse(question.staticTexts["This cannot be undone."].exists)
    }
    
    /// The viewer closes with the question on it.
    func testDeletingAnOpenedFile() {
        let app = launch("iconNames", settings: ["WITLY_ICON": "ownPhoto", "WITLY_MESSAGE_MENU": "1"])
        let info = app.buttons["Info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 20))
        info.tap()
        checkCancel(in: app, after: "Delete file", question: "Delete for everyone?", confirm: "Delete")
        
        app.buttons["Delete file"].firstMatch.tap()
        let question = app.alerts["Delete for everyone?"].firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers())
        question.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Delete file"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(info.waitForNonExistence(timeout: 5), "The photo closes too.")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "File-Deleted")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    /// The user stays in it on WhatsApp.
    func testRemovingAGroupFromChats() {
        let app = launch("chatInfoGroupEnd", settings: ["WITLY_CHAT_INFO": "1"])
        let question = checkCancel(in: app, after: "Remove from Chats", question: "Remove this group from Chats?", confirm: "Remove", closes: false)
        XCTAssertTrue(question.staticTexts["You’ll still be in the group on WhatsApp. It comes back here when something new happens in it."].exists)
        XCTAssertFalse(app.buttons["Leave chat"].exists)
    }
    
    func testRemovingAChatBetweenTwoFromChats() {
        let app = launch("chatInfoEnd", settings: ["WITLY_CHAT_INFO": "1"])
        let question = checkCancel(in: app, after: "Remove from Chats", question: "Remove this chat?", confirm: "Remove", closes: false)
        XCTAssertTrue(question.staticTexts["It stays on WhatsApp. It comes back here when something new happens in it."].exists)
        XCTAssertFalse(app.buttons["Leave chat"].exists)
    }
    
    /// Nobody has tried it there yet. Reporting stays.
    func testLeavingIsHiddenOnInstagramAndSlack() {
        for platform in ["instagram", "slack"] {
            for screen in ["chatInfoEnd", "chatInfoGroupEnd"] {
                let app = launch(screen, settings: ["WITLY_CHAT_INFO": "1", "WITLY_FROM": platform])
                XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Report chat'")).firstMatch.waitForExistence(timeout: 20))
                attach(app, "Hidden-\(platform)-\(screen)")
                XCTAssertFalse(app.buttons["Leave chat"].exists)
                XCTAssertFalse(app.buttons["Remove from Chats"].exists)
            }
            let app = launch("reportChat", settings: ["WITLY_FROM": platform])
            XCTAssertTrue(app.buttons["Send report"].firstMatch.waitForExistence(timeout: 20))
            attach(app, "Hidden-\(platform)-reportChat")
            XCTAssertEqual(app.switches.count, 0)
        }
    }
    
    /// Only a chat from no other app says that it can be left.
    func testLeavingAGroupFromNoOtherApp() {
        var app = launch("chatInfoGroupEnd", settings: ["WITLY_CHAT_INFO": "1", "WITLY_FROM": "unknown"])
        XCTAssertTrue(app.buttons["Leave chat"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Remove from Chats"].exists)
        app = launch("reportChat", settings: ["WITLY_FROM": "unknown"])
        XCTAssertTrue(app.switches["Leave chat"].firstMatch.waitForExistence(timeout: 20))
    }
    
    /// Held in the inbox. Removing never ends here.
    func testRemovingAHeldChat() {
        for (name, title, running) in [("Flat 4", "Remove this group from Chats?", "Removing group"), ("Mum", "Remove this chat?", "Removing chat")] {
            let app = launch("appLeaving", settings: ["WITLY_INBOX": "1"])
            hold(name, in: app)
            attach(app, "Held-\(name)")
            let question = checkCancel(in: app, after: "Remove from Chats", question: title, confirm: "Remove", closes: false)
            question.buttons["Cancel"].firstMatch.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 5))
            
            hold(name, in: app)
            app.buttons["Remove from Chats"].firstMatch.tap()
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            question.buttons["Remove"].firstMatch.tap()
            let words = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", running)).firstMatch
            XCTAssertTrue(words.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            attach(app, running.replacingOccurrences(of: " ", with: "-") + "-Inbox")
        }
    }
    
    func testAHeldChatFromInstagramOrSlackCannotBeRemoved() {
        let app = launch("appLeaving", settings: ["WITLY_INBOX": "1"])
        for name in ["Kofi", "Design team"] {
            hold(name, in: app)
            attach(app, "Held-\(name)")
            XCTAssertFalse(app.buttons["Remove from Chats"].exists)
            XCTAssertFalse(app.buttons["Leave chat"].exists)
            // The edge of the screen, which neither the chat nor its menu reaches. The menu has no button to close it.
            app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.5)).withOffset(.init(dx: 5, dy: 0)).tap()
            XCTAssertTrue(app.descendants(matching: .any)["witly-inbox-held_chat"].firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Chat info"].exists)
        }
    }
    
    /// It never ends here.
    func testWhatTheAppSaysWhileAGroupIsRemoved() {
        let app = launch("chatInfoGroupLeaving", settings: ["WITLY_CHAT_INFO": "1"])
        let remove = app.buttons["Remove from Chats"].firstMatch
        XCTAssertTrue(app.staticTexts["Chat info"].firstMatch.waitForExistence(timeout: 20))
        for _ in 0..<6 where !(remove.exists && remove.isHittable) {
            app.swipeUp()
        }
        remove.tap()
        let question = app.alerts["Remove this group from Chats?"].firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers())
        question.buttons["Remove"].firstMatch.tap()
        let words = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Removing group'")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Removing-Group")
    }
    
    func testTheSwitchOfTheReportPage() {
        let app = launch("reportChat")
        XCTAssertTrue(app.switches["Remove from Chats"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["It comes back when something new happens in it."].exists)
        attach(app, "Report-Chat")
        XCTAssertFalse(app.switches["Leave chat"].exists)
    }
    
    func testWhatTheReportPageSaysAfterwards() {
        var app = report()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Reported and removed from Chats'")).firstMatch.waitForExistence(timeout: 5))
        attach(app, "Reported-And-Removed")
        
        app = report(settings: ["WITLY_REPORT": "notRemoved"])
        let alert = app.alerts["Reported, but the chat couldn’t be removed."].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        attach(app, "Reported-Not-Removed")
        XCTAssertTrue(alert.buttons["Dismiss"].exists)
        XCTAssertTrue(alert.buttons["Try again"].exists)
    }
    
    // MARK: - Our own card
    
    func testWhatDidNotGoOutIsOurCard() {
        // Six starts of the app take longer than the two minutes of the test plan.
        executionTimeAllowance = 300
        for (screen, title) in [("message", "Might not have sent"), ("edit", "Edit not sent"), ("deletion", "Not deleted in WhatsApp")] {
            for (isDark, appearance) in [("0", "Light"), ("1", "Dark")] {
                let app = launch("chat-notices-tap-\(screen)", settings: ["WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_DARK": isDark])
                let card = ownCard(in: app)
                XCTAssertTrue(card.waitForExistence(timeout: 20), title)
                XCTAssertTrue(card.staticTexts[title].exists, title)
                Thread.sleep(forTimeInterval: 1)
                attach(app, "Own-Card-\(screen)-\(appearance)")
                // The same quiet fill for each of them.
                let fills = card.buttons.allElementsBoundByIndex.map { fill(of: $0) }
                XCTAssertFalse(fills.isEmpty, title)
                for fill in fills {
                    XCTAssertEqual(fill.count, 3, title)
                    XCTAssertLessThan((fill.max() ?? 255) - (fill.min() ?? 0), 40, "\(title) \(fill)")
                    XCTAssertEqual(fill, fills[0], title)
                }
            }
        }
    }
    
    // MARK: - Messages from before a new start
    
    func testLockedMessages() {
        for (isDark, appearance) in [("0", "Light"), ("1", "Dark")] {
            let app = launch("chat-locked", settings: ["WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1", "WITLY_DARK": isDark])
            let locked = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "This message is locked")).firstMatch
            XCTAssertTrue(locked.waitForExistence(timeout: 20))
            for words in ["See it in WhatsApp.", "Locked message", "Waiting for this message"] {
                XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch.exists, words)
            }
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Locked-Messages-\(appearance)")
        }
    }
    
    func testOurCardClosesWithATapBesideIt() {
        let app = launch("chat-notices-tap-message", settings: ["WITLY_LOOK": "1", "WITLY_IDEA_CARD": "1"])
        let card = ownCard(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: app.frame.midX, dy: card.frame.minY - 60)).tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
    }
    
    // MARK: - Helpers
    
    private func ownCard(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-question"].firstMatch
    }
    
    /// Without a recovery code, so that Settings is there too.
    private func openLogOutQuestion(settings: [String: String] = [:], line: UInt = #line) -> XCUIApplication {
        let app = launch("logOut", settings: settings.merging(["WITLY_LOOK": "1", "WITLY_BAR": "1", "WITLY_BOARD": "1", "WITLY_LOG_OUT": "noCode"]) { $1 })
        let account = app.buttons["witly-board-account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 20), line: line)
        account.tap()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 10), line: line)
        logOut.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20), line: line)
        return app
    }
    
    /// The accent has a red, green and blue far apart, and a grey nearly the same.
    private func checkGrey(_ question: XCUIElement, in app: XCUIApplication, name: String, line: UInt = #line) {
        // Until the question stands.
        Thread.sleep(forTimeInterval: 1)
        attach(app, name)
        let fill = fill(of: question.buttons["Cancel"].firstMatch)
        XCTAssertEqual(fill.count, 3, line: line)
        XCTAssertLessThan((fill.max() ?? 255) - (fill.min() ?? 0), 40, "\(name) \(fill)", line: line)
    }
    
    /// Red, green and blue beside the word of a button, each up to 255.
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
    
    /// Opens the menu of a chat in the inbox.
    private func hold(_ name: String, in app: XCUIApplication, line: UInt = #line) {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), line: line)
        row.press(forDuration: 1)
        XCTAssertTrue(app.buttons["Chat info"].firstMatch.waitForExistence(timeout: 5), line: line)
    }
    
    /// Reports the made-up group and removes it.
    private func report(settings: [String: String] = [:]) -> XCUIApplication {
        let app = launch("reportChat", settings: settings)
        let remove = app.switches["Remove from Chats"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 20))
        // Its thumb: a tap in the middle of the row may do nothing.
        remove.coordinate(withNormalizedOffset: .init(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(remove.value as? String, "1")
        let types = [XCUIElement.ElementType.textField, .textView].map(\.rawValue)
        app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@", types)).firstMatch.tap()
        app.typeText("Spam")
        app.buttons["Send report"].firstMatch.tap()
        return app
    }
    
    /// `XCUIKeyboardKey.return` and `.escape` don't reach an alert in the simulator. A line break is Return. Nothing stands for Escape, so it isn't
    /// checked here, only Command and full stop, which cancels too.
    private static let keys: [(name: String, key: String, flags: XCUIElement.KeyModifierFlags)] = [("Return", "\n", []), ("Command and full stop", ".", .command)]
    
    /// Both keys close the question, and what it asks about is still there.
    private func checkKeys(in app: XCUIApplication, after button: String, question title: String, wayOut: String = "Cancel", line: UInt = #line) {
        let opener = app.buttons[button].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 20), line: line)
        // Until the page or the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        for key in Self.keys {
            press(key, on: app.alerts[title].firstMatch, in: app, wayOut: wayOut, line: line) { opener.tap() }
            XCTAssertTrue(opener.exists, "\(title) \(key.name) changes nothing.", line: line)
        }
    }
    
    /// Opens the question and presses the key. The first question after the simulator's start ignores every key, and the next one takes the first.
    /// So if nothing happens, the question is closed with its button and opened once more.
    private func press(_ key: (name: String, key: String, flags: XCUIElement.KeyModifierFlags), on question: XCUIElement, in app: XCUIApplication,
                       wayOut: String = "Cancel", line: UInt = #line, open: () -> Void) {
        open()
        XCTAssertTrue(question.waitForExistence(timeout: 20), line: line)
        app.typeKey(key.key, modifierFlags: key.flags)
        // A key that arrives closes the question, whichever button it takes.
        if !question.waitForNonExistence(timeout: 2) {
            XCTAssertTrue(question.waitUntilItTakesAnswers(), line: line)
            question.buttons[wayOut].firstMatch.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 5), line: line)
            open()
            XCTAssertTrue(question.waitForExistence(timeout: 20), line: line)
            app.typeKey(key.key, modifierFlags: key.flags)
        }
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "\(key.name) closes it.", line: line)
        // For what the red button would do.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.alerts.firstMatch.exists, line: line)
    }
    
    /// - Parameter wayOut: the button that changes nothing.
    /// - Parameter closes: whether to tap it, which has to leave the button there.
    @discardableResult
    private func checkCancel(in app: XCUIApplication, after button: String, question title: String, confirm: String, wayOut: String = "Cancel", closes: Bool = true,
                             line: UInt = #line) -> XCUIElement {
        let opener = app.buttons[button].firstMatch
        XCTAssertTrue(opener.waitForExistence(timeout: 20), line: line)
        // Until the page or the sheet stands.
        Thread.sleep(forTimeInterval: 1)
        opener.tap()
        let question = app.alerts[title].firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers(), line: line)
        attach(app, title.replacingOccurrences(of: " ", with: "-"))
        XCTAssertTrue(question.buttons[confirm].exists, line: line)
        XCTAssertTrue(question.buttons[wayOut].firstMatch.isHittable, line: line)
        if closes {
            question.buttons[wayOut].firstMatch.tap()
            XCTAssertTrue(question.waitForNonExistence(timeout: 5), line: line)
            XCTAssertTrue(opener.exists, "\(wayOut) changes nothing.", line: line)
        }
        return question
    }
    
    private func launch(_ screen: String, settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = settings.merging(["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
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
