//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

nonisolated enum WitlyPlatform: CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case whatsapp
    case instagram
    case slack
    
    var id: Self {
        self
    }
    
    var name: String {
        switch self {
        case .whatsapp: "WhatsApp"
        case .instagram: "Instagram"
        case .slack: "Slack"
        }
    }
    
    var markAssetName: String {
        switch self {
        case .whatsapp: "WitlyWhatsAppMark"
        case .instagram: "WitlyInstagramMark"
        case .slack: "WitlySlackMark"
        }
    }
    
    /// The same app as the chats name it.
    var identity: WitlyPlatformIdentity {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        case .slack: .slack
        }
    }
    
    var service: BridgeService {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        case .slack: .slack
        }
    }
    
    /// What names the logged-in account on the app's own page.
    var accountLabel: String {
        switch self {
        case .whatsapp: "Phone number"
        case .instagram: "Username"
        case .slack: "Workspace"
        }
    }
    
    /// The platforms Settings may offer Connect/Reconnect for. Slack's pilot sign-in is opt-in per build.
    static func connectable(isSlackLoginEnabled: Bool) -> Set<WitlyPlatform> {
        isSlackLoginEnabled ? [.whatsapp, .instagram, .slack] : [.whatsapp, .instagram]
    }
    
    @MainActor var connectPlatform: WitlyConnectPlatform {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        case .slack: .slack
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
    /// Connected while the bridge is still importing history. Never means the import is done.
    case connectedImportingHistory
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
        // An older server reports LOGGED_OUT both before a first login and after a remote logout, and still does for older rows, so
        // (.loggedOut, .loggedOut) can't prove a previous link; `WitlyAppsReport.status` adds that from the chats on the phone.
        // .notProvisioned proves that there was none: `neverLinkedPlatforms()`.
        case (.notProvisioned, .loggedOut), (.notProvisioned, .loggingIn),
             (.loggedOut, .loggedOut), (.loggedOut, .loggingIn):
            self = .readyToLink
        // Only an account that was linked can have bad credentials. While the user signs in to it again, or after leaving that
        // sign-in, it is still stopped. A first sign-in is one of those above.
        case (.loggedOut, .disconnected), (.badCredentials, .loggedOut), (.badCredentials, .disconnected), (.badCredentials, .loggingIn):
            self = .disconnected
        case (.connected, .connected):
            self = row.backfilling ? .connectedImportingHistory : .connected
        case (.backfilling, .connected):
            self = .connectedImportingHistory
        case (.transientDisconnect, .connected):
            self = .interrupted
        default:
            self = .unknown
        }
    }
    
    /// A bridge row exists on the server, so connecting must reuse it rather than `POST` a new one.
    var hasExistingBridge: Bool {
        switch self {
        case .readyToLink, .disconnected, .connected, .connectedImportingHistory, .interrupted: true
        case .checking, .notConfigured, .settingUp, .needsAttention, .removing, .unknown: false
        }
    }
    
    /// Known to have nobody logged in. A stopped app may still have its account, so its page asks, and `unknown` says nothing either way.
    var hasNoAccount: Bool {
        self == .notConfigured || self == .readyToLink
    }
    
    /// The account is linked and syncing, whether or not older history is still being imported.
    var isConnected: Bool {
        self == .connected || self == .connectedImportingHistory
    }
    
    /// A stopped app doesn't have to be connected again first.
    var allowsRemoval: Bool {
        isConnected || self == .disconnected
    }
    
    var allowsConnect: Bool {
        switch self {
        case .notConfigured, .readyToLink, .disconnected: true
        case .checking, .settingUp, .needsAttention, .connected, .connectedImportingHistory, .interrupted, .removing, .unknown: false
        }
    }
}

/// Which apps were just connected on this phone, so they read as still syncing even before the backend says so.
/// Kept in memory only: it is forgotten when the app closes. A page that asks changes as soon as an app is connected.
@Observable
final class WitlyRecentConnections {
    static let shared = WitlyRecentConnections(defaults: .standard)
    /// How long after connecting an app is shown as syncing, whatever the backend says about importing.
    static let syncingWindow: TimeInterval = 120
    
    private var connectedAt: [WitlyPlatform: Date] = [:]
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let defaults: UserDefaults?
    
    /// - Parameters:
    ///   - now: the time.
    ///   - defaults: where `WitlyReadMarksModel` keeps which apps have followed its switch, nil for nowhere.
    init(now: @escaping () -> Date = Date.init, defaults: UserDefaults? = nil) {
        self.now = now
        self.defaults = defaults
    }
    
    func record(_ platform: WitlyPlatform) {
        connectedAt[platform] = now()
        if let defaults {
            WitlyReadMarksModel.forgetOff(in: platform, defaults: defaults)
        }
    }
    
    func forget(_ platform: WitlyPlatform) {
        connectedAt[platform] = nil
    }
    
