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
    
    /// What the switch that also leaves the chat does. The page is the same in both looks, and only the redesign leaves the switch out.
    /// - Parameter members: who is in the chat. A bridge's bot gives it away while the app itself isn't known, as in chat info.
    static func leaving(roomID: String, members: [RoomMemberProxyProtocol], clientProxy: ClientProxyProtocol,
                        isRedesign: Bool = WitlyRedesign.showsInbox || WitlyRedesign.showsChatInfo) -> WitlyLeaving {
        let summary = clientProxy.roomSummaryForIdentifier(roomID)
        let leaving = WitlyLeaving(summary?.platform ?? .unknown, isGroup: summary?.isDirect != true, isFromAnotherApp: members.witlyBotCount > 0)
        return leaving == .hidden && !isRedesign ? .leave : leaving
    }
    
    static func leave(isRemoval: Bool) -> String {
        isRemoval ? UntranslatedL10n.screenWitlyChatInfoRemoveAction : UntranslatedL10n.screenWitlyChatInfoLeaveAction
    }
    
    /// After both the report and leaving worked.
    static func reportedAndLeft(isRemoval: Bool) -> String {
        isRemoval ? UntranslatedL10n.screenWitlyChatReportedAndRemoved : UntranslatedL10n.screenWitlyChatReportedAndLeft
    }
    
    /// When leaving failed. Only for after the server has taken the report, as the words say so.
    static func leaveFailed(isRemoval: Bool) -> (title: String, message: String?) {
        if isRemoval {
            (UntranslatedL10n.screenWitlyChatReportRemoveFailedTitle, nil)
        } else {
            (UntranslatedL10n.screenWitlyChatReportLeaveFailedTitle, UntranslatedL10n.screenWitlyChatReportLeaveFailedMessage)
        }
    }
}
