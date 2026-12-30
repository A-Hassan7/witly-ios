//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The invented chats as "Witly in this chat" and "Flirting" take them.
extension WitlyMadeUp {
    static let knownChats = chats.map { chat in
        let summary = chat.summary
        return WitlyKnowsChat(id: summary.id, name: summary.name, avatar: summary.avatar, platform: summary.platform, isGroup: chat.isGroup)
    }
    
    /// Knows the invented chats. What it learned in the first of them is new.
    static func assistant(service: WitlyPreviewContextService? = nil, isOff: Bool = false) -> WitlyAssistant {
        let roomID = chats[0].id
        let news = WitlyContextLine(title: "Karaoke", text: "Priya wants to sing a duet on Friday", lastSeen: Date(timeIntervalSince1970: 1_790_000_000))
        let service = service ?? .init(briefs: [roomID: .init(sections: ["open": [news]])])
        let knows = WitlyKnows.preview(service: service, directory: .init(chats: knownChats))
        if isOff {
            knows.loader.chatsOff.changed(roomID, isOff: true)
        }
        return .inert(knows: knows)
    }
}
#endif
