//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// The chats on "Flirting", and what the page says while there are none.
@Observable
final class WitlyFlirtingModel {
    enum Empty: Equatable {
        /// No app is connected.
        case connectFirst
        case stopped(WitlyStoppedApps)
        /// They arrive only from an app that is connected. Not promised while that isn't known, or its setup didn't finish.
        case noChats(willArrive: Bool)
        
        /// What the button opens on top of Connected apps, as on Chats: the sign-in of the app that stopped. With several, or
        /// none, it is only the list.
        var step: WitlyConnectedAppsStep? {
            guard case .stopped(let stopped) = self, case .reconnect(let app) = stopped.action else { return nil }
            return .reconnect(app)
        }
    }
    
    private(set) var chats: [WitlyKnowsChat]
    
    /// Nil until it is known, so that nobody with an app is asked to connect their first one.
    var empty: Empty? {
        guard chats.isEmpty, let state = apps.state else { return nil }
        // As on Chats without chats, an app that stopped comes first, whatever the others do.
        if let stopped = WitlyStoppedApps(WitlyPlatform.allCases.filter { state.kinds[$0] == .disconnected }) {
            return .stopped(stopped)
        }
        let kinds = Set(state.kinds.values)
        if !kinds.isDisjoint(with: [.connected, .bringingIn, .reconnecting]) {
            return .noChats(willArrive: true)
        }
        return kinds.isDisjoint(with: [.setupUnfinished, .unknown]) ? .connectFirst : .noChats(willArrive: false)
    }
    
    @ObservationIgnored private let currentChats: () -> [WitlyKnowsChat]
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let appsInterval: Duration
    private let apps: WitlyEmptyInbox
    
    init(chats: @escaping () -> [WitlyKnowsChat], apps: WitlyEmptyInbox, interval: Duration = .seconds(2), appsInterval: Duration = .seconds(10)) {
        self.chats = chats()
        currentChats = chats
        self.apps = apps
        self.interval = interval
        self.appsInterval = appsInterval
    }
    
    /// Shows the first chats as they arrive, until the task is cancelled. They are on the phone, so this asks no server.
    func waitForChats() async {
        chats = currentChats()
        while chats.isEmpty, !Task.isCancelled {
            try? await Task.sleep(for: interval)
            chats = currentChats()
        }
    }
    
    func loadApps() async {
        guard chats.isEmpty else { return }
        await apps.load()
    }
    
    /// Asks again while an app's state isn't known, as without a connection, until the task is cancelled.
    func keepAppsCurrent() async {
        await loadApps()
        while chats.isEmpty, !Task.isCancelled {
            try? await Task.sleep(for: appsInterval)
            if !Task.isCancelled, apps.state?.kinds.values.contains(.unknown) != false {
                await loadApps()
            }
        }
    }
}