    /// Only replaces answers that can merely be lagging behind a login that just succeeded. A sign-out,
    /// failure or removal the server reports is always shown.
    func apply(to status: WitlyPlatformStatus, of platform: WitlyPlatform) -> WitlyPlatformStatus {
        guard let date = connectedAt[platform], now().timeIntervalSince(date) < Self.syncingWindow else { return status }
        return switch status {
        case .connected, .readyToLink, .unknown: .connectedImportingHistory
        default: status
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
    /// The setup failed and the server shows the app was never linked, so setting it up again loses nothing.
    var canRetrySetup = false
    
    var id: WitlyPlatform {
        platform
    }
}

struct WitlyPlatformsViewState: BindableState {
    var rows = WitlyPlatform.allCases.map { WitlyPlatformRow(platform: $0) }
    /// Platforms Connect/Reconnect may start for; others show their status and removal only.
    var connectablePlatforms = WitlyPlatform.connectable(isSlackLoginEnabled: false)
    /// The app whose own page is open.
    var detailPlatform: WitlyPlatform?
    /// Who is logged in to `detailPlatform`, and nobody once that app is known to have no account. Held only while its page is open:
    /// never stored or logged.
    var accounts: [String] = []
    var bindings = WitlyPlatformsViewStateBindings()
    
    /// Something on screen is expected to change by itself, so it's worth asking the server again. So is an app that couldn't be checked.
    var isWaitingForServer: Bool {
        rows.contains { row in
            row.removal == .queued || [.settingUp, .interrupted, .removing, .connectedImportingHistory, .unknown].contains(row.status)
        }
    }
}

struct WitlyPlatformsViewStateBindings {
    /// The platform whose removal is awaiting the user's explicit confirmation.
    var platformPendingRemoval: WitlyPlatform?
}

enum WitlyPlatformsViewAction {
    case refresh
    /// A background check while something is in progress.
    case poll
    case connect(WitlyPlatform)
    case retrySetup(WitlyPlatform)
    case openDetail(WitlyPlatform)
    /// In the redesign an app that isn't connected has a page too, with the button to connect it.
    case openPage(WitlyPlatform)
    case loadAccounts
    case detailClosed
    case requestRemoval(WitlyPlatform)
    case confirmRemoval(WitlyPlatform)
    case cancelRemoval
}

enum WitlyPlatformsViewModelAction {
    /// Start the existing connect login for `platform`; `reusingExistingBridge` skips creating a bridge.
    case connect(WitlyPlatform, reusingExistingBridge: Bool)
    /// Set a never-linked, failed bridge up again, then log in.
    case retrySetup(WitlyPlatform)
    case showDetail(WitlyPlatform)
    case closeDetail
}

/// What one app's row and page say: each state once, with a button only when there is something to do.
struct WitlyPlatformPresentation: Equatable {
    enum Tone: Equatable {
        case positive, warning, critical, neutral, progress
    }
    
    enum Action: Equatable {
        case connect, reconnect, retrySetup, refresh
        
        var title: String {
            switch self {
            case .connect: "Connect"
            case .reconnect: "Reconnect"
            case .retrySetup, .refresh: "Try again"
            }
        }
        
        func viewAction(for platform: WitlyPlatform) -> WitlyPlatformsViewAction {
            switch self {
            case .connect, .reconnect: .connect(platform)
            case .retrySetup: .retrySetup(platform)
            case .refresh: .refresh
            }
        }
    }
    
    let status: String
    let tone: Tone
    var note: String?
    var action: Action?
    
    init(row: WitlyPlatformRow, isConnectable: Bool) {
        let name = row.platform.name
        switch row.removal {
        case .removing:
            self.init(status: "Removing…", tone: .progress)
        case .queued:
            self.init(status: "Removing…", tone: .progress, note: "This can take a few minutes.")
        case .failed where row.status == .checking:
            self.init(status: UntranslatedL10n.screenWitlyPlatformsDescriptionChecking, tone: .progress)
        case .failed where row.status == .unknown:
            // Such as offline. What can be done depends on how the app is, so that comes first.
            self.init(status: "Couldn’t remove \(name)", tone: .critical, note: UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown, action: .refresh)
        case .failed:
            // A stopped app can still be connected again, which is also the way out if it can't be removed.
            self.init(status: "Couldn’t remove \(name)", tone: .critical, note: "Please try again.",
                      action: isConnectable && row.status == .disconnected ? .reconnect : nil)
        case .removed, .idle:
            if !isConnectable, row.status.allowsConnect {
                self.init(status: row.status == .disconnected ? "Disconnected" : "Not connected",
                          tone: row.status == .disconnected ? .warning : .neutral,
                          note: UntranslatedL10n.screenWitlyPlatformsDescriptionConnectUnavailable(name))
                return
            }
            switch row.status {
            case .checking:
                self.init(status: UntranslatedL10n.screenWitlyPlatformsDescriptionChecking, tone: .progress)
            case .notConfigured, .readyToLink:
                self.init(status: "Not connected", tone: .neutral, action: .connect)
            case .settingUp:
                self.init(status: "Setting up…", tone: .progress, note: "You can leave this screen.")
            case .needsAttention:
                if row.canRetrySetup, isConnectable {
                    self.init(status: "Setup didn’t finish", tone: .critical, action: .retrySetup)
                } else {
                    self.init(status: "Setup didn’t finish", tone: .critical, note: UntranslatedL10n.screenWitlyPlatformsFailed(name))
                }
            case .connected:
                self.init(status: "Connected", tone: .positive)
            case .connectedImportingHistory:
                self.init(status: UntranslatedL10n.screenWitlyPlatformsDescriptionConnectedImporting, tone: .progress,
                          note: UntranslatedL10n.screenWitlySyncingDuration)
            case .disconnected:
                self.init(status: "Disconnected", tone: .warning, action: .reconnect)
            case .interrupted:
                self.init(status: "Reconnecting…", tone: .progress,
                          note: UntranslatedL10n.screenWitlyPlatformsDescriptionInterrupted)
            case .removing:
                self.init(status: "Removing…", tone: .progress)
            case .unknown:
                self.init(status: UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown, tone: .neutral, action: .refresh)
            }
        }
    }
    
    private init(status: String, tone: Tone, note: String? = nil, action: Action? = nil) {
        self.status = status
        self.tone = tone
        self.note = note
        self.action = action
    }
}
