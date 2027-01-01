//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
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
        case .long: [WitlyMadeUp.longReply]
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
            suggestions.ideaCard?.showsStickers = true
            suggestions.generate()
        case .off:
            suggestions.assistant.knows.loader.chatsOff.changed(suggestions.roomID, isOff: true)
        }
    }
}

/// Priya's chat, where Send adds the message, and a voice message can be recorded, stopped and sent, though nothing listens. It counts all of
/// these, for a test.
/// `WITLY_DOWNS=1` also says when each finger went down, and with `WITLY_RECORDER=500` the recorder needs 500 milliseconds to start.
final class WitlyMadeUpSendScreen: WitlyMadeUpScreen {
    override static var name: String {
        "chat-send"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSendView())
    }
}

private struct WitlyMadeUpSendView: View {
    @State private var chat = WitlyMadeUpSendChat()
    
    var body: some View {
        chat.chat.screen
            .witlyMadeUpDowns()
            .overlay(alignment: .top) {
                Text(verbatim: "sent \(chat.sent) recorded \(chat.recorded) stopped \(chat.stopped) voices \(chat.voices)")
                    .font(.caption2)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("late-state")
            }
    }
}

@Observable
private final class WitlyMadeUpSendChat {
    private(set) var sent = 0
    private(set) var recorded = 0
    private(set) var stopped = 0
    /// Voice messages that were sent.
    private(set) var voices = 0
    @ObservationIgnored let chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0])
    /// In place of the one that uses the microphone.
    @ObservationIgnored private let recorder = AudioRecorderMock()
    @ObservationIgnored private var watching: AnyCancellable?
    
    init() {
        recorder.underlyingActions = Empty().eraseToAnyPublisher()
        recorder.underlyingCurrentTime = 1
        recorder.underlyingIsRecording = true
        recorder.averagePowerClosure = { 0.5 }
        // As in the app, where the answer comes a moment later.
        watching = chat.composer.actions
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.answer($0) }
    }
    
    private func answer(_ action: ComposerToolbarViewModelAction) {
        switch action {
        case .sendMessage(let text, _, _, _):
            sent += 1
            chat.show(TextRoomTimelineItem(id: .event(uniqueID: .init("sent-\(sent)"), eventOrTransactionID: .eventID("$sent-\(sent)")),
                                           timestamp: .now, isOutgoing: true, isEditable: true, canBeRepliedTo: true,
                                           sender: .init(id: WitlyMadeUp.me.id, displayName: WitlyMadeUp.me.name), content: .init(body: text)))
            chat.composer.process(timelineAction: .clear)
        case .voiceMessage(.startRecording):
            recorded += 1
            guard let time = ProcessInfo.witlySetting("WITLY_RECORDER").flatMap(Int.init) else { return showRecorder() }
            Task {
                try? await Task.sleep(for: .milliseconds(time))
                showRecorder()
            }
        case .voiceMessage(.stopRecording):
            stopped += 1
            showRecording(isUploading: false)
        case .voiceMessage(.send):
            voices += 1
            showRecording(isUploading: true)
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                chat.composer.process(timelineAction: .setMode(mode: .default))
            }
        case .voiceMessage(.deleteRecording):
            chat.composer.process(timelineAction: .setMode(mode: .default))
        default:
            break
        }
    }
    
    private func showRecorder() {
        let state = AudioRecorderState()
        state.attachAudioRecorder(recorder)
        chat.composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: state)))
    }
    
    private func showRecording(isUploading: Bool) {
        let state = AudioPlayerState(id: .recorderPreview, title: L10n.commonVoiceMessage, duration: 1)
        chat.composer.process(timelineAction: .setMode(mode: .previewVoiceMessage(state: state, waveform: .data([0.2, 0.8, 0.4]), isUploading: isUploading)))
    }
}
#endif
