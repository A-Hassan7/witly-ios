//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Element's message about the connection stands below the top bar of what lies over an open chat, and says "No signal" there.
struct WitlyConnectionNoticeTests {
    private let chats = WitlyInboxesOnScreen(pause: .milliseconds(20))
    private let place = WitlyInboxPlace(noticesPages: true) { false }
    private let window: UIWindow
    private let pages = UINavigationController()
    private let name: WitlyChatPlaceView.PlaceView
    
    init() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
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
    
    // MARK: - The two lines in a chat's top bar
    
    @Test("Both lines grow with the text, and the second one stops first")
    func titleSizes() {
        #expect(WitlyChatTitleSizes(for: .large, height: 50) == .init(name: .large, line: .large))
        #expect(WitlyChatTitleSizes(for: .xLarge, height: 50) == .init(name: .xLarge, line: .xLarge))
        let largest = WitlyChatTitleSizes(for: .xxxLarge, height: 50)
        #expect(largest.name == .xxxLarge)
        #expect(largest.line > .large)
        #expect(largest.line < .xxxLarge)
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
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
