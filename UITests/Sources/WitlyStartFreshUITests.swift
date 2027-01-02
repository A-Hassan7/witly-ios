//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Start fresh, one step on each page, on made-up data that changes nothing. With pictures in light and dark. Run it on an iPhone.
@MainActor
final class WitlyStartFreshUITests: XCTestCase {
    private enum Appearance: String, CaseIterable {
        case light, dark
    }
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }
    
    func testEveryStepToTheNewCode() {
        for appearance in Appearance.allCases {
            let app = launch("startFresh", appearance)
            XCTAssertTrue(app.staticTexts["Your account stays. Your old messages don’t."].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts["Everything in WhatsApp, Instagram and Slack themselves."].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["What Witly knows, and your questions to Ask Witly."].firstMatch.exists)
            XCTAssertFalse(text("Starting fresh also turns on the backup", in: app).exists, "One runs already")
            XCTAssertTrue(app.buttons["Close"].exists && app.buttons["Cancel"].exists)
            attach(app, "what-changes", appearance)
            
            app.buttons["Continue"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Sign in again to carry on. Nothing has changed yet."].firstMatch.exists)
            attach(app, "check", appearance)
            
            signIn(in: app)
            XCTAssertTrue(app.staticTexts["Start fresh now?"].firstMatch.exists)
            attach(app, "confirm", appearance)
            
            pressRed(in: app)
            XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Start fresh now?"].firstMatch.waitForNonExistence(timeout: 2))
            XCTAssertFalse(app.buttons["Back"].exists || app.buttons["Close"].exists || app.buttons["Cancel"].exists)
            swipeBack(in: app)
            XCTAssertTrue(app.staticTexts["Starting fresh…"].exists, "Nothing leads away now")
            attach(app, "running", appearance)
            
            XCTAssertTrue(app.staticTexts["You’ve started fresh"].firstMatch.waitForExistence(timeout: 15))
            XCTAssertTrue(app.staticTexts["witly-start-fresh-code"].firstMatch.exists, "The code shows at once")
            attach(app, "done", appearance)
            app.buttons["Copy"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Copied to clipboard"].firstMatch.waitForExistence(timeout: 5))
            
            let isKept = appearance == .light
            app.buttons[isKept ? "I’ve saved it" : "Later"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Left: done(isCodeKept: \(isKept))"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    /// From both pages that say "Your messages are locked". Where the X leads is in `WitlyStartFreshFlowTests`.
    func testTheWaysIn() {
        for size in ["L", "AccessibilityXXXL"] {
            var app = launch("lockedAccount", .light, size: size)
            var button = app.buttons["witly-locked-account-start-fresh"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            XCTAssertTrue(text("You can keep the account and start fresh without them.", in: app).exists)
            XCTAssertTrue(app.buttons["Try again"].exists && app.buttons["Delete account"].exists)
            XCTAssertTrue(app.scroll(toAllOf: button))
            button.tap()
            XCTAssertTrue(app.staticTexts["Your account stays. Your old messages don’t."].firstMatch.waitForExistence(timeout: 10))
            app.buttons["Close"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Left: closed"].firstMatch.waitForExistence(timeout: 5))
            
            for (offer, message) in [("", "If it’s really gone, you can keep this account"), ("both", "If both are really gone, you can keep this account"),
                                     ("device", "If there’s really none, you can keep this account")] {
                app = launch("lostCode", .light, size: size, settings: ["WITLY_IDENTITY": offer])
                let question = app.buttons["witly-lost-code-question"].firstMatch
                XCTAssertTrue(question.waitForExistence(timeout: 20))
                XCTAssertTrue(app.scroll(toAllOf: question))
                question.tap()
                button = app.buttons["witly-lost-code-start-fresh"].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 10))
                XCTAssertTrue(text(message, in: app).exists)
                XCTAssertTrue(app.scroll(toAllOf: button))
                attach(app, "lost-code-\(offer)-\(size)", .light)
                button.tap()
                XCTAssertTrue(app.staticTexts["Your account stays. Your old messages don’t."].firstMatch.waitForExistence(timeout: 10))
            }
        }
    }
    
    /// "Use the one you saved" would be wrong there, as no code works until it is finished.
    func testThePageRecoveryCodeSaysThatItIsNotFinished() {
        for size in ["L", "AccessibilityXXXL"] {
            let app = launch("recoveryUnfinished", .light, size: size)
            XCTAssertTrue(app.staticTexts["Starting fresh isn’t finished"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(app.navigationBars["Recovery code"].exists)
            app.buttons["Finish"].firstMatch.tap()
            XCTAssertTrue(text("Witly can’t connect right now. Try again in a moment.", in: app).waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Finish"].firstMatch.isEnabled)
            attach(app, "recovery-code-\(size)", .light)
        }
    }
    
    func testChatsSaysThatNobodyHasToStartFresh() {
        for (appearance, size) in [(Appearance.light, "L"), (.dark, "L"), (.light, "AccessibilityXXXL")] {
            let app = launch("startFreshWayBack", appearance, size: size)
            let notice = app.descendants(matching: .any)["witly-inbox-way_back"].firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: 20))
            XCTAssertTrue(notice.label.contains("No need to start fresh"))
            XCTAssertTrue(notice.label.contains("Your old messages can be opened on this phone after all. Nothing was changed."))
            attach(app, "way-back-\(size)", appearance)
            app.buttons["Close"].firstMatch.tap()
            XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        }
    }
    
    func testTheConnectedAppsAreNamed() {
        var app = launch("startFresh", .light, settings: ["WITLY_APPS": "whatsapp"])
        XCTAssertTrue(app.staticTexts["Everything in WhatsApp itself."].firstMatch.waitForExistence(timeout: 20))
        app = launch("startFresh", .light, settings: ["WITLY_APPS": "none"])
        XCTAssertTrue(app.staticTexts["Your account, your AI credits and your connected apps."].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(text("Everything in", in: app).exists)
    }
    
    /// With the button and with a swipe from the edge. Each time it takes a new sign-in.
    func testTheWaysBack() {
        let app = launch("startFresh", .light)
        for isSwipe in [false, true] {
            app.buttons["Continue"].firstMatch.tapWhenThere()
            signIn(in: app)
            goBack(in: app, isSwipe: isSwipe)
            XCTAssertTrue(app.buttons["Verify identity"].firstMatch.waitForExistence(timeout: 5), "One page back, and to sign in again")
            XCTAssertTrue(app.staticTexts["Step 2 of 2"].firstMatch.waitForNonExistence(timeout: 5))
            goBack(in: app, isSwipe: isSwipe)
            XCTAssertTrue(app.staticTexts["Your account stays. Your old messages don’t."].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Back"].exists)
        }
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Left: closed"].firstMatch.waitForExistence(timeout: 5))
    }
    
    /// The red button starts close to the edge, so a finger can start and lift on it.
    func testASwipeOverTheRedButtonStartsNothing() {
        let app = launch("startFresh", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        let red = app.buttons["witly-start-fresh-start"].firstMatch
        let finger = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 22, dy: red.frame.midY))
        finger.press(forDuration: 0.05, thenDragTo: finger.withOffset(.init(dx: 60, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertFalse(app.staticTexts["Starting fresh…"].firstMatch.waitForExistence(timeout: 1.5))
        pressRed(in: app)
        XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testWithoutAPasscodeItSaysWhatToDo() {
        for size in ["L", "AccessibilityXXXL"] {
            let app = launch("startFreshNoPasscode", .light, size: size)
            app.buttons["Continue"].firstMatch.tapWhenThere()
            XCTAssertTrue(app.staticTexts["Set a passcode first"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(text("Nothing has changed yet.", in: app).exists)
            attach(app, "no-passcode-\(size)", .light)
            app.buttons["Try again"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    func testASignInThatDoesNotWork() {
        for (screen, message) in [("startFreshNotSignedIn", "That didn’t work. Check your details and try again."),
                                  ("startFreshOffline", "We couldn’t reach Witly. Nothing was changed. Try again.")] {
            let app = launch(screen, .light)
            app.buttons["Continue"].firstMatch.tapWhenThere()
            app.buttons["Verify identity"].firstMatch.tapWhenThere()
            if screen == "startFreshNotSignedIn" {
                app.buttons["Continue with Google"].firstMatch.tapWhenThere()
            }
            XCTAssertTrue(text(message, in: app).waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Step 1 of 2"].exists)
            attach(app, screen, .light)
        }
    }
    
    /// Nothing there says "Try again", and only Cancel and Back lead away.
    func testAnAccountThatHasToWait() {
        let app = launch("startFreshNotYet", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        app.buttons["Verify identity"].firstMatch.tapWhenThere()
        XCTAssertTrue(text("Try again another day.", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Verify identity"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Try again"].exists || app.buttons["Your devices"].exists)
        attach(app, "not-yet", .light)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Left: closed"].firstMatch.waitForExistence(timeout: 5))
    }
    
    /// The field for the password is the one of Delete account.
    func testWithAnEmailAddressItAsksForThePasswordOrACode() {
        let app = launch("startFreshEmail", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        app.buttons["Verify identity"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.buttons["Verify identity"].firstMatch.waitForNonExistence(timeout: 5))
        attach(app, "email", .light)
    }
    
    func testFaceIDThatIsNotRight() {
        let app = launch("startFreshNotConfirmed", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        pressRed(in: app)
        XCTAssertTrue(text("That didn’t work. Nothing has changed. Try again.", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 2 of 2"].exists)
        attach(app, "not-confirmed", .light)
        pressRed(in: app)
        XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testOneThatFailedBeforeAnythingChanged() {
        let app = launch("startFreshRefused", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        pressRed(in: app)
        XCTAssertTrue(app.staticTexts["That didn’t work"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Nothing has changed."].firstMatch.exists)
        attach(app, "failed", .light)
        app.buttons["Try again"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["You’ve started fresh"].firstMatch.waitForExistence(timeout: 15))
    }
    
    func testOneThatWasCutOffCanBeFinished() {
        let app = launch("startFreshCut", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        pressRed(in: app)
        XCTAssertTrue(app.staticTexts["Starting fresh isn’t finished"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Back"].exists || app.buttons["Close"].exists || app.buttons["Cancel"].exists)
        swipeBack(in: app)
        attach(app, "unfinished", .light)
        
        app.buttons["Log out"].firstMatch.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].firstMatch.tap()
        
        app.buttons["Finish"].firstMatch.tapWhenThere()
        let google = app.buttons["Continue with Google"].firstMatch
        XCTAssertTrue(google.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Starting fresh isn’t finished"].exists, "The sign-in shows on the same page")
        attach(app, "unfinished-sign-in", .light)
        google.tap()
        XCTAssertTrue(app.staticTexts["You’ve started fresh"].firstMatch.waitForExistence(timeout: 15))
    }
    
    func testItSaysThatTheBackupComesOn() {
        for appearance in Appearance.allCases {
            let app = launch("startFreshWithoutBackup", appearance)
            XCTAssertTrue(app.staticTexts["Starting fresh also turns on the backup of your messages. You can turn it off again in Privacy and lock."]
                .firstMatch.waitForExistence(timeout: 20))
            attach(app, "without-backup", appearance)
        }
    }
    
    func testAnotherDeviceStartedFresh() {
        let app = launch("startFreshElsewhere", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        pressRed(in: app)
        XCTAssertTrue(app.staticTexts["Already started fresh"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["This account was started fresh on another device. Nothing was changed on this phone."].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back"].exists || app.buttons["Close"].exists || app.buttons["Cancel"].exists)
        attach(app, "elsewhere", .light)
        app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Left: startedElsewhere"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testAnotherDeviceChangedTheAccount() {
        let app = launch("startFreshChanged", .light)
        app.buttons["Continue"].firstMatch.tapWhenThere()
        signIn(in: app)
        pressRed(in: app)
        XCTAssertTrue(app.staticTexts["That didn’t work"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Nothing has changed."].firstMatch.exists)
        app.buttons["Try again"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Left: changed"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testOneThatCanNotBeFinishedNow() {
        let app = launch("startFreshNotNow", .light)
        app.buttons["Finish"].firstMatch.tapWhenThere()
        app.buttons["Continue with Google"].firstMatch.tapWhenThere()
        XCTAssertTrue(text("Witly can’t finish this right now. Try again in a few minutes.", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Starting fresh isn’t finished"].exists)
        XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForNonExistence(timeout: 5))
        attach(app, "not-now", .light)
        app.buttons["Finish"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.staticTexts["You’ve started fresh"].firstMatch.waitForExistence(timeout: 15))
    }
    
    /// "Log out" asks nothing there.
    func testOneThatCanNotBeFinishedHere() {
        for (screen, title, message) in [("startFreshCannotFinish", "This can’t be finished on this phone", "Log out and sign in again to carry on."),
                                         ("startFreshBeingDeleted", "This account is being deleted", "There’s nothing left to finish here.")] {
            let app = launch(screen, .light)
            app.buttons["Finish"].firstMatch.tapWhenThere()
            app.buttons["Continue with Google"].firstMatch.tapWhenThere()
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 15))
            XCTAssertTrue(app.staticTexts[message].firstMatch.exists)
            XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Finish"].exists || app.buttons["Back"].exists || app.buttons["Close"].exists || app.buttons["Cancel"].exists)
            XCTAssertEqual(app.buttons.matching(identifier: "Log out").count, 1)
            attach(app, screen, .light)
            app.buttons["Log out"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Left: loggedOut"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    /// Somebody else can have the phone by then. Before the new code has shown, nobody can have saved it.
    func testTheCodeIsHiddenOnceTheAppWasLeft() {
        for isStillRunning in [false, true] {
            let app = launch(isStillRunning ? "startFresh" : "startFreshDone", .light)
            if isStillRunning {
                app.buttons["Continue"].firstMatch.tapWhenThere()
                signIn(in: app)
                pressRed(in: app)
                XCTAssertTrue(app.staticTexts["Starting fresh…"].firstMatch.waitForExistence(timeout: 5))
            } else {
                XCTAssertTrue(app.staticTexts["witly-start-fresh-code"].firstMatch.waitForExistence(timeout: 20))
                XCTAssertTrue(app.buttons["I’ve saved it"].exists)
                XCTAssertTrue(text(Self.codeIsShown, in: app).exists)
            }
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
            app.activate()
            
            let show = app.buttons["Show my code"].firstMatch
            XCTAssertTrue(show.waitForExistence(timeout: 15))
            XCTAssertFalse(app.staticTexts["witly-start-fresh-code"].exists)
            XCTAssertEqual(app.buttons["I’ve saved it"].exists, !isStillRunning)
            XCTAssertTrue(app.buttons["Later"].exists)
            XCTAssertTrue(text(Self.codeIsHidden, in: app).exists)
            XCTAssertFalse(text(Self.codeIsShown, in: app).exists, "There is none to see")
            attach(app, "code-hidden-\(isStillRunning ? "before" : "after")", .light)
            show.tap()
            XCTAssertTrue(app.staticTexts["witly-start-fresh-code"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["I’ve saved it"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(text(Self.codeIsShown, in: app).exists)
            XCTAssertFalse(text(Self.codeIsHidden, in: app).exists)
        }
    }
    
    // MARK: "Was this you?"
    
    func testItWasMe() {
        for appearance in Appearance.allCases {
            let app = launch("wasThisYou", appearance)
            XCTAssertTrue(app.staticTexts["Was this you?"].firstMatch.waitForExistence(timeout: 20))
            XCTAssertTrue(text("Somebody started fresh with your account on “iPhone 17”", in: app).exists)
            XCTAssertFalse(app.buttons["Back"].exists || app.buttons["Close"].exists || app.buttons["Cancel"].exists)
            swipeBack(in: app)
            attach(app, "was-this-you", appearance)
            let (yes, no) = (app.buttons["It was me"].firstMatch.frame, app.buttons["It wasn’t me"].firstMatch.frame)
            XCTAssertEqual(yes.size.height, no.size.height, accuracy: 1)
            XCTAssertGreaterThanOrEqual(yes.height, 51.5)
            XCTAssertLessThan(yes.maxY, no.minY)
            tapOnceRested(app.buttons["It was me"].firstMatch)
            XCTAssertTrue(app.staticTexts["Left: itWasMe"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    func testItWasntMeLeadsToTheNewCode() {
        for appearance in Appearance.allCases {
            let app = launch("wasThisYou", appearance)
            openTakeBack(in: app)
            XCTAssertTrue(text("First change the password of your Google account.", in: app).waitForExistence(timeout: 5))
            attach(app, "take-back", appearance)
            goBack(in: app, isSwipe: appearance == .light)
            XCTAssertTrue(app.staticTexts["Was this you?"].firstMatch.waitForExistence(timeout: 5))
            openTakeBack(in: app)
            
            app.buttons["Start fresh"].firstMatch.tapWhenThere()
            XCTAssertTrue(text("“iPhone 17” and all your other devices are signed out.", in: app).waitForExistence(timeout: 5))
            XCTAssertFalse(text("have to be confirmed again", in: app).exists)
            attach(app, "take-back-what-changes", appearance)
            app.buttons["Continue"].firstMatch.tapWhenThere()
            signIn(in: app)
            pressRed(in: app)
            XCTAssertTrue(app.staticTexts["You’ve started fresh"].firstMatch.waitForExistence(timeout: 15))
        }
    }
    
    func testTakingBackNotNow() {
        let app = launch("wasThisYou", .light, settings: ["WITLY_DEVICES": "two", "WITLY_NAME": "none"])
        XCTAssertTrue(text("with your account on a device without a name, ", in: app).waitForExistence(timeout: 20))
        attach(app, "was-this-you-without-name", .light)
        openTakeBack(in: app)
        app.buttons["Start fresh"].firstMatch.tapWhenThere()
        XCTAssertTrue(text("A device without a name is signed out.", in: app).waitForExistence(timeout: 5))
        attach(app, "take-back-one-device", .light)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Left: putOff"].firstMatch.waitForExistence(timeout: 5))
    }
    
    func testTakingBackThatHasToWait() {
        for (isConfirmed, message) in [("1", "sign it out there."), ("0", "Try again another day.")] {
            let app = launch("wasThisYou", .light, settings: ["WITLY_TAKE_BACK": "notYet", "WITLY_CONFIRMED": isConfirmed])
            openTakeBack(in: app)
            app.buttons["Start fresh"].firstMatch.tapWhenThere()
            app.buttons["Continue"].firstMatch.tapWhenThere()
            app.buttons["Verify identity"].firstMatch.tapWhenThere()
            XCTAssertTrue(text(message, in: app).waitForExistence(timeout: 5))
            attach(app, "take-back-not-yet-\(isConfirmed)", .light)
            guard isConfirmed == "1" else {
                XCTAssertFalse(app.buttons["Your devices"].exists)
                continue
            }
            app.buttons["Your devices"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Left: devices"].firstMatch.waitForExistence(timeout: 5))
        }
    }
    
    func testTakingBackThatFailed() {
        for (setting, message) in [("unconfirmed", "We couldn’t confirm that your other devices are signed out"), ("signedOut", "“iPhone 17” is signed out, but starting fresh didn’t begin.")] {
            for size in ["L", "AccessibilityXXXL"] {
                let app = launch("wasThisYou", .light, size: size, settings: ["WITLY_TAKE_BACK": setting])
                openTakeBack(in: app)
                app.buttons["Start fresh"].firstMatch.tapWhenThere()
                app.buttons["Continue"].firstMatch.tapWhenThere()
                signIn(in: app)
                pressRed(in: app)
                XCTAssertTrue(text(message, in: app).waitForExistence(timeout: 15))
                XCTAssertTrue(app.staticTexts["That didn’t work"].exists)
                XCTAssertFalse(app.staticTexts["Nothing has changed."].exists)
                attach(app, "take-back-\(setting)-\(size)", .light)
                app.buttons["Try again"].firstMatch.tap()
                XCTAssertTrue(app.staticTexts["You’ve started fresh"].firstMatch.waitForExistence(timeout: 15))
            }
        }
    }
    
    /// Look at the pictures, also of the end of the page.
    func testPicturesOfTakingBack() {
        for size in ["L", "AccessibilityXXXL"] {
            for appearance in Appearance.allCases {
                let app = launch("wasThisYou", appearance, size: size, settings: ["WITLY_TAKE_BACK": "page"])
                XCTAssertTrue(app.staticTexts["Take your account back"].firstMatch.waitForExistence(timeout: 20))
                attach(app, "take-back-page-\(size)", appearance)
                guard size != "L" else { continue }
                app.swipe(.up)
                attach(app, "take-back-page-\(size)-end", appearance)
            }
        }
    }
    
    func testTheQuestionInChats() {
        for (appearance, size) in [(Appearance.light, "L"), (.dark, "L"), (.light, "XXXL"), (.light, "AccessibilityM"), (.light, "AccessibilityXXXL"), (.dark, "AccessibilityXXXL")] {
            let app = launch("wasThisYouNotice", appearance, size: size)
            let notice = app.descendants(matching: .any)["witly-inbox-was_this_you"].firstMatch
            XCTAssertTrue(notice.waitForExistence(timeout: 20))
            attach(app, "was-this-you-chats-\(size)", appearance)
            let look = app.buttons["Have a look"].firstMatch
            guard !size.hasPrefix("Accessibility") else {
                XCTAssertFalse(notice.label.contains("iPhone 17"), "It is short")
                XCTAssertTrue(notice.label.contains("Somebody started fresh with your account."))
                XCTAssertFalse(app.buttons["It was me"].exists || app.buttons["It wasn’t me"].exists)
                XCTAssertTrue(look.isHittable)
                XCTAssertLessThanOrEqual(look.frame.maxY, app.frame.maxY + 0.5, "In view at once")
                look.tap()
                XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
                continue
            }
            XCTAssertFalse(look.exists)
            let (yes, no) = (app.buttons["It was me"].firstMatch.frame, app.buttons["It wasn’t me"].firstMatch.frame)
            XCTAssertEqual(yes.width, no.width, accuracy: 1)
            XCTAssertGreaterThanOrEqual(min(yes.height, no.height), 43.5)
            if size == "L" {
                XCTAssertEqual(yes.minY, no.minY, accuracy: 1)
            }
            app.buttons["It was me"].firstMatch.tap()
            XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        }
    }
    
    func testItWasntMeOnThePageForTheNewCode() {
        for (appearance, size) in [(Appearance.light, "L"), (.dark, "L"), (.light, "AccessibilityXXXL")] {
            let app = launch("changedCode", appearance, size: size, settings: ["WITLY_WAS_THIS_YOU": "1"])
            XCTAssertTrue(app.staticTexts["Your recovery code has changed"].firstMatch.waitForExistence(timeout: 20))
            let button = app.buttons["witly-start-fresh-it-wasnt-me"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            XCTAssertEqual(button.label, "It wasn’t me")
            attach(app, "it-wasnt-me-\(size)", appearance)
        }
    }
    
    /// Look at the pictures: nothing may be cut, and the buttons stay at the bottom.
    func testPicturesOfEveryPage() {
        for (name, size) in [("usual", "L"), ("large", "AccessibilityM"), ("largest", "AccessibilityXXXL")] {
            for screen in ["startFresh", "startFreshWithoutBackup", "startFreshConfirm", "startFreshRunning", "startFreshWaiting", "startFreshUnfinished", "startFreshDone", "wasThisYou"] {
                for appearance in Appearance.allCases {
                    let app = launch(screen, appearance, size: size)
                    let heading = screen == "wasThisYou" ? app.staticTexts["Was this you?"] : app.navigationBars["Start fresh"]
                    XCTAssertTrue(heading.firstMatch.waitForExistence(timeout: 20))
                    attach(app, "\(screen)-\(name)", appearance)
                    guard size != "L" else { continue }
                    app.swipe(.up)
                    attach(app, "\(screen)-\(name)-end", appearance)
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func openTakeBack(in app: XCUIApplication) {
        let button = app.buttons["It wasn’t me"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        tapOnceRested(button)
        XCTAssertTrue(app.staticTexts["Take your account back"].firstMatch.waitForExistence(timeout: 5))
    }
    
    /// One that came up by itself takes no tap for a second and a half.
    private func tapOnceRested(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.6)
        button.tap()
    }
    
    private func signIn(in app: XCUIApplication) {
        app.buttons["Verify identity"].firstMatch.tapWhenThere()
        app.buttons["Continue with Google"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.staticTexts["Step 2 of 2"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Step 1 of 2"].firstMatch.waitForNonExistence(timeout: 5))
    }
    
    /// It came up where the tap before was, and takes none for a second and a half.
    private func pressRed(in app: XCUIApplication) {
        let red = app.buttons["witly-start-fresh-start"].firstMatch
        XCTAssertTrue(red.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.6)
        red.tap()
    }
    
    private func goBack(in app: XCUIApplication, isSwipe: Bool) {
        if isSwipe {
            swipeBack(in: app)
        } else {
            app.buttons["Back"].firstMatch.tapWhenThere()
        }
    }
    
    private func swipeBack(in app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.4))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.4)))
    }
    
    private func text(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    
    private static let codeIsShown = "This is your new recovery code."
    private static let codeIsHidden = "Your new recovery code is ready."
    
    private func launch(_ screen: String, _ appearance: Appearance, size: String = "L", settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_LOOK": "1", "WITLY_BOARD": "1", "WITLY_DARK": appearance == .dark ? "1" : "0"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }
    
    /// Once nothing moves any more.
    private func attach(_ app: XCUIApplication, _ name: String, _ appearance: Appearance) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "startFresh-\(name)-\(appearance.rawValue)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElement {
    func tapWhenThere(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: 20), "\(self) isn't there", file: file, line: line)
        tap()
    }
}
