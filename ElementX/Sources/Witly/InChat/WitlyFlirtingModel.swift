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
        /// This app was connected, and has to be again.
        case stopped(app: String)
        /// They arrive only from an app that is connected. Not promised while that isn't known, or its setup didn't finish.
        case noChats(willArrive: Bool)
    }
    
    private(set) var chats: [WitlyKnowsChat]
    
    /// Nil until it is known, so that nobody with an app is asked to connect their first one.
    var empty: Empty? {
        guard chats.isEmpty, let state = apps.state else { return nil }
        return switch state.kind {
        case .connectFirst: .connectFirst
        case .disconnected: .stopped(app: state.platform.name)
        case .setupUnfinished, .unknown: .noChats(willArrive: false)
        case .bringingIn, .reconnecting, .connected: .noChats(willArrive: true)
        }
    }
    
    @ObservationIgnored private let currentChats: () -> [WitlyKnowsChat]
    @ObservationIgnored private let interval: Duration
    private let apps: WitlyEmptyInbox
    
    init(chats: @escaping () -> [WitlyKnowsChat], apps: WitlyEmptyInbox, interval: Duration = .seconds(2)) {
        self.chats = chats()
        currentChats = chats
        self.apps = apps
        self.interval = interval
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
}
