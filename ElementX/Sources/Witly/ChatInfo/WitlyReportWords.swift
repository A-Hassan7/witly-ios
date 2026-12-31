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
    
    /// The switch that also leaves the chat. One from another app only goes from Witly, also a chat between two.
    static func leave(roomID: String, clientProxy: ClientProxyProtocol) -> String {
        leave(platform: clientProxy.roomSummaryForIdentifier(roomID)?.platform ?? .unknown)
    }
    
    static func leave(platform: WitlyPlatformIdentity) -> String {
        platform.displayName == nil ? UntranslatedL10n.screenWitlyChatInfoLeaveAction : UntranslatedL10n.screenWitlyChatInfoRemoveAction
    }
    
    /// After both the report and leaving worked.
    static func reportedAndLeft(platform: WitlyPlatformIdentity) -> String {
        platform.displayName == nil ? UntranslatedL10n.screenWitlyChatReportedAndLeft : UntranslatedL10n.screenWitlyChatReportedAndRemoved
    }
    
    /// When leaving failed. Only for after the server has taken the report, as the words say so.
    static func leaveFailed(platform: WitlyPlatformIdentity) -> (title: String, message: String) {
        if platform.displayName == nil {
            (UntranslatedL10n.screenWitlyChatReportLeaveFailedTitle, UntranslatedL10n.screenWitlyChatReportLeaveFailedMessage)
        } else {
            (UntranslatedL10n.screenWitlyChatReportRemoveFailedTitle, UntranslatedL10n.screenWitlyChatReportRemoveFailedMessage)
        }
    }
}
