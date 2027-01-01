//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Log out on the page Account in You. Run it on an iPhone.
@MainActor
final class WitlyLogOutUITests: XCTestCase {
    /// The look for unsent messages takes 8 seconds there.
    func testADoubleTapShowsThatItLooksAndAsksOnce() {
        let app = launch("logOut")
        let account = app.buttons["witly-board-account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 20))
        // You still moves while it comes in, and the tap would hit the row beside it.
        waitUntilStill(app)
        account.tap()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 10))
        waitUntilStill(app)
        XCTAssertTrue(logOut.isEnabled)
        let height = logOut.frame.height
        attach(app, "Before")
        
        logOut.doubleTap()
        
        XCTAssertTrue(logOut.wait(for: \.isEnabled, toEqual: false, timeout: 3))
        XCTAssertEqual(logOut.value as? String, "Loading…")
        XCTAssertEqual(logOut.frame.height, height, accuracy: 1, "The row keeps its height")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        attach(app, "Looking")
        
        let question = app.alerts["Log out of Witly?"].firstMatch
        XCTAssertTrue(question.waitUntilItTakesAnswers(timeout: 20))
        attach(app, "Question")
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(logOut.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertNotEqual(logOut.value as? String, "Loading…")
        
        // A second check would ask within 8 seconds.
        XCTAssertFalse(question.waitForExistence(timeout: 10))
        attach(app, "After-Cancel")
    }
    
    func testWithoutARecoveryCodeTheWarningOffersOne() {
        for isDark in [false, true] {
            let appearance = isDark ? "dark" : "light"
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "noCode"])
            let warning = openWarning(in: app)
            XCTAssertTrue(warning.buttons["Log out"].exists)
            XCTAssertTrue(warning.buttons["Cancel"].exists)
            XCTAssertFalse(warning.buttons["Settings"].exists)
            attach(app, "Warning-no-code-\(appearance)")
            
