//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The app with the first chat open.
final class WitlyMadeUpChatScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "chat"
    }
    
    override var route: AppRoute? {
        .room(roomID: WitlyMadeUp.chats[0].id, via: [])
    }
}
#endif
