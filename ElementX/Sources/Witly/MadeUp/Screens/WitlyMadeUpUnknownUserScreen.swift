//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Chats with a chat at the top whose person has no name on Instagram, so that the bridge calls them "Unknown user" and Witly "Unknown person", and below it one with
/// somebody on Slack who chose that name and keeps their letter. Start it with `WITLY_LOOK=1`, which the picture needs.
final class WitlyMadeUpInboxUnknownUserScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_unknown_user"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        let nameless = WitlyMadeUp.Person(name: "Unknown user", id: "@instagram_1001:example.com")
        let named = WitlyMadeUp.Person(name: "Unknown user", id: "@slack_t01-u1234:example.com")
        return [.init(id: "!unknown:example.com", name: WitlyPersonName.shown(nameless.name, of: nameless.id), platform: .instagram, people: [nameless],
                      messages: [.init(id: "$unknown", sender: nameless, text: "is the bike still for sale?", time: "18:52")], unread: 1),
                .init(id: "!named:example.com", name: named.name, platform: .slack, people: [named],
                      messages: [.init(id: "$named", sender: named, text: "yes, that's really my name here", time: "18:50")])] + super.chats
    }
}
#endif
