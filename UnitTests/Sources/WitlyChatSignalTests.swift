//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// An open chat says under the name what is wrong with the connection, and Element's messages over the app stay away.
struct WitlyChatSignalTests {
    // MARK: - The line under the name
    
    @Test("No connection counts before a server that doesn't answer, and that before catching up")
    func firstTrouble() {
        #expect(WitlyConnectionTrouble(network: .unreachable, server: .unreachable, loading: .loading) == .noSignal)
        #expect(WitlyConnectionTrouble(network: .reachable, server: .unreachable, loading: .loading) == .serverUnreachable)
        #expect(WitlyConnectionTrouble(network: .reachable, server: .reachable, loading: .loading) == .syncing)
        #expect(WitlyConnectionTrouble(network: .reachable, server: .reachable, loading: .notLoading) == nil)
        #expect(WitlyConnectionTrouble(network: .reachable, server: .suspended, loading: .loading) == nil)
    }
    
    @Test("The trouble stands in place of the app")
    func inPlaceOfTheApp() {
        #expect(line(nil).text == "WhatsApp")
        #expect(line(.noSignal).text == "No signal")
        #expect(line(.serverUnreachable).text == "Server unreachable")
        #expect(line(.syncing).text == "Syncing")
    }
    
    @Test("Only \"Server unreachable\" stands without the app's logo, as it isn't the app's server")
    func logo() {
        #expect(line(nil).showsLogo)
        #expect(line(.noSignal).showsLogo)
        #expect(!line(.serverUnreachable).showsLogo)
        #expect(line(.syncing).showsLogo)
    }
    
    @Test("A chat from no other app has a line only while there is something to say")
    func noApp() {
        #expect(line(nil, platform: .unknown).text == nil)
        #expect(line(.noSignal, platform: .unknown).text == "No signal")
        #expect(line(.noSignal, platform: .unknown).spoken == "No signal")
    }
    
    @Test("VoiceOver reads the app and then the trouble")
    func voiceOver() {
        #expect(line(nil).spoken == "WhatsApp")
        #expect(line(.noSignal).spoken == "WhatsApp, No signal")
        #expect(line(.serverUnreachable).spoken == "WhatsApp, Server unreachable")
        #expect(line(.syncing).spoken == "WhatsApp, Syncing")
    }
    
    // MARK: - When it changes
    
    @Test("Without a connection the line says so from the start, before the app's name could show")
    func fromTheStart() {
        let chat = Followed(network: .unreachable)
        #expect(chat.connection.shown == .noSignal)
    }
    
