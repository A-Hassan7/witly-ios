//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Recognises Matrix user IDs belonging to mautrix bridge ghosts (remote-contact puppets), so
/// bridge-specific crypto/verification quirks can be told apart from genuine Matrix-native issues.
/// Centralised here rather than scattered `hasPrefix("@whatsapp_")` checks, so adding Meta/
/// Telegram support later is a one-line addition to `ghostLocalpartPrefixes`.
nonisolated enum WitlyBridgeIdentity {
    /// Localpart prefixes mautrix bridges assign to their ghost users, taken from each bridge's
    /// `appservice.username_template` config (e.g. `infrastructure/bridges/whatsapp/config.yaml`'s
    /// `username_template: whatsapp_{{.}}`). Mirrors the equivalent classifier on web
    /// (`client/witly-web/apps/web/src/matrix/platformDetection.ts`'s `GHOST_PREFIXES`).
    private static let ghostLocalpartPrefixes = ["whatsapp_", "instagram_", "slack_"]
    
    /// True if `userID` (a full `@localpart:server` Matrix ID) is a recognised bridge ghost.
    static func isBridgeGhost(userID: String) -> Bool {
        guard let localpart = localpart(of: userID) else { return false }
        return ghostLocalpartPrefixes.contains { localpart.hasPrefix($0) }
    }
    
    /// The app that somebody with this `userID` is from, `unknown` if the ID doesn't say.
    static func platform(ofGhost userID: String) -> WitlyPlatformIdentity {
        guard let localpart = localpart(of: userID) else { return .unknown }
        return WitlyPlatformIdentity.selectable.first { localpart.hasPrefix("\($0.rawValue)_") } ?? .unknown
    }
    
    /// True if `userID` is a recognised bridge bot account (e.g. `@whatsappbot:<server>` or `@whatsappbot-1a2b3c4d:<server>`), which —
    /// like ghosts — actually owns the megolm session for every message the bridge relays, including
    /// the double-puppeted messages it sends on behalf of the logged-in Witly user.
    static func isBridgeBot(userID: String) -> Bool {
        guard let localpart = localpart(of: userID) else { return false }
        return WitlyPlatformIdentity.selectable.contains { $0.isBotLocalpart(String(localpart)) }
    }
    
    /// The app that a person or a bridge's bot is from, `unknown` if the ID doesn't say.
    static func platform(ofBridge userID: String) -> WitlyPlatformIdentity {
        guard let localpart = localpart(of: userID) else { return .unknown }
        return WitlyPlatformIdentity.selectable.first { $0.isBotLocalpart(String(localpart)) } ?? platform(ofGhost: userID)
    }
    
    /// Only a bot on the user's own server is one of theirs. Anybody can take such a name on another server.
    static func isOwnBridgeBot(_ userID: String, ownUserID: String) -> Bool {
        isOnOwnServer(userID, ownUserID: ownUserID) && isBridgeBot(userID: userID)
    }
    
    static func isOnOwnServer(_ userID: String, ownUserID: String) -> Bool {
        guard let server = WitlyPlatformIdentity.server(of: ownUserID) else { return false }
        return WitlyPlatformIdentity.server(of: userID) == server
    }
    
    /// True if `userID` is any recognised bridge-owned identity (ghost or bot).
    static func isBridgeIdentity(userID: String) -> Bool {
        isBridgeGhost(userID: userID) || isBridgeBot(userID: userID)
    }
    
    /// True for everybody whose name comes from a bridge. Also for Messenger, which isn't in the lists above until it is switched on.
    static func isFromAnotherApp(userID: String) -> Bool {
        isBridgeIdentity(userID: userID) || hasPlaceholderName(userID)
    }
    
    /// True if any of `memberIDs` (a room's member list) is a recognised bridge identity — i.e.
    /// this room is managed by a mautrix bridge. Intended to be computed once per room (e.g. from
    /// the room's member list) rather than re-derived per timeline item.
    static func isBridgedRoom(memberIDs: some Sequence<String>) -> Bool {
        memberIDs.contains { isBridgeIdentity(userID: $0) }
    }
    
    // MARK: - People without a name
    
    /// What the bridges of Instagram and Messenger call somebody who has neither a name nor a user name, the last word of their
    /// `displayname_template` (`infrastructure/bridges/instagram/config.yaml`). It isn't translated.
    private static let placeholderName = "Unknown user"
    private static let placeholderLocalpartPrefixes = ["instagram_", "messenger_"]
    
    /// The name, or nil if the bridge made it up. Somebody on Matrix may call themselves so, and then it is their name, as it is that
    /// of a chat whose own ID is given.
    static func knownName(_ name: String?, of userID: String) -> String? {
        guard name?.trimmingCharacters(in: .whitespacesAndNewlines) == placeholderName, hasPlaceholderName(userID) else { return name }
        return nil
    }
    
    /// True if the person's bridge has a name for people without one.
    private static func hasPlaceholderName(_ userID: String) -> Bool {
        guard let localpart = localpart(of: userID) else { return false }
        return placeholderLocalpartPrefixes.contains { localpart.hasPrefix($0) }
    }
    
    private static func localpart(of userID: String) -> Substring? {
        guard userID.hasPrefix("@"), let colonIndex = userID.firstIndex(of: ":") else {
            return nil
        }
        return userID[userID.index(after: userID.startIndex)..<colonIndex]
    }
}
