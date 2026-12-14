//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

enum WitlyPlatform: CaseIterable, Identifiable, Equatable {
    case whatsapp
    case instagram
    
    var id: Self {
        self
    }
    
    var name: String {
        switch self {
        case .whatsapp: "WhatsApp"
        case .instagram: "Instagram"
        }
    }
    
    var markAssetName: String {
        switch self {
        case .whatsapp: "WitlyWhatsAppMark"
        case .instagram: "WitlyInstagramMark"
        }
    }
    
    var service: BridgeService {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        }
    }
    
    var connectPlatform: WitlyConnectPlatform {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        }
    }
}

/// What the app can honestly say about one platform. `unknown` is the stable answer whenever the backend
/// couldn't confirm a fresh state (stale, unreachable, failed or still setting up) — it never implies an
/// outage or a logout.
enum WitlyPlatformStatus: Equatable {
    case checking
    case notConfigured
    /// A valid bridge exists but nothing is linked yet: connecting must not create it again.
    case readyToLink
    case connected
    /// Linked before, now signed out or revoked.
    case loggedOut
    case unknown
    
    init(bridge: BridgeStatusResponse?) {
        guard let bridge else {
            self = .notConfigured
            return
        }
        
        // Only a fresh answer is trusted; a missing flag (older backend) counts as not fresh.
        guard bridge.statusStale == false else {
            self = .unknown
            return
        }
        
        let isLinked = bridge.loginStatus == "CONNECTED"
        switch bridge.remoteState {
        case .notProvisioned:
            if isLinked {
                self = .unknown
            } else {
                self = bridge.isReadyForLogin ? .readyToLink : .notConfigured
            }
        case .loggedOut, .badCredentials:
            self = bridge.isReadyForLogin ? .loggedOut : .unknown
        case .connected, .backfilling, .transientDisconnect:
            self = bridge.isReadyForLogin && isLinked ? .connected : .unknown
        }
    }
    
    /// A bridge row exists on the server, so connecting must reuse it rather than `POST` a new one.
    var hasExistingBridge: Bool {
        switch self {
        case .readyToLink, .loggedOut, .connected: true
        case .checking, .notConfigured, .unknown: false
        }
    }
}

/// Progress of a permanent removal, shown on the row of the platform being removed only.
enum WitlyPlatformRemoval: Equatable {
    case idle
    case removing
    /// The server accepted the request (202) but hasn't finished: not a success yet.
    case queued
    case failed
    /// Confirmed by a `204` or by an independent status check.
    case removed
}

struct WitlyPlatformRow: Equatable, Identifiable {
    let platform: WitlyPlatform
    var status: WitlyPlatformStatus = .checking
    var removal: WitlyPlatformRemoval = .idle
    
    var id: WitlyPlatform {
        platform
    }
}

struct WitlyPlatformsViewState: BindableState {
    var rows = WitlyPlatform.allCases.map { WitlyPlatformRow(platform: $0) }
    var bindings = WitlyPlatformsViewStateBindings()
}

struct WitlyPlatformsViewStateBindings {
    /// The platform whose removal is awaiting the user's explicit confirmation.
    var platformPendingRemoval: WitlyPlatform?
}

enum WitlyPlatformsViewAction {
    case refresh
    case connect(WitlyPlatform)
    case requestRemoval(WitlyPlatform)
    case confirmRemoval(WitlyPlatform)
    case cancelRemoval
}

enum WitlyPlatformsViewModelAction {
    /// Start the existing connect login for `platform`; `reusingExistingBridge` skips creating a bridge.
    case connect(WitlyPlatform, reusingExistingBridge: Bool)
}
