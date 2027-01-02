//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// One bridge row of `GET /bridges` after tolerant decoding. A row never fails the whole list: what the app
/// can and can't say about each row is decided here, and absence is only ever concluded from a list in which
/// every row could be attributed to a service.
nonisolated struct WitlyBridgeList: Sendable, Decodable, Equatable {
    enum Entry: Sendable, Equatable {
        /// No readable service ID: it could belong to any platform, so it makes absence unprovable.
        case unidentifiable
        /// A readable service ID that this app doesn't manage (e.g. `messenger`): safe to ignore.
        case unsupportedService
        /// A WhatsApp/Instagram/Slack row; `nil` when its fields are missing or hold values this app doesn't know.
        case platform(WitlyPlatform, WitlyBridgeRow?)
    }
    
    let entries: [Entry]
    
    init(entries: [Entry]) {
        self.entries = entries
    }
    
    /// Accepts a bare array or `{"bridges": [...]}`; anything else is not an authoritative list and throws.
    init(from decoder: Decoder) throws {
        if let rows = try? [RowDecoder](from: decoder) {
            entries = rows.map(\.entry)
        } else {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            entries = try container.decode([RowDecoder].self, forKey: .bridges).map(\.entry)
        }
    }
    
    private enum CodingKeys: String, CodingKey {
        case bridges
    }
    
    private struct RowDecoder: Decodable {
        let entry: Entry
        
        init(from decoder: Decoder) throws {
            guard let container = try? decoder.container(keyedBy: WitlyBridgeRow.CodingKeys.self),
                  let service = try? container.decode(String.self, forKey: .service),
                  !service.isEmpty else {
                entry = .unidentifiable
                return
            }
            
            guard let platform = WitlyPlatform.allCases.first(where: { $0.service.rawValue == service }) else {
                entry = .unsupportedService
                return
            }
            
            entry = .platform(platform, WitlyBridgeRow(container: container))
        }
    }
}

/// The backend's four status dimensions for one bridge, parsed strictly: an unknown value is a malformed
/// row, never a guess.
nonisolated struct WitlyBridgeRow: Sendable, Equatable {
    enum Deploy: String, Sendable {
        case provisioning = "PROVISIONING"
        case ready = "READY"
        case error = "ERROR"
        case deleting = "DELETING"
        case deleted = "DELETED"
    }
    
    enum Registration: String, Sendable {
        case pending = "PENDING"
        case registered = "REGISTERED"
        case error = "ERROR"
    }
    
    enum Login: String, Sendable {
        case loggedOut = "LOGGED_OUT"
        case loggingIn = "LOGGING_IN"
        case connected = "CONNECTED"
        case disconnected = "DISCONNECTED"
        case error = "ERROR"
    }
    
    let deploy: Deploy
    let registration: Registration
    let login: Login
    let remote: BridgeRemoteState
    /// `nil` when an older backend doesn't report it: freshness is then unproven, not assumed.
    let statusStale: Bool?
    /// The server saw older messages being imported recently. `false` when unknown or not reported.
    var backfilling = false
    /// `nil` when it isn't reported.
    var id: String?
    
    /// The server can show no account was ever linked: a linked bridge leaves `NOT_PROVISIONED` for good.
    var isNeverLinked: Bool {
        login == .loggedOut && remote == .notProvisioned
    }
    
    enum CodingKeys: String, CodingKey {
        case service
        case deployStatus = "deploy_status"
        case registrationStatus = "registration_status"
        case loginStatus = "login_status"
        case remoteState = "remote_state"
        case statusStale = "status_stale"
        case backfilling
        case id = "bridge_id"
    }
    
    init(deploy: Deploy, registration: Registration, login: Login, remote: BridgeRemoteState, statusStale: Bool?,
         backfilling: Bool = false, id: String? = nil) {
        self.deploy = deploy
        self.registration = registration
        self.login = login
        self.remote = remote
        self.statusStale = statusStale
        self.backfilling = backfilling
        self.id = id
    }
    
    init?(container: KeyedDecodingContainer<CodingKeys>) {
        guard let deploy = (try? container.decode(String.self, forKey: .deployStatus)).flatMap(Deploy.init(rawValue:)),
              let registration = (try? container.decode(String.self, forKey: .registrationStatus)).flatMap(Registration.init(rawValue:)),
              let login = (try? container.decode(String.self, forKey: .loginStatus)).flatMap(Login.init(rawValue:)),
              let remote = (try? container.decode(String.self, forKey: .remoteState)).flatMap(BridgeRemoteState.init(rawValue:)) else {
            return nil
        }
        
        self.init(deploy: deploy,
                  registration: registration,
                  login: login,
                  remote: remote,
                  statusStale: try? container.decodeIfPresent(Bool.self, forKey: .statusStale),
                  backfilling: (try? container.decodeIfPresent(Bool.self, forKey: .backfilling)) ?? false,
                  id: try? container.decodeIfPresent(String.self, forKey: .id))
    }
}

