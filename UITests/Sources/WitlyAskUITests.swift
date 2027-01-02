//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The ways to the new Ask Witly from a chat and from You. Run it on an iPhone.
@MainActor
final class WitlyAskUITests: XCTestCase {
    func testAChatsAnswerLeadsToItsMessageAndBack() {
        checkAnswerLeadsToItsMessageAndBack(in: launch("chat"))
    }
    
    func testAnAnswerInAChatFromTheListLeadsToItsMessageAndBack() {
        let app = launch("app")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Priya'")).firstMatch.tapWhenThere()
        checkAnswerLeadsToItsMessageAndBack(in: app)
    }
    
    /// The chat with Priya is open.
    private func checkAnswerLeadsToItsMessageAndBack(in app: XCUIApplication) {
        app.buttons["Chat options"].firstMatch.tapWhenThere()
        app.buttons["Ask about this chat"].firstMatch.tapWhenThere()
        
        let backToChat = app.buttons["Back to Priya"].firstMatch
        XCTAssertTrue(backToChat.waitForExistence(timeout: 10))
        attach(app, "Empty")
        
        let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
        field.firstMatch.tapWhenThere()
        field.firstMatch.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
        let sources = app.buttons["Sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 20))
        attach(app, "Answer")
        
        sources.tap()
        let isMessage = NSPredicate(format: "label CONTAINS 'karaoke friday'")
        let message = app.buttons.matching(isMessage).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        attach(app, "Sources")
        message.tap()
        
        XCTAssertTrue(sources.waitForNonExistence(timeout: 10), "Both sheets have to be gone")
        // Long enough for a chat that would open anew.
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Message")
        let backToAnswer = app.buttons["Back to answer"].firstMatch
        XCTAssertTrue(backToAnswer.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any).matching(isMessage).firstMatch.exists, "The chat shows its messages")
        XCTAssertTrue(app.buttons["Chat options"].firstMatch.isHittable)
        
        backToAnswer.tap()
        XCTAssertTrue(sources.waitForExistence(timeout: 10), "The answer is still there")
        attach(app, "Back-To-Answer")
        
        backToChat.tapWhenThere()
        XCTAssertTrue(sources.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Chat options"].firstMatch.waitForExistence(timeout: 5))
        attach(app, "Back-To-Chat")
    }
    
    /// They are pushed inside the sheet, with only Back.
    func testTheClockOfAChatOpensItsPastQuestions() {
        let app = launch("chat")
        app.buttons["Chat options"].firstMatch.tapWhenThere()
        app.buttons["Ask about this chat"].firstMatch.tapWhenThere()
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.staticTexts["Only this chat"].firstMatch.waitForExistence(timeout: 10))
        attach(app, "Past-Questions-Of-A-Chat")
        
        app.navigationBars["Past questions"].buttons.firstMatch.tapWhenThere()
        XCTAssertTrue(app.buttons["Back to Priya"].firstMatch.waitForExistence(timeout: 5))
    }
    
