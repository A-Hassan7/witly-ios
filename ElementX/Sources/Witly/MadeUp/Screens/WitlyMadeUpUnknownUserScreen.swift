//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Chats with a chat at the top whose person has no name on Instagram, so that the bridge calls them "Unknown user". Start it with
/// `WITLY_LOOK=1`, which its picture needs.
final class WitlyMadeUpInboxUnknownUserScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_unknown_user"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        let person = WitlyMadeUp.Person(name: "Unknown user")
        return [.init(id: "!unknown:example.com", name: person.name, platform: .instagram, people: [person],
                      messages: [.init(id: "$unknown", sender: person, text: "is the bike still for sale?", time: "18:52")], unread: 1)] + super.chats
    }
}
#endif