            warning.buttons["Get a recovery code"].firstMatch.tap()
            let title = app.staticTexts["Save your recovery code"].firstMatch
            // The page once stayed empty but for its title in the bar. The picture is there then too.
            let isThere = title.waitForExistence(timeout: 10)
            attach(app, "Save-your-recovery-code-\(appearance)")
            XCTAssertTrue(isThere, "The page is empty")
            XCTAssertTrue(app.buttons["Get my code"].firstMatch.exists)
            XCTAssertTrue(app.switches["Back up my chats"].firstMatch.exists)
            checkBackLeadsToAccount(from: title, in: app)
        }
    }
    
    /// Nobody knows whether the new code counts.
    func testTheQuestionSaysThatTheNewCodeIsUnclear() {
        checkNewCode(["codeUnclear", "codeUnclearFirst"], offersCode: false)
    }
    
    /// It counts, and nobody has seen it.
    func testTheQuestionOffersTheNewCodeThatNobodyHasSeen() {
        checkNewCode(["codeUnseen", "codeUnseenFirst"], offersCode: true)
    }
    
    private static let newCodeWords = [
        "codeUnclear": "We can’t tell yet which recovery code works: your old one, or a new one you haven’t seen. "
            + "If it’s the new one, you may not be able to open your old messages on another phone.",
        "codeUnclearFirst": "We can’t tell yet if your new recovery code is ready, and you haven’t seen it. "
            + "Without it, you may not be able to open your old messages on another phone.",
        "codeUnseen": "Your old recovery code no longer works, and you haven’t seen the new one yet. "
            + "Without it, you may not be able to open your old messages on another phone.",
        "codeUnseenFirst": "You haven’t seen your new recovery code yet. Without it, you may not be able to open your old messages on another phone."
    ]
    /// Where the code can't be shown.
    private static let signInHere = " If you log out, sign in again on this phone first."
    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"
    
    private func checkNewCode(_ settings: [String], offersCode: Bool) {
        for setting in settings {
            for isDark in [false, true] {
                let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": setting])
                let question = openWarning(in: app)
                attach(app, "Question-\(setting)-\(isDark ? "dark" : "light")")
                checkWords(Self.newCodeWords[setting], in: question)
                XCTAssertEqual(question.buttons["Show my code"].exists, offersCode, setting)
            }
        }
    }
    
    /// The code shows without another tap, and nothing logs out by itself.
    func testShowMyCodeShowsItAtOnceAndLeadsBackToAccount() {
        let app = launch("logOut", settings: ["WITLY_LOG_OUT": "codeUnseen", "WITLY_CODE": "unseen"])
        let question = openWarning(in: app)
        question.buttons["Show my code"].firstMatch.tap()
        let code = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "MADE UPMA")).firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 10), "It waits for no other button")
        waitUntilStill(app)
        attach(app, "Code-at-once")
        
        app.buttons["I’ve saved it"].firstMatch.tap()
        XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.waitForExistence(timeout: 10), "Back where Log out was tapped")
        XCTAssertTrue(code.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 3)
        attach(app, "Code-saved")
        XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.isHittable, "It never logs out by itself")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    /// A question over the page, with its title, its whole text and both ways on.
    private func checkWords(_ words: String?, in question: XCUIElement) {
        XCTAssertEqual(question.label, "Log out of Witly?")
        // By a predicate, as a query by the words themselves takes no more than 128 characters.
        XCTAssertTrue(question.staticTexts.matching(NSPredicate(format: "label == %@", words ?? "?")).firstMatch.exists, words ?? "No words")
        XCTAssertTrue(question.buttons["Log out anyway"].exists)
        XCTAssertTrue(question.buttons["Cancel"].exists)
    }
    
    /// The page of the only device says it in place of its usual text.
    func testThePageOfTheOnlyDeviceSpeaksOfTheNewCode() {
        for (setting, offersCode) in [("codeUnclear", false), ("codeUnseen", true)] {
            for isDark in [false, true] {
                let app = launch("logOutOnlyDevice", isDark: isDark, settings: ["WITLY_LOG_OUT": setting])
                let words = app.staticTexts.matching(NSPredicate(format: "label == %@", Self.newCodeWords[setting] ?? "?")).firstMatch
                XCTAssertTrue(words.waitForExistence(timeout: 20), setting)
                waitUntilStill(app)
                attach(app, "Only-device-\(setting)-\(isDark ? "dark" : "light")")
                XCTAssertTrue(app.staticTexts["Log out of Witly?"].firstMatch.exists)
                XCTAssertEqual(app.buttons["Show my code"].firstMatch.exists, offersCode, setting)
                XCTAssertTrue(app.buttons["Log out anyway"].firstMatch.isHittable)
                XCTAssertTrue(app.buttons["Cancel"].firstMatch.isHittable)
                XCTAssertFalse(app.buttons["Get a new code"].firstMatch.exists)
            }
        }
    }
    
    /// The code must not show on a locked app.
    func testForgotPINSpeaksOfTheNewCode() {
        for isDark in [false, true] {
            let app = launch("enterPIN", isDark: isDark, settings: ["WITLY_LOG_OUT": "codeUnseen"])
            let forgotPIN = app.buttons["Forgot PIN?"].firstMatch
            XCTAssertTrue(forgotPIN.waitForExistence(timeout: 20))
            waitUntilStill(app)
            forgotPIN.tap()
            let first = app.alerts["This device is being removed"].firstMatch
            XCTAssertTrue(first.waitUntilItTakesAnswers(timeout: 10))
            first.buttons["OK"].firstMatch.tap()
            let question = app.alerts["Log out of Witly?"].firstMatch
            XCTAssertTrue(question.waitUntilItTakesAnswers(timeout: 20))
            attach(app, "Forgot-PIN-codeUnseen-\(isDark ? "dark" : "light")")
            checkWords(Self.newCodeWords["codeUnseen"].map { $0 + Self.signInHere }, in: question)
            XCTAssertFalse(question.buttons["Show my code"].exists)
        }
    }
    
    /// Without a backup there is no code to get, so the button doesn't promise one.
    func testWithoutABackupTheWarningSaysSettings() {
        let app = launch("logOut", settings: ["WITLY_LOG_OUT": "noBackup"])
        let warning = openWarning(in: app)
        XCTAssertEqual(warning.label, "Your messages aren’t being backed up")
        XCTAssertTrue(warning.buttons["Log out anyway"].exists)
        XCTAssertFalse(warning.buttons["Get a recovery code"].exists)
        attach(app, "Warning-no-backup")
        
        warning.buttons["Settings"].firstMatch.tap()
        let backup = app.switches["Back up my chats"].firstMatch
        let isThere = backup.waitForExistence(timeout: 10)
        attach(app, "No-backup")
        XCTAssertTrue(isThere, "The page is empty")
        XCTAssertFalse(app.buttons["Get my code"].firstMatch.exists)
        checkBackLeadsToAccount(from: backup, in: app)
    }
    
    /// The app was opened without a connection, so it can't know about the recovery, and the newest message isn't backed up.
    func testOpenedWithoutAConnectionItSaysThatTheBackupIsNotFinished() {
        for isDark in [false, true] {
            let appearance = isDark ? "dark" : "light"
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "openedOffline"])
            tapLogOut(in: app)
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertFalse(app.alerts.firstMatch.exists)
            XCTAssertFalse(app.buttons["Check my recovery code"].firstMatch.exists, "It would call the right code incorrect")
            XCTAssertFalse(app.buttons["Get a new code"].firstMatch.exists, "It would open a page that only says that an error occurred")
            attach(app, "Opened-offline-question-\(appearance)")
            
            app.buttons[A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout].firstMatch.tap()
            let title = app.staticTexts["Your backup isn’t finished"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertTrue(app.buttons["Log out anyway"].firstMatch.exists)
            attach(app, "Opened-offline-not-finished-\(appearance)")
            
            app.buttons["Stay signed in"].firstMatch.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    /// The way from the warning through a new code to the log-out. The new backup takes ten seconds.
    func testWithoutABackupANewCodeStartsOneBeforeTheLogOut() {
        for isDark in [false, true] {
            let appearance = isDark ? "dark" : "light"
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "backupOff"])
            tapLogOut(in: app)
            let title = app.staticTexts["You won’t be able to get back in"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            XCTAssertFalse(app.alerts.firstMatch.exists)
            attach(app, "No-backup-runs-\(appearance)")
            
            app.buttons["Get a recovery code"].firstMatch.tap()
            let copy = app.buttons[A11yIdentifiers.secureBackupRecoveryKeyScreen.copyRecoveryKey].firstMatch
            XCTAssertTrue(copy.waitForExistence(timeout: 10), "It has to make the code at once")
            attach(app, "No-backup-new-code-\(appearance)")
            copy.tap()
            app.buttons[A11yIdentifiers.secureBackupRecoveryKeyScreen.done].firstMatch.tap()
            let question = app.alerts["Have you saved your recovery code?"].firstMatch
            XCTAssertTrue(question.waitForExistence(timeout: 5))
            question.buttons["Continue"].firstMatch.tap()
            
            let progress = app.progressIndicators.firstMatch
            XCTAssertTrue(progress.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            // Not by its words, which the button on the page Account behind the sheet has too.
            let logOut = app.buttons[A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout].firstMatch
            XCTAssertTrue(progress.exists)
            XCTAssertFalse(logOut.exists, "Not before the backup is finished")
            XCTAssertFalse(app.buttons["Log out anyway"].exists)
            attach(app, "No-backup-progress-\(appearance)")
            
            // Then it asks, and stays.
            XCTAssertTrue(app.staticTexts["Do you have your recovery code?"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(logOut.waitForExistence(timeout: 5))
            XCTAssertEqual(logOut.label, "Log out")
            Thread.sleep(forTimeInterval: 3)
            XCTAssertTrue(logOut.exists, "It never logs out by itself")
            attach(app, "No-backup-finished-\(appearance)")
        }
    }
    
    /// Nothing is left to back up, and the phone takes its backup for a working one.
    func testABackupThatTheServerHasLostIsSaidBeforeTheLogOut() {
        for isDark in [false, true] {
            let app = launch("logOut", isDark: isDark, settings: ["WITLY_LOG_OUT": "backupGone"])
            tapLogOut(in: app)
            XCTAssertTrue(app.staticTexts["Your messages aren’t being backed up"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertFalse(app.alerts.firstMatch.exists)
            XCTAssertTrue(app.buttons["Get a new code"].firstMatch.exists)
            XCTAssertTrue(app.buttons["Log out anyway"].firstMatch.exists)
            attach(app, "Backup-gone-\(isDark ? "dark" : "light")")
        }
    }
    
    /// A new code from here ends the one from before too.
    /// The page said that a log-out costs the account, so a code that didn't come must not log out.
    func testClosingThePageWithoutANewCodeDoesNotLogOut() {
        for (setting, close) in [("codeFails", "Cancel"), ("codeRefused", "OK")] {
            let app = launch("logOut", settings: ["WITLY_LOG_OUT": setting])
            tapLogOut(in: app)
            let title = app.staticTexts["You won’t be able to get back in"].firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            waitUntilStill(app)
            app.buttons["Get a recovery code"].firstMatch.tap()
            let button = app.buttons[close].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            waitUntilStill(app)
            attach(app, "No-new-code-\(setting)")
            button.tap()
            
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            // It would be logged out, or wait for the backup, by now.
            Thread.sleep(forTimeInterval: 3)
            attach(app, "After-\(setting)")
            XCTAssertTrue(title.exists)
            XCTAssertTrue(app.buttons["Get a recovery code"].firstMatch.isHittable)
            XCTAssertTrue(app.buttons["Stay signed in"].firstMatch.exists)
        }
    }
    
    func testANewCodeBeforeTheLogOutAsksFirst() {
        let app = launch("logOutOnlyDevice")
        let newCode = app.buttons["Get a new code"].firstMatch
        XCTAssertTrue(newCode.waitForExistence(timeout: 20))
        waitUntilStill(app)
        newCode.tap()
        let question = app.alerts["Get a new code?"].firstMatch
        let isThere = question.waitForExistence(timeout: 5)
        attach(app, "New-code-question")
        XCTAssertTrue(isThere)
        question.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(newCode.exists)
    }
    
    /// Run it on an iPhone SE, which has the least room.
    func testTheQuestionOnConfirmYourIdentityCanBeReadWithTheLargestText() {
        let app = launch("confirmIdentity", size: Self.largestText)
        let signOut = app.buttons["Log out"].firstMatch
        XCTAssertTrue(signOut.waitForExistence(timeout: 20))
        signOut.tap()
        let question = app.alerts["Your messages aren’t being backed up"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 20))
        let text = question.staticTexts["If you log out now, you may not be able to open some of your messages again, even if you have a recovery code."].firstMatch
        XCTAssertTrue(text.exists)
        XCTAssertTrue(question.buttons["Log out anyway"].exists)
        XCTAssertTrue(question.buttons["Cancel"].exists)
        
        checkItCanBeReadToItsEnd(text, in: question, of: app, name: "Confirm-identity-largest")
    }
    
    /// The longest of the four, with the sentence behind it. Run it on an iPhone SE, which has the least room.
    func testTheQuestionAboutAnUnclearCodeCanBeReadWithTheLargestText() {
        let app = launch("confirmIdentity", size: Self.largestText, settings: ["WITLY_LOG_OUT": "codeUnclear"])
        let signOut = app.buttons["Log out"].firstMatch
        XCTAssertTrue(signOut.waitForExistence(timeout: 20))
        signOut.tap()
        let question = app.alerts["Log out of Witly?"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 20))
        let words = (Self.newCodeWords["codeUnclear"] ?? "?") + Self.signInHere
        checkWords(words, in: question)
        checkItCanBeReadToItsEnd(question.staticTexts.matching(NSPredicate(format: "label == %@", words)).firstMatch, in: question, of: app,
                                 name: "Code-unclear-largest")
    }
    
    /// The same on the page of the only device, which scrolls. Run it on an iPhone SE too.
    func testThePageAboutAnUnclearCodeCanBeUsedWithTheLargestText() {
        let app = launch("logOutOnlyDevice", size: Self.largestText, settings: ["WITLY_LOG_OUT": "codeUnclear"])
        let words = app.staticTexts.matching(NSPredicate(format: "label == %@", Self.newCodeWords["codeUnclear"] ?? "?")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 20))
        waitUntilStill(app)
        attach(app, "Only-device-code-unclear-largest")
        let cancel = app.buttons["Cancel"].firstMatch
        for _ in 0..<8 where !cancel.isHittable {
            app.swipeUp(velocity: .slow)
        }
        attach(app, "Only-device-code-unclear-largest-end")
        XCTAssertTrue(cancel.isHittable)
    }
    
    private func checkItCanBeReadToItsEnd(_ text: XCUIElement, in question: XCUIElement, of app: XCUIApplication, name: String) {
        // iOS scrolls what doesn't fit, with the buttons below it or in it. So the end of the text has to come into view.
        let box = question.scrollViews.firstMatch
        func bottom() -> CGFloat {
            min(box.exists ? box.frame.maxY : .infinity, question.frame.maxY, app.windows.firstMatch.frame.maxY)
        }
        attach(app, name)
        for _ in 0..<8 where text.frame.maxY > bottom() + 0.5 {
            (box.exists ? box : question).swipeUp(velocity: .slow)
        }
        attach(app, "\(name)-end")
        XCTAssertLessThanOrEqual(text.frame.maxY, bottom() + 0.5, "The text has to be readable to its end")
    }
    
    // MARK: - Helpers
    
    /// The question of Log out on the page Account, with something to do before it.
    private func openWarning(in app: XCUIApplication) -> XCUIElement {
        tapLogOut(in: app)
        let warning = app.alerts.firstMatch
        XCTAssertTrue(warning.waitUntilItTakesAnswers(timeout: 20))
        return warning
    }
    
    private func tapLogOut(in app: XCUIApplication) {
        let account = app.buttons["witly-board-account"].firstMatch
        XCTAssertTrue(account.waitForExistence(timeout: 20))
        waitUntilStill(app)
        if account.frame.midY > app.frame.midY {
            // Away from the bar at the bottom.
            app.swipeUp()
            waitUntilStill(app)
        }
        account.tap()
        let logOut = app.buttons["witly-account-logout"].firstMatch
        XCTAssertTrue(logOut.waitForExistence(timeout: 10))
        waitUntilStill(app)
        logOut.tap()
    }
    
    /// - Parameter element: something on the page Recovery code.
    private func checkBackLeadsToAccount(from element: XCUIElement, in app: XCUIApplication) {
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["witly-account-logout"].firstMatch.waitForExistence(timeout: 5), "Back leads to the page Account")
        XCTAssertTrue(element.waitForNonExistence(timeout: 5))
    }
    
    private func launch(_ screen: String, isDark: Bool = false, size: String = "UICTContentSizeCategoryL", settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_DARK": isDark ? "1" : "0"].merging(settings) { $1 }
        for name in ["LOOK", "BAR", "BOARD"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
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
