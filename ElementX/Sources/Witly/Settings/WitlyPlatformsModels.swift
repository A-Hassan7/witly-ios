//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated enum WitlyPlatform: CaseIterable, Identifiable, Equatable, Hashable, Sendable {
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
    
    @MainActor var connectPlatform: WitlyConnectPlatform {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        }
    }
}

/// What the app can honestly say about one platform. Only a fresh, valid list with no row for the platform
/// yields `notConfigured`; every other uncertainty is `unknown` (or a more specific present state), and none
/// of them implies an outage or a sign-out.
nonisolated enum WitlyPlatformStatus: Equatable, Sendable {
    case checking
    /// Authoritative absence: the platform was never set up, or its removal is complete.
    case notConfigured
    /// A bridge row exists but is still being deployed or registered.
    case settingUp
    /// A bridge row exists but its deployment or registration failed.
    case needsAttention
    /// A valid bridge exists but no account is linked yet: connecting must not create it again.
    case readyToLink
    case connected
    /// Linked before, now disconnected (signed out or credentials revoked).
    case disconnected
    /// Linked, but the remote connection is temporarily down. Not a sign-out.
    case interrupted
    /// The server is removing this platform.
    case removing
    /// Stale, malformed, duplicated, contradictory or unreachable: nothing can be claimed.
    case unknown
    
    /// Maps one bridge row. Health-derived states need a fresh answer (a missing flag counts as not fresh);
    /// combinations the backend never produces are `unknown` rather than interpreted.
    init(row: WitlyBridgeRow) {
        switch row.deploy {
        case .deleting:
            self = .removing
            return
        case .deleted:
            self = .notConfigured
            return
        case .provisioning:
            self = .settingUp
            return
        case .error:
            self = .needsAttention
            return
        case .ready:
            break
        }
        
        switch row.registration {
        case .pending:
            self = .settingUp
            return
        case .error:
            self = .needsAttention
            return
        case .registered:
            break
        }
        
        guard row.statusStale == false else {
            self = .unknown
            return
        }
        
        switch (row.remote, row.login) {
        // The bridge reports LOGGED_OUT both before a first login and after a remote logout, so
        // (.loggedOut, .loggedOut) can't prove a previous link; the view model adds that from what it saw.
        case (.notProvisioned, .loggedOut), (.notProvisioned, .loggingIn),
             (.loggedOut, .loggedOut), (.loggedOut, .loggingIn):
            self = .readyToLink
        case (.loggedOut, .disconnected), (.badCredentials, .loggedOut), (.badCredentials, .disconnected):
            self = .disconnected
        case (.connected, .connected), (.backfilling, .connected):
            self = .connected
        case (.transientDisconnect, .connected):
            self = .interrupted
        default:
            self = .unknown
        }
    }
    
    /// A bridge row exists on the server, so connecting must reuse it rather than `POST` a new one.
    var hasExistingBridge: Bool {
        switch self {
        case .readyToLink, .disconnected, .connected, .interrupted: true
        case .checking, .notConfigured, .settingUp, .needsAttention, .removing, .unknown: false
        }
    }
    
    var allowsConnect: Bool {
        switch self {
        case .notConfigured, .readyToLink, .disconnected: true
        case .checking, .settingUp, .needsAttention, .connected, .interrupted, .removing, .unknown: false
        }
    }
}

/// Progress of a permanent removal, shown on the row of the platform being removed only.
nonisolated enum WitlyPlatformRemoval: Equatable, Sendable {
    case idle
    case removing
    /// The server accepted the request (202) but hasn't finished: not a success yet.
    case queued
    case failed
    /// Confirmed by a `204` or by a later fresh status that shows the platform gone.
    case removed
    
    /// Sent but unconfirmed: conflicting actions on the platform wait.
    var isInFlight: Bool {
        self == .removing || self == .queued
    }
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
