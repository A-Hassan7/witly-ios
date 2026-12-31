//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// You and Ask Witly say under their title what is wrong with the connection, and Element's messages over the app stay away.
struct WitlyPageSignalTests {
    private let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
    private let server = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
    private let places = WitlyInboxesOnScreen(pause: .milliseconds(20))
    private let spoken = Spoken()
    private let connection: WitlyChatConnection
    private let window: UIWindow
    private let pages = UINavigationController()
    private let title = UIView()
    private let next = UIView()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        let spoken = spoken
        // Knows nothing of the calls in other tests, which run at the same time.
        connection = WitlyChatConnection(place: .init(noticesPages: true) { false }, places: places, pause: .milliseconds(20)) { spoken.texts.append($0) }
        let clientProxy = ClientProxyMock(.init())
        clientProxy.homeserverReachabilityPublisher = server.asCurrentValuePublisher()
        connection.follow(network: NetworkMonitorMock(.init(reachabilityPublisher: network.asCurrentValuePublisher())), clientProxy: clientProxy)
    }
    
    // MARK: - The line
    
    @Test("The page moves down for the line, which has 6 above it and nothing below, and back once all is well")
    func pageMoves() async throws {
        try await showPage()
        #expect(abs(gap) < 1)
        
        network.send(.unreachable)
        let line = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: .init(preferredContentSizeCategory: .large)).lineHeight
        try await waitUntil { abs(gap - 6 - line) < 3 }
        
        network.send(.reachable)
        try await waitUntil { abs(gap) < 1 }
    }
    
    @Test("A page that opens without a connection has the line from the start")
    func fromTheStart() async throws {
        network.send(.unreachable)
        try await waitUntil { connection.shown == .noSignal }
        try await showPage()
        #expect(gap > 6)
        #expect(places.isShown.value)
    }
    
    @Test("Ask Witly over a chat leaves the message to Element and keeps its room free, at every text size", arguments: [DynamicTypeSize.large, .accessibility5])
    func overAChat(textSize: DynamicTypeSize) async throws {
        try await showPage(isOverAChat: true, textSize: textSize)
        #expect(abs(gap) < 1)
        
        network.send(.unreachable)
        let message = UIHostingController(rootView: UserIndicatorToastView(indicator: .init(title: "No signal")).dynamicTypeSize(textSize))
        let height = message.sizeThatFits(in: window.bounds.size).height
        #expect(height > 30)
        try await waitUntil { abs(gap - 8 - height) < 1 }
        #expect(!places.isShown.value)
        #expect(spoken.texts.isEmpty)
        
        network.send(.reachable)
        try await waitUntil { abs(gap) < 1 }
    }
    
    @Test("A page over a chat keeps the room of the message above its content, at every text size", arguments: [DynamicTypeSize.large, .accessibility5])
    func roomOverAChat(textSize: DynamicTypeSize) async throws {
        let chats = try await showChat()
        pages.pushViewController(pageWithRoom(over: chats, textSize: textSize), animated: false)
        try await waitUntil { next.window != nil && next.bounds.height > 0 }
        let start = top
        
        network.send(.unreachable)
        let message = UIHostingController(rootView: UserIndicatorToastView(indicator: .init(title: "No signal")).dynamicTypeSize(textSize))
        let height = message.sizeThatFits(in: window.bounds.size).height
        try await waitUntil { abs(top - start - 8 - height) < 1 }
        
        network.send(.reachable)
        try await waitUntil { abs(top - start) < 1 }
    }
    
    @Test("A page that opens over a chat without a connection has the room")
    func roomFromTheStart() async throws {
        network.send(.unreachable)
        try await waitUntil { connection.shown == .noSignal }
        let chats = try await showChat()
        pages.pushViewController(pageWithRoom(over: chats), animated: false)
        try await waitUntil { next.window != nil && top - pages.navigationBar.convert(pages.navigationBar.bounds, to: window).maxY > 30 }
    }
    
    @Test("The same page without a chat below it has no room, as the message stands at the very top there")
    func noRoomWithoutAChat() async throws {
        pages.viewControllers = [pageWithRoom(over: .init())]
        window.rootViewController = pages
        window.isHidden = false
        try await waitUntil { next.window != nil && next.bounds.height > 0 }
        let start = top
        network.send(.unreachable)
        try await waitUntil { connection.shown == .noSignal }
        // Longer than the page takes to look for a chat again.
        try await Task.sleep(for: .milliseconds(500))
        #expect(abs(top - start) < 1)
    }
    
    // MARK: - VoiceOver
    
    @Test("VoiceOver hears each trouble once, and \"Back online\" once all is well again")
    func announcements() async throws {
        try await showPage()
        network.send(.unreachable)
        try await waitUntil { spoken.texts == ["No signal"] }
        server.send(.unreachable)
        network.send(.reachable)
        try await waitUntil { spoken.texts == ["No signal", "Server unreachable"] }
        server.send(.reachable)
        try await waitUntil { spoken.texts == ["No signal", "Server unreachable", "Back online"] }
    }
    
    @Test("The one of the two pages that isn't in front tells VoiceOver nothing")
    func notInFront() async throws {
        network.send(.unreachable)
        try await waitUntil { connection.shown == .noSignal }
        network.send(.reachable)
        try await waitUntil { connection.shown == nil }
        #expect(spoken.texts.isEmpty)
    }
    
    // MARK: - Element's messages over the app
    
    @Test("They stay away while the page can be seen, and show on a page that opens from it")
    func nextPage() async throws {
        network.send(.unreachable)
        try await showPage()
        try await waitUntil { places.isShown.value && connection.place.isSeen }
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { !places.isShown.value }
        pages.popViewController(animated: false)
        try await waitUntil { places.isShown.value }
    }
    
    @Test("A page over everything lets them show, and a low sheet leaves the title and its line free")
    func sheets() async throws {
        network.send(.unreachable)
        try await showPage()
        try await waitUntil { connection.place.isSeen }
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .pageSheet
        sheet.sheetPresentationController?.detents = [.custom { _ in 200 }]
        pages.present(sheet, animated: false)
        try await waitUntil { sheet.view.window != nil && sheet.view.convert(sheet.view.bounds, to: window).minY > window.bounds.midY }
        #expect(connection.place.isSeen)
        
        sheet.sheetPresentationController?.detents = [.large()]
        try await waitUntil { !places.isShown.value }
    }
    
    @Test("You as a sheet says it itself, and a page over that sheet covers it")
    func pageIsASheet() async throws {
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        network.send(.unreachable)
        pages.viewControllers = [page()]
        pages.setNavigationBarHidden(true, animated: false)
        pages.modalPresentationStyle = .pageSheet
        root.present(pages, animated: false)
        try await waitUntil { connection.place.isSeen && places.isShown.value }
        
        let cover = UIViewController()
        cover.modalPresentationStyle = .overFullScreen
        pages.present(cover, animated: false)
        try await waitUntil { !places.isShown.value }
    }
    
    // MARK: - Helpers
    
    private final class Spoken {
        var texts: [String] = []
    }
    
    private struct Part: UIViewRepresentable {
        let view: UIView
        
        func makeUIView(context: Context) -> UIView {
            view
        }
        
        func updateUIView(_ uiView: UIView, context: Context) { }
    }
    
    /// Built as the two pages are.
    private struct Page: View {
        let connection: WitlyChatConnection
        let isOverAChat: Bool
        let textSize: DynamicTypeSize
        let places: WitlyInboxesOnScreen
        let title: UIView
        let next: UIView
        
        var body: some View {
            VStack(spacing: 0) {
                Part(view: title)
                    .frame(height: 44)
                    .witlyConnectionLine(connection, isOverAChat: isOverAChat)
                Part(view: next)
            }
            .dynamicTypeSize(textSize)
            .witlySaysConnection(isOverAChat ? nil : connection, in: places)
        }
    }
    
    /// Between the title and what comes next.
    private var gap: CGFloat {
        next.convert(next.bounds, to: window).minY - title.convert(title.bounds, to: window).maxY
    }
    
    private func page(isOverAChat: Bool = false, textSize: DynamicTypeSize = .large) -> UIViewController {
        UIHostingController(rootView: Page(connection: connection, isOverAChat: isOverAChat, textSize: textSize, places: places, title: title, next: next))
    }
    
    private func showPage(isOverAChat: Bool = false, textSize: DynamicTypeSize = .large) async throws {
        pages.viewControllers = [page(isOverAChat: isOverAChat, textSize: textSize)]
        pages.setNavigationBarHidden(true, animated: false)
        window.rootViewController = pages
        window.isHidden = false
        try await waitUntil { next.window != nil && next.bounds.height > 0 && (isOverAChat || connection.place.isSeen) }
    }
    
    /// Of what the page with the room starts with.
    private var top: CGFloat {
        next.convert(next.bounds, to: window).minY
    }
    
    /// Built as chat info and "Photos and files" are.
    private func pageWithRoom(over chats: WitlyInboxesOnScreen, textSize: DynamicTypeSize = .large) -> UIViewController {
        UIHostingController(rootView: ScrollView {
            Part(view: next)
                .frame(height: 100)
                .witlyRoomForConnection(connection, over: chats)
        }
        .dynamicTypeSize(textSize))
    }
    
    /// An open chat that tells where its name is.
    private func showChat() async throws -> WitlyInboxesOnScreen {
        let chats = WitlyInboxesOnScreen(pause: .milliseconds(20))
        let place = WitlyInboxPlace(noticesPages: true) { false }
        let name = WitlyChatPlaceView.PlaceView(place: place, places: chats)
        name.frame = CGRect(x: 0, y: 0, width: 150, height: 44)
        let chat = UIViewController()
        chat.navigationItem.titleView = name
        pages.viewControllers = [chat]
        window.rootViewController = pages
        window.isHidden = false
        place.page = chat.view
        try await waitUntil { place.isSeen }
        return chats
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