    /// Today's look. A swipe deletes without asking, and the next question comes up under the finger. Opening one closes the sheet.
    func testASecondQuickTapOnDeleteOpensNoOtherPastQuestion() throws {
        for gap in [0.45, 0.6] {
            let app = launch("today-questions", settings: ["WITLY_REDESIGN": "0"])
            func question(_ start: String) -> XCUIElement {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
            }
            let (first, next) = (question("What did we say about Friday?"), question("Who’s bringing the cake?"))
            XCTAssertTrue(first.waitForExistence(timeout: 20))
            // Until the sheet stands.
            Thread.sleep(forTimeInterval: 1)
            // Not as far as would delete it by itself.
            let start = first.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: -110, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1)
            let delete = app.buttons["Delete"].firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
            let place = CGPoint(x: delete.frame.midX, y: delete.frame.midY)
            try WitlyFingers.play([.tap(place, at: 0), .tap(place, at: gap)])
            
            Thread.sleep(forTimeInterval: 2)
            attach(app, "Past-Question-Deleted-Twice-\(gap)")
            XCTAssertFalse(first.exists, "It is deleted")
            XCTAssertTrue(next.exists, "A tap \(gap) s after Delete opened the next question")
            // Or that tap had nothing to open.
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: place.x, dy: place.y)).tap()
            XCTAssertTrue(next.waitForNonExistence(timeout: 10), "Later the same tap opens it")
        }
    }
    
    func testAPastQuestionUnderAICreditsOpensInAskWitly() {
        let app = launch("settings")
        let credits = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'AI credits'")).firstMatch
        for _ in 0..<5 where !credits.waitForExistence(timeout: 5) || !credits.isHittable {
            app.swipeUp()
        }
        credits.tap()
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let question = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        attach(app, "Past-Questions")
        app.navigationBars["Past questions"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["AI credits"].waitForExistence(timeout: 5), "Back leads to the credits")
        
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        question.tapWhenThere()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Bohemian Rhapsody'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(askTab(in: app).isSelected)
        attach(app, "Chosen")
        
        youTab(in: app).tap()
        // The bar is only on the first page of a tab.
        XCTAssertTrue(app.navigationBars["AI credits"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Past questions"].exists)
    }
    
    func testBackFromTheCreditsLeadsToAskWitly() {
        let app = launch("askTabNoCredits")
        app.buttons["See credits"].firstMatch.tapWhenThere()
        let credits = app.navigationBars["AI credits"]
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        attach(app, "Credits-From-Ask")
        
        credits.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["See credits"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Credits-Back-In-Ask")
        XCTAssertTrue(app.buttons["See credits"].firstMatch.isHittable)
        XCTAssertTrue(askTab(in: app).isSelected)
        
        youTab(in: app).tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(credits.exists, "You is at its first page")
    }
    
    /// Someone without credits asks one more free question about Witly than there are in a day.
    func testAfterTheLastFreeQuestionTheCardSaysWhenThereAreMore() {
        let app = launch("askTabHelpLimit")
        let hint = text("You can still ask how Witly works.", in: app)
        XCTAssertTrue(hint.waitForExistence(timeout: 20), "Nobody would know that help is free")
        attach(app, "Free-Help-Hint")
        
        ask(in: app)
        XCTAssertTrue(text("That’s today’s 30 free help questions", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(text("You’ll get 30 more", in: app).exists)
        XCTAssertFalse(text("Out of AI credits", in: app).exists, "The day the credits come back is weeks away")
        XCTAssertFalse(hint.exists)
        attach(app, "Free-Help-Used-Up")
        
        app.buttons["See credits"].firstMatch.tapWhenThere()
        XCTAssertTrue(app.navigationBars["AI credits"].waitForExistence(timeout: 5))
    }
    
    /// The app was closed after today's last free question.
    func testAfterANewStartTheCardKnowsThatTheFreeQuestionsAreUsedUp() {
        let app = launch("askTabHelpLimitKnown")
        XCTAssertTrue(text("That’s today’s 30 free help questions", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(text("You’ll get 30 more", in: app).exists)
        XCTAssertFalse(text("You can still ask how Witly works.", in: app).exists, "The next question would be refused")
        attach(app, "Free-Help-Used-Up-After-A-Start")
    }
    
    func testATapOnYouLeavesTheCreditsForYou() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Only an iPad has the bar on this page")
        let app = launch("askTabNoCredits")
        app.buttons["See credits"].firstMatch.tapWhenThere()
        let credits = app.navigationBars["AI credits"]
        XCTAssertTrue(credits.waitForExistence(timeout: 5))
        
        youTab(in: app).tap()
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Credits-Tap-On-You")
        XCTAssertFalse(credits.exists, "You is at its first page")
        XCTAssertTrue(youTab(in: app).isSelected)
        XCTAssertFalse(askTab(in: app).isSelected)
    }
    
    // MARK: - What is typed
    
    /// As in a chat, what was typed and not sent is there again.
    func testClosingTheAppKeepsWhatIsTyped() {
        let app = launch("askDraft", settings: ["WITLY_FRESH": "1"])
        let before = field("Message Witly", in: app)
        before.tapWhenThere()
        before.typeText("When is karaoke?")
        XCTAssertEqual(before.value as? String, "When is karaoke?")
        
        XCUIDevice.shared.press(.home)
        app.terminate()
        let after = field("Message Witly", in: launch("askDraft"))
        XCTAssertEqual(after.value as? String, "When is karaoke?")
        attach(app, "Typed-Before-Closing")
    }
    
    // MARK: - An answer that was charged
    
    /// The connection is gone for 15 seconds after the question.
    func testAnAnswerSurvivesALostConnection() {
        let app = launch("askLost")
        let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
        field.firstMatch.tapWhenThere()
        field.firstMatch.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
        
        Thread.sleep(forTimeInterval: 8)
        attach(app, "Lost-Connection")
        XCTAssertFalse(failure(in: app).exists, "The answer can still come")
        XCTAssertTrue(app.buttons["Sources"].firstMatch.waitForExistence(timeout: 40))
        XCTAssertFalse(failure(in: app).exists)
        attach(app, "Answer-After-A-Lost-Connection")
    }
    
    /// Asked half a minute before the app was opened, which closed right after the question.
    func testAnAnswerSurvivesClosingTheApp() {
        let app = launch("askClosed")
        openPastQuestion(in: app)
        // It waits for 15 seconds, and has to say so.
        XCTAssertTrue(text("Thinking", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(text("You can close this and come back.", in: app).exists)
        let answer = text("Nobody has told Jonah yet", in: app)
        XCTAssertFalse(answer.exists)
        attach(app, "Opened-Again")
        XCTAssertTrue(answer.waitForExistence(timeout: 40))
        XCTAssertFalse(text("Thinking", in: app).exists)
        XCTAssertFalse(failure(in: app).exists)
        attach(app, "Answer-After-Closing")
    }
    
    /// The app was closed before the server said that it took the question, so it has to ask what became of it.
    func testAnAnswerIsFoundWithoutItsKey() {
        let app = launch("askNoKey")
        openPastQuestion(in: app)
        XCTAssertTrue(text("Thinking", in: app).waitForExistence(timeout: 5))
        let answer = text("Nobody has told Jonah yet", in: app)
        XCTAssertFalse(answer.exists)
        XCTAssertTrue(answer.waitForExistence(timeout: 40))
        XCTAssertFalse(text("Thinking", in: app).exists)
        XCTAssertFalse(failure(in: app).exists)
        attach(app, "Answer-Without-Its-Key")
    }
    
    /// Asked six minutes before: the server doesn't have the answer any more.
    func testAnAnswerThatIsGoneIsAFailure() {
        let app = launch("askTooLate")
        openPastQuestion(in: app)
        XCTAssertTrue(failure(in: app).waitForExistence(timeout: 20))
        attach(app, "Too-Late")
    }
    
    /// An answer that is still to come can be about any chat, so the page closes its conversation.
    func testAChatSwitchedOffElsewhereEndsTheQuestion() {
        let app = launch("askOffElsewhere")
        ask(in: app)
        XCTAssertTrue(text("Thinking", in: app).waitForExistence(timeout: 10))
        attach(app, "Off-Elsewhere-Before")
        
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        XCTAssertTrue(text("Thinking", in: app).waitForNonExistence(timeout: 10))
        XCTAssertFalse(text("When is karaoke?", in: app).exists)
        XCTAssertFalse(failure(in: app).exists)
        XCTAssertTrue(field("Message Witly", in: app).exists, "The page is empty again")
        attach(app, "Off-Elsewhere-After")
    }
    
    /// A past question that used a chat where Witly was switched off later.
    func testAnEndedConversationOffersANewQuestion() {
        let app = launch("askEnded")
        openPastQuestion(in: app)
        let line = text("This conversation ends here, because you turned Witly off in a chat.", in: app)
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertTrue(text("Nobody has told Jonah yet", in: app).exists, "Its answer can still be read")
        XCTAssertFalse(app.buttons["Send question"].exists, "Nothing can be asked in it")
        attach(app, "Ended")
        
        app.buttons["witlyAskEndedNewQuestion"].firstMatch.tapWhenThere()
        XCTAssertTrue(line.waitForNonExistence(timeout: 5))
        ask(in: app)
        XCTAssertTrue(app.buttons["Sources"].firstMatch.waitForExistence(timeout: 20))
        attach(app, "After-The-End")
    }
    
    /// The line and the button leave no room for the answer then, so they are below it.
    func testAnEndedConversationWithTheLargestText() {
        let app = launch("askEnded", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        openPastQuestion(in: app)
        let button = app.buttons["witlyAskEndedNewQuestion"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        for _ in 0..<8 where !button.isHittable {
            app.swipeUp()
        }
        attach(app, "Ended-Large")
        button.tap()
        XCTAssertTrue(field("Message Witly", in: app).exists)
    }
    
    private func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }
    
    private func openPastQuestion(in app: XCUIApplication) {
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Who tells Jonah?'")).firstMatch.tapWhenThere()
        XCTAssertTrue(app.navigationBars["Past questions"].waitForNonExistence(timeout: 10))
    }
    
    private func failure(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Witly couldn’t answer this'")).firstMatch
    }
    
    // MARK: - Witly's help
    
    /// The texts answer their titles, so without them they can begin with "Not all of it.".
    func testATextFromTheHelpHasItsTitle() {
        checkTheTextHasItsTitle("Help-Title", in: launch("ask-help", settings: ["WITLY_DARK": "0"]))
    }
    
    func testATextFromTheHelpHasItsTitleInTheDark() {
        checkTheTextHasItsTitle("Help-Title-Dark", in: launch("ask-help", settings: ["WITLY_DARK": "1"]))
    }
    
    private func checkTheTextHasItsTitle(_ name: String, in app: XCUIApplication) {
        let title = app.staticTexts["How do I add a chat app to Witly?"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        attach(app, name)
        let words = text("In Witly, open Settings.", in: app)
        XCTAssertEqual(words.frame.minY - title.frame.maxY, 4, accuracy: 2)
        XCTAssertEqual(words.frame.minX, title.frame.minX, accuracy: 1)
    }
    
    func testEachTextFromTheHelpHasItsTitle() {
        checkEachTextHasItsTitle("Help-Titles", in: launch("ask-help-two", settings: ["WITLY_DARK": "0"]))
    }
    
    func testEachTextFromTheHelpHasItsTitleInTheDark() {
        checkEachTextHasItsTitle("Help-Titles-Dark", in: launch("ask-help-two", settings: ["WITLY_DARK": "1"]))
    }
    
    private func checkEachTextHasItsTitle(_ name: String, in app: XCUIApplication) {
        let second = app.staticTexts["Can I take a chat app out of Witly again, and what happens to its chats then?"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 20))
        attach(app, name)
        let first = app.staticTexts["How do I add a chat app to Witly?"].firstMatch
        let end = text("Choose the app.", in: app)
        let words = text("Its chats go from Witly", in: app)
        XCTAssertLessThan(first.frame.maxY, end.frame.minY)
        XCTAssertEqual(second.frame.minY - end.frame.maxY, 16, accuracy: 3)
        XCTAssertEqual(words.frame.minY - second.frame.maxY, 4, accuracy: 2)
        XCTAssertGreaterThan(second.frame.height, first.frame.height * 1.5, "A long title wraps")
        let lines = app.staticTexts.matching(NSPredicate(format: "label == 'From Witly’s help'"))
        XCTAssertEqual(lines.count, 1)
        XCTAssertGreaterThan(lines.firstMatch.frame.minY, words.frame.maxY)
    }
    
    // MARK: - The +
    
    func testTheMenuOfThePlus() {
        let app = launch("askTab")
        let field = field("Message Witly", in: app)
        field.tapWhenThere()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The simulator needs its own keyboard, without a hardware one")
        field.typeText("Who else")
        
        plus(in: app).tapWhenThere()
        let make = app.buttons["Make something"].firstMatch
        let photo = app.buttons["Add photo"].firstMatch
        let creations = app.buttons["Your creations"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The menu takes the place of the keyboard")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Menu-Of-The-Plus")
        XCTAssertTrue(make.isHittable && photo.isHittable && creations.isHittable)
        XCTAssertLessThan(make.frame.maxY, photo.frame.midY)
        XCTAssertLessThan(photo.frame.maxY, creations.frame.midY)
        XCTAssertLessThan(creations.frame.maxY, field.frame.minY, "It stands above the field")
        
        // Beside it, over the title.
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.12)).tap()
        XCTAssertTrue(make.waitForNonExistence(timeout: 5), "A tap beside it closes it")
        XCTAssertEqual(field.value as? String, "Who else", "What was typed stays")
        
        plus(in: app).tap()
        make.tapWhenThere()
        XCTAssertTrue(make.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "Make-From-The-Plus")
        XCTAssertFalse(plus(in: app).isHittable, "The Make sheet is over the page")
    }
    
    /// It is as high as what is in it, as in a chat: nothing is left free between the note and the price.
    func testTheMakeSheetIsAsHighAsInAChat() {
        checkMakeSheetIsAsHighAsInAChat("Usual", textSize: "UICTContentSizeCategoryL")
    }
    
    func testTheMakeSheetIsAsHighAsInAChatWithLargeText() {
        checkMakeSheetIsAsHighAsInAChat("Large", textSize: "UICTContentSizeCategoryXXXL")
    }
    
    /// There it takes all of the height.
    func testTheMakeSheetIsAsHighAsInAChatWithAccessibilityText() {
        checkMakeSheetIsAsHighAsInAChat("Accessibility", textSize: "UICTContentSizeCategoryAccessibilityM")
    }
    
    func testYourCreationsAreInTheMenuOfThePlus() {
        let app = launch("askTab")
        plus(in: app).tapWhenThere()
        app.buttons["Your creations"].firstMatch.tapWhenThere()
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "Creations-From-The-Plus")
        XCTAssertFalse(plus(in: app).isHittable, "Your creations are over the page")
    }
    
    /// The photos belong to the system, so this only opens and closes them.
    func testClosingThePhotosLeadsBackToTheMenu() {
        let app = launch("askTab")
        plus(in: app).tapWhenThere()
        let photo = app.buttons["Add photo"].firstMatch
        photo.tapWhenThere()
        XCTAssertTrue(photo.waitForNonExistence(timeout: 5))
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 20))
        // While its page still says "Loading…", iOS takes no tap.
        _ = app.buttons["Collections"].firstMatch.waitForExistence(timeout: 20)
        attach(app, "Photos")
        cancel.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "The menu is back")
        attach(app, "Back-From-The-Photos")
    }
    
    func testASlowDragPressesNothingInTheMenuOfThePlus() {
        let app = launch("askTab")
        plus(in: app).tapWhenThere()
        for name in ["Make something", "Add photo", "Your creations"] {
            let item = app.buttons[name].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 0.5)
            for rest in [0.05, 1.2] {
                let start = item.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                // It ends on the same item.
                start.press(forDuration: rest, thenDragTo: start.withOffset(.init(dx: 60, dy: 0)), withVelocity: 40, thenHoldForDuration: 0)
                Thread.sleep(forTimeInterval: 1)
                attach(app, "Slow-Drag-\(name)-\(rest)")
                XCTAssertTrue(item.exists && item.isHittable, "A slow drag pressed \(name)")
            }
        }
    }
    
    private func plus(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Make and photos"].firstMatch
    }
    
    // MARK: - The start page
    
    func testARecentQuestionOpensAndBackLeadsToTheStart() {
        let app = launch("askTab")
        let hello = app.staticTexts["What’s up?"].firstMatch
        XCTAssertTrue(hello.waitForExistence(timeout: 20))
        let recent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        attach(app, "Start")
        XCTAssertFalse(app.buttons["Back"].exists, "Nothing is behind the start page of a tab")
        recent.tap()
        XCTAssertTrue(text("Bohemian Rhapsody", in: app).waitForExistence(timeout: 10))
        attach(app, "Recent-Question")
        
        app.buttons["Back"].firstMatch.tapWhenThere()
        XCTAssertTrue(hello.waitForExistence(timeout: 5), "Back leads to the start page")
        XCTAssertTrue(app.buttons["Back"].waitForNonExistence(timeout: 5))
    }
    
    /// With the largest text the page scrolls. A tap on a chip only fills the field in.
    func testASlowScrollDoesNotOpenARecentQuestion() {
        let app = launch("askTab", textSize: Self.largestText)
        let recent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 20))
        let field = field("Message Witly", in: app)
        // On a small iPhone hardly any of the question shows above the field at first.
        for _ in 0..<3 {
            let missing = Self.fingerSize - recent.frame.intersection(startPage(in: app, above: field)).height
            guard missing > 0 else { break }
            // In the margin, where there is no button. The first points of a drag don't scroll.
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 8, dy: startPage(in: app, above: field).maxY - 20))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -missing - 20)), withVelocity: .slow, thenHoldForDuration: 0.5)
            Thread.sleep(forTimeInterval: 1)
        }
        checkSlowScroll(app, from: recent, isAtEnd: false) { self.startPage(in: app, above: field) }
        checkSlowScroll(app, from: recent, isAtEnd: false, afterResting: 1.2) { self.startPage(in: app, above: field) }
    }
    
    // MARK: - Slow scrolls in the sheet of a chat
    
    // As in `WitlySlowScrollUITests`: a finger that scrolls slowly must not press the button it started on.
    
    func testASlowScrollDoesNotOpenTheSources() {
        let app = launch("chat", textSize: Self.largestText)
        openAsk(in: app)
        let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
        field.firstMatch.tapWhenThere()
        field.firstMatch.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
        
        let sources = app.buttons["Sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 20))
        checkSlowScroll(app, from: sources, isAtEnd: true)
        // A finger that rests first. A tap gesture around the buttons stops nothing then.
        checkSlowScroll(app, from: sources, isAtEnd: true, afterResting: 1.2)
        sources.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'karaoke friday'")).firstMatch.waitForExistence(timeout: 10),
                      "A tap still opens them")
    }
    
    /// The number stood beside the words and took their width, so long words broke. VoiceOver has the row as one, so this looks at its picture.
    func testASourceHasTheWholeWidthWithTheLargestText() throws {
        let app = launch("ask-sources", textSize: Self.largestText, settings: ["WITLY_DARK": "0"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'karaoke friday'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        // The sheet has come up.
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Sources-Largest")
        
        let size = CGSize(width: row.frame.width.rounded(), height: row.frame.height.rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let screenshot = row.screenshot().image
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in screenshot.draw(in: .init(origin: .zero, size: size)) }
        let (width, height) = (Int(size.width), Int(size.height))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            try context.draw(XCTUnwrap(image.cgImage), in: .init(origin: .zero, size: size))
        }
        
        // Only the number has the accent's colour.
        var number = (right: 0, bottom: 0)
        var dark: [(x: Int, y: Int)] = []
        for y in 0..<height {
            for x in 0..<width {
                let start = (y * width + x) * 4
                let (red, green, blue) = (Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2]))
                if red - max(green, blue) > 60 {
                    number = (max(number.right, x), y)
                } else if max(red, green, blue) < 90 {
                    dark.append((x, y))
                }
            }
        }
        XCTAssertGreaterThan(number.bottom, 0, "The number is there")
        XCTAssertLessThan(number.bottom, height / 3, "The number is on the first line")
        XCTAssertTrue(dark.contains { $0.x < number.right && $0.y > number.bottom }, "The message starts under the number")
    }
    
    /// From the bin beside a question. The question itself can't show the fault: it has a menu for a held finger.
    func testASlowScrollDoesNotDeleteAPastQuestion() {
        let app = launch("chat", textSize: Self.largestText)
        openAsk(in: app)
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let bin = app.buttons["Delete question"].firstMatch
        XCTAssertTrue(bin.waitForExistence(timeout: 10))
        checkSlowScroll(app, from: bin, isAtEnd: false)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        bin.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "A tap still asks whether to delete it")
    }
    
    func testHoldingAPastQuestionOpensItsMenu() {
        let app = launch("chat")
        openAsk(in: app)
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let question = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        XCTAssertFalse(menuItem(in: app).exists)
        question.press(forDuration: 1)
        XCTAssertTrue(menuItem(in: app).waitForExistence(timeout: 5))
        attach(app, "Menu-Of-A-Past-Question")
        XCTAssertFalse(app.buttons["Sources"].firstMatch.exists, "Holding doesn't open the question")
    }
    
    /// A usual scroll starts long before the menu would come, also if the finger rests afterwards.
    func testScrollingFromAPastQuestionOpensNoMenu() {
        let app = launch("chat", textSize: Self.largestText)
        openAsk(in: app)
        app.buttons["Past questions"].firstMatch.tapWhenThere()
        
        let question = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What did Priya say about karaoke?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        let before = question.frame.minY
        let start = question.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -60)), withVelocity: 400, thenHoldForDuration: 1)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Scroll-From-A-Past-Question")
        XCTAssertFalse(menuItem(in: app).exists)
        XCTAssertTrue(question.exists && question.isHittable, "The question was opened")
        XCTAssertGreaterThan(abs(question.frame.minY - before), 5, "It has to scroll, or this proves nothing")
    }
    
    /// Also for a film: the hint comes back while the field goes down with the keyboard, and has to be in it all the way. VoiceOver has
    /// the hint as the name of the field, so nothing here can say where it stands: look at the film for that.
    func testTheHintComesBackAfterSending() {
        for _ in 0..<3 {
            let app = launch("ask")
            XCTAssertTrue(app.buttons["Send question"].firstMatch.waitForExistence(timeout: 20))
            let field = app.textViews["Message Witly"].exists ? app.textViews["Message Witly"] : app.textFields["Message Witly"]
            field.tapWhenThere()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
            field.typeText("What did I miss?")
            Thread.sleep(forTimeInterval: 1)
            app.buttons["Send question"].firstMatch.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 2)
            let next = app.textViews["Ask a follow-up"].exists ? app.textViews["Ask a follow-up"] : app.textFields["Ask a follow-up"]
            XCTAssertTrue(next.exists)
        }
    }
    
    // MARK: - Putting the keyboard away
    
    // It covers the bottom bar, so there has to be a way on every page, also on one with nothing to scroll.
    
    func testTheKeyboardGoesOnAnEmptyPage() {
        let app = launch("askTab")
        checkKeyboardGoes(in: app, from: "Message Witly", name: "Empty")
        checkBarWorks(in: app)
    }
    
    func testTheKeyboardGoesAfterAShortAnswer() {
        let app = launch("askTab")
        ask(in: app)
        XCTAssertTrue(app.buttons["Sources"].firstMatch.waitForExistence(timeout: 20))
        checkKeyboardGoes(in: app, from: "Ask a follow-up", name: "Short-Answer")
        checkBarWorks(in: app)
    }
    
    func testTheKeyboardGoesAfterALongAnswer() {
        let app = launch("askTabLong")
        ask(in: app)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Quite a lot'")).firstMatch.waitForExistence(timeout: 20))
        checkKeyboardGoes(in: app, from: "Ask a follow-up", name: "Long-Answer")
        checkBarWorks(in: app)
    }
    
    /// In a sheet, where a drag down also pulls at the sheet.
    func testTheKeyboardGoesInTheSheetOfAChat() {
        executionTimeAllowance = 240
        let app = launch("chat")
        openAsk(in: app)
        checkKeyboardGoes(in: app, from: "Message Witly", name: "Chat-Empty")
        XCTAssertTrue(app.buttons["Back to Priya"].firstMatch.exists, "The sheet stays open")
        
        app.buttons["Send question"].firstMatch.tapWhenThere()
        let sources = app.buttons["Sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 20))
        checkKeyboardGoes(in: app, from: "Ask a follow-up", name: "Chat-Answer")
        XCTAssertTrue(app.buttons["Back to Priya"].firstMatch.exists, "The sheet stays open")
        
        // One tap does both.
        field("Ask a follow-up", in: app).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        sources.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'karaoke friday'")).firstMatch.waitForExistence(timeout: 10),
                      "A button on the page still works while the keyboard is open")
    }
    
    /// The page is the same one as before, and its field had the keyboard before the answer.
    func testTheKeyboardGoesAfterBackToAnswer() {
        let app = launch("askTab")
        ask(in: app)
        let sources = app.buttons["Sources"].firstMatch
        XCTAssertTrue(sources.waitForExistence(timeout: 20))
        sources.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'karaoke friday'")).firstMatch.tapWhenThere()
        app.buttons["Back to answer"].firstMatch.tapWhenThere()
        XCTAssertTrue(sources.waitForExistence(timeout: 10))
        // The tab has to be in place.
        Thread.sleep(forTimeInterval: 1)
        
        checkKeyboardGoes(in: app, from: "Ask a follow-up", name: "Back-To-Answer")
        checkBarWorks(in: app)
    }
    
    /// The first pull closes the keyboard and nothing else, however long it is. The next one closes the sheet.
    func testALongPullClosesTheKeyboardBeforeTheSheet() {
        executionTimeAllowance = 240
        let app = launch("chat")
        openAsk(in: app)
        let field = field("Message Witly", in: app)
        let keyboard = app.keyboards.firstMatch
        let back = app.buttons["Back to Priya"].firstMatch
        let title = title(in: app)
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The simulator needs its own keyboard, without a hardware one")
        field.typeText("Who else")
        
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let end = origin.withOffset(.init(dx: app.frame.midX, dy: app.frame.maxY - 40))
        let starts: [(name: String, start: () -> CGPoint)] = [
            // Its lower edge: on a small iPhone iOS takes a pull from its middle for the Notification Centre now and then.
            ("Title", { .init(x: title.frame.midX, y: title.frame.maxY - 1) }),
            ("Page", { .init(x: app.frame.midX, y: field.frame.minY - 160) })
        ]
        for (name, start) in starts {
            for velocity in [XCUIGestureVelocity.default, .fast] {
                if !keyboard.exists {
                    field.tap()
                    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
                }
                Thread.sleep(forTimeInterval: 1)
                let point = start()
                origin.withOffset(.init(dx: point.x, dy: point.y))
                    .press(forDuration: 0.05, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0)
                XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "\(name): the keyboard goes")
                Thread.sleep(forTimeInterval: 1.5)
                attach(app, "Long-Pull-\(name)-\(velocity == .fast ? "Fast" : "Usual")")
                XCTAssertTrue(back.exists && back.isHittable, "\(name): the sheet stays open")
                XCTAssertEqual(field.value as? String, "Who else", "\(name): what was typed stays")
            }
        }
        
        let point = starts[0].start()
        origin.withOffset(.init(dx: point.x, dy: point.y)).press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "Without the keyboard a pull closes the sheet")
    }
    
    /// Only an iPad has room beside a sheet.
    func testATapBesideTheSheetClosesTheKeyboardFirst() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "An iPhone's sheet is as wide as the screen.")
        let app = launch("chat")
        openAsk(in: app)
        let field = field("Message Witly", in: app)
        let keyboard = app.keyboards.firstMatch
        let back = app.buttons["Back to Priya"].firstMatch
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The simulator needs its own keyboard, without a hardware one")
        field.typeText("Who else")
        Thread.sleep(forTimeInterval: 1)
        
        let beside = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 12, dy: app.frame.height * 0.3))
        beside.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "The first tap puts the keyboard away")
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "Tap-Beside-The-Sheet")
        XCTAssertTrue(back.exists && back.isHittable, "The sheet stays open")
        XCTAssertEqual(field.value as? String, "Who else", "What was typed stays")
        
        beside.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "The second tap closes the sheet")
    }
    
    /// Types something, and puts the keyboard away in each way. What was typed has to stay.
    private func checkKeyboardGoes(in app: XCUIApplication, from fieldName: String, name: String) {
        let field = field(fieldName, in: app)
        let keyboard = app.keyboards.firstMatch
        let text = "Who else"
        field.tapWhenThere()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The simulator needs its own keyboard, without a hardware one")
        field.typeText(text)
        
        // Points on the screen. The field stands right above the keyboard, and what is above it is the page.
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let middle = app.frame.midX
        let ways: [(name: String, move: (CGRect) -> Void)] = [
            ("Tap-On-The-Page", {
                // The start page has recent questions right above the field, and a tap on one opens it.
                let hello = app.staticTexts["What’s up?"].firstMatch
                if hello.exists, hello.isHittable {
                    hello.tap()
                } else {
                    origin.withOffset(.init(dx: middle, dy: $0.minY - 40)).tap()
                }
            }),
            ("Tap-At-The-Edge", { origin.withOffset(.init(dx: 5, dy: $0.minY - 120)).tap() }),
            ("Tap-Beside-The-Field", { origin.withOffset(.init(dx: 3, dy: $0.midY)).tap() }),
            // From the title, where nothing scrolls.
            ("Drag-On-The-Title", { _ in
                let title = self.title(in: app).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                title.press(forDuration: 0.05, thenDragTo: title.withOffset(.init(dx: 0, dy: 90)), withVelocity: 200, thenHoldForDuration: 0.3)
            }),
            // It ends well above the keyboard.
            ("Drag-On-The-Page", { field in
                let start = origin.withOffset(.init(dx: middle, dy: field.minY - 160))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 90)), withVelocity: 200, thenHoldForDuration: 0.3)
            }),
            ("Drag-Into-The-Keyboard", { field in
                let start = origin.withOffset(.init(dx: middle, dy: field.minY - 100))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: 220)), withVelocity: 300, thenHoldForDuration: 0.3)
            })
        ]
        for way in ways {
            if !keyboard.exists {
                field.tap()
                XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "A tap on the field opens it again, before \(way.name)")
            }
            // The keyboard may still be moving.
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Keyboard-\(name)-Before-\(way.name)")
            way.move(field.frame)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "\(name): the keyboard is still there after \(way.name)")
            XCTAssertEqual(field.value as? String, text, "\(name): what was typed has to stay after \(way.name)")
            attach(app, "Keyboard-\(name)-After-\(way.name)")
        }
    }
    
    private func checkBarWorks(in app: XCUIApplication) {
        let you = app.tabBars.buttons["You"].firstMatch
        you.tapWhenThere()
        XCTAssertTrue(you.isSelected, "The bottom bar can be reached")
    }
    
    private func ask(in app: XCUIApplication) {
        let field = field("Message Witly", in: app)
        field.tapWhenThere()
        field.typeText("When is karaoke?")
        app.buttons["Send question"].firstMatch.tapWhenThere()
    }
    
    /// The one at the top of the page. The tab has the same name.
    private func title(in app: XCUIApplication) -> XCUIElement {
        let titles = app.staticTexts.matching(identifier: "Ask Witly").allElementsBoundByIndex
        guard let title = titles.min(by: { $0.frame.minY < $1.frame.minY }) else {
            XCTFail("The page has no title")
            return app.staticTexts["Ask Witly"].firstMatch
        }
        return title
    }
    
    /// Once the page is there.
    private func field(_ name: String, in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.buttons["Send question"].firstMatch.waitForExistence(timeout: 20))
        return app.textViews[name].exists ? app.textViews[name].firstMatch : app.textFields[name].firstMatch
    }
    
    // MARK: - Helpers
    
    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"
    private static let fingerSize: CGFloat = 40
    
    private func askTab(in app: XCUIApplication) -> XCUIElement {
        tab("Ask Witly", identifier: "witly-tabs-ask", in: app)
    }
    
    private func youTab(in app: XCUIApplication) -> XCUIElement {
        tab("You", identifier: "witly-tabs-you", in: app)
    }
    
    /// An iPad has no tab bar for a test, only the buttons in it.
    private func tab(_ name: String, identifier: String, in app: XCUIApplication) -> XCUIElement {
        UIDevice.current.userInterfaceIdiom == .pad ? app.buttons[identifier].firstMatch : app.tabBars.buttons[name].firstMatch
    }
    
    private func openAsk(in app: XCUIApplication) {
        app.buttons["Chat options"].firstMatch.tapWhenThere()
        let ask = app.buttons["Ask about this chat"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 20))
        for _ in 0..<4 where !ask.isHittable {
            app.swipeUp()
        }
        ask.tap()
        XCTAssertTrue(app.buttons["Back to Priya"].firstMatch.waitForExistence(timeout: 10))
    }
    
    /// The page behind the price is lower, so this shows that a later change arrives too, also at the usual text size.
    func testTheMakeSheetChangesItsHeightAsInAChat() {
        let ask = launch("askTab")
        plus(in: ask).tapWhenThere()
        ask.buttons["Make something"].firstMatch.tapWhenThere()
        let inAsk = checkBill(in: ask, "Make-Bill-From-Ask")
        let inAChat = checkBill(in: openMakeSheetInAChatWithoutLooking(), "Make-Bill-From-A-Chat")
        XCTAssertEqual(inAsk.bill, inAChat.bill, accuracy: 1.5)
        XCTAssertEqual(inAsk.back, inAChat.back, accuracy: 1.5)
        // A short phone gives every page all of its height.
        if ask.windows.firstMatch.frame.height >= 716 {
            XCTAssertGreaterThan(abs(inAsk.bill - inAsk.back), 10, "The two pages are as high as each other, so this proves nothing")
        }
    }
    
    /// Where the button at the top right is on the page behind the price, and back on the form.
    private func checkBill(in app: XCUIApplication, _ name: String) -> (bill: CGFloat, back: CGFloat) {
        _ = checkMakeSheet(in: app, "\(name)-Before")
        app.buttons["witly-make-price"].firstMatch.tap()
        let backs = app.buttons.matching(identifier: "Back")
        XCTAssertTrue(backs.firstMatch.waitForExistence(timeout: 5), name)
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, name)
        // A chat has a Back of its own, behind the sheet.
        let back = backs.allElementsBoundByIndex.first { $0.isHittable } ?? backs.firstMatch
        let bill = back.frame.minY
        back.tap()
        return (bill, checkMakeSheet(in: app, "\(name)-Back").top)
    }
    
    private func checkMakeSheetIsAsHighAsInAChat(_ name: String, textSize: String) {
        let ask = launch("askTab", textSize: textSize)
        plus(in: ask).tapWhenThere()
        ask.buttons["Make something"].firstMatch.tapWhenThere()
        let inAsk = checkMakeSheet(in: ask, "Make-From-Ask-\(name)")
        let inAChat = checkMakeSheet(in: openMakeSheetInAChatWithoutLooking(textSize: textSize), "Make-From-A-Chat-\(name)")
        XCTAssertEqual(inAsk.gap, inAChat.gap, accuracy: 1.5, name)
        XCTAssertEqual(inAsk.top, inAChat.top, accuracy: 1.5, name)
        
        // Where Witly looks for an idea there is room for a second line below the pictures, and for no more than that.
        let looking = launch("dubMake", textSize: textSize)
        looking.buttons["witly-dub-make-meme"].firstMatch.tapWhenThere()
        let whereItLooks = checkMakeSheet(in: looking, "Make-From-A-Chat-Looking-\(name)")
        // A low sheet is higher by it. One with all of the height has that much less room above the price.
        let more = inAChat.top - whereItLooks.top + inAChat.gap - whereItLooks.gap
        let traits = UITraitCollection(preferredContentSizeCategory: .init(rawValue: textSize))
        // That of the text in a chat, which is a little larger.
        let line = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).lineHeight
        XCTAssertGreaterThan(more, -1.5, name)
        XCTAssertLessThan(more, line + 1.5, name)
    }
    
    /// Ask Witly never looks for an idea when the sheet opens, and a sheet for which Witly looks is a line higher, so only a chat in which it
    /// has looked already, and found nothing, has to have the same height.
    private func openMakeSheetInAChatWithoutLooking(textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let chat = launch("dubMakeLook", textSize: textSize)
        chat.buttons["witly-dub-make-image"].firstMatch.tapWhenThere()
        // The first picture says "Looking…" until then.
        XCTAssertTrue(chat.buttons["Not today"].firstMatch.waitForExistence(timeout: 20))
        chat.buttons["witly-make-close"].firstMatch.tap()
        XCTAssertTrue(chat.descendants(matching: .any)["witly-make-kind"].firstMatch.waitForNonExistence(timeout: 5))
        chat.buttons["witly-dub-make-meme"].firstMatch.tapWhenThere()
        XCTAssertTrue(chat.buttons["Not today"].firstMatch.waitForExistence(timeout: 5), "It looks again")
        return chat
    }
    
    /// The distance from the words on the meme to the price, and where the title is.
    private func checkMakeSheet(in app: XCUIApplication, _ name: String) -> (gap: CGFloat, top: CGFloat) {
        let price = app.buttons["witly-make-price"].firstMatch
        XCTAssertTrue(price.waitForExistence(timeout: 20), name)
        XCTAssertTrue(app.buttons["Popular memes and GIFs"].firstMatch.waitForExistence(timeout: 10), name)
        // Until it has come up and checked its height.
        Thread.sleep(forTimeInterval: 2.5)
        attach(app, name)
        let words = app.textFields["witly-make-lettering"].firstMatch
        return (price.frame.minY - words.frame.maxY, app.descendants(matching: .any)["witly-make-kind"].firstMatch.frame.minY)
    }
    
    /// In the menu of a past question. The button beside each question is called "Delete question".
    private func menuItem(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Delete"].firstMatch
    }
    
    /// What scrolls on the start page: below the header and above the field, whose background begins 15 points above its text.
    private func startPage(in app: XCUIApplication, above field: XCUIElement) -> CGRect {
        let top = app.buttons["New question"].firstMatch.frame.maxY
        let bottom = min(field.frame.minY, app.buttons["Send question"].firstMatch.frame.minY) - 16
        return .init(x: 0, y: top, width: app.frame.width, height: max(0, bottom - top))
    }
    
    /// Moves the finger slowly, in one and a half seconds. Either button shows something over the page when it is pressed.
    /// - Parameter page: where the button shows, if something can cover a part of it. The finger then starts in the middle of what shows of it.
    private func checkSlowScroll(_ app: XCUIApplication, from button: XCUIElement, isAtEnd: Bool, afterResting rest: TimeInterval = 0.05,
                                 in page: (() -> CGRect)? = nil) {
        for distance in [34, 60] as [CGFloat] {
            // Quickly, which presses nothing. The other way it would close the sheet.
            for _ in 0..<4 where isAtEnd {
                app.swipeUp()
            }
            Thread.sleep(forTimeInterval: 1)
            guard button.exists, button.isHittable else {
                attach(app, "Slow-Scroll-Missing")
                XCTFail("\(button) can't be reached")
                return
            }
            let before = button.frame.minY
            var start = button.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            if let page {
                let shown = button.frame.intersection(page())
                guard shown.height >= Self.fingerSize else {
                    attach(app, "Slow-Scroll-Covered")
                    XCTFail("Too little of \(button) shows for a finger")
                    return
                }
                start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: shown.midX, dy: shown.midY))
            }
            start.press(forDuration: rest, thenDragTo: start.withOffset(.init(dx: 0, dy: isAtEnd ? distance : -distance)),
                        withVelocity: .init(distance / 1.5), thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "Slow-Scroll-\(rest)-\(Int(distance))")
            guard button.exists, button.isHittable else {
                XCTFail("Scrolling by \(Int(distance)) points pressed \(button)")
                return
            }
            XCTAssertGreaterThan(abs(button.frame.minY - before), 5, "It has to scroll, or this proves nothing")
        }
    }
    
    private func launch(_ screen: String, textSize: String = "UICTContentSizeCategoryL", settings: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen]
        for name in ["LOOK", "BAR", "ASK", "BOARD", "IN_CHAT", "IDEA_CARD", "MAKE"] {
            app.launchEnvironment["WITLY_\(name)"] = "1"
        }
        app.launchEnvironment.merge(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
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

private extension XCUIElement {
    func tapWhenThere(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitForExistence(timeout: 20), "\(self) isn't there", file: file, line: line)
        tap()
    }
}