extension WitlyBridgeList {
    /// The status of every managed platform from one list. A platform is `notConfigured` only when the list
    /// has no row for it and every row in the list could be attributed; a duplicated, malformed or
    /// contradictory row never claims a state.
    func statuses() -> [WitlyPlatform: WitlyPlatformStatus] {
        let isAbsenceProvable = !entries.contains(.unidentifiable)
        
        var result: [WitlyPlatform: WitlyPlatformStatus] = [:]
        for platform in WitlyPlatform.allCases {
            var rows: [WitlyBridgeRow?] = []
            for case .platform(let rowPlatform, let row) in entries where rowPlatform == platform {
                rows.append(row)
            }
            
            let status: WitlyPlatformStatus = switch rows.count {
            case 0: isAbsenceProvable ? .notConfigured : .unknown
            case 1: rows[0].map { WitlyPlatformStatus(row: $0) } ?? .unknown
            default: .unknown
            }
            result[platform] = status
        }
        return result
    }
    
    /// The ID of each app's bridge, for apps with exactly one.
    func bridgeIDs() -> [WitlyPlatform: String] {
        var rows: [WitlyPlatform: [WitlyBridgeRow?]] = [:]
        for case .platform(let platform, let row) in entries {
            rows[platform, default: []].append(row)
        }
        return rows.compactMapValues { $0.count == 1 ? $0[0]?.id : nil }
    }
    
    /// Apps that are disconnected or whose setup did not finish. Anything unknown is not counted.
    var needsYouCount: Int {
        statuses().values.count { $0 == .disconnected || $0 == .needsAttention }
    }
    
    /// Apps that failed after they had been linked. Nothing is wrong with the user's account.
    func failedLinkedPlatforms() -> Set<WitlyPlatform> {
        let statuses = statuses()
        var result: Set<WitlyPlatform> = []
        for case .platform(let platform, let row?) in entries where statuses[platform] == .needsAttention && !row.isNeverLinked {
            result.insert(platform)
        }
        return result
    }
    
    /// Apps that are set up and that the server knows were never linked, also while a first sign-in is open or after it was left.
    /// An older server, and a row from before the server kept this, says `LOGGED_OUT` instead, which doesn't tell.
    func neverLinkedPlatforms() -> Set<WitlyPlatform> {
        let statuses = statuses()
        var result: Set<WitlyPlatform> = []
        for case .platform(let platform, let row?) in entries where statuses[platform] == .readyToLink && row.remote == .notProvisioned {
            result.insert(platform)
        }
        return result
    }
    
    /// Apps whose setup failed and that were never linked. Slack is never set up again from the app.
    func retryableSetupPlatforms() -> Set<WitlyPlatform> {
        let statuses = statuses()
        var result: Set<WitlyPlatform> = []
        for case .platform(let platform, let row?) in entries
            where platform != .slack && statuses[platform] == .needsAttention && row.isNeverLinked {
            result.insert(platform)
        }
        return result
    }
}

/// The part of `GET /bridges/{service}/login` that says who is logged in. Nothing else is decoded: the
/// response also carries internal fields, and none of it may be logged or stored.
nonisolated struct WitlyBridgeLogins: Sendable, Decodable {
    struct Login: Sendable, Decodable {
        var name: String?
        var profile: Profile?
    }
    
    struct Profile: Sendable, Decodable {
        var phone: String?
        var username: String?
    }
    
    let logins: [Login]
    
    /// One line per account that has something usable to show.
    func accounts(for platform: WitlyPlatform) -> [String] {
        logins.compactMap { login in
            let value: String? = switch platform {
            case .whatsapp: login.profile?.phone.nonEmpty ?? login.name.nonEmpty
            case .instagram: login.profile?.username.nonEmpty.map { "@\($0)" }
            case .slack: login.name.nonEmpty
            }
            return value
        }
    }
}

private extension String? {
    nonisolated var nonEmpty: String? {
        flatMap { $0.isEmpty ? nil : $0 }
    }
}
