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
    
    @Test("Without a connection of its own, as Ask Witly over a chat, a page has no line and says nothing")
    func overAChat() async throws {
        network.send(.unreachable)
        try await waitUntil { connection.shown == .noSignal }
        try await showPage(hasLine: false)
        #expect(abs(gap) < 1)
        #expect(!places.isShown.value)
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
        let connection: WitlyChatConnection?
        let places: WitlyInboxesOnScreen
        let title: UIView
        let next: UIView
        
        var body: some View {
            VStack(spacing: 0) {
                Part(view: title)
                    .frame(height: 44)
                    .witlyConnectionLine(connection)
                Part(view: next)
            }
            .dynamicTypeSize(.large)
            .witlySaysConnection(connection, in: places)
        }
    }
    
    /// Between the title and what comes next.
    private var gap: CGFloat {
        next.convert(next.bounds, to: window).minY - title.convert(title.bounds, to: window).maxY
    }
    
    private func page(hasLine: Bool = true) -> UIViewController {
        UIHostingController(rootView: Page(connection: hasLine ? connection : nil, places: places, title: title, next: next))
    }
    
    private func showPage(hasLine: Bool = true) async throws {
        pages.viewControllers = [page(hasLine: hasLine)]
        pages.setNavigationBarHidden(true, animated: false)
        window.rootViewController = pages
        window.isHidden = false
        try await waitUntil { next.window != nil && next.bounds.height > 0 && (!hasLine || connection.place.isSeen) }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
