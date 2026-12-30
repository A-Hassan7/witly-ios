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
    
    override var answers: [String: WitlyMadeUpAnswer] {
        guard WitlyRedesign.showsIdeaCard else { return super.answers }
        return super.answers.merging(WitlyMadeUp.ideaAnswers(WitlyMadeUp.replies.prefix(5).map(\.text), moods: WitlyMadeUp.moods)) { $1 }
    }
}
#endif
