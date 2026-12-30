//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Priya's chat with the idea card and the new message field, whatever the switch says. `WITLY_IDEA=<case>` says what they show.
final class WitlyMadeUpIdeaScreen: WitlyMadeUpScreen {
    enum Case: String {
        /// Without an idea.
        case resting
        case thinking
        case idea
        /// The longest that Witly writes.
        case long
        case emoji
        /// The user hasn't seen the idea: the message was there before the chat was opened.
        case waiting
        /// The same, with a draft.
        case waitingTyping
        case nothing
        case failed
        case credits
        /// The idea has taken the place of the user's words, with Undo. It stays for the picture.
        case replaced
        case typing
        /// More than the field shows at once with large text.
        case typingLong
        /// With the formatting bar.
        case formatting
        case reply
        case edit
        case voice
        /// The card with two ideas for pictures beside it.
        case pictures
        /// Witly is off in this chat.
        case off
    }
    
    private let shown = ProcessInfo.witlySetting("WITLY_IDEA").flatMap(Case.init) ?? .idea
    
    override class var name: String {
        "chat-idea"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let ideas: [String] = switch shown {
        case .long: ["we let him do it on one condition: he wears the cape, we stand in the front row with lighters, "
                + "and nobody, whatever happens in the guitar solo, looks him in the eye until it’s over"]
        case .emoji: ["💀"]
        case .nothing: []
        default: WitlyMadeUp.replies.map(\.text)
        }
        var answers = WitlyMadeUp.ideaAnswers(ideas)
        switch shown {
        case .thinking: answers["POST /suggestions"]?.isMissing = true
        case .failed: answers["POST /suggestions"] = .init("{}", status: 500)
        case .credits: answers["POST /suggestions"] = .init("{}", status: 402)
        case .pictures: answers.merge(WitlyMadeUp.stickerAnswers(WitlyMadeUp.ideas)) { $1 }
        default: break
        }
        return super.answers.merging(answers) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpIdeaView(shown: shown))
    }
}

private struct WitlyMadeUpIdeaView: View {
    let shown: WitlyMadeUpIdeaScreen.Case
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], showsIdeaCard: true)
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                await chat.start(shown)
            }
    }
}

private extension WitlyMadeUpOpenChat {
    func start(_ shown: WitlyMadeUpIdeaScreen.Case) async {
        let answered = WitlyMadeUp.chats[0].messages[4]
        switch shown {
        case .resting:
            break
        case .thinking, .idea, .long, .emoji, .nothing, .failed, .credits:
            suggestions.generate()
        case .waiting:
            suggestions.generate(isAutomatic: true)
        case .waitingTyping:
            composer.context.plainComposerText = .init(string: "not me, i like my knees")
            suggestions.generate(isAutomatic: true)
        case .replaced:
            composer.context.plainComposerText = .init(string: "not me")
            suggestions.generate()
            while suggestions.idea == nil, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            if let idea = suggestions.idea {
                suggestions.insertSuggestion(idea)
            }
        case .typing:
            composer.context.plainComposerText = .init(string: "not me, i like my knees")
            composer.process(timelineAction: .setFocus)
        case .typingLong:
            composer.context.plainComposerText = .init(string: "not me, i like my knees. ask the neighbours, they have been through this twice and "
                + "they still talk to him, which is more than i can say for the people from the karaoke bar")
            composer.process(timelineAction: .setFocus)
        case .formatting:
            composer.context.composerFormattingEnabled = true
        case .reply:
            composer.process(timelineAction: .setMode(mode: .reply(eventID: answered.id,
                                                                   replyDetails: .loaded(sender: .init(id: WitlyMadeUp.priya.id, displayName: WitlyMadeUp.priya.name),
                                                                                         eventID: answered.id,
                                                                                         eventContent: .message(.text(.init(body: answered.text)))),
                                                                   isThread: false)))
        case .edit:
            composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID(WitlyMadeUp.chats[0].messages[1].id), type: .default)))
            composer.process(timelineAction: .setText(plainText: WitlyMadeUp.chats[0].messages[1].text, htmlText: nil))
        case .voice:
            composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        case .pictures:
            suggestions.ideaCard?.offersMaking = true
            suggestions.generate()
        case .off:
            suggestions.assistant.knows.loader.chatsOff.changed(suggestions.roomID, isOff: true)
        }
    }
}
#endif
