//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation

extension WitlyMadeUp {
    /// None at first, and back after some seconds. `WITLY_LATER` says after how many.
    static var networkThatComesBack: CurrentValuePublisher<NetworkMonitorReachability, Never> {
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.unreachable)
        Task {
            try? await Task.sleep(for: .seconds(laterDelay))
            network.send(.reachable)
        }
        return network.asCurrentValuePublisher()
    }
    
    /// It answers for two seconds.
    static var serverThatStopsAnswering: CurrentValuePublisher<HomeserverReachability, Never> {
        let server = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
        Task {
            try? await Task.sleep(for: .seconds(2))
            server.send(.unreachable)
        }
        return server.asCurrentValuePublisher()
    }
}

/// The app with the first chat open and no connection. Start these with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new top bar.
class WitlyMadeUpChatOfflineScreen: WitlyMadeUpChatScreen {
    override class var name: String {
        "chat_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// The chat is from no other app, so only "No signal" stands under the name.
final class WitlyMadeUpChatOfflineNoAppScreen: WitlyMadeUpChatOfflineScreen {
    override class var name: String {
        "chat_offline_no_app"
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.platformIndex = WitlyMadeUp.platformIndex(WitlyMadeUp.chats.dropFirst().map(\.summary))
        return clientProxy
    }
}

/// The connection comes back after some seconds. `WITLY_LATER` says after how many.
final class WitlyMadeUpChatOfflineBackScreen: WitlyMadeUpChatOfflineScreen {
    override class var name: String {
        "chat_offline_back"
    }
    
    override var network: CurrentValuePublisher<NetworkMonitorReachability, Never> {
        WitlyMadeUp.networkThatComesBack
    }
}

/// The iPhone has a connection, but the server stops answering after two seconds: the pinned message only loads while it answers.
class WitlyMadeUpChatUnreachableScreen: WitlyMadeUpChatScreen {
    override class var name: String {
        "chat_unreachable"
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[0]
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let chat = chat
        clientProxy.roomForIdentifierClosure = { id in
            let opened = id == chat.id ? chat : WitlyMadeUp.chats.first { $0.id == id }
            return opened.map { .joined($0.infoRoomProxy(hasPins: true)) }
        }
        clientProxy.homeserverReachabilityPublisher = WitlyMadeUp.serverThatStopsAnswering
        return clientProxy
    }
}

/// The same with a name that is too long for the bar.
final class WitlyMadeUpChatUnreachableLongNameScreen: WitlyMadeUpChatUnreachableScreen {
    override class var name: String {
        "chat_unreachable_long_name"
    }
    
    override var chat: WitlyMadeUp.Chat {
        let chat = WitlyMadeUp.chats[0]
        return .init(id: chat.id, name: "Priya Karaoke-Champion of the Whole Street", platform: chat.platform, people: chat.people, messages: chat.messages)
    }
}

/// Chats are being caught up on, from the second second and for ever.
final class WitlyMadeUpChatSyncingScreen: WitlyMadeUpChatScreen {
    override class var name: String {
        "chat_syncing"
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let loading = CurrentValueSubject<ClientProxyLoadingState, Never>(.notLoading)
        clientProxy.loadingStatePublisher = loading.asCurrentValuePublisher()
        Task {
            try? await Task.sleep(for: .seconds(2))
            loading.send(.loading)
        }
        return clientProxy
    }
}
#endif
