//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// What Chats and You say about a recovery code, with and without a backup, in today's look and in the redesign. Run it on an iPhone.
@MainActor
final class WitlyBackupUITests: XCTestCase {
    private enum Look: String, CaseIterable {
        case today, redesign
    }
    
    private static let offer = "Get a recovery code"
    private static let offerButton = "home_screen-recovery_key_confirmation_continue"
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }
    
    /// The page keeps the room of "Code saved" while it can't tell whether that is true. Nobody may hear it then.
    func testNothingSaysThatTheCodeIsSavedWhileNobodyKnows() {
        let app = launch("recoveryNoAnswer", .redesign)
        XCTAssertTrue(text(containing: "Use it to open old messages", in: app).waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "recovery-no-answer")
        XCTAssertFalse(text(containing: "Code saved", in: app).exists)
    }
    
    /// A code would switch it on again.
    func testNothingOffersACodeWhileTheBackupIsSwitchedOff() {
        for look in Look.allCases {
            let app = openChats(look, backup: "off")
            // It would be there by now.
            Thread.sleep(forTimeInterval: 3)
            attach(app, "chats-off-\(look)")
            XCTAssertFalse(app.buttons[Self.offerButton].exists)
            XCTAssertFalse(text(containing: "backed up", in: app).exists)
            
            guard look == .redesign else { continue }
            app.tabBars.buttons["You"].firstMatch.tap()
            let privacy = app.buttons["witly-board-privacy"].firstMatch
            XCTAssertTrue(privacy.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "you-off")
            XCTAssertFalse(text(containing: "Save recovery code", in: app).exists)
            XCTAssertFalse(privacy.label.contains("Code needed"))
        }
    }
    
    func testWithoutACodeTheCardSaysWhatItIsFor() {
        for look in Look.allCases {
            let app = openChats(look, backup: "on")
            XCTAssertTrue(app.buttons[Self.offerButton].firstMatch.waitForExistence(timeout: 10))
            attach(app, "chats-no-code-\(look)")
            XCTAssertTrue(app.staticTexts[Self.offer].firstMatch.exists)
            XCTAssertTrue(app.staticTexts["Use it to open old messages on a new phone. Keep it somewhere safe."].firstMatch.exists)
            XCTAssertFalse(text(containing: "backed up", in: app).exists)
        }
    }
    
    /// The card and You only lead to the page. The code from before starts the backup again there.
    func testALostBackupIsSaidInChatsAndInYou() {
        for look in Look.allCases {
            let app = openChats(look, backup: "gone")
            let button = app.buttons[Self.offerButton].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "chats-gone-\(look)")
            XCTAssertTrue(app.staticTexts["Your messages aren’t being backed up"].firstMatch.exists)
            XCTAssertTrue(app.staticTexts["Use your recovery code to start your backup again."].firstMatch.exists)
            XCTAssertEqual(button.label, "Start backup again")
            XCTAssertFalse(app.buttons["Forgot your recovery code?"].exists)
            
            button.tap()
            let message = text(containing: "Enter the recovery code you saved to start your backup again.", in: app)
            XCTAssertTrue(message.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "chats-gone-page-\(look)")
            
            guard look == .redesign else { continue }
            app.navigationBars.buttons.firstMatch.tap()
            let needs = app.buttons["witly-board-needs"].firstMatch
            XCTAssertTrue(needs.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "you-gone")
            XCTAssertTrue(app.buttons["witly-board-privacy"].firstMatch.label.contains("Code needed"))
            XCTAssertTrue(needs.label.contains("Start your backup again") || text(containing: "Start your backup again", in: app).exists)
        }
    }
    
    func testWithoutACodeALostBackupIsSaidInChatsInYouAndOnThePage() {
        let title = "Your messages aren’t being backed up"
        for look in Look.allCases {
            let app = openChats(look, backup: "goneWithoutCode")
            let button = app.buttons[Self.offerButton].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "chats-gone-without-code-\(look)")
            XCTAssertTrue(app.staticTexts[title].firstMatch.exists)
            XCTAssertTrue(app.staticTexts["Get a recovery code to start your backup again."].firstMatch.exists)
            XCTAssertEqual(button.label, "Get a new code")
            
            guard look == .redesign else { continue }
            app.tabBars.buttons["You"].firstMatch.tap()
            let needs = app.buttons["witly-board-needs"].firstMatch
            XCTAssertTrue(needs.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "you-gone-without-code")
            XCTAssertTrue(app.buttons["witly-board-privacy"].firstMatch.label.contains("Code needed"))
            XCTAssertTrue(needs.label.contains("Start your backup again") || text(containing: "Start your backup again", in: app).exists)
        }
    }
    
    func testTheCodeFromBeforeStartsALostBackupAgain() {
        for look in Look.allCases {
            let app = openChats(look, backup: "gone")
            let card = app.buttons[Self.offerButton].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            card.tap()
            let enter = app.buttons["Enter recovery code"].firstMatch
            XCTAssertTrue(enter.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 1)
            enter.tap()
            let field = app.secureTextFields[A11yIdentifiers.secureBackupRecoveryKeyScreen.recoveryKeyField].firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10), "It makes no new code")
            XCTAssertEqual(app.alerts.count, 0)
            field.tap()
            field.typeText("made up code")
            app.buttons[A11yIdentifiers.secureBackupRecoveryKeyScreen.confirm].firstMatch.tap()
            
            XCTAssertTrue(field.waitForNonExistence(timeout: 10))
            XCTAssertTrue(app.switches.firstMatch.waitForExistence(timeout: 10), "The backup runs, as its switch says")
            attach(app, "backup-again-\(look)")
            // Also in Chats, which lies behind the page.
            XCTAssertTrue(text(containing: "Your messages aren’t being backed up", in: app).waitForNonExistence(timeout: 5))
        }
    }
    
    func testAfterANewCodeTheRightPagesAreNamed() {
        for look in Look.allCases {
            let app = launch("newRecoveryCode", look)
            let copy = app.buttons["secure_backup_recovery_key-copy_recovery_key"].firstMatch
            XCTAssertTrue(copy.waitForExistence(timeout: 20))
            copy.tap()
            let next = app.buttons["Continue"].firstMatch
            XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            next.tap()
            let question = app.alerts["Have you saved your recovery code?"].firstMatch
            XCTAssertTrue(question.waitUntilItTakesAnswers())
            question.buttons["Continue"].firstMatch.tap()
            
            let place = look == .today ? "Settings → Privacy and security → Recovery code" : "You → Privacy and lock → Recovery code"
            let notice = app.staticTexts["To change your recovery code, go to \(place)"].firstMatch
            let isThere = notice.waitForExistence(timeout: 10)
            attach(app, "new-code-\(look)")
            XCTAssertTrue(isThere)
        }
    }
    
    /// The phone has every key. The code from before goes first, as a new one ends it. Run it on an iPhone SE too, where the page is at its tightest.
    func testWithoutABackupTheRecoveryPageAsksForTheCodeFirst() {
        let getOne = "Get a recovery code to start your backup again."
        for look in Look.allCases {
            for (code, message) in [("sure", "Enter the recovery code you saved to start your backup again. If you can’t find it, get a new one. The old one then stops working."),
                                    ("unsure", getOne), ("none", getOne)] {
                let app = launch("recoveryBackupGone", look, ["WITLY_CODE": code])
                let newCode = app.buttons["Get a new code"].firstMatch
                XCTAssertTrue(newCode.waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 2)
                attach(app, "recovery-backup-gone-\(code)-\(look)")
                XCTAssertTrue(newCode.isHittable)
                XCTAssertTrue(text(containing: "Your messages aren’t being backed up", in: app).exists)
                XCTAssertTrue(text(containing: message, in: app).exists)
                let enter = app.buttons["Enter recovery code"].firstMatch
                XCTAssertEqual(enter.exists, code != "none")
                if code != "none" {
                    XCTAssertTrue(enter.isHittable)
                    XCTAssertEqual(newCode.frame.minY - enter.frame.minY > 0.5, code == "sure", "What helps first stands on top")
                }
                for other in ["Code saved", "Show my code", "I already have a code", "Enter recovery key"] {
                    XCTAssertFalse(text(containing: other, in: app).exists, other)
                }
                XCTAssertEqual(app.switches.count, 0, "Nobody switches off a backup that is lost")
                
                guard code == "sure" else { continue }
                newCode.tap()
                let question = app.alerts[look == .today ? "Change your recovery code?" : "Get a new code?"].firstMatch
                XCTAssertTrue(question.waitForExistence(timeout: 5))
                XCTAssertTrue(question.staticTexts["The recovery code you have now stops working straight away. Save the new one before you carry on."].exists)
            }
        }
    }
    
    /// The code from before stops working with the new one, so nothing is made before the answer.
    func testANewCodeIsOnlyMadeAfterAQuestion() {
        for look in Look.allCases {
            for (code, message) in [("sure", "The recovery code you have now stops working straight away. Save the new one before you carry on."),
                                    ("unsure", "If you have a recovery code, it stops working straight away. Save the new one before you carry on.")] {
                let app = launch("recoveryQuestion", look, ["WITLY_CODE": code])
                let button = look == .today ? app.buttons[A11yIdentifiers.secureBackupScreen.recoveryKey].firstMatch : app.buttons["Get a new code"].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 1)
                XCTAssertFalse(text(containing: "A new code replaces the old one", in: app).exists)
                button.tap()
                let question = app.alerts[look == .today ? "Change your recovery code?" : "Get a new code?"].firstMatch
                let isThere = question.waitForExistence(timeout: 5)
                attach(app, "new-code-question-\(code)-\(look)")
                XCTAssertTrue(isThere)
                XCTAssertTrue(question.staticTexts[message].exists)
                XCTAssertTrue(question.buttons[look == .today ? "Change recovery code" : "Get a new code"].exists)
                question.buttons["Cancel"].firstMatch.tap()
                XCTAssertTrue(question.waitForNonExistence(timeout: 5))
                XCTAssertTrue(button.exists)
            }
        }
    }
    
    /// Without an answer of the server there is no code to save. The second try has one.
    func testWithoutAConnectionNoNewCodeIsShown() {
        for look in Look.allCases {
            for (code, title, message) in [("offline", "No new code yet", "Witly can’t connect right now. Nothing has changed, and a code you saved before still works."),
                                           ("lost", "We’re still checking your new code", "Witly can’t connect right now, so we can’t tell yet whether your new code has "
                                               + "replaced the old one. Keep the one you have, and try again in a moment.")] {
                let app = launch("newRecoveryCode", look, ["WITLY_CODE": code])
                XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 1)
                attach(app, "no-new-code-\(code)-\(look)")
                XCTAssertTrue(text(containing: message, in: app).exists)
                let copy = app.buttons[A11yIdentifiers.secureBackupRecoveryKeyScreen.copyRecoveryKey].firstMatch
                XCTAssertFalse(copy.exists)
                XCTAssertEqual(app.buttons.matching(identifier: "Cancel").count, 1)
                
                app.buttons["Try again"].firstMatch.tap()
                XCTAssertTrue(copy.waitForExistence(timeout: 5))
                XCTAssertFalse(app.staticTexts[title].exists)
                XCTAssertFalse(app.buttons["Cancel"].exists, "This code counts already, so the page stays until it is saved")
            }
        }
    }
    
    /// The app asks again by itself. As long as it can't, the page promises nothing about either code.
    func testANewCodeThatIsStillCheckedPromisesNothing() {
        for look in Look.allCases {
            let app = launch("newRecoveryCode", look, ["WITLY_CODE": "unclear"])
            XCTAssertTrue(app.staticTexts["We’re still checking your new code"].firstMatch.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "new-code-unclear-\(look)")
            XCTAssertTrue(text(containing: "Witly can’t connect right now, so we can’t tell yet whether your new code has replaced the old one. "
                    + "Keep the one you have, and try again in a moment.", in: app).exists)
            XCTAssertFalse(text(containing: "Nothing has changed", in: app).exists)
            let copy = app.buttons[A11yIdentifiers.secureBackupRecoveryKeyScreen.copyRecoveryKey].firstMatch
            XCTAssertFalse(copy.exists)
            XCTAssertEqual(app.buttons.matching(identifier: "Cancel").count, 1)
            
            app.buttons["Try again"].firstMatch.tap()
            XCTAssertTrue(copy.waitForExistence(timeout: 5))
        }
    }
    
    /// The server had taken the code after all. Nobody taps anything until the page says so.
    func testAnOpenPageFindsOutThatTheNewCodeWorks() {
        for look in Look.allCases {
            let app = launch("newRecoveryCode", look, ["WITLY_CODE": "found"])
            XCTAssertTrue(app.staticTexts["We’re still checking your new code"].firstMatch.waitForExistence(timeout: 20))
            let show = app.buttons["Show my code"].firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 15))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "new-code-found-\(look)")
            XCTAssertTrue(app.staticTexts["Save your new code"].firstMatch.exists)
            XCTAssertTrue(text(containing: "Your new recovery code is ready, and the old one no longer works. Write the new one down or put it in a password "
                    + "manager, so it isn’t only on this phone.", in: app).exists)
            XCTAssertFalse(text(containing: "EsTM", in: app).exists, "It waits for its own button")
            XCTAssertFalse(app.buttons["Try again"].exists)
            XCTAssertFalse(app.buttons["Cancel"].exists)
            
            show.tap()
            XCTAssertTrue(text(containing: "EsTM", in: app).waitForExistence(timeout: 5))
            attach(app, "new-code-found-shown-\(look)")
            let saved = app.buttons["I’ve saved it"].firstMatch
            XCTAssertTrue(saved.isHittable)
            saved.tap()
            XCTAssertTrue(saved.waitForNonExistence(timeout: 5))
        }
    }
    
    /// Nobody knows which code counts, so nobody writes down the wrong one.
    func testWhileItIsUnclearNoCodeIsShown() {
        for look in Look.allCases {
            let app = launch("recoveryUnclear", look)
            let button = look == .today ? app.buttons[A11yIdentifiers.secureBackupScreen.recoveryKey].firstMatch : app.buttons["Get a new code"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "recovery-unclear-\(look)")
            XCTAssertTrue(text(containing: "We’re still checking your new code", in: app).exists)
            XCTAssertTrue(text(containing: "Keep the one you have, and try again in a moment.", in: app).exists)
            for other in ["Code saved", "Show my code", "Show Witly recovery code"] {
                XCTAssertFalse(text(containing: other, in: app).exists, other)
            }
        }
    }
    
    /// After a start without a connection there is only the text, and with a lost backup both codes.
    func testWhileItIsUnclearThePageSaysSoOfflineAndWithoutABackupToo() {
        for look in Look.allCases {
            for (code, hasButtons) in [("offline", false), ("backupGone", true)] {
                let app = launch("recoveryUnclear", look, ["WITLY_CODE": code])
                XCTAssertTrue(text(containing: "We’re still checking your new code", in: app).waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 2)
                attach(app, "recovery-unclear-\(code)-\(look)")
                XCTAssertTrue(text(containing: "Keep the one you have, and try again in a moment.", in: app).exists)
                XCTAssertFalse(text(containing: "Your messages aren’t being backed up", in: app).exists)
                XCTAssertEqual(app.buttons["Get a new code"].exists, hasButtons)
                XCTAssertEqual(app.buttons["Enter recovery code"].exists, hasButtons)
                XCTAssertEqual(app.switches.count, 0)
                XCTAssertEqual(app.activityIndicators.count, 0)
            }
        }
    }
    
    func testWithoutABackupAndWithoutAnAnswerThePageSaysThatItCanNotCheck() {
        for (look, code) in Look.allCases.flatMap({ look in ["unknown", "offline", "reconnected"].map { (look, $0) } }) {
            let app = launch("recoveryBackupGone", look, ["WITLY_CODE": code])
            XCTAssertTrue(text(containing: "We can’t check your backup right now", in: app).waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "recovery-no-answer-\(code)-\(look)")
            XCTAssertTrue(text(containing: "Witly can’t connect at the moment. We’ll check again as soon as it can.", in: app).exists)
            let tryAgain = app.buttons["witlyCheckBackup"].firstMatch
            XCTAssertTrue(tryAgain.isHittable)
            XCTAssertFalse(app.buttons["witlyShowRecoveryCode"].exists)
            XCTAssertFalse(app.buttons["Get a new code"].exists || app.buttons["Enter recovery code"].exists || app.switches.firstMatch.exists)
            XCTAssertEqual(app.activityIndicators.count, 0)
            tryAgain.tap()
            XCTAssertTrue(tryAgain.wait(for: \.isEnabled, toEqual: true, timeout: 5))
            XCTAssertTrue(text(containing: "We can’t check your backup right now", in: app).exists)
        }
    }
    
    /// Somebody may be writing it down. The second one has "I’ve saved it", and there the server answers at last.
    func testAShownCodeStaysInItsPlaceWhileThePageAsks() {
        for (look, isKept) in [(Look.today, true), (.redesign, false), (.redesign, true)] {
            let app = launch("recoveryReconnects", look, isKept ? [:] : ["WITLY_KEPT": "0", "WITLY_ANSWER": "yes"])
            let code = showCode(in: app)
            let place = code.frame
            let kept = app.buttons["witlyKeptRecoveryCode"].firstMatch
            XCTAssertEqual(kept.exists, !isKept)
            XCTAssertTrue(app.switches.firstMatch.exists)
            
            XCTAssertTrue(text(containing: "Loading", in: app).waitForExistence(timeout: 10))
            attach(app, "code-stays-asking-\(look)-\(isKept)")
            XCTAssertEqual(code.frame.minY, place.minY, accuracy: 0.5)
            XCTAssertFalse(app.switches.firstMatch.exists)
            
            XCTAssertTrue(text(containing: "We can’t check your backup right now", in: app).waitForExistence(timeout: 10))
            attach(app, "code-stays-no-answer-\(look)-\(isKept)")
            XCTAssertEqual(code.frame.minY, place.minY, accuracy: 0.5)
            XCTAssertTrue(app.buttons["witlyCheckBackup"].firstMatch.exists)
            XCTAssertFalse(app.switches.firstMatch.exists)
            guard isKept else {
                XCTAssertFalse(kept.isEnabled)
                XCTAssertTrue(kept.wait(for: \.isEnabled, toEqual: true, timeout: 15))
                XCTAssertEqual(code.frame.minY, place.minY, accuracy: 0.5)
                XCTAssertTrue(app.switches.firstMatch.exists)
                continue
            }
            let copy = app.buttons["witlyCopyRecoveryCode"].firstMatch
            copy.tap()
            XCTAssertTrue(copy.wait(for: \.label, toEqual: "Copied to clipboard", timeout: 5))
        }
    }
    
    func testAShownCodeGoesOnceItOpensNothing() {
        for (look, answer, title) in [(Look.today, "gone", "Your messages aren’t being backed up"), (.redesign, "gone", "Your messages aren’t being backed up"),
                                      (.redesign, "outdated", "Code not on this phone")] {
            let app = launch("recoveryReconnects", look, ["WITLY_ANSWER": answer])
            let code = showCode(in: app)
            XCTAssertTrue(text(containing: title, in: app).waitForExistence(timeout: 25))
            attach(app, "code-goes-\(answer)-\(look)")
            XCTAssertTrue(code.waitForNonExistence(timeout: 2))
            XCTAssertFalse(app.switches.firstMatch.exists)
        }
    }
    
    func testABackupThatThisPhoneDoesNotUseAsksForTheCode() {
        for (look, code) in Look.allCases.flatMap({ look in ["unused", "unusedOnly"].map { (look, $0) } }) {
            let app = launch("recoveryBackupGone", look, ["WITLY_CODE": code])
            XCTAssertTrue(text(containing: "Enter your recovery code", in: app).waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "recovery-backup-\(code)-\(look)")
            XCTAssertTrue(text(containing: "It opens your old messages on this phone and turns on the backup here.", in: app).exists)
            XCTAssertEqual(text(containing: "Can’t find it? On your other phone, go to You", in: app).exists, code == "unused")
            XCTAssertEqual(text(containing: "Can’t find it? It may be in your password manager", in: app).exists, code == "unusedOnly")
            XCTAssertFalse(text(containing: "Your messages aren’t being backed up", in: app).exists)
            XCTAssertTrue(app.buttons["Enter recovery code"].firstMatch.isHittable)
            XCTAssertFalse(app.buttons["Get a new code"].exists, "No new code can be made there")
            XCTAssertFalse(app.switches.firstMatch.exists, "It isn't switched off")
        }
    }
    
    /// "Incorrect" is only said of a code that was compared. The typed one stays each time.
    func testUnderATypedCodeStandsOnlyWhatIsKnown() {
        checkTypedCodes(["offline", "unclear", "wrong"])
    }
    
    func testARightCodeThatDoesNotOpenTheBackupSaysSo() {
        checkTypedCodes(["closed"])
    }
    
    private func checkTypedCodes(_ codes: [String]) {
        let notChecked = "Witly can’t connect right now, so we couldn’t check your code. Try again in a moment."
        let unclear = "That didn’t work, but your code may be right. Try again in a moment."
        let wrong = "Incorrect recovery code"
        let closed = "Your code is right, but it doesn’t open your message backup. If you’re signed in to Witly on another phone, try entering it there."
        for look in Look.allCases {
            for screen in ["checkRecoveryCode", "enterRecoveryCode"] {
                for (code, sentence) in [("offline", notChecked), ("unclear", unclear), ("wrong", wrong), ("closed", closed)] where codes.contains(code) {
                    let app = launch(screen, look, ["WITLY_CODE": code])
                    let field = app.secureTextFields[A11yIdentifiers.secureBackupRecoveryKeyScreen.recoveryKeyField].firstMatch
                    XCTAssertTrue(field.waitForExistence(timeout: 20))
                    field.tap()
                    field.typeText("made up code")
                    app.buttons[A11yIdentifiers.secureBackupRecoveryKeyScreen.confirm].firstMatch.tap()
                    let isThere = text(containing: sentence, in: app).waitForExistence(timeout: 5)
                    attach(app, "typed-\(screen)-\(code)-\(look)")
                    XCTAssertTrue(isThere, "\(screen), \(code)")
                    for other in [notChecked, unclear, wrong, closed] where other != sentence {
                        XCTAssertFalse(text(containing: other, in: app).exists, other)
                    }
                    XCTAssertEqual(app.alerts.count, 0)
                    XCTAssertEqual((field.value as? String)?.count, "made up code".count, "The typed code stays")
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func openChats(_ look: Look, backup: String) -> XCUIApplication {
        let app = launch("noCode", look, ["WITLY_BACKUP": backup])
        XCTAssertTrue(text(containing: "Priya", in: app).waitForExistence(timeout: 20))
        return app
    }
    
    private func showCode(in app: XCUIApplication) -> XCUIElement {
        let show = app.buttons["witlyShowRecoveryCode"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 20))
        show.tap()
        let code = text(containing: "MADE UPMA", in: app)
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1) // Until it has come in.
        return code
    }
    
    private func text(containing words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
    
    private func launch(_ screen: String, _ look: Look, _ settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen, "WITLY_DARK": "0"].merging(settings) { $1 }
        for name in ["LOOK", "BAR", "BOARD", "INBOX"] {
            app.launchEnvironment["WITLY_\(name)"] = look == .redesign ? "1" : "0"
        }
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
