//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What Element's three pages that report say about where a report goes, and the switch of the one about a chat.
enum WitlyReportWords {
    /// - Parameter roomID: the chat that the report is about. The foot names its app, if it is from one.
    static func foot(roomID: String, clientProxy: ClientProxyProtocol) -> String {
        foot(platform: clientProxy.roomSummaryForIdentifier(roomID)?.platform ?? .unknown)
    }
    
    static func foot(platform: WitlyPlatformIdentity) -> String {
        platform.displayName.map(UntranslatedL10n.screenWitlyChatReportFoot) ?? UntranslatedL10n.screenWitlyChatReportFootNoApp
    }
    
    /// Whether the switch that also leaves the chat only removes it from Chats (`WitlyChatRemoval`).
    static func isRemoval(roomID: String, clientProxy: ClientProxyProtocol) -> Bool {
        guard let summary = clientProxy.roomSummaryForIdentifier(roomID) else { return false }
        return WitlyChatRemoval.isOnlyFromChats(summary.platform, isGroup: !summary.isDirect)
    }
    
    static func leave(isRemoval: Bool) -> String {
        isRemoval ? UntranslatedL10n.screenWitlyChatInfoRemoveAction : UntranslatedL10n.screenWitlyChatInfoLeaveAction
    }
}
