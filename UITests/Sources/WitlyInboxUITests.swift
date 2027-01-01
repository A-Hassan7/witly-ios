//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The new inbox: "Show all chats" with the largest text, where it starts below the end of the screen, a search without
/// a match, "No signal", what waits beside the title, drafts, no favourites, the end of the list on its side, and swiping and holding
/// a chat.
@MainActor
final class WitlyInboxUITests: XCTestCase {
    /// 44 points, less half a one: a frame can be 43.99999999999997 high.
    private static let tapSize: CGFloat = 43.5
    
    func testShowAllChatsCanBeReachedAboveTheBar() {
        for screen in ["inbox_only_requests", "inbox_only_requests_muted"] {
            checkShowAll(in: launch(screen, hasBar: true), hasBar: true, name: "\(screen)-Bar")
        }
    }
    
    func testShowAllChatsCanBeReachedWithoutTheBar() {
        for screen in ["inbox_only_requests", "inbox_only_requests_muted"] {
            checkShowAll(in: launch(screen, hasBar: false), hasBar: false, name: screen)
        }
    }
    
    /// The same button in the whole app, where no chat is both a group and a favourite.
    func testShowAllChatsCanBeReachedInTheWholeApp() {
        let app = launch("app", hasBar: true)
        // Favourites or Favorites.
        for filter in ["Groups", "Favo"] {
            let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", filter)).firstMatch
            XCTAssertTrue(chip.waitForExistence(timeout: 20))
            chip.tap()
        }
        checkShowAll(in: app, hasBar: true, name: "app-Bar")
    }
    
