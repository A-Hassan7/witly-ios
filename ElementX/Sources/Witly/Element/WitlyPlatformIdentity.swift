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
    
    /// Exact bridge-bot localpart AGChat registers on the user's homeserver for each platform.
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
            guard let botID = platform.botID(server: server) else { return false }
            return creators.contains(botID) || serviceMembers.contains(botID)
        }
        
        guard evidence.count == 1, let platform = evidence.first, let botID = platform.botID(server: server),
              creators.contains(botID), serviceMembers.contains(botID)
        else {
            return .unknown
        }
        
        return platform
    }
    
    /// True when this platform's exact same-homeserver bot is a creator or a service member. Deliberately weaker
    /// than `classify`, for callers that must fail safe on partial evidence.
    func hasBotEvidence(creators: [String], serviceMembers: [String], ownUserID: String) -> Bool {
        guard let server = Self.server(of: ownUserID), let botID = botID(server: server) else { return false }
        return creators.contains(botID) || serviceMembers.contains(botID)
    }
    
    private func botID(server: String) -> String? {
        botLocalpart.map { "@\($0):\(server)" }
    }
    
    static func server(of userID: String) -> String? {
        guard userID.hasPrefix("@"), let colonIndex = userID.firstIndex(of: ":") else { return nil }
        let server = userID[userID.index(after: colonIndex)...]
        return server.isEmpty ? nil : String(server)
    }
}
