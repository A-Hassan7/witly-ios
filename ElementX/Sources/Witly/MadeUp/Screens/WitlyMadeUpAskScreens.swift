//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Ask Witly before the first question. Its subclasses show it in every other state.
class WitlyMadeUpAskScreen: WitlyMadeUpScreen {
    override class var name: String {
        "ask"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpAskView(state: Self.state))
    }
    
    fileprivate class var state: WitlyMadeUpAskView.State {
        .empty
    }
}

/// The same with questions from before.
final class WitlyMadeUpAskRecentScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-recent"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .recent
    }
}

/// The menu of the + is open.
final class WitlyMadeUpAskMenuScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-menu"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .menu
    }
}

final class WitlyMadeUpAskChatScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-chat"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .chat
    }
}

final class WitlyMadeUpAskThinkingScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-thinking"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .thinking
    }
}

final class WitlyMadeUpAskAnswerScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-answer"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .answer
    }
}

final class WitlyMadeUpAskSourcesScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-sources"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .sources
    }
}

/// An answer with a list, and a number in the text for each source.
final class WitlyMadeUpAskListScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-list"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .list
    }
}

/// An answer from messages and from the web.
final class WitlyMadeUpAskWebScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-web"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .web
    }
}

/// A real answer, with "Not from your chats. Check anything important."
final class WitlyMadeUpAskGeneralScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-general"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .general
    }
}

/// A greeting has no line under it.
final class WitlyMadeUpAskGreetingScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-greeting"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .greeting
    }
}

/// Nor has a message for the user to send.
final class WitlyMadeUpAskMessageScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-message"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .message
    }
}

/// An answer from Witly's help says so, and has its title above it.
final class WitlyMadeUpAskHelpScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-help"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .help
    }
}

/// One with two sections, each with its title.
final class WitlyMadeUpAskHelpOfTwoScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-help-two"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .helpOfTwo
    }
}

final class WitlyMadeUpAskAreaScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-area"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .area
    }
}

/// Witly suggests something to make, which opens today's Make sheet by itself.
final class WitlyMadeUpAskMakeScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-make"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .make
    }
}

/// The same while the user types: it stays closed, with "Edit idea" under the answer.
final class WitlyMadeUpAskMakeTypingScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-make-typing"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .makeTyping
    }
}

final class WitlyMadeUpAskPastScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-past"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .past
    }
}

final class WitlyMadeUpAskNoPastScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-past-empty"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .noPast
    }
}

final class WitlyMadeUpAskBusyScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-busy"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .busy
    }
}

final class WitlyMadeUpAskFailedScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-failed"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .failed
    }
}

final class WitlyMadeUpAskNotReadyScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-not-ready"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .notReady
    }
}

final class WitlyMadeUpAskOfflineScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-offline"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .offline
    }
}

final class WitlyMadeUpAskNoCreditsScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-no-credits"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .noCredits
    }
}

/// The same after the last free question about Witly today.
final class WitlyMadeUpAskHelpLimitScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-help-limit"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .helpLimit
    }
}

/// A second question without a connection, below an answer that fills the screen.
final class WitlyMadeUpAskOfflineLaterScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-offline-later"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .offlineLater
    }
}

/// Witly was switched off in a chat that this conversation used.
final class WitlyMadeUpAskEndedScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-ended"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .ended
    }
}

// MARK: - Scrolled to the end, for the largest text

final class WitlyMadeUpAskEndedEndScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-ended-end"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .endedEnd
    }
}

final class WitlyMadeUpAskAnswerEndScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-answer-end"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .answerEnd
    }
}

final class WitlyMadeUpAskAreaEndScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-area-end"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .areaEnd
    }
}

final class WitlyMadeUpAskPastEndScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-past-end"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .pastEnd
    }
}

final class WitlyMadeUpAskFailedEndScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-failed-end"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .failedEnd
    }
}

/// The notice goes after five seconds.
final class WitlyMadeUpAskDraftReplacedScreen: WitlyMadeUpAskScreen {
    override class var name: String {
        "ask-draft-replaced"
    }
    
    override fileprivate class var state: WitlyMadeUpAskView.State {
        .draftReplaced
    }
}

private struct WitlyMadeUpAskView: View {
    enum State: CaseIterable {
        case empty, recent, menu, chat, thinking, answer, list, web, sources, general, greeting, message, help, helpOfTwo, area, make, makeTyping, past, noPast, busy, failed
        case notReady, offline, offlineLater, noCredits, helpLimit, draftReplaced, ended
        case answerEnd, areaEnd, pastEnd, failedEnd, endedEnd
        
        var showsEnd: Bool {
            [.answerEnd, .areaEnd, .pastEnd, .failedEnd, .endedEnd].contains(self)
        }
    }
    
    private static let makeQuestion = "Make me a picture of Jonah in a cape at karaoke"
    
    let state: State
    let assistant: WitlyAssistant
    
    private var room: WitlyAskRoom? {
        guard state == .chat else { return nil }
        return .init(id: WitlyMadeUp.chats[0].id, name: WitlyMadeUp.chats[0].name, isDirect: true)
    }
    