    /// Without the bar the field is at the top of Chats on every iOS.
    func testAskWitlyInsteadBringsTheWords() {
        executionTimeAllowance = 300
        let app = launch("app", hasBar: false, hasLargeText: false)
        let field = app.textFields["witly-inbox-search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("karoke")
        XCTAssertTrue(app.staticTexts["No “karoke”"].waitForExistence(timeout: 10))
        attach(app, "Search-Nothing")
        
        app.buttons["witly-inbox-ask_instead"].firstMatch.tap()
        let isTyped = NSPredicate(format: "value == %@ AND identifier != %@", "karoke", "witly-inbox-search")
        let question = app.textViews.matching(isTyped).firstMatch
        let isThere = question.waitForExistence(timeout: 10) || app.textFields.matching(isTyped).firstMatch.exists
        attach(app, "Search-Ask")
        XCTAssertTrue(isThere)
        XCTAssertFalse(app.staticTexts["Draft replaced"].exists)
        
        // Once more, with the first words still in Ask Witly's field.
        app.buttons["Close"].firstMatch.tap()
        typeOn("x", in: field, of: app)
        XCTAssertTrue(app.staticTexts["No “karokex”"].waitForExistence(timeout: 10))
        app.buttons["witly-inbox-ask_instead"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Draft replaced"].waitForExistence(timeout: 10))
        // First of all, as the notice goes after five seconds.
        app.buttons["witly-undo"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Draft replaced"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.textViews.matching(isTyped).firstMatch.exists || app.textFields.matching(isTyped).firstMatch.exists)
        
        // And with something that the user typed there. The tap may select what stands there, so this
        // only makes sure that there is another draft.
        let isField = NSPredicate(format: "(elementType == %d OR elementType == %d) AND identifier != %@",
                                  XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue, "witly-inbox-search")
        let askField = app.descendants(matching: .any).matching(isField).firstMatch
        askField.tap()
        askField.typeText("!")
        let draft = askField.value as? String
        XCTAssertNotEqual(draft, "karoke")
        app.buttons["Close"].firstMatch.tap()
        typeOn("y", in: field, of: app)
        XCTAssertTrue(app.staticTexts["No “karokexy”"].waitForExistence(timeout: 10))
        app.buttons["witly-inbox-ask_instead"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Draft replaced"].waitForExistence(timeout: 10))
        app.buttons["witly-undo"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Draft replaced"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(askField.value as? String, draft)
        
        // Only for the picture, which takes long on a busy Mac.
        app.buttons["Close"].firstMatch.tap()
        typeOn("z", in: field, of: app)
        XCTAssertTrue(app.staticTexts["No “karokexyz”"].waitForExistence(timeout: 10))
        app.buttons["witly-inbox-ask_instead"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Draft replaced"].waitForExistence(timeout: 10))
        attach(app, "Search-DraftReplaced")
    }
    
    /// On this screen the app never learns that all chats are there.
    func testASearchEndsWhileChatsAreStillComing() {
        let app = launch("inbox_unread_loading", hasBar: false, hasLargeText: false)
        let field = app.textFields["witly-inbox-search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("karoke")
        XCTAssertTrue(app.staticTexts["No “karoke”"].waitForExistence(timeout: 10))
        attach(app, "Search-Nothing-Yet")
    }
    
    /// It stands at the top, where the chats go behind it.
    func testNoSignalStaysInViewWhileScrolling() {
        for hasLargeText in [false, true] {
            let app = launch("inbox_offline_many_chats", hasBar: true, hasLargeText: hasLargeText)
            let label = app.descendants(matching: .any)["witly-inbox-no_signal"].firstMatch
            XCTAssertTrue(label.waitForExistence(timeout: 20))
            let frame = label.frame
            for _ in 0..<3 {
                app.swipeUp()
            }
            Thread.sleep(forTimeInterval: 1)
            attach(app, "NoSignal-Scrolled\(hasLargeText ? "-Large" : "")")
            XCTAssertTrue(label.isHittable)
            XCTAssertEqual(label.frame.minY, frame.minY, accuracy: 1)
        }
    }
    
    /// On its side the largest phones may hide the list, and "No signal" with it. "Offline" has to show then. Run it on an
    /// iPhone Pro Max too.
    func testWithoutASignalTheAppAlwaysSaysSo() {
        let app = launch("app_offline", hasBar: true, hasLargeText: false)
        defer { XCUIDevice.shared.orientation = .portrait }
        let priya = row("Priya", in: app)
        checkSaysOffline(app, "Offline-Chats")
        priya.tap()
        checkSaysOffline(app, "Offline-Chat")
        for (orientation, name) in [(UIDeviceOrientation.landscapeLeft, "Side"), (.portrait, "Upright"), (.landscapeLeft, "Side-Again"), (.portrait, "Upright-Again")] {
            XCUIDevice.shared.orientation = orientation
            checkSaysOffline(app, "Offline-\(name)")
        }
    }
    
    /// VoiceOver skips the mascot, so its colour has to tell it from Element's logo, which has no red.
    func testTheEmptySideOfAWideIPhoneShowsTheMascot() throws {
        continueAfterFailure = false
        defer { XCUIDevice.shared.orientation = .portrait }
        for isDark in [false, true] {
            XCUIDevice.shared.orientation = .landscapeLeft
            let app = XCUIApplication()
            app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "app",
                                     "WITLY_REDESIGN": "1", "WITLY_DARK": isDark ? "1" : "0"]
            app.launch()
            let priya = row("Priya", in: app)
            Thread.sleep(forTimeInterval: 2)
            try XCTSkipUnless(app.frame.width > 900, "Only an iPhone Pro Max on its side has room for a chat beside the list")
            
            // The one of the app is broken on a phone on its side with iOS 27.0.
            let screenshot = XCUIScreen.main.screenshot()
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = "Empty-Side-\(isDark ? "Dark" : "Light")"
            attachment.lifetime = .keepAlways
            add(attachment)
            
            // The mascot has about 5100 points of coral, the logo 8600 of other colours.
            let points = try colouredPoints(of: screenshot, screen: app.frame.size, rightOf: priya.frame.maxX + 2)
            XCTAssertGreaterThan(points.coral, 3000, "The mascot isn't there")
            XCTAssertLessThan(points.other, 300, "Something else is there, such as Element's logo")
        }
    }
    
    // MARK: - Requests
    
    /// It opens a page, so a tap doesn't choose it.
    func testRequestsIsTheLastPillAndNoFilter() {
        for hasLargeText in [false, true] {
            let app = launch("inbox_requests_pill", hasBar: false, hasLargeText: hasLargeText)
            let pill = app.buttons["witly-inbox-requests"].firstMatch
            XCTAssertTrue(pill.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Requests-Pill\(hasLargeText ? "-Large" : "")")
            XCTAssertEqual(pill.label, "Requests")
            XCTAssertLessThanOrEqual(pill.frame.maxX, app.frame.maxX)
            XCTAssertGreaterThanOrEqual(pill.frame.height, Self.tapSize)
            pill.tap()
            XCTAssertFalse(pill.isSelected)
            // Nothing waits.
            XCTAssertFalse(app.buttons["witly-inbox-requests_waiting"].exists)
        }
    }
    
    func testBothWaysOpenThePage() {
        let app = launch("app_requests", hasBar: true, hasLargeText: false)
        let page = app.navigationBars.staticTexts["Requests"].firstMatch
        for identifier in ["witly-inbox-requests_waiting", "witly-inbox-requests"] {
            let button = app.buttons[identifier].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            // On a small iPhone the pill is outside of the screen, at the end of the row. Xcode 27.3 fails there when it is asked whether it can be
            // tapped, instead of saying no.
            for _ in 0..<3 where !app.frame.contains(button.frame) {
                let row = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: 0, dy: button.frame.midY))
                row.withOffset(.init(dx: app.frame.width * 0.8, dy: 0))
                    .press(forDuration: 0.05, thenDragTo: row.withOffset(.init(dx: app.frame.width * 0.1, dy: 0)))
                Thread.sleep(forTimeInterval: 1)
            }
            XCTAssertTrue(app.frame.contains(button.frame), "\(identifier) can't be reached")
            XCTAssertTrue(button.isHittable, "\(identifier) can't be tapped")
            button.tap()
            XCTAssertTrue(page.waitForExistence(timeout: 5), identifier)
            attach(app, "Requests-Page")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(page.waitForNonExistence(timeout: 5))
        }
    }
    
    /// There is no row of filters, so it is the only way to them.
    func testWhatWaitsShowsOnAPageWithoutChatsToo() {
        let app = launch("inbox_empty_requests", hasBar: false, hasLargeText: false)
        let waiting = app.buttons["witly-inbox-requests_waiting"].firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["WhatsApp stopped"].firstMatch.waitForExistence(timeout: 10))
        attach(app, "Requests-Without-Chats")
        XCTAssertTrue(waiting.isHittable)
        XCTAssertFalse(app.buttons["witly-inbox-requests"].exists)
    }
    
    /// The row of filters and the button beside the title stay.
    func testAListWithNothingButRequestsLeadsToThem() {
        for (screen, words) in [("inbox_requests_alone_one", "1 request to answer"), ("inbox_requests_alone", "2 requests to answer")] {
            for hasLargeText in [false, true] {
                let app = launch(screen, hasBar: false, hasLargeText: hasLargeText)
                XCTAssertTrue(app.staticTexts["No chats yet"].firstMatch.waitForExistence(timeout: 20))
                XCTAssertTrue(app.staticTexts[words].firstMatch.exists)
                XCTAssertTrue(app.buttons["witly-inbox-requests_waiting"].firstMatch.exists)
                XCTAssertTrue(app.buttons["witly-inbox-requests"].firstMatch.exists)
                attach(app, "\(screen)\(hasLargeText ? "-Large" : "")")
                let button = app.buttons["witly-inbox-requests_only"].firstMatch
                XCTAssertEqual(button.label, "Requests")
                for _ in 0..<3 where !button.isHittable {
                    app.swipeUp()
                }
                XCTAssertTrue(button.isHittable)
            }
        }
        
        // With a filter it is the filter's page again.
        let app = launch("inbox_requests_alone", hasBar: false, hasLargeText: false)
        let unread = app.buttons["Unread"].firstMatch
        XCTAssertTrue(unread.waitForExistence(timeout: 20))
        unread.tap()
        XCTAssertTrue(app.staticTexts["No unread chats"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["witly-inbox-requests_only"].exists)
    }
    
    func testWhatWaitsStandsBesideTheTitleAndMovesNothing() {
        let app = launch("inbox_requests_come", hasBar: false, hasLargeText: false, later: 12)
        let (title, filter, waiting) = (app.staticTexts["Chats"].firstMatch, app.buttons["Unread"].firstMatch, app.buttons["witly-inbox-requests_waiting"].firstMatch)
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        XCTAssertFalse(waiting.exists, "They came too early for this test. Give them more time.")
        let before = (title.frame, filter.frame)
        
        XCTAssertTrue(waiting.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Requests-Beside")
        XCTAssertEqual(waiting.label, "2 requests, from Ines and Theo")
        checkSame(title.frame, before.0, "The title")
        checkSame(filter.frame, before.1, "The filter")
        // Two elements for VoiceOver, neither over the other.
        XCTAssertFalse(title.frame.intersects(waiting.frame), "\(title.frame) and \(waiting.frame)")
        XCTAssertTrue(waiting.isHittable)
        XCTAssertEqual(waiting.frame.minX, title.frame.maxX + 10, accuracy: 1)
        XCTAssertEqual(waiting.frame.midY, title.frame.midY, accuracy: 1)
        XCTAssertGreaterThanOrEqual(waiting.frame.height, Self.tapSize)
    }
    
    /// At the top of the list.
    func testWithLargeTextTheListMovesDownForTheLineAndUpAgain() {
        for (screen, comes) in [("inbox_requests_come", true), ("inbox_requests_go", false)] {
            let app = launch(screen, hasBar: false, later: 15)
            let (filter, waiting) = (app.buttons["Unread"].firstMatch, app.buttons["witly-inbox-requests_waiting"].firstMatch)
            XCTAssertTrue(filter.waitForExistence(timeout: 12))
            if !comes {
                XCTAssertTrue(waiting.waitForExistence(timeout: 5))
            }
            XCTAssertEqual(waiting.exists, !comes, "Too late for this test. Give it more time.")
            Thread.sleep(forTimeInterval: 1)
            let before = filter.frame.minY
            
            XCTAssertTrue(comes ? waiting.waitForExistence(timeout: 25) : waiting.waitForNonExistence(timeout: 25))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "\(screen)-Top-Large")
            let moved = filter.frame.minY - before
            XCTAssertGreaterThanOrEqual(comes ? moved : -moved, Self.tapSize)
        }
    }
    
    /// Scrolled down, the chats stay under the finger that is about to tap one: all that are in view, the whole time.
    func testWithLargeTextTheChatsInViewStayWhenTheLineComesAndGoes() throws {
        for (screen, comes) in [("inbox_requests_come", true), ("inbox_requests_go", false)] {
            let later: TimeInterval = 25
            let start = Date.now
            let app = launch(screen, hasBar: false, later: later)
            let launched = Date.now
            let filter = app.buttons["Unread"].firstMatch
            XCTAssertTrue(filter.waitForExistence(timeout: 12))
            let top = filter.frame.minY
            app.swipeUp()
            app.swipeUp()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertLessThan(filter.frame.minY, top - 20, "The list has to be scrolled down")
            let before = try chatsInView(of: app)
            XCTAssertGreaterThanOrEqual(before.count, 2)
            attach(app, "\(screen)-Scrolled-Before")
            XCTAssertLessThan(Date.now.timeIntervalSince(start), later, "Too late for this test. Give it more time.")
            
            // A jump that is taken back would be wrong too.
            while Date.now.timeIntervalSince(launched) < later + 3 {
                try checkStayed(before, in: app)
                Thread.sleep(forTimeInterval: 0.2)
            }
            try checkStayed(before, in: app)
            attach(app, "\(screen)-Scrolled-After")
            // In the slim bar only the sign shows it.
            XCTAssertEqual(app.buttons["witly-inbox-requests_sign"].firstMatch.exists, comes)
            XCTAssertFalse(app.buttons["witly-inbox-requests_waiting"].firstMatch.exists)
            
            for _ in 0..<4 {
                app.swipeDown()
            }
            Thread.sleep(forTimeInterval: 1)
            attach(app, "\(screen)-Scrolled-Back")
            XCTAssertEqual(app.buttons["witly-inbox-requests_waiting"].firstMatch.exists, comes)
        }
    }
    
    /// The list is behind the chat then. Coming back, the user finds the chats where they were.
    func testWithLargeTextTheChatsStayWhenTheLineComesBehindAnOpenChat() throws {
        let later: TimeInterval = 30
        let start = Date.now
        let app = launch("app_requests_come", hasBar: true, later: later)
        let launched = Date.now
        let filter = app.buttons["Unread"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 12))
        let top = filter.frame.minY
        app.swipeUp()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertLessThan(filter.frame.minY, top - 20, "The list has to be scrolled down")
        let before = try chatsInView(of: app)
        // One is opened, and at least one more has to be there to compare.
        XCTAssertGreaterThanOrEqual(before.count, 2)
        attach(app, "Requests-Behind-A-Chat-Before")
        let chat = try XCTUnwrap(before.min { abs($0.value.midY - app.frame.midY) < abs($1.value.midY - app.frame.midY) })
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: chat.value.midX, dy: chat.value.midY)).tap()
        XCTAssertTrue(filter.waitForNonExistence(timeout: 5))
        XCTAssertLessThan(Date.now.timeIntervalSince(start), later, "Too late for this test. Give it more time.")
        
        Thread.sleep(forTimeInterval: max(0, later + 2 - Date.now.timeIntervalSince(launched)))
        attach(app, "Requests-Behind-A-Chat-Open")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Requests-Behind-A-Chat-Back")
        // The one that was opened may have been read.
        try checkStayed(before.filter { $0.key != chat.key }, in: app)
        
        for _ in 0..<3 {
            app.swipeDown()
        }
        XCTAssertTrue(app.buttons["witly-inbox-requests_waiting"].firstMatch.waitForExistence(timeout: 5))
        attach(app, "Requests-Behind-A-Chat-Top")
    }
    
    /// The bar is gone while the chat is open, so the list can't be scrolled as far then.
    func testAtTheEndOfTheListTheChatsStayAfterAChat() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "On an iPad the bar and the list stay while a chat is open")
        XCTAssertTrue(try checkTheEndStays(hasLargeText: true, name: "End-Large"), "The list has to scroll")
    }
    
