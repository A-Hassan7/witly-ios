//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import QuickLook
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
    
    @Test("Catching up at any other time shows as soon as the SDK says it, which is after a second")
    func syncWithoutAnOutage() async throws {
        let chat = Followed(pause: .seconds(60))
        chat.loading.send(.loading)
        try await waitUntil { chat.connection.shown == .syncing }
        chat.loading.send(.notLoading)
        try await waitUntil { chat.connection.shown == nil }
        #expect(chat.history == [nil, .syncing, nil])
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
    
    @Test("In the background nobody asks the server any more, which isn't told as being back online, then or later")
    func intoTheBackground() async throws {
        let chat = Followed()
        let bar = try Bar(place: chat.connection.place)
        chat.server.send(.unreachable)
        try await waitUntil { chat.announced == ["Server unreachable"] }
        chat.server.send(.suspended)
        try await waitUntil { chat.connection.shown == nil }
        chat.server.send(.reachable)
        try await settle()
        #expect(chat.announced == ["Server unreachable"])
        withExtendedLifetime(bar) { }
    }
    
    @Test("Without a signal the way through the background changes nothing, and its end is told")
    func throughTheBackgroundWithoutASignal() async throws {
        let chat = Followed()
        let bar = try Bar(place: chat.connection.place)
        chat.network.send(.unreachable)
        try await waitUntil { chat.announced == ["No signal"] }
        chat.server.send(.suspended)
        try await settle()
        chat.server.send(.reachable)
        try await settle()
        chat.network.send(.reachable)
        try await waitUntil { chat.announced == ["No signal", "Back online"] }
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
        let bar = try Bar(place: chatPlace(), places: places)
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
    
    @Test("After trouble that ended under a sheet, Element's message doesn't show for a moment when the next one starts")
    func troubleEndsUnderASheet() async throws {
        let chat = Followed(server: .unreachable)
        let bar = try Bar(place: chat.connection.place, places: chat.places)
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .overFullScreen
        bar.root.present(sheet, animated: false)
        try await waitUntil { !chat.places.isShown.value }
        chat.server.send(.reachable)
        try await waitUntil { chat.places.isShown.value }
        sheet.dismiss(animated: false)
        try await waitUntil { chat.connection.place.isSeen }
        
        var said: [Bool] = []
        let cancellable = chat.places.isShown.sink { said.append($0) }
        chat.server.send(.unreachable)
        try await waitUntil { chat.connection.shown == .serverUnreachable }
        try await settle()
        #expect(said == [true])
        withExtendedLifetime(cancellable) { }
    }
    
    @Test("A page that opens from the chat lies over the name, also if iOS keeps the name in the bar or puts it there again")
    func nextPage() async throws {
        let chat = Followed(server: .unreachable)
        let bar = try Bar(place: chat.connection.place, places: chat.places)
        let page = UIViewController()
        let pages = UINavigationController(rootViewController: page)
        bar.root.addChild(pages)
        pages.view.frame = bar.root.view.bounds
        bar.root.view.insertSubview(pages.view, at: 0)
        pages.didMove(toParent: bar.root)
        chat.connection.place.page = page.view
        pages.view.layoutIfNeeded()
        try await waitUntil { chat.connection.place.isSeen }
        try await settle()
        #expect(chat.places.isShown.value)
        
        pages.pushViewController(UIViewController(), animated: false)
        #expect(!chat.connection.place.isSeen)
        try await waitUntil { !chat.places.isShown.value }
        let superview = try #require(bar.view.superview)
        bar.view.removeFromSuperview()
        superview.addSubview(bar.view)
        #expect(!chat.places.isShown.value)
        
        pages.popViewController(animated: false)
        try await waitUntil { chat.connection.place.isSeen && chat.places.isShown.value }
    }
    
    @Test("A name that iOS keeps in the bar after the chat is gone doesn't count")
    func chatIsGone() throws {
        let place = chatPlace()
        let bar = try Bar(place: place)
        #expect(place.isSeen)
        place.page = nil
        #expect(!place.isSeen)
        withExtendedLifetime(bar) { }
    }
    
    @Test("A photo that is open in full lies over the name, although something deep inside the chat presents it")
    func photoOverTheName() async throws {
        let chat = Followed(network: .unreachable)
        let bar = try Bar(place: chat.connection.place, places: chat.places)
        let presenter = UIViewController()
        presenter.definesPresentationContext = true
        bar.root.addChild(presenter)
        presenter.view.frame = bar.root.view.bounds
        bar.root.view.insertSubview(presenter.view, at: 0)
        presenter.didMove(toParent: bar.root)
        let photo = QLPreviewController()
        presenter.present(photo, animated: false)
        try await waitUntil { !chat.places.isShown.value }
        
        photo.dismiss(animated: false)
        try await waitUntil { chat.places.isShown.value }
    }
    
    /// Without any waiting, as other tests start apps too, and the last one that starts says whether there is a call.
    @Test("A call that fills the screen lies over Chats and the open chat, and a small one doesn't")
    func callOverTheApp() throws {
        let root = NavigationRootCoordinator()
        let tabs = NavigationTabCoordinator<Int>()
        let bar = try Bar(place: .init(noticesPages: true))
        WitlyNoSignal.watchPages(over: tabs, and: nil, under: root)
        #expect(bar.view.place.isSeen)
        
        root.setOverlayCoordinator(Call(), presentationMode: .fullScreen)
        #expect(!bar.view.place.isSeen)
        root.setOverlayPresentationMode(.minimized)
        #expect(bar.view.place.isSeen)
        root.setOverlayPresentationMode(.fullScreen)
        #expect(!bar.view.place.isSeen)
        root.setOverlayCoordinator(nil)
        #expect(bar.view.place.isSeen)
    }
    
    @Test("On an iPad another chat can take over the bar, and the old one then counts as gone")
    func anotherChatInTheSameBar() throws {
        let old = chatPlace()
        let bar = try Bar(place: old)
        #expect(old.isSeen)
        let new = chatPlace()
        new.page = bar.root.view
        bar.view.place = new
        #expect(!old.isSeen)
        #expect(new.isSeen)
    }
    
    // MARK: - Helpers
    
    private final class Call: CoordinatorProtocol { }
    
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
            connection = WitlyChatConnection(place: chatPlace(), places: places, pause: pause) { spoken.texts.append($0) }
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
        
        init(place: WitlyInboxPlace, places: WitlyInboxesOnScreen = .init()) throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            view = .init(place: place, places: places)
            place.page = root.view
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

/// Knows nothing of the calls in other tests, which run at the same time.
private func chatPlace() -> WitlyInboxPlace {
    .init(noticesPages: true) { false }
}
