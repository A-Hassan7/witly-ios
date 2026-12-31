//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the question before blocking somebody says. Element's says that they can't send messages any more, which isn't true for
/// somebody from another app: blocking only hides them here.
enum WitlyBlockWords {
    /// - Parameter roomID: a chat with them, which says what app they are from.
    static func message(userID: String, roomID: String, clientProxy: ClientProxyProtocol) -> String {
        let chat = clientProxy.roomSummaryForIdentifier(roomID)?.platform ?? .unknown
        return message(platform: chat == .unknown ? WitlyBridgeIdentity.platform(ofGhost: userID) : chat)
    }
    
    static func message(platform: WitlyPlatformIdentity) -> String {
        platform.displayName.map(UntranslatedL10n.screenWitlyBlockMessageApp) ?? UntranslatedL10n.screenWitlyBlockMessage
    }
}
