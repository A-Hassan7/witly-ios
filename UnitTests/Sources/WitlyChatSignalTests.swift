//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// Without a connection an open chat says "No signal" under the name, and Element's "Offline" stays away.
struct WitlyChatSignalTests {
    // MARK: - The line under the name
    
    @Test("Without a connection the line says so in place of the app")
    func noConnection() {
        #expect(WitlyChatLine(platform: .whatsapp, hasNoSignal: false).text == "WhatsApp")
        #expect(WitlyChatLine(platform: .whatsapp, hasNoSignal: true).text == "No signal")
    }
    
    @Test("A chat from no other app has a line only while there is no connection")
    func noApp() {
        #expect(WitlyChatLine(platform: .unknown, hasNoSignal: false).text == nil)
        #expect(WitlyChatLine(platform: .unknown, hasNoSignal: true).text == "No signal")
    }
    
    @Test("VoiceOver reads the app and then that there is no signal")
    func voiceOver() {
        #expect(WitlyChatLine(platform: .whatsapp, hasNoSignal: false).spoken == "WhatsApp")
        #expect(WitlyChatLine(platform: .whatsapp, hasNoSignal: true).spoken == "WhatsApp, No signal")
        #expect(WitlyChatLine(platform: .unknown, hasNoSignal: true).spoken == "No signal")
    }
    
    @Test("An open chat follows the connection as it goes and comes back")
    func followsTheConnection() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: assistant.styleControls,
                                                      assistant: assistant)
        #expect(!viewModel.hasNoSignal)
        
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.unreachable)
        viewModel.followSignal(of: NetworkMonitorMock(.init(reachabilityPublisher: network.asCurrentValuePublisher())))
        // Right from the start, so that the app's name doesn't show first.
        #expect(viewModel.hasNoSignal)
        
        network.send(.reachable)
        try await waitUntil { !viewModel.hasNoSignal }
        network.send(.unreachable)
        try await waitUntil { viewModel.hasNoSignal }
    }
    
    // MARK: - Element's message over the app
    
    @Test("Element's message stays away while the name of the chat can be seen, and shows once the chat is gone")
    func openChat() async throws {
        let chat = try Chat()
        #expect(chat.inboxes.isShown.value)
        try await waitUntil { chat.isPastStart }
        #expect(chat.inboxes.isShown.value)
        
        chat.view.removeFromSuperview()
        #expect(!chat.inboxes.isShown.value)
        #expect(chat.inboxes.chatBarHeight == 0)
    }
    
    @Test("Element's message shows over a sheet that covers the name, and goes with the sheet")
    func sheetOverTheName() async throws {
        let chat = try Chat()
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .overFullScreen
        chat.root.present(sheet, animated: false)
        try await waitUntil { !chat.inboxes.isShown.value }
        #expect(chat.inboxes.chatBarHeight == 0)
        
        sheet.dismiss(animated: false)
        try await waitUntil { chat.inboxes.isShown.value }
    }
    
    @Test("The message about the server goes below the whole top bar, not only below the name")
    func belowTheBar() throws {
        let chat = try Chat()
        let bar = chat.bar.convert(chat.bar.bounds, to: chat.window)
        #expect(chat.inboxes.chatBarHeight == bar.maxY - chat.window.safeAreaInsets.top)
        #expect(chat.inboxes.chatBarHeight >= chat.view.convert(chat.view.bounds, to: chat.window).maxY - chat.window.safeAreaInsets.top)
    }
    
    // MARK: - Helpers
    
    /// A window with a top bar and the name in it.
    private final class Chat {
        let inboxes = WitlyInboxesOnScreen(pause: .milliseconds(20))
        let window: UIWindow
        let root = UIViewController()
        let bar = UINavigationBar()
        let view: WitlyChatPlaceView.PlaceView
        private let opened = ContinuousClock.now
        
        /// A chat that has just opened counts in any case.
        var isPastStart: Bool {
            opened.duration(to: .now) > .milliseconds(100)
        }
        
        init() throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            view = .init(inboxes: inboxes)
            window.rootViewController = root
            window.isHidden = false
            bar.frame = CGRect(x: 0, y: 100, width: window.bounds.width, height: 54)
            root.view.addSubview(bar)
            view.frame = CGRect(x: 60, y: 5, width: 150, height: 44)
            inboxes.isOffline = true
            bar.addSubview(view)
        }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
