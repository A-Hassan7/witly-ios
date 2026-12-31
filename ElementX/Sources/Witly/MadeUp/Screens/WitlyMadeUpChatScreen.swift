//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The app with the first chat open.
class WitlyMadeUpChatScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "chat"
    }
    
    override var route: AppRoute? {
        .room(roomID: WitlyMadeUp.chats[0].id, via: [])
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        guard WitlyRedesign.showsIdeaCard else { return super.answers }
        return super.answers.merging(WitlyMadeUp.ideaAnswers(WitlyMadeUp.replies.prefix(5).map(\.text), moods: WitlyMadeUp.moods)) { $1 }
    }
}

/// A chat with only two messages and much empty background, which shows the app's short messages, such as "Copied".
final class WitlyMadeUpShortChatScreen: WitlyMadeUpChatScreen {
    override static var name: String {
        "chat-short"
    }
    
    override var route: AppRoute? {
        WitlyMadeUp.chats.first { $0.name == "Mum" }.map { .room(roomID: $0.id, via: []) }
    }
    
    override var showsIndicators: Bool {
        true
    }
}
#endif
