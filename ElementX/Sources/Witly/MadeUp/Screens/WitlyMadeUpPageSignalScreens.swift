//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation

// You and Ask Witly while something is wrong with the connection. Start them with `WITLY_BAR=1`, and with `WITLY_BOARD=1` or `WITLY_ASK=1`.

/// You without a connection.
class WitlyMadeUpSettingsOfflineScreen: WitlyMadeUpSettingsScreen {
    override class var name: String {
        "settings_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// The same until the connection is back.
final class WitlyMadeUpSettingsOfflineBackScreen: WitlyMadeUpSettingsOfflineScreen {
    override class var name: String {
        "settings_offline_back"
    }
    
    override var network: CurrentValuePublisher<NetworkMonitorReachability, Never> {
        WitlyMadeUp.networkThatComesBack
    }
}

/// The iPhone has a connection, but the server stops answering.
final class WitlyMadeUpSettingsUnreachableScreen: WitlyMadeUpSettingsScreen {
    override class var name: String {
        "settings_unreachable"
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.homeserverReachabilityPublisher = WitlyMadeUp.serverThatStopsAnswering
        return clientProxy
    }
}

/// Ask Witly without a connection.
class WitlyMadeUpAskTabOfflineScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askTab_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// The same until the connection is back.
final class WitlyMadeUpAskTabOfflineBackScreen: WitlyMadeUpAskTabOfflineScreen {
    override class var name: String {
        "askTab_offline_back"
    }
    
    override var network: CurrentValuePublisher<NetworkMonitorReachability, Never> {
        WitlyMadeUp.networkThatComesBack
    }
}

/// The iPhone has a connection, but the server stops answering.
final class WitlyMadeUpAskTabUnreachableScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askTab_unreachable"
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.homeserverReachabilityPublisher = WitlyMadeUp.serverThatStopsAnswering
        return clientProxy
    }
}
#endif
