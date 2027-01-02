//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// Element's message about the connection stands below the top bar of what lies over an open chat, and says "No signal" there.
/// One after the other: where the message stands is the same for the whole app (`WitlyConnectionNotice.standing`).
@Suite(.serialized)
struct WitlyConnectionNoticeTests {
    private let chats = WitlyInboxesOnScreen(pause: .milliseconds(20))
    private let call: Call
    private let place: WitlyInboxPlace
    private let window: UIWindow
    private let pages = UINavigationController()
    private let name: WitlyChatPlaceView.PlaceView
    
    init() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        let call = Call()
        self.call = call
        place = WitlyInboxPlace(noticesPages: true) { call.fillsScreen }
        name = .init(place: place, places: chats)
        name.frame = CGRect(x: 0, y: 0, width: 150, height: 44)
        let chat = UIViewController()
        chat.navigationItem.titleView = name
        pages.viewControllers = [chat]
        window.rootViewController = pages
        window.isHidden = false
        place.page = chat.view
        try await waitUntil { place.isSeen }
    }
    
    // MARK: - What it says
    
    @Test("While the chat says it itself, and without a chat, the message is as Element has it")
    func nothingOverTheChat() {
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
        #expect(WitlyConnectionNotice.offlineTitle(in: .init()) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: .init()) == nil)
    }
    
    @Test("A chat with today's top bar never tells where its name is, so nothing changes over it")
    func todaysLook() async throws {
        let chats = WitlyInboxesOnScreen()
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { place.cover != nil }
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
    }
    
    // MARK: - Where it stands
    
    @Test("On a page from the chat it says \"No signal\" 8 below the top bar, and is as before once the chat is back")
    func nextPage() async throws {
        pages.pushViewController(UIViewController(), animated: false)
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        try await waitUntil { WitlyConnectionNotice.Spot(in: chats) != nil }
        let spot = try #require(WitlyConnectionNotice.Spot(in: chats))
        let bar = pages.navigationBar.convert(pages.navigationBar.bounds, to: window)
        #expect(abs(spot.down + window.safeAreaInsets.top - bar.maxY - 8) < 1)
        #expect(spot.sideways == 0)
        
        pages.popViewController(animated: false)
        try await waitUntil { place.isSeen }
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
    }
    
    @Test("On a page over everything it stands below the bar of that page, also over chat info")
    func pageOverEverything() async throws {
        pages.pushViewController(UIViewController(), animated: false)
        let page = UINavigationController(rootViewController: UIViewController())
        page.modalPresentationStyle = .overFullScreen
        pages.present(page, animated: false)
        try await waitUntil { place.cover === page.view && page.view.window != nil }
        page.view.layoutIfNeeded()
        
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        let spot = try #require(WitlyConnectionNotice.Spot(in: chats))
        let bar = page.navigationBar.convert(page.navigationBar.bounds, to: window)
        #expect(abs(spot.down + window.safeAreaInsets.top - bar.maxY - 8) < 1)
    }
    
    @Test("A page with a bar of its own has it below that, however high it is")
    func ownBar() async throws {
        let page = UIViewController()
        page.modalPresentationStyle = .overFullScreen
        pages.present(page, animated: false)
        try await waitUntil { place.cover === page.view && page.view.window != nil }
        let top = window.safeAreaInsets.top
        // Without any bar it leaves the room of a usual one.
        #expect(try #require(WitlyConnectionNotice.Spot(in: chats)).down == 62)
        
        let bar = WitlyTopBarMark.MarkView(frame: CGRect(x: 0, y: top, width: 300, height: 90))
        page.view.addSubview(bar)
        #expect(try #require(WitlyConnectionNotice.Spot(in: chats)).down == 98)
        bar.isHidden = true
        #expect(try #require(WitlyConnectionNotice.Spot(in: chats)).down == 62)
    }
    
    @Test("A low sheet leaves the message below the bar of the page behind it, and takes it once it is pulled up", arguments: [true, false])
    func lowSheet(isOverPresentedPage: Bool) async throws {
        // A photo or Ask Witly, or else chat info.
        let page = UINavigationController(rootViewController: UIViewController())
        if isOverPresentedPage {
            page.modalPresentationStyle = .overFullScreen
            pages.present(page, animated: false)
            try await waitUntil { place.cover === page.view && page.view.window != nil }
        } else {
            pages.pushViewController(UIViewController(), animated: false)
            try await waitUntil { place.cover === pages.view }
        }
        let behind: UIView? = place.cover
        behind?.layoutIfNeeded()
        let before = try #require(WitlyConnectionNotice.Spot(in: chats))
        
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .pageSheet
        sheet.sheetPresentationController?.detents = [.custom { _ in 200 }]
        // Higher than the bar behind it. A full sheet can start as high as that page, and with a usual bar both places would be the same.
        let bar = WitlyTopBarMark.MarkView(frame: CGRect(x: 0, y: 0, width: 300, height: 90))
        sheet.view.addSubview(bar)
        (isOverPresentedPage ? page : pages).present(sheet, animated: false)
        try await waitUntil { sheet.view.window != nil && top(of: sheet.view) > window.bounds.midY }
        #expect(place.cover === behind)
        #expect(WitlyConnectionNotice.Spot(in: chats) == before)
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        
        sheet.sheetPresentationController?.detents = [.large()]
        try await waitUntil { place.cover === sheet.view }
        let pulledUp = try #require(WitlyConnectionNotice.Spot(in: chats))
        #expect(abs(pulledUp.down + window.safeAreaInsets.top - bar.convert(bar.bounds, to: window).maxY - 8) < 1)
        #expect(pulledUp != before)
    }
    
    @Test("During a call over chat info the message is as Element has it, and is back below the bar after it")
    func callOverChatInfo() async throws {
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { WitlyConnectionNotice.Spot(in: chats) != nil }
        call.fillsScreen = true
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
        call.fillsScreen = false
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        #expect(WitlyConnectionNotice.Spot(in: chats) != nil)
    }
    
    // MARK: - On a page that opens from below, without a chat
    
    @Test("On a page that opens from below it stands inside it, centred and in line with the X, also at the largest text", arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func inLineWithTheX(textSize: UIContentSizeCategory) async throws {
        let (sheet, app) = try await openSheet(title: "")
        let sign = try SignWindow(offline, over: app, textSize: textSize)
        let edge = frame(of: sheet.view, in: app)
        let close = try #require(closeButton(in: sheet.navigationBar, of: app))
        
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.midY - close.midY) < 1 }
        #expect(sign.title == "Offline")
        #expect(sign.frame.minY >= edge.minY + 4, "It lies over the upper edge of the page")
        #expect(abs(sign.frame.midX - edge.midX) < 1)
        #expect(!sign.frame.intersects(close))
        #expect(WitlyConnectionNotice.Spot(in: .init(), appWindow: app)?.isLow == false)
        
        // A tap on it is for the page.
        try await waitUntil { WitlyConnectionNotice.standing.map { abs($0.midY - close.midY) < 1 } ?? false }
        
        // Back where Element has it once the page is closed.
        app.rootViewController?.dismiss(animated: false)
        try await waitUntil { abs(sign.frame.minY - sign.usualTop) < 1 && WitlyConnectionNotice.standing == nil }
    }
    
    @Test("In a low bar, as on an iPhone on its side before iOS 26, it is lower and stays above the title of the page", arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func lowBar(textSize: UIContentSizeCategory) async throws {
        let app = try appWindow()
        let page = UIViewController()
        page.modalPresentationStyle = .pageSheet
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: app.bounds.width, height: 32))
        bar.addSubview(UIButton(frame: CGRect(x: 16, y: 0, width: 50, height: 32)))
        page.view.addSubview(bar)
        app.rootViewController?.present(page, animated: false)
        try await waitUntil { page.view.window != nil }
        
        let sign = try SignWindow(offline, over: app, textSize: textSize)
        let place = frame(of: bar, in: app)
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.midY - place.midY) < 1 && sign.frame.height < 32 }
        #expect(sign.frame.minY > frame(of: page.view, in: app).minY)
        // The title starts 8 below the bar (`WitlyLogOutQuestionOnItsSide`).
        #expect(sign.frame.maxY < place.maxY + 1)
    }
    
    /// Its place once changed its size, and its size its place, until the app hung.
    @Test("At every text size, upright and on its side, it finds its place and then nothing is built again",
          arguments: [UIContentSizeCategory.extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge,
                      .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge, .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge])
    func comesToRest(textSize: UIContentSizeCategory) async throws {
        // In the bar, where the longer one has less room, and below it, on a page that makes room for it.
        for (title, words) in [("", "Server unreachable"), ("Recovery code", "Offline")] {
            let (sheet, app) = try await openSheet(title: title)
            if !title.isEmpty {
                let page = UIHostingController(rootView: FieldPage(room: .shared))
                page.title = title
                sheet.viewControllers = [page]
            }
            let sign = try SignWindow(.init(id: offline.id, title: words, persistent: true), over: app, textSize: textSize)
            let upright = app.bounds.size
            for isOnItsSide in [false, true, false] {
                let size = isOnItsSide ? CGSize(width: upright.height, height: upright.width) : upright
                app.traitOverrides.verticalSizeClass = isOnItsSide ? .compact : .regular
                app.frame.size = size
                sign.turn(to: size)
                app.layoutIfNeeded()
                #expect(try await isAtRest(sign), "\(words), \(title), on its side: \(isOnItsSide)")
                #expect(sign.frame.minY > frame(of: sheet.view, in: app).minY, "It lies over the upper edge of the page")
            }
            app.rootViewController?.dismiss(animated: false)
        }
    }
    
    /// Whether it stops being built, for a little longer than the 0.2 seconds between two looks for its place. It has 3 seconds for that.
    private func isAtRest(_ sign: SignWindow) async throws -> Bool {
        let start = ContinuousClock.now
        var (builds, since) = (sign.builds, start)
        while start.duration(to: .now) < .seconds(3) {
            try await Task.sleep(for: .milliseconds(10))
            if sign.builds != builds {
                (builds, since) = (sign.builds, .now)
            } else if since.duration(to: .now) > .milliseconds(260) {
                return true
            }
        }
        return false
    }
    
    @Test("Once another message is the active one, taps in the old place are no longer let through")
    func forgotten() async throws {
        let controller = UserIndicatorController()
        let app = try appWindow()
        let over = try UIWindow(windowScene: #require(app.windowScene))
        over.windowLevel = .statusBar
        controller.window = over
        over.isHidden = false
        controller.submitIndicator(offline, delay: nil)
        // It is on the screen by then, and has said where it is.
        try await Task.sleep(for: .milliseconds(300))
        WitlyNoticeRoom.shared.sign = CGRect(x: 0, y: 0, width: 80, height: 40)
        WitlyNoticeRoom.shared.isInOurPlace = true
        #expect(WitlyConnectionNotice.standing != nil)
        controller.submitIndicator(.init(id: "other", title: "Copied", persistent: true), delay: nil)
        try await waitUntil { WitlyConnectionNotice.standing == nil }
    }
    
    @Test("Where the page has a title, or something else in the middle of its bar, it stands below the bar", arguments: [true, false])
    func belowATitle(isTitle: Bool) async throws {
        let (sheet, app) = try await openSheet(title: isTitle ? "Recovery code" : "")
        if !isTitle {
            let middle = UILabel(frame: CGRect(x: sheet.navigationBar.bounds.midX - 30, y: 10, width: 60, height: 20))
            sheet.navigationBar.addSubview(middle)
        }
        let sign = try SignWindow(offline, over: app, textSize: .large)
        let bar = frame(of: sheet.navigationBar, in: app)
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.minY - bar.maxY - 8) < 1 }
        try await waitUntil { abs(WitlyNoticeRoom.shared.height - sign.frame.height - 8) < 1 }
        #expect(sign.frame.minY > frame(of: sheet.view, in: app).minY)
        #expect(sign.title == "Offline")
    }
    
    @Test("With very large text on an iPhone on its side it is lower and nearer to the bar, so that a line of text fits above the keyboard",
          arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func belowATitleOnItsSide(textSize: UIContentSizeCategory) async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        // As an iPhone SE.
        app.traitOverrides.verticalSizeClass = .compact
        app.frame.size = CGSize(width: 667, height: 375)
        app.layoutIfNeeded()
        let sign = try SignWindow(offline, over: app, textSize: textSize)
        sign.turn(to: app.bounds.size)
        let isLow = textSize != .large
        let gap: CGFloat = isLow ? 4 : 8
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.minY - frame(of: sheet.navigationBar, in: app).maxY - gap) < 1 }
        try await waitUntil { abs(WitlyNoticeRoom.shared.height - sign.frame.height - gap) < 1 }
        #expect((sign.frame.height < 32) == isLow)
    }
    
    @Test("An empty name in the bar is no title, also if the page has one for Back")
    func emptyName() async throws {
        let (sheet, app) = try await openSheet(title: "What Witly knows")
        sheet.viewControllers[0].navigationItem.titleView = UIView()
        sheet.navigationBar.layoutIfNeeded()
        try await waitUntil { WitlyConnectionNotice.Spot(in: .init(), appWindow: app)?.isBelowBar == false }
    }
    
    @Test("A page with a field first moves down for it and back, and the field keeps its text, its cursor and the keyboard")
    func roomForAField() async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        let room = WitlyNoticeRoom()
        room.isShown = true
        sheet.viewControllers = [UIHostingController(rootView: FieldPage(room: room))]
        try await waitUntil { textView(in: sheet.view)?.window != nil }
        let field = try #require(textView(in: sheet.view))
        // Until the page stands.
        try await Task.sleep(for: .milliseconds(300))
        app.makeKey()
        #expect(field.becomeFirstResponder())
        field.selectedRange = NSRange(location: 5, length: 0)
        let before = frame(of: field, in: app).minY
        
        room.belowBar = 48
        try await waitUntil { abs(frame(of: field, in: app).minY - before - 48) < 1 }
        #expect(textView(in: sheet.view) === field)
        #expect(field.isFirstResponder)
        #expect(field.selectedRange == NSRange(location: 5, length: 0))
        
        room.belowBar = 0
        try await waitUntil { abs(frame(of: field, in: app).minY - before) < 1 }
        #expect(field.isFirstResponder)
        #expect(field.selectedRange == NSRange(location: 5, length: 0))
        #expect(field.text == "Likes tea")
    }
    
    @Test("The message waits until the page has made room, and the page until the message is gone")
    func takeTurns() async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        let room = WitlyNoticeRoom()
        room.turn = .milliseconds(400)
        room.isShown = true
        #expect(!room.isWaiting(for: 48), "No page makes room, so there is nothing to wait for")
        sheet.viewControllers = [UIHostingController(rootView: FieldPage(room: room))]
        try await waitUntil { textView(in: sheet.view)?.window != nil && room.isWaiting(for: 48) }
        let field = try #require(textView(in: sheet.view))
        try await Task.sleep(for: .milliseconds(300))
        let before = frame(of: field, in: app).minY
        
        room.belowBar = 48
        try await waitUntil { abs(frame(of: field, in: app).minY - before - 48) < 1 }
        #expect(room.isWaiting(for: 48))
        try await waitUntil { !room.isWaiting(for: 48) }
        
        // Off and on again at once, so the room is still there.
        room.isShown = false
        try await Task.sleep(for: .milliseconds(100))
        room.isShown = true
        try await Task.sleep(for: .milliseconds(500))
        #expect(abs(frame(of: field, in: app).minY - before - 48) < 1 && !room.isWaiting(for: 48))
        
        room.isShown = false
        try await Task.sleep(for: .milliseconds(150))
        #expect(abs(frame(of: field, in: app).minY - before - 48) < 1, "It moves onto the message, which still fades")
        try await waitUntil { abs(frame(of: field, in: app).minY - before) < 1 && room.isWaiting(for: 48) }
    }
    
    @Test("Where the page moves down for it, the line with the cursor doesn't stay out of sight")
    func cursorStaysInSight() async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        let room = WitlyNoticeRoom()
        room.isShown = true
        sheet.viewControllers = [UIHostingController(rootView: LowPage(room: room))]
        try await waitUntil { textView(in: sheet.view)?.window != nil }
        let field = try #require(textView(in: sheet.view))
        app.makeKey()
        #expect(field.becomeFirstResponder())
        // The first looks are over by then.
        try await Task.sleep(for: .seconds(1))
        let page = frame(of: sheet.navigationBar, in: app).maxY
        let bottom = page + LowPage.height
        #expect(frame(of: field, in: app).maxY <= bottom + 1)
        
        room.belowBar = 60
        try await waitUntil { frame(of: field, in: app).maxY > bottom + 1 }
        try await waitUntil { frame(of: field, in: app).maxY <= bottom + 1 }
        #expect(frame(of: field, in: app).minY >= page + 60 - 1, "It is behind the message")
        #expect(field.isFirstResponder)
    }
    
    @Test("Typing brings back the line with the cursor after somebody has scrolled away from it")
    func typedLineComesBack() async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        sheet.viewControllers = [UIHostingController(rootView: LowPage(room: WitlyNoticeRoom()))]
        try await waitUntil { textView(in: sheet.view)?.window != nil }
        let field = try #require(textView(in: sheet.view))
        app.makeKey()
        let keyboards = Keyboards()
        #expect(field.becomeFirstResponder())
        try await waitForLooks(after: keyboards)
        let form = try #require(sequence(first: field as UIView, next: \.superview).dropFirst().lazy.compactMap { $0 as? UIScrollView }.first)
        form.setContentOffset(CGPoint(x: 0, y: form.contentSize.height - LowPage.height), animated: false)
        let top = frame(of: sheet.navigationBar, in: app).maxY
        try await waitUntil { frame(of: field, in: app).maxY < top }
        
        field.insertText("!")
        try await waitUntil { frame(of: field, in: app).minY >= top - 1 && frame(of: field, in: app).maxY <= top + LowPage.height + 1 }
    }
    
    @Test("Someone who has scrolled to the buttons stays there when the page moves, and when it moves back")
    func staysAtTheButtons() async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        let room = WitlyNoticeRoom()
        room.isShown = true
        sheet.viewControllers = [UIHostingController(rootView: LowPage(room: room))]
        try await waitUntil { textView(in: sheet.view)?.window != nil }
        let field = try #require(textView(in: sheet.view))
        app.makeKey()
        let keyboards = Keyboards()
        #expect(field.becomeFirstResponder())
        let form = try #require(sequence(first: field as UIView, next: \.superview).dropFirst().lazy.compactMap { $0 as? UIScrollView }.first)
        let top = frame(of: sheet.navigationBar, in: app).maxY
        
        var isJudged = false
        for _ in 0..<5 where !isJudged {
            try await waitForLooks(after: keyboards)
            let count = keyboards.count
            form.setContentOffset(CGPoint(x: 0, y: form.contentSize.height - LowPage.height), animated: false)
            try await waitUntil { frame(of: field, in: app).maxY < top }
            
            var places: [CGFloat] = []
            for height in [60, 0] as [CGFloat] {
                room.belowBar = height
                try await waitUntil { room.made == height }
                // Longer than until the page would look for the cursor.
                try await Task.sleep(for: .seconds(1))
                places.append(frame(of: field, in: app).maxY)
            }
            // A keyboard that came meanwhile brings the cursor back, as it should. Then it says nothing about the moves.
            isJudged = keyboards.count == count
            if isJudged {
                #expect(places.allSatisfy { $0 < top }, "It scrolled away from the buttons: \(places), \(top)")
            }
        }
        #expect(isJudged, "A keyboard came each time")
        #expect(field.isFirstResponder)
    }
    
    @Test("\"Syncing\" that is soon over moves nothing, and one that stays does")
    func shortSyncing() async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        let room = WitlyNoticeRoom()
        room.patience = .milliseconds(600)
        room.mayBeShort = true
        sheet.viewControllers = [UIHostingController(rootView: FieldPage(room: room))]
        try await waitUntil { textView(in: sheet.view)?.window != nil && room.isWaiting(for: 48) }
        let field = try #require(textView(in: sheet.view))
        try await Task.sleep(for: .milliseconds(300))
        let before = frame(of: field, in: app).minY
        
        room.belowBar = 48
        room.isShown = true
        try await Task.sleep(for: .milliseconds(200))
        #expect(abs(frame(of: field, in: app).minY - before) < 1 && room.isWaiting(for: 48))
        room.isShown = false
        try await Task.sleep(for: .milliseconds(700))
        #expect(abs(frame(of: field, in: app).minY - before) < 1)
        
        room.isShown = true
        try await waitUntil { abs(frame(of: field, in: app).minY - before - 48) < 1 && !room.isWaiting(for: 48) }
    }
    
    @Test("On a page from the right that makes room it stands below the bar, and on every other one where Element has it")
    func pageFromTheRight() async throws {
        let app = try appWindow()
        let stack = UINavigationController(rootViewController: UIViewController())
        app.rootViewController = stack
        try await waitUntil { stack.navigationBar.window != nil }
        #expect(WitlyConnectionNotice.Spot(in: .init(), appWindow: app) == nil)
        
        let account = UIHostingController(rootView: FieldPage(room: .shared))
        account.title = "Account"
        stack.pushViewController(account, animated: false)
        let sign = try SignWindow(offline, over: app, textSize: .large)
        let bar = frame(of: stack.navigationBar, in: app)
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.minY - bar.maxY - 8) < 1 }
        #expect(abs(sign.frame.midX - bar.midX) < 1)
        let field = try #require(textView(in: account.view))
        try await waitUntil { frame(of: field, in: app).minY > sign.frame.maxY }
        
        stack.pushViewController(UIViewController(), animated: false)
        try await waitUntil { WitlyConnectionNotice.Spot(in: .init(), appWindow: app) == nil && abs(sign.frame.minY - sign.usualTop) < 1 }
    }
    
    @Test("A page made with WitlyPage makes that room itself, so the message doesn't cover its name")
    func boardPageFromTheRight() async throws {
        let app = try appWindow()
        let stack = UINavigationController(rootViewController: UIViewController())
        app.rootViewController = stack
        try await waitUntil { stack.navigationBar.window != nil }
        
        let page = UIHostingController(rootView: WitlyPage(title: "Recovery code") {
            TextField("", text: .constant("Likes tea"), axis: .vertical)
        })
        stack.pushViewController(page, animated: false)
        let sign = try SignWindow(offline, over: app, textSize: .large)
        let bar = frame(of: stack.navigationBar, in: app)
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.minY - bar.maxY - 8) < 1 }
        let field = try #require(textView(in: page.view))
        try await waitUntil { frame(of: field, in: app).minY > sign.frame.maxY }
    }
    
    @Test("In a page that fills the screen, as Delete account over the tabs, it stands below the bar of the page that makes room")
    func fullScreenPage() async throws {
        let app = try appWindow()
        let page = UIHostingController(rootView: FieldPage(room: .shared))
        page.title = "Delete account"
        let cover = UINavigationController(rootViewController: page)
        cover.modalPresentationStyle = .fullScreen
        app.rootViewController?.present(cover, animated: false)
        try await waitUntil { cover.navigationBar.window != nil }
        let sign = try SignWindow(offline, over: app, textSize: .large)
        let bar = frame(of: cover.navigationBar, in: app)
        try await waitUntil { sign.frame.height > 20 && abs(sign.frame.minY - bar.maxY - 8) < 1 }
        app.rootViewController?.dismiss(animated: false)
    }
    
    @Test("As the page moves it takes no tap for a moment, but its bar does, and so does a question over it", arguments: [false, true])
    func noTapWhileItMoves(isPaused: Bool) async throws {
        let (sheet, app) = try await openSheet(title: "In your words")
        let room = WitlyNoticeRoom()
        let taps = WitlyLateTaps { [] }
        room.isShown = true
        // The room that is there from the start moves nothing.
        room.belowBar = 20
        sheet.viewControllers = [UIHostingController(rootView: FieldPage(room: room, isPaused: isPaused, taps: taps))]
        try await waitUntil { textView(in: sheet.view)?.window != nil }
        try await Task.sleep(for: .milliseconds(300))
        let page = frame(of: sheet.view, in: app)
        let bar = frame(of: sheet.navigationBar, in: app)
        let middle = CGPoint(x: page.midX, y: page.midY)
        #expect(!taps.stopsTap(at: middle))
        
        for height in [68, 20] as [CGFloat] {
            let start = ContinuousClock.now
            room.belowBar = height
            if isPaused {
                try await Task.sleep(for: .milliseconds(200))
                #expect(!taps.stopsTap(at: middle, begunAt: start))
            } else {
                try await waitUntil { taps.stopsTap(at: middle, begunAt: start) }
                #expect(!taps.stopsTap(at: CGPoint(x: bar.midX, y: bar.midY), begunAt: start))
                // Until that one is over.
                try await waitUntil { !taps.stopsTap(at: middle) }
            }
        }
    }
    
    @Test("What was presented over the page takes taps while the page behind it moves", arguments: [false, true])
    func noStopUnderASheet(isAlert: Bool) async throws {
        let app = try appWindow()
        let room = WitlyNoticeRoom()
        let taps = WitlyLateTaps { [] }
        room.isShown = true
        let account = UIHostingController(rootView: FieldPage(room: room, taps: taps))
        let stack = UINavigationController(rootViewController: account)
        app.rootViewController = stack
        try await waitUntil { textView(in: account.view)?.window != nil }
        let field = try #require(textView(in: account.view))
        try await Task.sleep(for: .milliseconds(300))
        let before = frame(of: field, in: app).minY
        let middle = CGPoint(x: app.bounds.midX, y: app.bounds.midY)
        
        let over: UIViewController = isAlert ? UIAlertController(title: "Log out?", message: nil, preferredStyle: .alert) : UIViewController()
        stack.present(over, animated: false)
        try await waitUntil { over.view.window != nil }
        var start = ContinuousClock.now
        room.belowBar = 48
        try await waitUntil { room.made == 48 }
        #expect(!taps.stopsTap(at: middle, begunAt: start))
        
        over.dismiss(animated: false)
        try await waitUntil { stack.presentedViewController == nil }
        start = .now
        room.belowBar = 0
        try await waitUntil { taps.stopsTap(at: middle, begunAt: start) && abs(frame(of: field, in: app).minY - before) < 1 }
    }
    
    @Test("A message that only fades can't move the page or hold taps any more, and one that is back can")
    func fading() {
        let room = WitlyNoticeRoom.shared
        room.isShown = true
        room.belowBar = 48
        room.sign = CGRect(x: 0, y: 0, width: 80, height: 40)
        room.isInOurPlace = true
        #expect(room.height == 48)
        room.isShown = false
        // It still looks for its place.
        room.belowBar = 50
        room.sign = CGRect(x: 0, y: 2, width: 80, height: 40)
        #expect(room.height == 0)
        #expect(WitlyConnectionNotice.standing == nil)
        room.isShown = true
        #expect(room.height == 50)
        #expect(WitlyConnectionNotice.standing?.minY == 2)
        room.isShown = false
    }
    
    @Test("A low sheet, a page that fills the screen and no page at all leave it where Element has it", arguments: [0, 1, 2])
    func elsewhere(page: Int) async throws {
        let app = try appWindow()
        if page > 0 {
            let over = UIViewController()
            over.modalPresentationStyle = page == 1 ? .pageSheet : .fullScreen
            if page == 1 {
                over.sheetPresentationController?.detents = [.custom { _ in 200 }]
            }
            app.rootViewController?.present(over, animated: false)
            try await waitUntil { over.view.window != nil && (page == 2 || frame(of: over.view, in: app).minY > app.bounds.midY) }
        }
        #expect(WitlyConnectionNotice.Spot(in: .init(), appWindow: app) == nil)
        app.rootViewController?.dismiss(animated: false)
    }
    
    // MARK: - While it shows
    
    @Test("Another short message stands at the top as before, and the one about the connection is back in its place after it")
    func anotherMessage() async throws {
        let shown = try await showOverChatInfo()
        shown.show(.init(title: "Copied"))
        try await waitUntil { shown.toast.title == "Copied" && abs(shown.down) < 1 }
        // Longer than between two looks for the bar.
        try await Task.sleep(for: .milliseconds(300))
        #expect(abs(shown.down) < 1)
        
        shown.show(offline)
        try await waitUntil { shown.toast.title == "No signal" && abs(shown.down - shown.lowered) < 1 }
    }
    
    @Test("A call that opens while it shows gives it Element's word and place, and both change back after the call")
    func callWhileItShows() async throws {
        let shown = try await showOverChatInfo()
        call.fillsScreen = true
        try await waitUntil { shown.toast.title == "Offline" && abs(shown.down) < 1 }
        call.fillsScreen = false
        try await waitUntil { shown.toast.title == "No signal" && abs(shown.down - shown.lowered) < 1 }
    }
    
    @Test("Only \"Offline\" changes its word over a chat")
    func words() {
        let id = "io.element.elementx.reachability.notification"
        #expect(WitlyConnectionNotice.worded(.init(id: id, title: "Offline"), isOverChat: true).title == "No signal")
        #expect(WitlyConnectionNotice.worded(.init(id: id, title: "No signal"), isOverChat: false).title == "Offline")
        #expect(WitlyConnectionNotice.worded(.init(id: id, title: "Server unreachable"), isOverChat: true).title == "Server unreachable")
        #expect(WitlyConnectionNotice.worded(.init(title: "Offline"), isOverChat: true).title == "Offline")
    }
    
    // MARK: - The two lines in a chat's top bar
    
    @Test("Both lines grow with the text, the name up to 19, and where not both have room the second one stops first")
    func titleSizes() {
        // Not a fixed height: the lines are taller if the iPhone also has a language such as Thai or Hindi, and less fits then.
        let height = WitlyChatTitleSizes.height(name: .xLarge, line: .xLarge)
        #expect(WitlyChatTitleSizes(for: .large, height: height) == .init(name: .large, line: .large))
        #expect(WitlyChatTitleSizes(for: .xLarge, height: height) == .init(name: .xLarge, line: .xLarge))
        #expect(WitlyChatTitleSizes(for: .xxxLarge, height: height) == .init(name: .xLarge, line: .xLarge))
        let full = WitlyChatTitleSizes.height(name: .xLarge, line: .large)
        #expect(WitlyChatTitleSizes(for: .xLarge, height: full) == .init(name: .xLarge, line: .large))
    }
    
    @Test("They never get smaller than usual or higher than the bar, and don't grow on at the accessibility sizes")
    func titleSizesFit() {
        #expect(WitlyChatTitleSizes(for: .xSmall, height: 50) == .init(name: .large, line: .large))
        #expect(WitlyChatTitleSizes(for: .accessibility5, height: 50) == WitlyChatTitleSizes(for: .xxxLarge, height: 50))
        #expect(WitlyChatTitleSizes(for: .xxxLarge, height: 10) == .init(name: .large, line: .large))
        for height in [44, 50] as [CGFloat] {
            for size in DynamicTypeSize.allCases {
                let sizes = WitlyChatTitleSizes(for: size, height: height)
                #expect(WitlyChatTitleSizes.height(name: sizes.name, line: sizes.line) <= height)
                #expect(sizes.line <= sizes.name)
            }
        }
    }
    
    // MARK: - Helpers
    
    private let offline = UserIndicator(id: "io.element.elementx.reachability.notification", title: "Offline", persistent: true)
    
    private final class Call {
        var fillsScreen = false
    }
    
    /// Stands for the message, and knows where it is.
    private struct Toast: UIViewRepresentable {
        final class ToastView: UIView {
            var title = ""
        }
        
        let title: String
        let view: ToastView
        
        func makeUIView(context: Context) -> ToastView {
            view
        }
        
        func updateUIView(_ uiView: ToastView, context: Context) {
            uiView.title = title
        }
    }
    
    private struct Page: View {
        let indicator: UserIndicator
        let chats: WitlyInboxesOnScreen
        let toast: Toast.ToastView
        
        var body: some View {
            WitlyConnectionNoticeView(indicator: indicator, in: chats) { Toast(title: $0.title, view: toast).frame(width: 100, height: 40) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
    
    /// A message in a window over the app, as Element shows it.
    private final class Shown {
        let toast = Toast.ToastView()
        /// Where it stands below the bar.
        let lowered: CGFloat
        private let chats: WitlyInboxesOnScreen
        private let window: UIWindow
        private let page: UIHostingController<Page>
        
        /// How far it is from where Element has it.
        var down: CGFloat {
            toast.convert(toast.bounds, to: window).minY - window.safeAreaInsets.top
        }
        
        init(_ indicator: UserIndicator, in chats: WitlyInboxesOnScreen, lowered: CGFloat, scene: UIWindowScene) {
            self.chats = chats
            self.lowered = lowered
            page = .init(rootView: Page(indicator: indicator, chats: chats, toast: toast))
            window = UIWindow(windowScene: scene)
            window.windowLevel = .statusBar
            window.rootViewController = page
            window.isHidden = false
        }
        
        func show(_ indicator: UserIndicator) {
            page.rootView = Page(indicator: indicator, chats: chats, toast: toast)
        }
    }
    
    private func showOverChatInfo() async throws -> Shown {
        chats.isOffline = true
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { !chats.isShown.value && WitlyConnectionNotice.Spot(in: chats) != nil }
        pages.view.layoutIfNeeded()
        let lowered = try #require(WitlyConnectionNotice.Spot(in: chats)).down
        #expect(lowered > 40)
        let shown = try Shown(offline, in: chats, lowered: lowered, scene: #require(window.windowScene))
        try await waitUntil { shown.toast.window != nil && shown.toast.title == "No signal" && abs(shown.down - lowered) < 1 }
        return shown
    }
    
    /// The message as the app shows it, in a window over the one with the pages.
    private final class SignWindow {
        private final class Seen {
            var title = ""
            var frame = CGRect.zero
            var builds = 0
            
            func count(_ indicator: UserIndicator) -> UserIndicator {
                builds += 1
                return indicator
            }
        }
        
        private struct Page: View {
            let indicator: UserIndicator
            let app: UIWindow
            let seen: Seen
            
            var body: some View {
                WitlyConnectionNoticeView(indicator: indicator, in: .init(), appWindow: { app }, toast: { shown in
                    UserIndicatorToastView(indicator: seen.count(shown))
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { seen.frame = $0 }
                        .onChange(of: shown.title, initial: true) { seen.title = shown.title }
                })
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .witlyForgetsConnectionNotice(unless: indicator)
            }
        }
        
        private let seen = Seen()
        private let window: UIWindow
        
        var title: String {
            seen.title
        }
        
        var frame: CGRect {
            seen.frame
        }
        
        /// How often the message was built.
        var builds: Int {
            seen.builds
        }
        
        func turn(to size: CGSize) {
            window.frame.size = size
            window.layoutIfNeeded()
        }
        
        var usualTop: CGFloat {
            window.safeAreaInsets.top
        }
        
        init(_ indicator: UserIndicator, over app: UIWindow, textSize: UIContentSizeCategory) throws {
            window = try UIWindow(windowScene: #require(app.windowScene))
            window.windowLevel = .statusBar
            window.traitOverrides.preferredContentSizeCategory = textSize
            window.rootViewController = UIHostingController(rootView: Page(indicator: indicator, app: app, seen: seen))
            window.isHidden = false
        }
    }
    
    private struct FieldPage: View {
        let room: WitlyNoticeRoom
        var isPaused = false
        var taps = WitlyLateTaps { [] }
        @State private var text = "Likes tea"
        
        var body: some View {
            ScrollView {
                TextField("", text: $text, axis: .vertical)
                    .padding(16)
            }
            .witlyMakesRoomForConnectionNotice(on: .white, isPaused: isPaused, room: room, taps: taps)
        }
    }
    
    /// As little room as above the keyboard of an iPhone on its side.
    private struct LowPage: View {
        static let height: CGFloat = 120
        
        let room: WitlyNoticeRoom
        @State private var text = "Likes quiet walks"
        
        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 60)
                    TextField("", text: $text, axis: .vertical)
                    Color.clear.frame(height: 400)
                }
            }
            .witlyKeepsCursorInSight { text }
            .witlyMakesRoomForConnectionNotice(on: .white, room: room, taps: WitlyLateTaps { [] })
            .frame(height: Self.height)
            .frame(maxHeight: .infinity, alignment: .top)
            .dynamicTypeSize(.large)
        }
    }
    
    /// The page looks for the cursor after every keyboard that comes, for up to 1.8 seconds, and a simulator can be slow to bring one.
    private func waitForLooks(after keyboards: Keyboards) async throws {
        var count: Int?
        while count != keyboards.count {
            count = keyboards.count
            try await Task.sleep(for: .seconds(2))
        }
    }
    
    /// How many have come.
    private final class Keyboards {
        private(set) var count = 0
        private var cancellable: AnyCancellable?
        
        init() {
            cancellable = NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification).sink { [weak self] _ in self?.count += 1 }
        }
    }
    
    private func textView(in view: UIView) -> UITextView? {
        view as? UITextView ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }
    
    /// Not the window with the chat.
    private func appWindow() throws -> UIWindow {
        let app = try UIWindow(windowScene: #require(window.windowScene))
        app.rootViewController = UIViewController()
        app.isHidden = false
        return app
    }
    
    /// A page with an X, as before a log-out.
    private func openSheet(title: String) async throws -> (UINavigationController, UIWindow) {
        let app = try appWindow()
        let page = UIViewController()
        page.title = title
        page.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close)
        let sheet = UINavigationController(rootViewController: page)
        sheet.modalPresentationStyle = .pageSheet
        app.rootViewController?.present(sheet, animated: false)
        try await waitUntil { sheet.view.window != nil && closeButton(in: sheet.navigationBar, of: app) != nil }
        return (sheet, app)
    }
    
    private func closeButton(in view: UIView, of window: UIWindow) -> CGRect? {
        if view is UIControl, view.bounds.width > 20, view.bounds.width < 100 {
            return frame(of: view, in: window)
        }
        return view.subviews.lazy.compactMap { closeButton(in: $0, of: window) }.first
    }
    
    private func frame(of view: UIView, in window: UIWindow) -> CGRect {
        view.convert(view.bounds, to: window)
    }
    
    private func top(of view: UIView) -> CGFloat {
        view.convert(view.bounds, to: window).minY
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
