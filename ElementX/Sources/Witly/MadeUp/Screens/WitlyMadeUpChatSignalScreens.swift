//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation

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
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.unreachable)
        Task {
            try? await Task.sleep(for: .seconds(WitlyMadeUp.laterDelay))
            network.send(.reachable)
        }
        return network.asCurrentValuePublisher()
    }
}

/// The iPhone has a connection, but the server doesn't answer.
final class WitlyMadeUpChatUnreachableScreen: WitlyMadeUpChatScreen {
    override class var name: String {
        "chat_unreachable"
    }
    
    override var showsMessages: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.homeserverReachabilityPublisher = .init(.unreachable)
        return clientProxy
    }
}
#endif
