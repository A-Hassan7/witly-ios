//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The app with a chat open, for its top bar: here one from Instagram. `chat` is one from WhatsApp. Start these with `WITLY_LOOK=1` and
/// `WITLY_IDEA_CARD=1`.
class WitlyMadeUpChatTitleScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "chat-title-instagram"
    }
    
    var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[2]
    }
    
    override var route: AppRoute? {
        .room(roomID: chat.id, via: [])
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let chat = chat
        clientProxy.roomForIdentifierClosure = { id in
            let opened = id == chat.id ? chat : WitlyMadeUp.chats.first { $0.id == id }
            return opened.map { .joined($0.roomProxy) }
        }
        return clientProxy
    }
}

final class WitlyMadeUpChatTitleSlackScreen: WitlyMadeUpChatTitleScreen {
    override class var name: String {
        "chat-title-slack"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[5]
    }
}

final class WitlyMadeUpChatTitleGroupScreen: WitlyMadeUpChatTitleScreen {
    override class var name: String {
        "chat-title-group"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[1]
    }
}

/// Which app the chat is from isn't known.
final class WitlyMadeUpChatTitleNoAppScreen: WitlyMadeUpChatTitleScreen {
    override class var name: String {
        "chat-title-no-app"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[0]
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.platformIndex = WitlyMadeUp.platformIndex(WitlyMadeUp.chats.dropFirst().map(\.summary))
        return clientProxy
    }
}

/// A name that needs two lines on every iPhone.
final class WitlyMadeUpChatTitleLongNameScreen: WitlyMadeUpChatTitleScreen {
    override class var name: String {
        "chat-title-long-name"
    }
    
    override var chat: WitlyMadeUp.Chat {
        let chat = WitlyMadeUp.chats[0]
        return .init(id: chat.id, name: "Priya Chandrasekhar from the choir", platform: chat.platform, people: chat.people, messages: chat.messages)
    }
}
#endif
