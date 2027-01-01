//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Block and Unblock on made-up data, where the bridges are invented too: nothing is sent to anybody. Run it on an iPhone.
@MainActor
final class WitlyBlockUITests: XCTestCase {
    private let onlyInWitly = "You won’t see their messages in Witly. They may still be able to message and call you on WhatsApp."
    
    override func setUp() async throws {
        continueAfterFailure = false
        executionTimeAllowance = 300
    }
    
    func testBlockAndUnblockInAChatBetweenTwo() {
        let app = launch("chatInfoApp")
        let row = blockRow(in: app)
        XCTAssertTrue(row.label.contains("Also blocks them on WhatsApp."), row.label)
        row.tap()
        
        answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
        wait(for: row, toSay: "They won’t be able to message or call you on WhatsApp.")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Blocked in Witly and WhatsApp"].firstMatch.exists)
        attach(app, "blocked")
        waitUntilRowsBelowNoticeTakeTaps(in: app)
        
        row.tap()
        answer(in: app, "You’ll see new messages from them again. Also unblocks them on WhatsApp.", with: "Unblock")
        wait(for: row, toSay: "Also blocks them on WhatsApp.")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    func testUndoInAChatBetweenTwo() {
        let app = launch("chatInfoApp")
        let row = blockRow(in: app)
        XCTAssertLessThanOrEqual(row.frame.maxY, app.frame.maxY - 39.5, "All of the row is in view")
        row.tap()
        answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
        XCTAssertTrue(undo(in: app).waitForExistence(timeout: 20))
        undo(in: app).tap()
        wait(for: row, toSay: "Also blocks them on WhatsApp.")
        XCTAssertFalse(undo(in: app).exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
    
    func testASecondTapOnUndoPressesNothingBelowIt() {
        func block() -> (app: XCUIApplication, row: XCUIElement) {
            let app = launch("chatInfoApp")
            let row = blockRow(in: app)
            // To the end, where "Remove from Chats" is below the notice.
            app.swipeUp()
            app.swipeUp()
            row.tap()
            answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
            XCTAssertTrue(undo(in: app).waitForExistence(timeout: 20))
            return (app, row)
        }
        
        // First only where Undo is and what lies below it. The notice goes after five seconds, and on a busy Mac this takes longer.
        var (app, row) = block()
        let frame = undo(in: app).frame
        let point = CGPoint(x: frame.midX, y: frame.midY)
        attach(app, "undo-above-rows", waits: false)
        let isSomethingBelow = app.buttons.allElementsBoundByIndex.contains { $0.identifier != "witly-undo" && $0.frame.contains(point) }
        XCTAssertTrue(isSomethingBelow, "There has to be a row below Undo, or this proves nothing")
        
        (app, row) = block()
        let place = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: point.x, dy: point.y))
        // About 0.4 seconds apart, and the place takes taps for a second. `doubleTap()` proves nothing: its second tap never reaches the row.
        place.tap()
        place.tap()
        attach(app, "undo-tapped-twice")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2), "The second tap went through")
        XCTAssertTrue(row.exists, "Another page opened")
        wait(for: row, toSay: "Also blocks them on WhatsApp.")
    }
    
    /// In Blocked people, where a tap on the row below opens a question again. After Block nothing opens, even if the card doesn't rest.
    func testASecondQuickTapOnCancelOpensNothingBelowTheQuestion() {
        for textSize in Self.textSizes {
            var app = launch("blockedInApps", textSize: textSize)
            wait(for: person("Nadia", in: app), toSay: "Also on WhatsApp")
            guard let point = pointOnRow(below: "Cancel", asking: "Nadia", rows: Self.blockedPeople, in: app) else { continue }
            
            // The same page, where the card rests for longer than two taps of a test can take.
            app = launch("blockedInAppsSlow", textSize: textSize)
            wait(for: person("Nadia", in: app), toSay: "Also on WhatsApp")
            person("Nadia", in: app).tap()
            let card = openedQuestion(in: app)
            attach(app, "question-above-rows")
            Thread.sleep(forTimeInterval: Self.slowRest)
            tapTwice(at: point, in: app)
            // A question that the second tap opened would still be there then.
            Thread.sleep(forTimeInterval: Self.slowRest)
            XCTAssertFalse(card.exists, "The second tap opened the question of the row below")
            attach(app, "cancel-tapped-twice")
            XCTAssertTrue(person("Nadia", in: app).exists, "Still blocked")
            return
        }
        XCTFail("There has to be a row below Cancel, or this proves nothing")
    }
    
    /// The card opens with the first tap, and the second one lands on it.
    func testASecondQuickTapOnTheRowDoesNotAnswerTheQuestionItOpens() {
        for textSize in Self.textSizes {
            var app = launch("blockedInApps", textSize: textSize)
            wait(for: person("Nadia", in: app), toSay: "Also on WhatsApp")
            var found: (name: String, point: CGPoint)?
            for name in Self.blockedPeople where found == nil {
                found = pointOnRow(below: "Unblock", asking: name, rows: [name], in: app).map { (name, $0) }
            }
            guard let target = found else { continue }
            
            // The same page, where the card rests for longer than two taps of a test can take.
            app = launch("blockedInAppsSlow", textSize: textSize)
            wait(for: person("Nadia", in: app), toSay: "Also on WhatsApp")
            tapTwice(at: target.point, in: app)
            checkQuestionStays(in: app, name: "unblock-row-tapped-twice")
            XCTAssertTrue(person(target.name, in: app).exists, "Still blocked")
            
            // At the top of the first row the second tap lands beside the card, which would close it unread.
            let first = person("Nadia", in: app).frame
            tapTwice(at: .init(x: first.midX, y: first.minY + 12), in: app)
            checkQuestionStays(in: app, name: "first-row-tapped-twice")
            XCTAssertTrue(person("Nadia", in: app).exists, "Still blocked")
            return
        }
        XCTFail("There has to be a row below Unblock, or this proves nothing")
    }
    
    /// With the largest text and as long as the card really rests, with taps as far apart as those of somebody who taps slowly.
    func testASecondSlowTapInBlockedPeopleDoesNotAnswerTheQuestion() throws {
        for gap in Self.slowGaps {
            let app = launch("blockedInApps", textSize: Self.largestText)
            let row = person("Nadia", in: app)
            wait(for: row, toSay: "Also on WhatsApp")
            let point = pointOnRow(below: "Unblock", asking: "Nadia", rows: ["Nadia"], in: app) ?? besideCard(on: row, in: app)
            try WitlyFingers.play([.tap(point, at: 0), .tap(point, at: gap)])
            let card = question(in: app)
            XCTAssertTrue(card.waitForExistence(timeout: 2), "The second tap answered it after \(gap) s")
            Thread.sleep(forTimeInterval: 1)
            attach(app, "unblock-row-tapped-slowly-\(gap)")
            XCTAssertTrue(card.exists, "The second tap answered it after \(gap) s")
            XCTAssertTrue(row.exists, "Unblocked after \(gap) s")
            
            // Now it counts.
            scroll(to: card.buttons["Unblock"].firstMatch, in: app).tap()
            XCTAssertTrue(card.waitForNonExistence(timeout: 5))
            XCTAssertTrue(row.waitForNonExistence(timeout: 20), "The answer got lost")
        }
    }
    
    func testASecondSlowTapInChatInfoDoesNotAnswerTheQuestion() throws {
        for gap in Self.slowGaps {
            let app = launch("chatInfoApp", textSize: Self.largestText)
            let point = besideCard(on: blockRow(in: app), in: app)
            try WitlyFingers.play([.tap(point, at: 0), .tap(point, at: gap)])
            let card = question(in: app)
            XCTAssertTrue(card.waitForExistence(timeout: 2), "The second tap answered it after \(gap) s")
            Thread.sleep(forTimeInterval: 1)
            attach(app, "block-row-tapped-slowly-\(gap)")
            XCTAssertTrue(card.exists, "The second tap answered it after \(gap) s")
            XCTAssertFalse(undo(in: app).exists, "Blocked after \(gap) s")
            
            // To the end, as a red button waits for its words.
            app.swipeUp()
            scroll(to: card.buttons["Block"].firstMatch, in: app).tap()
            XCTAssertTrue(card.waitForNonExistence(timeout: 5))
            XCTAssertTrue(undo(in: app).waitForExistence(timeout: 20), "The answer got lost")
        }
    }
    
    /// The first tap is beside the card, which is the way out at any text size, and a row lies below it.
    func testASecondSlowTapAfterAnAnswerOpensNothing() throws {
        for gap in Self.slowGaps {
            let app = launch("blockedInApps", textSize: Self.largestText)
            let row = person("Nadia", in: app)
            wait(for: row, toSay: "Also on WhatsApp")
            let point = besideCard(on: row, in: app)
            row.tap()
            let card = openedQuestion(in: app)
            try WitlyFingers.play([.tap(point, at: 0), .tap(point, at: gap)])
            Thread.sleep(forTimeInterval: 1.5)
            attach(app, "beside-card-tapped-slowly-\(gap)")
            XCTAssertFalse(card.exists, "The second tap opened the question of the row below after \(gap) s")
            
            // The same place opens it now, or this proves nothing.
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: point.x, dy: point.y)).tap()
            XCTAssertTrue(card.waitForExistence(timeout: 5))
        }
    }
    
    /// The alert of iOS stopped in the middle of a sentence. Run it on an iPhone SE.
    func testTheWholeQuestionCanBeReadWithTheLargestTextAndCancelChangesNothing() {
        let app = launch("chatInfoApp", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let row = blockRow(in: app)
        row.tap()
        let question = openedQuestion(in: app)
        attach(app, "question-largest")
        let text = question.staticTexts["You won’t see their messages in Witly. Also blocks them on WhatsApp."].firstMatch
        let (cancel, block) = (question.buttons["Cancel"].firstMatch, question.buttons["Block"].firstMatch)
        XCTAssertTrue(text.exists)
        XCTAssertGreaterThanOrEqual(min(cancel.frame.minY, block.frame.minY), text.frame.maxY - 0.5, "The buttons come after the last sentence")
        XCTAssertTrue(cancel.frame.maxY <= block.frame.minY + 0.5 || block.frame.maxY <= cancel.frame.minY + 0.5, "Under each other")
        XCTAssertTrue(scroll(to: block, in: app).isHittable)
        XCTAssertTrue(scroll(to: cancel, in: app).isHittable)
        attach(app, "question-largest-end")
        cancel.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Also blocks them on WhatsApp."), row.label)
        XCTAssertFalse(undo(in: app).exists)
        
        // Beside the card.
        Thread.sleep(forTimeInterval: Self.rest)
        row.tap()
        XCTAssertTrue(openedQuestion(in: app).exists)
        app.coordinate(withNormalizedOffset: .init(dx: 0.01, dy: 0.5)).tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Also blocks them on WhatsApp."), row.label)
        XCTAssertFalse(undo(in: app).exists)
    }
    
    /// The card was cut right below "Cancel" and looked complete. Run it on an iPhone SE, and for the pictures on a larger one too. What the fade
    /// looks like is only in the pictures; `WitlyQuestionCardTests.fade` checks when it is there.
    func testTheQuestionFadesAtItsFootAndCancelTakesATapThere() {
        executionTimeAllowance = 300
        for (screen, settings) in [("chatInfoApp", [:]), ("person", ["WITLY_CHAT_INFO": "1"])] as [(String, [String: String])] {
            for look in ["Light", "Dark"] {
                let app = launch(screen, settings.merging(["WITLY_DARK": look == "Dark" ? "1" : "0"]) { $1 }, textSize: Self.largestText)
                let row = screen == "person" ? scroll(to: app.buttons["room_member_details-ignore"].firstMatch, in: app) : blockRow(in: app)
                row.tap()
                let card = openedQuestion(in: app)
                attach(app, "fade-\(screen)-\(look)-open")
                let (cancel, block) = (card.buttons["Cancel"].firstMatch, card.buttons["Block"].firstMatch)
                // On a large iPhone it can fit.
                let isCut = block.frame.maxY > card.frame.maxY + 1
                app.swipeUp()
                XCTAssertTrue(scroll(to: block, in: app).isHittable)
                attach(app, "fade-\(screen)-\(look)-end")
                XCTAssertLessThanOrEqual(block.frame.maxY, card.frame.maxY + 0.5, "The last button has to be in view at the end")
                
                if isCut {
                    bringIntoTheFade(cancel, of: card, in: app)
                    attach(app, "fade-\(screen)-\(look)-cancel")
                }
                // In the lowest points of the card, where the least of it shows.
                let y = min(cancel.frame.maxY, card.frame.maxY) - 4
                app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: cancel.frame.midX, dy: y)).tap()
                XCTAssertTrue(card.waitForNonExistence(timeout: 5), "\(screen), \(look): “Cancel” does nothing in the fade")
                XCTAssertFalse(undo(in: app).exists, "It blocked")
            }
        }
    }
    
    /// Scrolls until "Cancel" goes on a little below the foot of the card, or as far up as the card goes.
    private func bringIntoTheFade(_ cancel: XCUIElement, of card: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 {
            let way = card.frame.maxY + 10 - cancel.frame.maxY
            guard abs(way) > 6 else { break }
            let before = cancel.frame.minY
            // The first points of a drag don't scroll.
            let step = min(max(way, -120), 120) + (way > 0 ? 10 : -10)
            let start = card.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).withOffset(.init(dx: 0, dy: -step / 2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: step)), withVelocity: 100, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.5)
            if abs(cancel.frame.minY - before) < 1 { break }
        }
        XCTAssertGreaterThan(cancel.frame.maxY, card.frame.maxY - 30, "“Cancel” has to be in the fade, or this proves nothing")
        XCTAssertLessThan(cancel.frame.minY, card.frame.maxY - 8, "“Cancel” has to be in the fade, or this proves nothing")
    }
    
    func testABridgeThatRefuses() {
        let app = launch("chatInfoApp", ["WITLY_BRIDGE": "refuses"])
        let row = blockRow(in: app)
        row.tap()
        answer(in: app, "You won’t see their messages in Witly. Also blocks them on WhatsApp.", with: "Block")
        
        let alert = app.alerts["Blocked only in Witly"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        XCTAssertTrue(alert.staticTexts[onlyInWitly].exists)
        XCTAssertFalse(undo(in: app).exists)
        attach(app, "refused")
        alert.buttons.firstMatch.tap()
        wait(for: row, toSay: "Only in Witly")
        XCTAssertTrue(row.label.contains("Unblock this person"), row.label)
    }
    
    /// Somebody in a group is only blocked in Witly.
    func testAPersonInAGroup() {
        let app = launch("person", ["WITLY_CHAT_INFO": "1"])
        let block = scroll(to: app.buttons["room_member_details-ignore"].firstMatch, in: app)
        XCTAssertTrue(block.isHittable)
        XCTAssertTrue(block.label.contains("Only in Witly. This won’t change anything in WhatsApp."), block.label)
        XCTAssertFalse(block.label.contains("Also"), block.label)
        attach(app, "group")
        
        block.tap()
        XCTAssertTrue(question(in: app).buttons["Block"].firstMatch.waitForExistence(timeout: 10))
        attach(app, "group-question")
        question(in: app).buttons["Block"].firstMatch.tap()
        XCTAssertTrue(undo(in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Blocked only in Witly"].firstMatch.exists)
        undo(in: app).tap()
        wait(for: block, toSay: "This won’t change anything in WhatsApp.")
    }
    
    func testBlockedPeople() {
        let app = launch("blockedInApps")
        for (name, place) in [("Nadia", "Also on WhatsApp"), ("Omar", "Only in Witly"), ("Theo", "Blocked in WhatsApp"),
                              ("Vera", "Only in Witly"), ("Robin Vale", "Blocked from Witly on ")] {
            wait(for: person(name, in: app), toSay: place)
        }
        XCTAssertTrue(app.staticTexts["Changes you make in Instagram don’t show here."].firstMatch.exists)
        attach(app, "people")
        
        person("Omar", in: app).tap()
        answer(in: app, "You’ll see new messages from them again.", with: "Unblock")
        XCTAssertTrue(person("Omar", in: app).waitForNonExistence(timeout: 20))
        
        person("Nadia", in: app).tap()
        answer(in: app, "You’ll see new messages from them again. Also unblocks them on WhatsApp.", with: "Unblock")
        XCTAssertTrue(person("Nadia", in: app).waitForNonExistence(timeout: 20))
        XCTAssertTrue(person("Theo", in: app).exists)
    }
    
    /// They stay in the list, with where they are still blocked.
    func testAnUnblockThatIsNotConfirmed() {
        let app = launch("blockedInApps", ["WITLY_BRIDGE": "refuses"])
        wait(for: person("Nadia", in: app), toSay: "Also on WhatsApp")
        person("Nadia", in: app).tap()
        answer(in: app, "You’ll see new messages from them again. Also unblocks them on WhatsApp.", with: "Unblock")
        
        let alert = app.alerts["Unblocked only in Witly"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 20))
        XCTAssertTrue(alert.staticTexts["They may still be blocked on WhatsApp. You can try again in Blocked people."].exists)
        attach(app, "unblock-refused")
        alert.buttons.firstMatch.tap()
        wait(for: person("Nadia", in: app), toSay: "Blocked in WhatsApp")
        XCTAssertTrue(person("Nadia", in: app).label.contains("Unblock"))
    }
    
    /// Somebody who is only blocked in the other app is missing then, and the page says so.
    func testAppsThatCannotBeAsked() {
        let missing = "Couldn’t check WhatsApp and Instagram"
        let note = "People blocked there may be missing here."
        var app = launch("blockedInApps", ["WITLY_BRIDGE": "silent"])
        wait(for: person("Nadia", in: app), toSay: "Couldn’t check WhatsApp")
        XCTAssertFalse(person("Theo", in: app).exists)
        let foot = app.staticTexts.matching(.init(format: "label CONTAINS %@ AND label CONTAINS %@", missing + ".", note)).firstMatch
        XCTAssertTrue(foot.exists)
        attach(app, "unchecked")
        
        app = launch("blockedNobody", ["WITLY_BRIDGE": "silent"])
        let title = app.descendants(matching: .any).matching(.init(format: "label CONTAINS %@", missing)).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any).matching(.init(format: "label CONTAINS %@", note)).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(.init(format: "label CONTAINS 'Nobody blocked'")).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(.init(format: "label CONTAINS %@", missing + ".")).firstMatch.exists, "A title")
        attach(app, "unchecked-nobody")
    }
    
    // MARK: - Invitations
    
    func testDeclineAndBlockAnInvitation() {
        // First what the page shows, and Undo in a second pass. The notice goes after five seconds, and on a busy Mac this takes longer.
        var app = launch("requests_join")
        XCTAssertTrue(app.buttons["witly-requests-decline_and_block"].firstMatch.waitForExistence(timeout: 20))
        attach(app, "invitation")
        app.buttons["witly-requests-decline_and_block"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Declined and blocked in Witly"].firstMatch.waitForExistence(timeout: 10))
        attach(app, "invitation-blocked")
        XCTAssertTrue(invitation("Ines", in: app).waitForExistence(timeout: 5), "Requests, without the sheet")
        XCTAssertTrue(invitation("Park run", in: app).waitForNonExistence(timeout: 5))
        
        app = launch("requests_join")
        let button = app.buttons["witly-requests-decline_and_block"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(undo(in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(undo(in: app).label, "Undo block")
        waitUntilRequestsTakeTaps()
        undo(in: app).tap()
        let unblocked = app.staticTexts["Unblocked. The invitation stays declined."].firstMatch
        XCTAssertTrue(unblocked.waitForExistence(timeout: 10))
        XCTAssertTrue(app.frame.contains(unblocked.frame), "\(unblocked.frame)")
        attach(app, "invitation-unblocked", waits: false)
        XCTAssertTrue(invitation("Ines", in: app).exists, "Still on Requests")
        XCTAssertFalse(button.exists)
        XCTAssertFalse(invitation("Park run", in: app).exists)
    }
    
    func testAnInvitationThatCannotBeDeclinedOrBlockedAtFirst() {
        var app = launch("requests_chat", ["WITLY_INVITATION": "decline"])
        let button = app.buttons["witly-requests-decline_and_block"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.staticTexts["witly-requests-failure"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(undo(in: app).exists)
        attach(app, "invitation-not-declined")
        button.tap()
        XCTAssertTrue(app.staticTexts["Declined and blocked in Witly"].firstMatch.waitForExistence(timeout: 10))
        
        func declineWithoutBlock() {
            app = launch("requests_chat", ["WITLY_INVITATION": "block"])
            let button = app.buttons["witly-requests-decline_and_block"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            button.tap()
            XCTAssertTrue(app.staticTexts["Declined, but not blocked."].firstMatch.waitForExistence(timeout: 10))
        }
        
        // First what the page shows, and the button of the notice in a second pass, as the notice goes after five seconds.
        declineWithoutBlock()
        XCTAssertTrue(invitation("Park run", in: app).waitForExistence(timeout: 5), "Requests, without the sheet")
        XCTAssertTrue(invitation("Nina", in: app).waitForNonExistence(timeout: 5), "It is declined all the same")
        
        declineWithoutBlock()
        waitUntilRequestsTakeTaps()
        undo(in: app).tap()
        XCTAssertTrue(app.staticTexts["Declined and blocked in Witly"].firstMatch.waitForExistence(timeout: 10))
    }
    
    /// The next row comes up under the finger.
    func testASecondQuickTapOnAnAnswerOpensNoOtherRequest() throws {
        // It starts the app four times. The plan allows two minutes.
        executionTimeAllowance = 600
        for (answer, gap) in [("decline", 0.45), ("decline", 0.6), ("decline_and_block", 0.6), ("accept", 0.6)] {
            let app = launch("requests_invitations")
            let row = invitation("Park run", in: app)
            XCTAssertTrue(row.waitForExistence(timeout: 20))
            let place = row.frame
            row.tap()
            try checkSecondTap(at: place, after: gap, on: answer, in: app)
        }
    }
    
    /// The row goes only after the sheet has closed and its time is over.
    func testATapRightAfterALateRowHasGoneOpensNoOtherRequest() throws {
        let app = launch("requests_invitations", ["WITLY_INVITATION": "slow"])
        let row = standing(invitation("Park run", in: app))
        let place = row.frame
        row.tap()
        let decline = standing(app.buttons["witly-requests-decline"].firstMatch).frame
        // The sheet needs about half a second, and then the made-up server one.
        try WitlyFingers.play([.tap(.init(x: decline.midX, y: decline.midY), at: 0), .tap(.init(x: place.midX, y: place.midY), at: 2)])
        
        Thread.sleep(forTimeInterval: 2)
        attach(app, "invitation-declined-late")
        XCTAssertFalse(app.staticTexts["Join Park run?"].exists, "Its row was still there, so this Mac is too slow for the times of this test")
        XCTAssertFalse(app.buttons["Cancel"].firstMatch.exists, "The tap opened the next request")
        XCTAssertFalse(invitation("Park run", in: app).exists, "It is declined")
        // Or that tap had nothing to open.
        tap(at: place, in: app)
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 5), "Later the same tap opens the row that is there")
    }
    
    /// The second of two taps on a row comes when the sheet is still on its way, and is usually lost there. So this doesn't show the rest for sure:
    /// the next test does, and `WitlyTapsAfterNoticeTests`.
    func testASecondQuickTapOnARowAnswersNothing() throws {
        var app = launch("requests_invitations")
        standing(invitation("Park run", in: app)).tap()
        let place = standing(app.buttons["witly-requests-decline"].firstMatch).frame
        
        for gap in [0.45, 0.6] {
            app = launch("requests_invitations")
            let row = standing(invitation("Park run", in: app)).frame
            try WitlyFingers.play([.tap(.init(x: row.midX, y: row.midY), at: 0), .tap(.init(x: place.midX, y: place.midY), at: gap)])
            let decline = app.buttons["witly-requests-decline"].firstMatch
            XCTAssertTrue(decline.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 2)
            attach(app, "invitation-opened-twice-\(gap)")
            XCTAssertTrue(decline.exists, "A tap \(gap) s after the one on the row answered")
            // Or that tap had nothing to press.
            tap(at: place, in: app)
            XCTAssertTrue(decline.waitForNonExistence(timeout: 5))
            XCTAssertTrue(invitation("Park run", in: app).waitForNonExistence(timeout: 5), "Later the same tap declines")
        }
    }
    
    /// Somebody who keeps tapping must not answer an invitation that they can't have read yet. The app never hears of the tap that comes while the
    /// sheet is on its way, and the next one answered.
    func testTapsThatGoOnAnswerNoInvitationForThreeSeconds() throws {
        // It starts the app at least four times.
        executionTimeAllowance = 900
        let app = launch("requests_invitations")
        standing(invitation("Park run", in: app)).tap()
        let decline = standing(app.buttons["witly-requests-decline"].firstMatch).frame
        // All that is wrong, and not only the first.
        continueAfterFailure = true
        for gap in [0.35, 0.5, 0.6] {
            try checkTaps(every: gap, at: .init(x: decline.midX, y: decline.midY))
        }
    }
    
    /// Only the answers wait for longer, also after a tap on one of them that came too soon.
    func testCancelWorksWhileTheAnswersStillRest() throws {
        // It starts the app up to five times.
        executionTimeAllowance = 600
        var app = launch("requests_invitations")
        standing(invitation("Park run", in: app)).tap()
        let decline = standing(app.buttons["witly-requests-decline"].firstMatch).frame
        let cancel = app.buttons["Cancel"].firstMatch.frame
        
        for _ in 0..<4 {
            app = launch("requests_invitations", ["WITLY_DOWNS": "1"])
            let row = standing(invitation("Park run", in: app)).frame
            let count = downs(in: app).count
            // The sheet stands after about 0.6 seconds, and the tap on Decline starts the time of the answers again.
            try WitlyFingers.play([.tap(.init(x: row.midX, y: row.midY), at: 0), .tap(.init(x: decline.midX, y: decline.midY), at: 0.9),
                                   .tap(.init(x: cancel.midX, y: cancel.midY), at: 1.25)])
            let isClosed = app.buttons["Cancel"].firstMatch.waitForNonExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 2)
            attach(app, "invitation-cancelled-early")
            if !isClosed {
                // It would hide the record.
                app.buttons["Cancel"].firstMatch.tap()
                XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForNonExistence(timeout: 5), "A calm tap on Cancel closes the sheet")
            }
            let isThere = invitation("Park run", in: app).exists
            
            // All three are long before the calm one.
            let heard = downs(in: app, after: count, until: 3000)
            // One that is missing came while the sheet was on its way. Later than that Decline can rightly answer, or has no rest left.
            guard heard.count == 3, heard[1] < 1200, heard[2] - heard[1] < 700 else {
                keep("This try proves nothing: Cancel, heard after \(heard) ms")
                continue
            }
            XCTAssertTrue(isClosed, "Cancel closes the sheet: \(heard)")
            XCTAssertTrue(isThere, "Nothing was answered: \(heard)")
            keep("Cancel, heard after \(heard) ms")
            return
        }
        XCTFail("No try proved anything. The notes say when each finger went down")
    }
    
    func testASecondQuickTapOnDeclineOpensNoOtherRequestWithTheLargestText() throws {
        let size = "UICTContentSizeCategoryAccessibilityXXXL"
        // The first row stays where it is. While the sheet is open, nobody can say where that is.
        let row = invitation("Ines", in: launch("requests", textSize: size))
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        let place = row.frame
        try checkSecondTap(at: place, after: 0.6, on: "decline", in: launch("requests_join", textSize: size))
    }
    
    func testReportAnInvitation() {
        let app = launch("requests_join", ["WITLY_INVITATION": "report"])
        let report = app.buttons["witly-requests-report"].firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 20))
        report.tap()
        
        let send = app.buttons["witly-requests-report_and_decline"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Report invitation"].exists)
        XCTAssertFalse(send.isEnabled, "Without a reason")
        attach(app, "invitation-report")
        let reason = standing(app.descendants(matching: .any).matching(identifier: "witly-requests-reason").firstMatch)
        reason.tap()
        app.typeText("Spam")
        
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        attach(app, "invitation-report-typed")
        // It stands at the foot of the page, so nobody has to scroll to it.
        XCTAssertTrue(send.isHittable)
        XCTAssertLessThanOrEqual(send.frame.maxY, keyboard.frame.minY + 0.5)
        send.tap()
        let failure = app.staticTexts["witly-requests-failure"].firstMatch
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "The tap closes it")
        attach(app, "invitation-report-failed")
        XCTAssertLessThanOrEqual(failure.frame.maxY, send.frame.minY + 0.5)
        XCTAssertTrue(failure.isHittable)
        XCTAssertTrue(send.isHittable)
        XCTAssertTrue(send.isEnabled, "What was typed stays")
        send.tap()
        XCTAssertTrue(app.staticTexts["Reported and declined"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(undo(in: app).exists)
        XCTAssertTrue(send.waitForNonExistence(timeout: 10))
    }
    
    /// What failed stands above the button, which scrolls at this size.
    func testAFailedReportShowsWhatFailedAndTheButtonWithTheLargestText() {
        let app = launch("requests_report", ["WITLY_INVITATION": "report"], textSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let reason = app.descendants(matching: .any).matching(identifier: "witly-requests-reason").firstMatch
        XCTAssertTrue(reason.waitForExistence(timeout: 20))
        reason.tap()
        app.typeText("Spam")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        
        let send = app.buttons["witly-requests-report_and_decline"].firstMatch
        func isAboveKeyboard() -> Bool {
            send.exists && send.isHittable && send.frame.maxY <= keyboard.frame.minY + 0.5
        }
        for _ in 0..<8 where !isAboveKeyboard() {
            // On the page, as a swipe over the whole screen starts on the keyboard of a small iPhone. The bar with the suggested words is
            // above the keyboard's frame, about 50 points high, and nothing scrolls from there.
            let start = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: app.frame.midX, dy: keyboard.frame.minY - 100))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -150)))
        }
        XCTAssertTrue(isAboveKeyboard())
        send.tap()
        let failure = app.staticTexts["witly-requests-failure"].firstMatch
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "The tap closes it")
        attach(app, "invitation-report-failed-largest")
        XCTAssertGreaterThanOrEqual(failure.frame.minY, app.navigationBars.firstMatch.frame.maxY - 0.5)
        XCTAssertLessThanOrEqual(send.frame.maxY, app.frame.maxY + 0.5)
        XCTAssertTrue(send.isHittable)
        XCTAssertTrue(send.isEnabled, "What was typed stays")
    }
    
    func testAnInvitationFoundInTheSearchIsDeclinedAndBlocked() throws {
        let app = try openFoundInvitation()
        let button = app.buttons["witly-requests-decline_and_block"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        attach(app, "found-invitation")
        standing(button).tap()
        XCTAssertTrue(app.staticTexts["Declined and blocked in Witly"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(undo(in: app).label, "Undo block")
        XCTAssertTrue(undo(in: app).isHittable)
        XCTAssertTrue(invitation("Park run", in: app).waitForNonExistence(timeout: 5))
        attach(app, "found-invitation-blocked")
    }
    
    /// The sooner one comes when the row can still be there, and would ask about the same invitation again.
    func testASecondQuickTapOnAnAnswerInTheSearchOpensNoChat() throws {
        for gap in [0.45, 0.6] {
            var place = CGRect.zero
            let app = try openFoundInvitation(typing: "P") { app in
                let (found, chat) = (standing(invitation("Park run", in: app)), standing(person("Priya", in: app)))
                // Whichever is the first now, the chat is there once the invitation has gone.
                place = found.frame.minY < chat.frame.minY ? found.frame : chat.frame
            }
            let button = app.buttons["witly-requests-decline"].firstMatch
            let decline = standing(button).frame
            try WitlyFingers.play([.tap(.init(x: decline.midX, y: decline.midY), at: 0), .tap(.init(x: place.midX, y: place.midY), at: gap)])
            
            Thread.sleep(forTimeInterval: 2)
            attach(app, "found-invitation-declined-twice-\(gap)")
            XCTAssertFalse(button.exists, "A tap \(gap) s after the answer asked again")
            XCTAssertFalse(app.staticTexts["Join Park run?"].exists, "A tap \(gap) s after the answer asked again")
            let field = app.textFields["witly-inbox-search"].firstMatch
            XCTAssertTrue(field.exists, "A tap \(gap) s after the answer opened a chat")
            XCTAssertFalse(invitation("Park run", in: app).exists, "It is declined")
            // Or that tap had nothing to open.
            tap(at: place, in: app)
            XCTAssertTrue(field.waitForNonExistence(timeout: 10), "Later the same tap opens the chat")
        }
    }
    
    func testWithoutTheSwitchAFoundInvitationOpensElementsPage() throws {
        let app = try openFoundInvitation(["WITLY_BLOCK": "0"])
        XCTAssertTrue(app.buttons["Decline and block"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Accept"].firstMatch.exists)
        XCTAssertFalse(app.buttons["witly-requests-accept"].exists)
        attach(app, "found-invitation-element")
    }
    
    /// No row is dropped: the sheet scrolls.
    func testEveryAnswerToAnInvitationCanBeReachedWithTheLargestText() {
        for screen in ["requests_join", "requests_chat"] {
            let app = launch(screen, textSize: "UICTContentSizeCategoryAccessibilityXXXL")
            XCTAssertTrue(app.buttons["witly-requests-accept"].firstMatch.waitForExistence(timeout: 20))
            attach(app, "\(screen)-largest")
            for id in ["accept", "decline", "decline_and_block", "report"] {
                let button = scroll(to: app.buttons["witly-requests-\(id)"].firstMatch, in: app)
                XCTAssertTrue(button.isHittable, "\(screen): \(id)")
            }
            XCTAssertTrue(scroll(to: app.buttons["Cancel"].firstMatch, in: app).isHittable, screen)
        }
    }
    
    // MARK: - Helpers
    
    private func blockRow(in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(app.buttons["witly-chat_info-mute"].firstMatch.waitForExistence(timeout: 20))
        // The page can still be coming in, and then a pull moves nothing.
        waitUntilStill(app)
        let row = scroll(to: app.buttons["witly-chat_info-block"].firstMatch, in: app)
        // All of it, above the line at the bottom of the screen. A tap on a row that only looks in misses it. With the largest text it can
        // be higher than the page.
        let top = app.navigationBars.firstMatch.frame.maxY
        for _ in 0..<8 where row.frame.maxY > app.frame.maxY - 40 && row.frame.minY > top {
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.6))
            let way = min(150, row.frame.maxY - app.frame.maxY + 60)
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 0, dy: -way)), withVelocity: .slow, thenHoldForDuration: 0.1)
            waitUntilStill(app)
        }
        XCTAssertTrue(row.isHittable)
        return row
    }
    
    /// Once it has stopped moving, and the page takes taps. The answers in a sheet do 0.7 seconds after it stands.
    private func standing(_ element: XCUIElement) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        return element
    }
    
    /// Opens "Park run" and goes on tapping where its sheet has an answer, for almost three seconds. It goes by when each finger really went down,
    /// so a try in which a busy Mac played them too late proves nothing, and there is another one.
    private func checkTaps(every gap: Double, at answer: CGPoint) throws {
        let times = Array(stride(from: gap, to: 2.9, by: gap))
        for _ in 0..<4 {
            let app = launch("requests_invitations", ["WITLY_DOWNS": "1"])
            let row = standing(invitation("Park run", in: app)).frame
            let count = downs(in: app).count
            try WitlyFingers.play([.tap(.init(x: row.midX, y: row.midY), at: 0)] + times.map { .tap(answer, at: $0) })
            Thread.sleep(forTimeInterval: 2)
            attach(app, "invitation-tapped-every-\(gap)")
            let decline = app.buttons["witly-requests-decline"].firstMatch
            let isOpen = decline.exists && app.staticTexts["Join Park run?"].exists
            if isOpen {
                // Or the others had nothing to press.
                app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: answer.x, dy: answer.y)).tap()
                XCTAssertTrue(decline.waitForNonExistence(timeout: 5), "A calm tap answers")
                XCTAssertTrue(invitation("Park run", in: app).waitForNonExistence(timeout: 5), "A calm tap declines")
            } else if app.buttons["Cancel"].firstMatch.exists {
                // The next invitation, which would hide the record.
                standing(app.buttons["Cancel"].firstMatch).tap()
            }
            
            // Without the calm one.
            let heard = downs(in: app, after: count, until: 4000)
            guard !heard.isEmpty else {
                XCTFail("The app has to say when each finger went down")
                return
            }
            let played = "every \(gap) s, heard after \(heard) ms"
            // After 0.7 seconds without a tap the next one rightly answers. Only once it can be longer, around the tap that is lost while the sheet
            // comes up, and then the next one has to come less than 0.7 seconds after that.
            let long = zip(heard, heard.dropFirst()).map { $1 - $0 }.filter { $0 >= 700 }
            let late = long.count > 1 || long.contains { Double($0) >= gap * 1000 + 700 }
            // While the sheet is open one of them can be lost, but no more.
            if late || (isOpen ? heard.count < times.count : (heard.last ?? 0) >= 3000) {
                keep("This try proves nothing: \(played)")
            } else {
                XCTAssertTrue(isOpen, "One of these taps answered or closed the sheet: \(played)")
                keep(played)
                return
            }
        }
        XCTFail("No try with taps every \(gap) s proved anything. The notes say when each finger went down")
    }
    
    /// When each finger went down, in milliseconds after the first one. Only while no sheet lies over the page.
    private func downs(in app: XCUIApplication) -> [Int] {
        let record = app.descendants(matching: .any)["late-downs"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        return record.label.split(separator: " ").compactMap { Int($0) }
    }
    
    /// Those that came after the first so many, in milliseconds after the first of them.
    private func downs(in app: XCUIApplication, after count: Int, until end: Int) -> [Int] {
        let new = downs(in: app).dropFirst(count)
        return new.map { $0 - (new.first ?? 0) }.filter { $0 < end }
    }
    
    /// What can't be right or wrong, as text in the result.
    private func keep(_ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = "block-note"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    private func tap(at place: CGRect, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: place.midX, dy: place.midY)).tap()
    }
    
    private func checkSecondTap(at place: CGRect, after gap: Double, on answer: String, in app: XCUIApplication) throws {
        let button = app.buttons["witly-requests-\(answer)"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        XCTAssertTrue(scroll(to: button, in: app).isHittable)
        // Until the sheet stands and takes taps.
        Thread.sleep(forTimeInterval: 1.5)
        let first = CGPoint(x: button.frame.midX, y: button.frame.midY)
        let second = CGPoint(x: place.midX, y: place.midY)
        try WitlyFingers.play([.tap(first, at: 0), .tap(second, at: gap)])
        
        Thread.sleep(forTimeInterval: 2)
        attach(app, "invitation-\(answer)-twice-\(gap)")
        XCTAssertFalse(app.buttons["Cancel"].firstMatch.exists, "A tap \(gap) s after \(answer) opened another request")
        XCTAssertFalse(invitation("Park run", in: app).exists, "It is answered")
        // Or that tap had nothing to open.
        tap(at: place, in: app)
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 5), "Later the same tap opens the row that is there")
    }
    
    /// After an answer the page takes no tap for a moment, and neither does the notice above it (`WitlyRestTime.question`).
    private func waitUntilRequestsTakeTaps() {
        Thread.sleep(forTimeInterval: 0.9)
    }
    
    private func undo(in app: XCUIApplication) -> XCUIElement {
        app.buttons["witly-undo"].firstMatch
    }
    
    /// For a tap on a row after a notice with Undo has gone. The place where the notice stood keeps every tap for one more second, so that
    /// the second of two quick taps on Undo presses nothing (`WitlyRestTime.undo`), and the notice can have covered the row.
    private func waitUntilRowsBelowNoticeTakeTaps(in app: XCUIApplication) {
        XCTAssertTrue(undo(in: app).waitForNonExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
    }
    
    private func person(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(.init(format: "label BEGINSWITH %@", name)).firstMatch
    }
    
    private func invitation(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(.init(format: "label BEGINSWITH %@", name)).firstMatch
    }
    
    /// Finds "Park run" with Find a chat and taps it.
    private func openFoundInvitation(_ settings: [String: String] = [:], typing words: String = "Park run",
                                     beforeTap: (XCUIApplication) -> Void = { _ in }) throws -> XCUIApplication {
        guard #available(iOS 26, *) else { throw XCTSkip("The bar has no search before iOS 26") }
        let app = launch("app_requests", ["WITLY_INBOX": "1", "WITLY_BAR": "1", "WITLY_ASK": "1"].merging(settings) { $1 })
        let search = app.buttons["witly-tabs-search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        let field = app.textFields["witly-inbox-search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the simulator needs its own keyboard, without a hardware one")
        field.typeText(words)
        let found = invitation("Park run", in: app)
        XCTAssertTrue(found.waitForExistence(timeout: 10))
        beforeTap(app)
        found.tap()
        return app
    }
    
    private func answer(in app: XCUIApplication, _ question: String, with button: String) {
        let card = openedQuestion(in: app)
        // XCUITest lists our card as an alert too.
        XCTAssertFalse(app.alerts.matching(NSPredicate(format: "identifier != %@", "witly-question")).firstMatch.exists, "It is a card of ours")
        XCTAssertTrue(card.staticTexts[question].exists, card.debugDescription)
        card.buttons[button].firstMatch.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
    }
    
    /// In the order of the page.
    private static let blockedPeople = ["Nadia", "Omar", "Robin Vale", "Theo", "Vera"]
    /// The rows have to reach the middle of the screen. On a tall iPhone they only do with the second one.
    private static let textSizes = ["UICTContentSizeCategoryXXXL", "UICTContentSizeCategoryAccessibilityM"]
    
    /// A little more than a question takes no tap, once it opens and once it was answered (`WitlyRestTime.question`).
    private static let rest: TimeInterval = 0.8
    /// The same for a question of `blockedInAppsSlow`.
    private static let slowRest: TimeInterval = 9
    
    /// Opens the question about somebody in Blocked people and closes it again.
    /// - Returns: where its button lies over one of the rows. Nil if it does over none of them.
    private func pointOnRow(below button: String, asking name: String, rows: [String], in app: XCUIApplication) -> CGPoint? {
        let asked = person(name, in: app)
        guard asked.exists, asked.isHittable else { return nil }
        let frames = rows.map { person($0, in: app) }.filter(\.exists).map(\.frame)
        asked.tap()
        let card = openedQuestion(in: app)
        // With the largest text it can be outside of the card, until that is scrolled. In the fade at the foot of the card it takes a tap too, as
        // neither "Unblock" nor "Cancel" is red: a red one waits for its words, and a tap there would prove nothing about the rest.
        let place = card.buttons[button].firstMatch.frame.intersection(card.frame)
        scroll(to: card.buttons["Cancel"].firstMatch, in: app).tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
        // Until the page takes taps again.
        Thread.sleep(forTimeInterval: Self.rest)
        return frames.map { $0.intersection(place) }.first { !$0.isNull && $0.height > 10 }.map { .init(x: $0.midX, y: $0.midY) }
    }
    
    private static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"
    /// In seconds. Both counted when the card only rested for 0.4 seconds.
    private static let slowGaps = [0.65, 0.5]
    
    /// On the part of the row that can be seen, near its edge: our card is never as wide.
    private func besideCard(on row: XCUIElement, in app: XCUIApplication) -> CGPoint {
        let top = app.navigationBars.firstMatch.frame.maxY
        let seen = row.frame.intersection(.init(x: 0, y: top, width: app.frame.width, height: app.frame.maxY - 40 - top))
        XCTAssertGreaterThan(seen.height, 20, "\(row.frame)")
        return .init(x: seen.minX + 12, y: seen.midY)
    }
    
    /// About 0.4 seconds apart. `doubleTap()` proves nothing: its second tap never reaches what the first one brought.
    private func tapTwice(at point: CGPoint, in app: XCUIApplication) {
        let place = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: point.x, dy: point.y))
        place.tap()
        place.tap()
    }
    
    /// On `blockedInAppsSlow`, and that it can be answered once it has rested.
    private func checkQuestionStays(in app: XCUIApplication, name: String) {
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5), "The second tap answered it")
        attach(app, name)
        XCTAssertTrue(question.exists, "The second tap answered it")
        Thread.sleep(forTimeInterval: Self.slowRest)
        question.buttons["Cancel"].firstMatch.tap()
        // The page takes no tap before that.
        Thread.sleep(forTimeInterval: Self.slowRest)
        XCTAssertFalse(question.exists)
    }
    
    /// Once it takes an answer, which it doesn't at first.
    private func openedQuestion(in app: XCUIApplication) -> XCUIElement {
        let question = question(in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: Self.rest)
        return question
    }
    
    /// Our card, not an alert.
    private func question(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["witly-question"].firstMatch
    }
    
    /// The bridge has up to ten seconds.
    private func wait(for element: XCUIElement, toSay text: String) {
        let says = XCTNSPredicateExpectation(predicate: .init(format: "exists == true AND label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [says], timeout: 25), .completed, "\(text): \(element.debugDescription)")
    }
    
    private func scroll(to element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<8 {
            if element.waitForExistence(timeout: 2), element.isHittable { break }
            app.swipeUp()
        }
        return element
    }
    
    private func launch(_ screen: String, _ settings: [String: String] = [:], textSize: String = "UICTContentSizeCategoryL") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_REDESIGN": "1", "WITLY_BLOCK": "1"].merging(settings) { $1 }
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize]
        app.launch()
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 20)
        waitUntilStill(app)
        return app
    }
    
    /// Once nothing moves any more, unless what it shows is gone by then.
    private func attach(_ app: XCUIApplication, _ name: String, waits: Bool = true) {
        if waits {
            Thread.sleep(forTimeInterval: 1)
        }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "block-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

@MainActor
extension XCTestCase {
    /// Until everything is where it was half a second before. On a busy Mac a page is still coming in when its buttons are there already, and a
    /// tap then misses them. Goes on after ten seconds, as something may never stand still.
    func waitUntilStill(_ app: XCUIApplication) {
        func frames(of element: XCUIElementSnapshot) -> [CGRect] {
            [element.frame] + element.children.flatMap(frames)
        }
        
        let end = Date.now.addingTimeInterval(10)
        var before: [CGRect]?
        while Date.now < end {
            let now = (try? app.snapshot()).map(frames)
            if let now, now == before { return }
            before = now
            Thread.sleep(forTimeInterval: 0.5)
        }
    }
}
