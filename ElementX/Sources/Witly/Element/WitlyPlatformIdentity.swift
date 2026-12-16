//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The messaging platform a room is bridged from. `unknown` covers native Matrix rooms and every room
/// whose provenance can't be proven from local room info.
nonisolated enum WitlyPlatformIdentity: String, CaseIterable, Hashable, Sendable {
    case whatsapp
    case instagram
    case slack
    case unknown
    
    /// The platforms offered in the inbox filter.
    static let selectable: [WitlyPlatformIdentity] = [.whatsapp, .instagram, .slack]
    
    /// Brand name; nil for `unknown`, which is never labelled.
    var displayName: String? {
        switch self {
        case .whatsapp: "WhatsApp"
        case .instagram: "Instagram"
        case .slack: "Slack"
        case .unknown: nil
        }
    }
    
    /// Approved brand mark in the asset catalog; nil for `unknown`.
    var assetName: String? {
        switch self {
        case .whatsapp: "WitlyWhatsAppMark"
        case .instagram: "WitlyInstagramMark"
        case .slack: "WitlySlackMark"
        case .unknown: nil
        }
    }
    
    /// Base bridge-bot localpart AGChat registers on the user's homeserver for each platform. Bridges created
    /// before per-bridge bots use it as-is; newer ones append `-<8 lowercase hex>` (see `isBotLocalpart`).
    private var botLocalpart: String? {
        switch self {
        case .whatsapp: "whatsappbot"
        case .instagram: "instagrambot"
        case .slack: "slackbot"
        case .unknown: nil
        }
    }
    
    /// Classifies a room from local `RoomInfo` fields only (no display name, avatar, members or events).
    ///
    /// mautrix bridgev2 creates portal rooms with its bot and lists that bot in `io.element.functional_members`,
    /// while management rooms are bot-created without the marker. So a platform is only reported when the same
    /// exact same-homeserver bot ID is both a creator and a service member, the room isn't a space and no other
    /// platform's bot shows up in either list. Absent, legacy or pending data stays `unknown`.
    static func classify(creators: [String], serviceMembers: [String], isSpace: Bool, ownUserID: String) -> WitlyPlatformIdentity {
        guard !isSpace, let server = server(of: ownUserID) else { return .unknown }
        
        let candidates = allCases.filter { $0 != .unknown }
        let evidence = candidates.filter { platform in
            !platform.botIDs(in: creators, server: server).isEmpty || !platform.botIDs(in: serviceMembers, server: server).isEmpty
        }
        
        guard evidence.count == 1, let platform = evidence.first,
              !platform.botIDs(in: creators, server: server).isDisjoint(with: platform.botIDs(in: serviceMembers, server: server))
        else {
            return .unknown
        }
        
        return platform
    }
    
    /// True when this platform's exact same-homeserver bot is a creator or a service member. Deliberately weaker
    /// than `classify`, for callers that must fail safe on partial evidence.
    func hasBotEvidence(creators: [String], serviceMembers: [String], ownUserID: String) -> Bool {
        guard let server = Self.server(of: ownUserID) else { return false }
        return !botIDs(in: creators, server: server).isEmpty || !botIDs(in: serviceMembers, server: server).isEmpty
    }
    
    /// True for this platform's bot localpart: `<service>bot` (older bridges) or `<service>bot-<8 lowercase hex>`
    /// (one bot per bridge, so a recreated bridge never reuses the old bot's cross-signing keys).
    func isBotLocalpart(_ localpart: String) -> Bool {
        guard let base = botLocalpart else { return false }
        if localpart == base {
            return true
        }
        guard localpart.hasPrefix(base + "-") else { return false }
        let suffix = localpart.dropFirst(base.count + 1)
        return suffix.count == 8 && suffix.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }
    
    private func botIDs(in userIDs: [String], server: String) -> Set<String> {
        Set(userIDs.filter { id in
            guard Self.server(of: id) == server, let colonIndex = id.firstIndex(of: ":") else { return false }
            return isBotLocalpart(String(id[id.index(after: id.startIndex)..<colonIndex]))
        })
    }
    
    static func server(of userID: String) -> String? {
        guard userID.hasPrefix("@"), let colonIndex = userID.firstIndex(of: ":") else { return nil }
        let server = userID[userID.index(after: colonIndex)...]
        return server.isEmpty ? nil : String(server)
    }
}
