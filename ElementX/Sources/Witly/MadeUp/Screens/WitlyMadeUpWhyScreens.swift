//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// "Why these replies?" in the new look, with one note for each kind of source. A tap opens a note. The message behind one opens only in
/// the whole app, as `chat` with `WITLY_KNOWS=1` and `WITLY_IN_CHAT=1` has it.
class WitlyMadeUpWhyScreen: WitlyMadeUpKnowsScreen {
    override class var name: String {
        "why"
    }
    
    var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[0]
    }
    
    var service: WitlyPreviewContextService {
        WitlyMadeUp.whyService
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(service: service)
    }
    
    override var destination: WitlyKnowsDestination {
        .trace(.replies(roomID: chat.id))
    }
}

final class WitlyMadeUpWhyLockedScreen: WitlyMadeUpWhyScreen {
    override static var name: String {
        "why-locked"
    }
    
    override var knows: WitlyKnows {
        WitlyMadeUp.knows(isOpen: false, service: service)
    }
}

final class WitlyMadeUpWhyLoadingScreen: WitlyMadeUpWhyScreen {
    override static var name: String {
        "why-loading"
    }
    
    override var service: WitlyPreviewContextService {
        .init(isStuck: true)
    }
}

final class WitlyMadeUpWhyGroupScreen: WitlyMadeUpWhyScreen {
    override static var name: String {
        "why-group"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chat("Sunday five-a-side")
    }
}

/// Nothing but the messages of the chat was used.
final class WitlyMadeUpWhyMessagesScreen: WitlyMadeUpWhyScreen {
    override static var name: String {
        "why-messages"
    }
    
    override var service: WitlyPreviewContextService {
        .init()
    }
}

final class WitlyMadeUpWhyOfflineScreen: WitlyMadeUpWhyScreen {
    override static var name: String {
        "why-offline"
    }
    
    override var service: WitlyPreviewContextService {
        .init(error: URLError(.notConnectedToInternet))
    }
}

final class WitlyMadeUpWhyFailedScreen: WitlyMadeUpWhyScreen {
    override static var name: String {
        "why-failed"
    }
    
    override var service: WitlyPreviewContextService {
        .init(error: AGChatAPIError(status: 500, detail: ""))
    }
}

private extension WitlyMadeUp {
    /// Most of it is the drawing's.
    static var whyService: WitlyPreviewContextService {
        let priya = chats[0]
        let team = chat("Sunday five-a-side")
        func line(_ title: String, _ text: String, from eventIDs: String..., in chat: Chat, isGuess: Bool = false) -> WitlyContextLine {
            .init(memoryID: title, title: title, text: text, isGuess: isGuess, sources: eventIDs.map { .init(roomID: chat.id, eventID: $0) })
        }
        return .init(notes: [.init(kind: .instructions, text: "Keep it friendly and short."),
                             .init(kind: .chat, roomID: priya.id, text: "My oldest friend. We met at school."),
                             .init(kind: .chat, roomID: team.id, text: "Nobody is any good, and that is fine.")],
                     briefs: [
                         priya.id: .init(sections: [
                             "history": [line("Friday is karaoke night.", "Seven people are coming.", from: priya.messages[0].id, in: priya)],
                             "in_jokes": [line("Jonah wants the whole song.", "All six minutes of it.",
                                               from: priya.messages[3].id, priya.messages[2].id, priya.messages[1].id, priya.messages[0].id,
                                               in: priya)],
                             "relationship": [line("You met at a karaoke night.", "It was the karaoke night of Tess, and you sang the last song together.",
                                                   from: priya.messages[0].id, in: priya),
                                              line("Priya likes a dry joke.", "The drier the better.", in: priya, isGuess: true),
                                              line("You usually offer to sing together.", "She picks the song.", from: "$gone", in: priya)],
                             "me": [line("You organise the nights out.", "And the taxi home.", from: priya.messages[1].id, in: priya)]
                         ]),
                         team.id: .init(sections: [
                             "history": [line("One player is missing.", "Kofi is in.", from: team.messages[1].id, in: team)],
                             "group": [line("You play on Sundays.", "Whatever the weather.", from: team.messages[0].id, in: team)]
                         ])
                     ])
    }
}
#endif