    private var conversation: WitlyAskConversation {
        assistant.conversation(for: room.map { .room(id: $0.id) } ?? .inbox)
    }
    
    init(state: State) {
        self.state = state
        assistant = switch state {
        case .empty, .menu, .chat, .noPast, .draftReplaced, .ended, .endedEnd: WitlyMadeUp.askAssistant()
        case .thinking: WitlyMadeUp.askAssistant(events: [.step(.searching)], isEndless: true)
        case .answer, .answerEnd: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.answer)])
        case .list: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.listAnswer)])
        case .web, .sources: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.mixedAnswer)])
        case .general: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.generalAnswer)])
        case .greeting: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.greetingAnswer)])
        case .message: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.messageAnswer)])
        case .help: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.helpAnswer)])
        case .helpOfTwo: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.helpAnswerOfTwo)])
        case .area, .areaEnd: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.areaAnswer)])
        case .make, .makeTyping: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.makeAnswer)])
        case .recent, .past, .pastEnd: WitlyMadeUp.askAssistant(past: WitlyMadeUp.pastQuestions)
        case .busy: WitlyMadeUp.askAssistant(error: .busy)
        case .failed, .failedEnd: WitlyMadeUp.askAssistant(error: .failed)
        case .notReady: WitlyMadeUp.askAssistant(error: .unavailable)
        case .offline: WitlyMadeUp.askAssistant(error: .offline)
        case .offlineLater: WitlyMadeUp.askAssistant(events: [.answer(WitlyMadeUp.longAnswer)], followUpError: .offline)
        case .noCredits: WitlyMadeUp.askAssistant(credits: 0)
        case .helpLimit: WitlyMadeUp.askAssistant(error: .helpLimit(WitlyMadeUp.helpLimit), credits: 0)
        }
        let question: String? = switch state {
        case .empty, .recent, .menu, .chat, .past, .pastEnd, .noPast, .noCredits, .makeTyping, .draftReplaced, .ended, .endedEnd: nil
        case .general: "How long is Bohemian Rhapsody?"
        case .greeting: "Hi"
        case .message: "Help me say no politely"
        case .help: "How do I add another chat app?"
        case .helpOfTwo: "How do I add a chat app, and can I take it out again?"
        case .helpLimit: "How do I delete my account?"
        case .area, .areaEnd: "Where can we sing karaoke nearby?"
        case .offlineLater: "What did I miss this week?"
        case .make: Self.makeQuestion
        default: WitlyMadeUp.question
        }
        if let question {
            conversation.ask(question)
        }
        if state == .ended || state == .endedEnd {
            let entries = WitlyAskConversation.savedEntries(from: [.init(content: .question(WitlyMadeUp.question, photo: nil)),
                                                                   .init(content: .answer(WitlyMadeUp.answer))])
            conversation.open(id: "ended", roomID: nil, saved: .init(entries: entries, isEnded: true))
        }
        if state == .draftReplaced {
            conversation.text = "What did Jonah say about"
            conversation.replaceText(with: "karoke")
        }
    }
    
    var body: some View {
        ElementNavigationStack {
            switch state {
            case .past, .pastEnd, .noPast:
                WitlyPastQuestionsPage(list: .init(conversation: conversation, assistant: assistant))
            default:
                WitlyAskPage(conversation: conversation, assistant: assistant, room: room, onBack: room == nil ? nil : { }, isAddMenuShown: state == .menu)
            }
        }
        .sheet(isPresented: .constant(state == .sources)) {
            WitlyAskSourcesSheet(answer: WitlyMadeUp.mixedAnswer, references: .all, loader: assistant.sources) { _ in }
        }
        .task {
            if state == .offlineLater {
                try? await Task.sleep(for: .seconds(1))
                conversation.ask("Who could book the room?")
            }
            if state == .makeTyping {
                try? await Task.sleep(for: .seconds(0.5))
                allViews.first { $0 is UITextView || $0 is UITextField }?.becomeFirstResponder()
                conversation.text = "And give him"
                try? await Task.sleep(for: .seconds(0.5))
                conversation.ask(Self.makeQuestion)
            }
            guard state.showsEnd else { return }
            // Once the answer is there and the page has scrolled to its start.
            try? await Task.sleep(for: .seconds(1.5))
            scrollToEnd()
        }
    }
    
    /// As a finger would, since a picture is taken without one.
    private func scrollToEnd() {
        for scrollView in allViews.compactMap({ $0 as? UIScrollView }) {
            let end = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
            if end > scrollView.contentOffset.y {
                scrollView.setContentOffset(.init(x: scrollView.contentOffset.x, y: end), animated: false)
            }
        }
    }
    
    private var allViews: [UIView] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).flatMap(withSubviews)
    }
    
    private func withSubviews(_ view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(withSubviews)
    }
}

struct WitlyAskPage_Previews: PreviewProvider {
    static var previews: some View {
        ForEach(WitlyMadeUpAskView.State.allCases, id: \.self) { state in
            WitlyMadeUpAskView(state: state)
                .previewDisplayName(String(describing: state))
        }
    }
}
#endif