    @Test("Catching up that is soon over never shows, and the line goes from \"No signal\" to the app's name")
    func shortSync() async throws {
        let chat = Followed(pause: .seconds(60))
        chat.network.send(.unreachable)
        try await waitUntil { chat.connection.shown == .noSignal }
        chat.loading.send(.loading)
        chat.network.send(.reachable)
        try await settle()
        #expect(chat.connection.shown == .noSignal)
        
        chat.loading.send(.notLoading)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.history == [nil, .noSignal, nil])
    }
    
    @Test("Catching up that lasts shows after a moment, without the app's name before it")
    func longSync() async throws {
        let chat = Followed(network: .unreachable, pause: .milliseconds(50))
        chat.loading.send(.loading)
        chat.network.send(.reachable)
        try await waitUntil { chat.connection.shown == .syncing }
        chat.loading.send(.notLoading)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.history == [.noSignal, .syncing, nil])
    }
    
    @Test("A server that answers again a moment after the iPhone is back is never called unreachable")
    func serverComesBackLater() async throws {
        let chat = Followed(network: .unreachable, server: .unreachable, pause: .seconds(60))
        chat.network.send(.reachable)
        try await settle()
        #expect(chat.connection.shown == .noSignal)
        chat.server.send(.reachable)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.history == [.noSignal, nil])
    }
    
    @Test("A server that stops answering shows at once")
    func serverStops() async throws {
        let chat = Followed(pause: .seconds(60))
        chat.server.send(.unreachable)
        try await waitUntil { chat.connection.shown == .serverUnreachable }
    }
    
    // MARK: - VoiceOver
    
    @Test("VoiceOver is told once that the connection is lost, that the server doesn't answer, and that all is well again")
    func announcements() async throws {
        let chat = Followed(pause: .milliseconds(50))
        let bar = try Bar(place: chat.connection.place)
        chat.network.send(.unreachable)
        try await waitUntil { chat.announced == ["No signal"] }
        chat.server.send(.unreachable)
        chat.network.send(.reachable)
        try await waitUntil { chat.announced == ["No signal", "Server unreachable"] }
        // Not before chats are caught up on, which isn't told itself.
        chat.loading.send(.loading)
        chat.server.send(.reachable)
        try await waitUntil { chat.connection.shown == .syncing }
        #expect(chat.announced == ["No signal", "Server unreachable"])
        chat.loading.send(.notLoading)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.announced == ["No signal", "Server unreachable", "Back online"])
        // Catching up once more has nothing to do with that.
        chat.loading.send(.loading)
        try await waitUntil { chat.connection.shown == .syncing }
        chat.loading.send(.notLoading)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.announced == ["No signal", "Server unreachable", "Back online"])
        withExtendedLifetime(bar) { }
    }
    
    @Test("\"Back online\" is only spoken: the line has the app again")
    func backOnlineIsNotShown() async throws {
        let chat = Followed(network: .unreachable)
        let bar = try Bar(place: chat.connection.place)
        chat.network.send(.reachable)
        try await waitUntil { chat.announced == ["Back online"] }
        #expect(line(chat.connection.shown).text == "WhatsApp")
        #expect(line(chat.connection.shown).spoken == "WhatsApp")
        withExtendedLifetime(bar) { }
    }
    
    @Test("A chat whose name can't be seen says nothing, as Element's message is announced then")
    func silentOutOfSight() async throws {
        let chat = Followed()
        chat.network.send(.unreachable)
        try await waitUntil { chat.connection.shown == .noSignal }
        chat.network.send(.reachable)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.announced.isEmpty)
    }
    
    // MARK: - Element's messages over the app
    
    @Test("An open chat says everything, and Chats only that there is no signal")
    func whoSaysWhat() {
        #expect(WitlyNoSignal.Said(byInbox: false, byChat: false) == .nothing)
        #expect(WitlyNoSignal.Said(byInbox: true, byChat: false) == .noSignal)
        #expect(WitlyNoSignal.Said(byInbox: false, byChat: true) == .everything)
        #expect(WitlyNoSignal.Said(byInbox: true, byChat: true) == .everything)
    }
    
    @Test("The chat counts as long as its name can be seen, and no longer once the chat is gone")
    func openChat() async throws {
        let places = WitlyInboxesOnScreen(pause: .milliseconds(20))
        places.isOffline = true
        let bar = try Bar(place: .init(), places: places)
        #expect(places.isShown.value)
        try await settle()
        #expect(places.isShown.value)
        
        bar.view.removeFromSuperview()
        #expect(!places.isShown.value)
    }
    
    @Test("A sheet over the name lets Element's message show, whatever the trouble is, and takes it away when it goes",
          arguments: [WitlyConnectionTrouble.noSignal, .serverUnreachable, .syncing])
    func sheetOverTheName(trouble: WitlyConnectionTrouble) async throws {
        let chat = Followed(network: trouble == .noSignal ? .unreachable : .reachable, server: trouble == .serverUnreachable ? .unreachable : .reachable,
                            loading: trouble == .syncing ? .loading : .notLoading)
        let bar = try Bar(place: chat.connection.place, places: chat.places)
        #expect(chat.places.isShown.value)
        
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .overFullScreen
        bar.root.present(sheet, animated: false)
        try await waitUntil { !chat.places.isShown.value }
        
        sheet.dismiss(animated: false)
        try await waitUntil { chat.places.isShown.value }
    }
    
    @Test("A sheet that is there before the trouble is noticed as soon as it starts")
    func sheetBeforeTheTrouble() async throws {
        let chat = Followed()
        let bar = try Bar(place: chat.connection.place, places: chat.places)
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .overFullScreen
        bar.root.present(sheet, animated: false)
        try await waitUntil { !chat.connection.place.isSeen }
        try await settle()
        
        chat.server.send(.unreachable)
        try await waitUntil { !chat.places.isShown.value }
        #expect(chat.announced.isEmpty)
    }
    
    @Test("On an iPad another chat can take over the bar, and the old one then counts as gone")
    func anotherChatInTheSameBar() throws {
        let old = WitlyChatPlace()
        let bar = try Bar(place: old)
        #expect(old.isSeen)
        let new = WitlyChatPlace()
        bar.view.place = new
        #expect(!old.isSeen)
        #expect(new.isSeen)
    }
    
    // MARK: - Helpers
    
    private func line(_ trouble: WitlyConnectionTrouble?, platform: WitlyPlatformIdentity = .whatsapp) -> WitlyChatLine {
        .init(platform: platform, trouble: trouble)
    }
    
    /// An open chat, with a connection that the test decides.
    private final class Followed {
        let network: CurrentValueSubject<NetworkMonitorReachability, Never>
        let server: CurrentValueSubject<HomeserverReachability, Never>
        let loading: CurrentValueSubject<ClientProxyLoadingState, Never>
        let places = WitlyInboxesOnScreen(pause: .milliseconds(20))
        let connection: WitlyChatConnection
        private(set) var history: [WitlyConnectionTrouble?] = []
        var announced: [String] {
            spoken.texts
        }
        
        private final class Spoken {
            var texts: [String] = []
        }
        
        private let spoken: Spoken
        private var cancellable: AnyCancellable?
        
        init(network: NetworkMonitorReachability = .reachable, server: HomeserverReachability = .reachable, loading: ClientProxyLoadingState = .notLoading,
             pause: Duration = .milliseconds(20)) {
            self.network = .init(network)
            self.server = .init(server)
            self.loading = .init(loading)
            let spoken = Spoken()
            self.spoken = spoken
            connection = WitlyChatConnection(places: places, pause: pause) { spoken.texts.append($0) }
            let clientProxy = ClientProxyMock(.init())
            clientProxy.homeserverReachabilityPublisher = self.server.asCurrentValuePublisher()
            clientProxy.loadingStatePublisher = self.loading.asCurrentValuePublisher()
            connection.follow(network: NetworkMonitorMock(.init(reachabilityPublisher: self.network.asCurrentValuePublisher())), clientProxy: clientProxy)
            cancellable = connection.$shown.sink { [weak self] in self?.history.append($0) }
        }
    }
    
    /// A window with a top bar and the name in it.
    private final class Bar {
        let window: UIWindow
        let root = UIViewController()
        let view: WitlyChatPlaceView.PlaceView
        
        init(place: WitlyChatPlace, places: WitlyInboxesOnScreen = .init()) throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            view = .init(place: place, places: places)
            window.rootViewController = root
            window.isHidden = false
            let bar = UINavigationBar(frame: CGRect(x: 0, y: 100, width: window.bounds.width, height: 54))
            root.view.addSubview(bar)
            view.frame = CGRect(x: 60, y: 5, width: 150, height: 44)
            bar.addSubview(view)
        }
    }
    
    /// Longer than a chat that has just opened counts in any case.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(100))
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