    /// On an iPhone SE, where the bar takes all of its height with it.
    func testAtTheEndOfTheListTheChatsStayWithNormalText() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "On an iPad the bar and the list stay while a chat is open")
        try XCTSkipUnless(checkTheEndStays(hasLargeText: false, name: "End"), "All chats fit on this screen. Run it on an iPhone SE.")
    }
    
    /// The floating bar lies over the list. Run it on an iPhone Pro Max too, which has the list in a column on its side.
    func testOnItsSideTheLastChatScrollsClearOfTheBar() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "On an iPad the bar is at the top")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch("app", hasBar: true, hasLargeText: false)
        let first = row("Priya", in: app)
        let isTurned = expectation(for: NSPredicate { _, _ in app.frame.width > app.frame.height }, evaluatedWith: nil)
        wait(for: [isTurned], timeout: 10)
        Thread.sleep(forTimeInterval: 2)
        // The first chat goes away with the list.
        let (start, middle) = (first.frame.minY, first.frame.midX)
        
        // To the end of the list, with the finger on a chat.
        for _ in 0..<5 {
            app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: middle, dy: app.frame.height * 0.7))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: middle, dy: app.frame.height * 0.3)))
        }
        // It has to stay there once the finger is gone.
        Thread.sleep(forTimeInterval: 2)
        // Of the whole screen, as a picture of the app is cut while the phone is on its side.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Side-End"
        attachment.lifetime = .keepAlways
        add(attachment)
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.exists)
        XCTAssertFalse(first.exists && abs(first.frame.minY - start) < 1, "The list has to scroll")
        // The list only has the chats in view, so this one wasn't there before.
        let last = row("Leila", in: app, isFirstWord: true)
        XCTAssertLessThanOrEqual(last.frame.maxY, bar.frame.minY + 0.5, "The last chat is at \(last.frame), the bar at \(bar.frame)")
    }
    
    // MARK: - Drafts and favourites
    
    /// Element's mocks keep no draft, so the made-up app does. The chat has a new message, whose count stays.
    func testADraftTakesThePlaceOfTheLastMessageUntilItIsEmptied() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "On an iPad the open chat stands beside the list, and its draft in its field")
        let app = launch("app", hasBar: true, hasLargeText: false)
        let kofi = row("Kofi", in: app, isFirstWord: true)
        let (label, frame) = (kofi.label, kofi.frame)
        XCTAssertTrue(label.contains("always"))
        
        let draft = "Nine works for me"
        kofi.tap()
        let field = app.textViews[A11yIdentifiers.roomScreen.messageComposer].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(draft)
        app.navigationBars.buttons.firstMatch.tap()
        wait(for: kofi, toSay: "Draft: \(draft)")
        attach(app, "Draft")
        XCTAssertEqual(kofi.label, label.replacingOccurrences(of: "always", with: "Draft: \(draft)"), "Only the last message has changed")
        XCTAssertEqual(kofi.frame.minY, frame.minY, accuracy: 1, "The chat doesn't move up")
        
        kofi.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Behind the last word.
        field.coordinate(withNormalizedOffset: .init(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: draft.count))
        app.navigationBars.buttons.firstMatch.tap()
        wait(for: kofi, toSay: "always")
        XCTAssertEqual(kofi.label, label)
    }
    
    /// Pictures: with new messages, muted and read, also with the largest text.
    func testPicturesOfDrafts() {
        for (isDark, hasLargeText) in [(false, false), (true, false), (false, true)] {
            let app = launch("inbox_drafts", hasBar: true, hasLargeText: hasLargeText, settings: ["WITLY_LOOK": "1", "WITLY_DARK": isDark ? "1" : "0"])
            wait(for: row("Priya", in: app), toSay: "Draft: i’ll tell him if you")
            attach(app, "Drafts\(isDark ? "-Dark" : "")\(hasLargeText ? "-Large" : "")")
        }
    }
    
    func testWithoutFavouritesItSaysHowToGetOne() {
        let app = launch("inbox_favourites", hasBar: true, hasLargeText: false)
        let title = app.staticTexts["No favourites yet"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Hold a chat, then tap Favourite."].firstMatch.exists)
        let showAll = app.buttons["witly-inbox-show_all"].firstMatch
        XCTAssertEqual(showAll.label, "Show all chats")
        attach(app, "No-Favourites")
        showAll.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        _ = row("Kofi", in: app)
    }
    
    // MARK: - The buttons of an iPad window
    
    /// With a made-up width, as a test can't make the window smaller. That the system reports the real one has to be seen on an iPad.
    func testTheTitlesStartToTheRightOfTheWindowButtons() {
        for (screen, name) in [("inbox", "Chats"), ("board", "You"), ("askTab", "Ask Witly")] {
            var frames: [CGRect] = []
            for width in [0, 90] {
                let app = launch(screen, hasBar: screen == "askTab", hasLargeText: false, settings: ["WITLY_WINDOW_BUTTONS": "\(width)", "WITLY_ASK": "1"])
                let title = app.staticTexts[name].firstMatch
                XCTAssertTrue(title.waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 1)
                attach(app, "WindowButtons-\(name)-\(width)")
                frames.append(title.frame)
            }
            XCTAssertLessThan(frames[0].minX, 30, name)
            XCTAssertEqual(frames[1].minX, 98, accuracy: 1, name)
            XCTAssertEqual(frames[1].midY, frames[0].midY, accuracy: 1, "\(name) stays on its line")
            XCTAssertEqual(frames[1].width, frames[0].width, accuracy: 1, name)
        }
    }
    
    // MARK: - Swipe and hold
    
    func testASwipeToTheLeftOffersMuteWithUndo() {
        let app = launch("inbox", hasBar: false, hasLargeText: false)
        let kofi = row("Kofi", in: app)
        drag(kofi, from: 0.8, to: 0.3)
        let mute = app.buttons["witly-inbox-swipe_mute"].firstMatch
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        attach(app, "Swipe-Left")
        
        // A tap on the chat only closes the buttons, and the finger that swiped didn't tap either.
        kofi.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.5)).tap()
        XCTAssertTrue(mute.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Unread"].firstMatch.isHittable)
        
        drag(kofi, from: 0.8, to: 0.3)
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        let notice = app.staticTexts["Muted in Witly"].firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        // First of all, as the notice goes after five seconds.
        app.buttons["witly-undo"].firstMatch.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 3))
        
        // Only for the picture, which takes long on a busy Mac. Where the notice stood nothing takes a tap for a second.
        Thread.sleep(forTimeInterval: 1.5)
        drag(kofi, from: 0.8, to: 0.3)
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        attach(app, "Swipe-Muted")
    }
    
    func testTheMutedNoticeStandsAboveTheBar() {
        let app = launch("inbox", hasBar: true, hasLargeText: false)
        drag(row("Kofi", in: app), from: 0.8, to: 0.3)
        let mute = app.buttons["witly-inbox-swipe_mute"].firstMatch
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        let undo = app.buttons["witly-undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        attach(app, "Swipe-Muted-Bar")
        // The notice has 4 points around "Undo".
        XCTAssertEqual(app.tabBars.firstMatch.frame.minY - undo.frame.maxY - 4, 12, accuracy: 2)
        XCTAssertTrue(undo.isHittable)
    }
    
    func testAfterAFailedUndoItCanBeTriedAgain() {
        let app = launch("inbox_failing", hasBar: true, hasLargeText: false)
        drag(row("Kofi", in: app), from: 0.8, to: 0.3)
        let mute = app.buttons["witly-inbox-swipe_mute"].firstMatch
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        let undo = app.buttons["witly-undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        let failed = app.staticTexts["That didn’t work. Try again."].firstMatch
        XCTAssertTrue(failed.waitForExistence(timeout: 5))
        attach(app, "Swipe-Failed-Bar")
        XCTAssertTrue(failed.waitForNonExistence(timeout: 5))
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Muted in Witly"].firstMatch.exists)
    }
    
    /// Only the largest phones make a new inbox for that, such as an iPhone Pro Max, so run it there.
    func testTheMutedNoticeStaysWhenThePhoneTurns() {
        let app = launch("app", hasBar: true, hasLargeText: false)
        defer { XCUIDevice.shared.orientation = .portrait }
        let mute = app.buttons["witly-inbox-swipe_mute"].firstMatch
        let notice = app.staticTexts["Muted in Witly"].firstMatch
        drag(row("Kofi", in: app), from: 0.8, to: 0.3)
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        // Short, as the notice goes after five seconds.
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertTrue(notice.exists)
        attach(app, "Swipe-Muted-Turned")
        XCTAssertTrue(notice.waitForNonExistence(timeout: 10))
        
        // Nor does it end the notices that come after it.
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1)
        drag(row("Priya", in: app), from: 0.8, to: 0.3)
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        attach(app, "Swipe-Muted-Turned-Back")
    }
    
    func testASwipeToTheRightOffersFavouriteWhoseStarShowsAtOnce() {
        let app = launch("inbox", hasBar: true, hasLargeText: false)
        let kofi = row("Kofi", in: app)
        drag(kofi, from: 0.3, to: 0.55)
        let favourite = app.buttons["witly-inbox-swipe_favourite"].firstMatch
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["witly-inbox-swipe_read"].firstMatch.isHittable)
        XCTAssertFalse(app.buttons["witly-inbox-swipe_mute"].firstMatch.exists, "that one is on the other side")
        attach(app, "Swipe-Right-Buttons")
        // A tap on the chat only closes the buttons.
        kofi.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: 0.5)).tap()
        XCTAssertTrue(favourite.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Unread"].firstMatch.isHittable)
        
        drag(kofi, from: 0.3, to: 0.55)
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        XCTAssertEqual(favourite.label, "Favourite")
        favourite.tap()
        XCTAssertTrue(favourite.waitForNonExistence(timeout: 5))
        attach(app, "Swipe-Favourite")
        drag(kofi, from: 0.3, to: 0.55)
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        XCTAssertEqual(favourite.label, "Unfavourite", "the chat has its star")
    }
    
    func testASwipeFromAnOpenButtonDoesNotPressIt() {
        let app = launch("inbox", hasBar: true, hasLargeText: false)
        let kofi = row("Kofi", in: app)
        drag(kofi, from: 0.3, to: 0.55)
        let favourite = app.buttons["witly-inbox-swipe_favourite"].firstMatch
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        let start = favourite.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: -80, dy: 0)))
        XCTAssertTrue(favourite.waitForNonExistence(timeout: 5), "the swipe closes the buttons")
        
        drag(kofi, from: 0.3, to: 0.55)
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        attach(app, "Swipe-From-Button")
        XCTAssertEqual(favourite.label, "Favourite", "the chat got no star")
    }
    
    func testAStarThatFailsGoesAgain() {
        let app = launch("inbox_failing", hasBar: true, hasLargeText: false)
        let kofi = row("Kofi", in: app)
        drag(kofi, from: 0.3, to: 0.55)
        let favourite = app.buttons["witly-inbox-swipe_favourite"].firstMatch
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        favourite.tap()
        XCTAssertTrue(app.staticTexts["That didn’t work. Try again."].firstMatch.waitForExistence(timeout: 5))
        attach(app, "Swipe-Favourite-Failed")
        drag(kofi, from: 0.3, to: 0.55)
        XCTAssertTrue(favourite.waitForExistence(timeout: 5))
        XCTAssertEqual(favourite.label, "Favourite")
    }
    
    func testAFullSwipeToTheRightDoesNotOpenTheChat() {
        let app = launch("app", hasBar: true, hasLargeText: false)
        drag(row("Kofi", in: app), from: 0.15, to: 0.95)
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Swipe-Right")
        XCTAssertTrue(app.buttons["Unread"].firstMatch.isHittable)
        XCTAssertFalse(app.buttons["witly-inbox-swipe_read"].firstMatch.exists, "it is done, and no button stays")
    }
    
    func testScrollingFromAChatDoesNotSwipeIt() {
        let app = launch("inbox_many_chats", hasBar: false, hasLargeText: false)
        let all = app.buttons["Unread"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 20))
        let top = all.frame.minY
        // As a thumb goes: mostly up, and a little to the side.
        app.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.8))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Swipe-Scrolled")
        XCTAssertLessThan(all.frame.minY, top - 20, "The list has to be scrolled down")
        XCTAssertFalse(app.buttons["witly-inbox-swipe_mute"].firstMatch.exists)
    }
    
    func testHoldingAChatOpensItsMenu() {
        let app = launch("app", hasBar: true, hasLargeText: false)
        let kofi = row("Kofi", in: app)
        kofi.press(forDuration: 1)
        let info = app.buttons["Chat info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        attach(app, "Hold-Menu")
        
        // Beside the menu.
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(info.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Unread"].firstMatch.isHittable)
        
        kofi.press(forDuration: 1)
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        info.tap()
        Thread.sleep(forTimeInterval: 2)
        attach(app, "Hold-Info")
        XCTAssertFalse(app.buttons["Unread"].firstMatch.isHittable)
    }
    
    /// With the largest text the rows of the menu scroll, and the chat stays above them.
    func testATapBesideItClosesTheMenuOfAChat() {
        for hasLargeText in [false, true] {
            let app = launch("inbox_held", hasBar: false, hasLargeText: hasLargeText)
            let menu = app.descendants(matching: .any)["witly-inbox-held_chat"].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 1)
            attach(app, "Hold-Open\(hasLargeText ? "-Large" : "")")
            
            if hasLargeText {
                let info = app.buttons["Chat info"].firstMatch
                for _ in 0..<3 where !info.isHittable {
                    app.swipeUp()
                }
                Thread.sleep(forTimeInterval: 1)
                attach(app, "Hold-Open-Large-End")
                XCTAssertTrue(info.isHittable)
            }
            // The edge of the screen, which neither the chat nor its menu reaches.
            app.coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.5)).withOffset(.init(dx: 5, dy: 0)).tap()
            XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
        }
    }
    
    /// No swipe starts at the edge of the screen, so the row stays pressed.
    func testAFingerThatMovesSlowlyFromTheEdgeDoesNotOpenTheMenu() {
        let app = launch("inbox", hasBar: false, hasLargeText: false)
        let start = row("Kofi", in: app).coordinate(withNormalizedOffset: .init(dx: 0, dy: 0.5)).withOffset(.init(dx: 12, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(.init(dx: 50, dy: 0)), withVelocity: 60, thenHoldForDuration: 1)
        XCTAssertFalse(app.descendants(matching: .any)["witly-inbox-held_chat"].firstMatch.waitForExistence(timeout: 2))
    }
    
    // MARK: - Helpers
    
    /// Goes on typing after coming back from Ask Witly, where the field has the cursor again without a tap. What was typed
    /// before must stay. A tap here could select it, and then hide or cause what this looks for.
    private func typeOn(_ text: String, in field: XCUIElement, of app: XCUIApplication) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let before = field.value as? String ?? ""
        let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: field)
        if XCTWaiter.wait(for: [hasCursor], timeout: 5) != .completed {
            field.tap()
        }
        // Until the keyboard stands. A selected text would show in the picture.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Search-Back-\(before)")
        field.typeText(text)
        XCTAssertEqual(field.value as? String, before + text)
    }
    
    /// Either Chats or Element's message over the app. Looks once all has settled, as the wrong one may show for a moment.
    private func checkSaysOffline(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 3)
        attach(app, name)
        let noSignal = app.descendants(matching: .any)["witly-inbox-no_signal"].firstMatch
        let isSaidByChats = noSignal.exists && app.frame.contains(noSignal.frame)
        XCTAssertTrue(isSaidByChats || app.staticTexts["Offline"].firstMatch.exists, name)
    }
    
    /// - Parameter isFirstWord: whether it is the chat's own name, and not that of somebody who wrote in another one.
    private func row(_ name: String, in app: XCUIApplication, isFirstWord: Bool = false) -> XCUIElement {
        let row = app.buttons.matching(NSPredicate(format: isFirstWord ? "label BEGINSWITH %@" : "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        return row
    }
    
    private func wait(for row: XCUIElement, toSay text: String) {
        let says = expectation(for: NSPredicate(format: "exists == true AND label CONTAINS %@", text), evaluatedWith: row)
        wait(for: [says], timeout: 10)
    }
    
    /// How many points right of `edge` are coral, and how many have another colour. Black, white and grey don't count.
    private func colouredPoints(of screenshot: XCUIScreenshot, screen: CGSize, rightOf edge: CGFloat) throws -> (coral: Int, other: Int) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        XCTAssertGreaterThan(screenshot.image.size.width, screenshot.image.size.height, "The picture isn't on its side")
        let image = UIGraphicsImageRenderer(size: screen, format: format).image { _ in screenshot.image.draw(in: .init(origin: .zero, size: screen)) }
        let (width, height) = (Int(screen.width), Int(screen.height))
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        try context.draw(XCTUnwrap(image.cgImage), in: .init(x: 0, y: 0, width: width, height: height))
        let data = try XCTUnwrap(context.data)
        
        var points = (coral: 0, other: 0)
        // The bytes are the context's.
        withExtendedLifetime(context) {
            let bytes = UnsafeRawBufferPointer(start: data, count: width * height * 4)
            for y in 0..<height {
                for x in Int(edge)..<width {
                    let start = (y * width + x) * 4
                    let (red, green, blue) = (Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2]))
                    if red - max(green, blue) > 40 {
                        points.coral += 1
                    } else if max(red, green, blue) - min(red, green, blue) > 40 {
                        points.other += 1
                    }
                }
            }
        }
        return points
    }
    
    private func checkSame(_ frame: CGRect, _ before: CGRect, _ name: String) {
        for side in [\CGRect.minX, \.minY, \.width, \.height] {
            XCTAssertEqual(frame[keyPath: side], before[keyPath: side], accuracy: 0.5, "\(name): \(before) is now \(frame)")
        }
    }
    
    /// Where the chats are that can be seen, all at one moment. Also those that are cut off: with the largest text a chat can be half
    /// as high as the screen, so where the list stops would decide how many are whole.
    /// - Parameter part: how many points of a chat have to be in view, without the edges of the screen.
    private func chatsInView(of app: XCUIApplication, atLeast part: CGFloat = 40) throws -> [String: CGRect] {
        var chats: [String: CGRect] = [:]
        let app = try app.snapshot()
        func look(at element: XCUIElementSnapshot) {
            let frame = element.frame
            let inView = min(frame.maxY, app.frame.height * 0.9) - max(frame.minY, app.frame.height * 0.1)
            if element.elementType == .button, element.identifier.hasPrefix(A11yIdentifiers.homeScreen.roomNamePrefix), inView >= part {
                chats[element.label] = frame
            }
            element.children.forEach(look)
        }
        look(at: app)
        return chats
    }
    
    private func checkStayed(_ before: [String: CGRect], in app: XCUIApplication) throws {
        // One that moved by less than the point below still counts.
        let after = try chatsInView(of: app, atLeast: 30)
        for (chat, frame) in before {
            let new = try XCTUnwrap(after[chat], "\(chat) isn't in view any more")
            XCTAssertEqual(new.minY, frame.minY, accuracy: 1, chat)
        }
    }
    
    /// - Returns: false if the list is too short to scroll, and then nothing was checked.
    private func checkTheEndStays(hasLargeText: Bool, name: String) throws -> Bool {
        let app = launch("app", hasBar: true, hasLargeText: hasLargeText)
        let filter = app.buttons["Unread"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        let start = try chatsInView(of: app)
        // To the end of the list.
        for _ in 0..<6 {
            app.swipeUp()
        }
        Thread.sleep(forTimeInterval: 2)
        let before = try chatsInView(of: app)
        // At the largest text an iPhone SE has room for only one.
        XCTAssertFalse(before.isEmpty)
        attach(app, "\(name)-Before")
        guard !before.contains(where: { abs($0.value.minY - (start[$0.key]?.minY ?? .infinity)) < 1 }) else { return false }
        
        let chat = try XCTUnwrap(before.min { abs($0.value.midY - app.frame.midY) < abs($1.value.midY - app.frame.midY) })
        app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: chat.value.midX, dy: chat.value.midY)).tap()
        XCTAssertTrue(filter.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        attach(app, "\(name)-After")
        try checkStayed(before, in: app)
        return true
    }
    
    private func drag(_ element: XCUIElement, from: CGFloat, to: CGFloat) {
        element.coordinate(withNormalizedOffset: .init(dx: from, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: .init(dx: to, dy: 0.5)))
    }
    
    private func launch(_ screen: String, hasBar: Bool, hasLargeText: Bool = true, later: TimeInterval? = nil,
                        settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_BAR": hasBar ? "1" : "0"]
        if let later {
            app.launchEnvironment["WITLY_LATER"] = "\(later)"
        }
        app.launchEnvironment.merge(settings) { $1 }
        if hasLargeText {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }
    
    private func checkShowAll(in app: XCUIApplication, hasBar: Bool, name: String) {
        let button = app.buttons["witly-inbox-show_all"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        let bar = app.tabBars.firstMatch
        XCTAssertEqual(bar.exists, hasBar)
        attach(app, "\(name)-Start")
        
        // To the end of the list.
        for _ in 0..<4 {
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)))
        }
        // It has to stay there once the finger is gone.
        Thread.sleep(forTimeInterval: 1)
        attach(app, "\(name)-End")
        XCTAssertGreaterThanOrEqual(button.frame.minY, app.frame.minY - 0.5)
        XCTAssertLessThanOrEqual(button.frame.maxY, (hasBar ? bar.frame.minY : app.frame.maxY) + 0.5)
        
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
