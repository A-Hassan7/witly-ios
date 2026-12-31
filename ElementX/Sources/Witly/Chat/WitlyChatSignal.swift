//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What is wrong with the connection. The first that is true counts.
enum WitlyConnectionTrouble: Equatable {
    /// The iPhone has no connection.
    case noSignal
    /// The iPhone has one, but the user's server doesn't answer.
    case serverUnreachable
    /// The chats are being caught up on.
    case syncing
    
    /// Nil while all is well.
    init?(network: NetworkMonitorReachability, server: HomeserverReachability, loading: ClientProxyLoadingState) {
        if network == .unreachable {
            self = .noSignal
        } else if server == .unreachable {
            self = .serverUnreachable
        } else if loading == .loading, server == .reachable {
            self = .syncing
        } else {
            return nil
        }
    }
    
    /// "No signal" as in Chats, and the others as in Element's messages.
    var text: String {
        switch self {
        case .noSignal: UntranslatedL10n.screenWitlyInboxNoSignal
        case .serverUnreachable: L10n.commonServerUnreachable
        case .syncing: L10n.commonSyncing
        }
    }
    
    /// Messages don't come in or go out.
    var isOutage: Bool {
        self != .syncing
    }
}

/// What stands under the name in the top bar of a chat: the app, or what is wrong with the connection.
struct WitlyChatLine: Equatable {
    let platform: WitlyPlatformIdentity
    let trouble: WitlyConnectionTrouble?
    
    /// Nil for a chat whose app isn't known, while there is nothing to say.
    var text: String? {
        trouble?.text ?? platform.displayName
    }
    
    /// With the logo "Server unreachable" would read as if the app's server were down.
    var showsLogo: Bool {
        trouble != .serverUnreachable
    }
    
    /// The logo doesn't say the app, so VoiceOver needs both.
    var spoken: String {
        [platform.displayName, trouble?.text].compactMap(\.self).joined(separator: ", ")
    }
}

/// The connection as one open chat says it, or You or Ask Witly (`WitlyPageSignal`).
final class WitlyChatConnection: ObservableObject {
    /// What the line under the name says.
    @Published private(set) var shown: WitlyConnectionTrouble?
    /// Where the name is.
    let place: WitlyInboxPlace
    
    private let places: WitlyInboxesOnScreen
    private let pause: Duration
    private let announce: @MainActor (String) -> Void
    /// What is true now, which the line may only say after a moment.
    private var latest: WitlyConnectionTrouble?
    private var waiting: Task<Void, Never>?
    private var following: AnyCancellable?
    /// The line said that the signal or the server is gone, and VoiceOver hasn't been told the end of it.
    private var hasSaidOutage = false
    
    /// - Parameter pause: how long the line keeps what it said about an outage that is over, before it says what is still wrong.
    init(place: WitlyInboxPlace = .init(noticesPages: true), places: WitlyInboxesOnScreen = WitlyNoSignal.chats, pause: Duration = .seconds(1),
         announce: @escaping @MainActor (String) -> Void = WitlyChatConnection.announce) {
        self.place = place
        self.places = places
        self.pause = pause
        self.announce = announce
    }
    
    func follow(network: NetworkMonitorProtocol, clientProxy: ClientProxyProtocol) {
        let network = network.reachabilityPublisher
        let server = clientProxy.homeserverReachabilityPublisher
        let loading = clientProxy.loadingStatePublisher
        // At once, so that the app's name doesn't show first.
        changed(to: .init(network: network.value, server: server.value, loading: loading.value), isSuspended: server.value == .suspended)
        following = network.combineLatest(server, loading)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] network, server, loading in
                self?.changed(to: .init(network: network, server: server, loading: loading), isSuspended: server == .suspended)
            }
    }
    
    /// - Parameter isSuspended: the app doesn't ask the server any more, as it is in the background. Nobody knows then whether it answers.
    private func changed(to new: WitlyConnectionTrouble?, isSuspended: Bool) {
        if new == nil, isSuspended {
            hasSaidOutage = false
        }
        // A sheet can cover the name in every trouble, and Element's message has to show then.
        places.isOffline = new != nil
        guard new != latest else { return }
        latest = new
        
        // Right after the iPhone is back, the server still counts as unreachable for a moment, and chats as being caught up on. What
        // stood there stays until then. At any other time the SDK itself waits a second before it says that it catches up.
        guard let new, new != .noSignal, let shown, shown.isOutage, new != shown else {
            waiting?.cancel()
            waiting = nil
            return show(new)
        }
        // One second in all, whatever is still wrong in it.
        guard waiting == nil else { return }
        waiting = Task { [weak self, pause] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled, let self else { return }
            waiting = nil
            show(latest)
        }
    }
    
    private func show(_ new: WitlyConnectionTrouble?) {
        guard new != shown else { return }
        shown = new
        let isBack = new == nil && hasSaidOutage
        if new == nil {
            hasSaidOutage = false
        } else if new?.isOutage == true {
            hasSaidOutage = true
        }
        
        // Element's messages are announced, but stay away while the name can be seen. Anywhere else they still do it.
        guard place.isSeen else { return }
        if let new, new.isOutage {
            announce(new.text)
        } else if isBack {
            // Only spoken: the line says the app again. Not while chats are still being caught up on.
            announce(UntranslatedL10n.screenWitlyChatBackOnline)
        }
    }
    
    static func announce(_ text: String) {
        var announcement = AttributedString(text)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}

extension WitlyRoomSuggestionsViewModel {
    func followConnection(network: NetworkMonitorProtocol, clientProxy: ClientProxyProtocol) {
        connection.follow(network: network, clientProxy: clientProxy)
    }
}

// MARK: - Where the name is

/// Goes behind the name in the top bar, and is as large. It counts for as long as it is in a window: SwiftUI's `onAppear` and
/// `onDisappear` can't be relied on in a bar.
struct WitlyChatPlaceView: UIViewRepresentable {
    let place: WitlyInboxPlace
    var places = WitlyNoSignal.chats
    
    func makeUIView(context: Context) -> PlaceView {
        PlaceView(place: place, places: places)
    }
    
    /// On an iPad the bar can stay while another chat opens.
    func updateUIView(_ uiView: PlaceView, context: Context) {
        uiView.place = place
    }
    
    final class PlaceView: UIView {
        var place: WitlyInboxPlace {
            didSet {
                guard place !== oldValue else { return }
                if oldValue.view === self {
                    oldValue.view = nil
                }
                tellPlaces()
            }
        }
        
        private let id = UUID()
        private let places: WitlyInboxesOnScreen
        
        init(place: WitlyInboxPlace, places: WitlyInboxesOnScreen = WitlyNoSignal.chats) {
            self.place = place
            self.places = places
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("Not made from a file")
        }
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            tellPlaces()
        }
        
        private func tellPlaces() {
            if window == nil {
                places.remove(id)
            } else {
                place.view = self
                places.add(id, at: place)
            }
        }
    }
}
