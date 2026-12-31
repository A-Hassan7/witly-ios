//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Popular memes over a chat. Scrolling brings a second page, and only "karaoke" finds something. The subclasses show its other states.
class WitlyMadeUpPopularScreen: WitlyMadeUpScreen {
    override class var name: String {
        "popular"
    }
    
    var kind: WitlyKlipyKind {
        .meme
    }
    
    /// What it searches for at once.
    var words: String {
        ""
    }
    
    /// The chat it is opened from.
    var roomID: String? {
        WitlyMadeUp.chats[0].id
    }
    
    /// Nil for the usual ones.
    var firstPage: WitlyMadeUpAnswer? {
        nil
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers.merging(WitlyMadeUp.popularAnswers) { $1 }
        if let firstPage {
            answers["GET /api/v1/made-up/\(kind.rawValue)/\(words.isEmpty ? "trending?" : "search?q=\(words)&")page=1&content_filter=high"] = firstPage
        }
        return answers
    }
    
    var clientProxy: ClientProxyMock {
        WitlyMadeUp.clientProxy
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpPopularView(screen: self, assistant: WitlyMadeUp.assistant(clientProxy: clientProxy)))
    }
}

final class WitlyMadeUpPopularGIFsScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-gifs"
    }
    
    override var kind: WitlyKlipyKind {
        .gif
    }
}

/// Opened from no chat, so Send asks for one first. Priya is there twice.
final class WitlyMadeUpPopularNoChatScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-no-chat"
    }
    
    override var roomID: String? {
        nil
    }
    
    override var clientProxy: ClientProxyMock {
        WitlyMadeUp.clientProxyWithPriyaTwice
    }
}

/// "Send to" at once, with Priya on WhatsApp and on Instagram.
final class WitlyMadeUpSendToScreen: WitlyMadeUpScreen {
    override class var name: String {
        "send-to"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSendToView(assistant: WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxyWithPriyaTwice)))
    }
}

final class WitlyMadeUpPopularNothingScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-nothing"
    }
    
    override var words: String {
        "jazz walrus"
    }
}

final class WitlyMadeUpPopularSearchingScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-searching"
    }
    
    override var words: String {
        "karaoke"
    }
    
    override var firstPage: WitlyMadeUpAnswer? {
        var answer: WitlyMadeUpAnswer = ""
        answer.isMissing = true
        return answer
    }
}

/// Too many requests this hour.
final class WitlyMadeUpPopularLimitScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-limit"
    }
    
    override var words: String {
        "karaoke"
    }
    
    override var firstPage: WitlyMadeUpAnswer? {
        .init("{}", status: 429)
    }
}

final class WitlyMadeUpPopularFailedScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-failed"
    }
    
    override var firstPage: WitlyMadeUpAnswer? {
        .init("{}", status: 503)
    }
}

final class WitlyMadeUpPopularOfflineScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-offline"
    }
    
    override var firstPage: WitlyMadeUpAnswer? {
        var answer: WitlyMadeUpAnswer = ""
        answer.isOffline = true
        return answer
    }
}

/// The second page never comes.
final class WitlyMadeUpPopularMoreScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-more"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        answers["GET /api/v1/made-up/static-memes/trending?page=2&content_filter=high"]?.isMissing = true
        return answers
    }
}

/// KLIPY doesn't take a report.
final class WitlyMadeUpPopularReportFailedScreen: WitlyMadeUpPopularScreen {
    override class var name: String {
        "popular-report-failed"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        for call in answers.keys where call.contains("/report/") {
            answers[call] = .init("{}", status: 503)
        }
        return answers
    }
}

private extension WitlyMadeUp {
    static var clientProxyWithPriyaTwice: ClientProxyMock {
        let other = Chat(id: "!priyaoninstagram:example.com", name: priya.name, platform: .instagram, people: [priya], messages: [])
        var list = chats
        list.insert(other, at: 3)
        let clientProxy = WitlyMadeUp.clientProxy
        // The list that the chat picker takes.
        clientProxy.alternateRoomSummaryProvider = RoomSummaryProviderMock(.init(state: .loaded(list.map(\.summary))))
        return clientProxy
    }
}

private struct WitlyMadeUpSendToView: View {
    let assistant: WitlyAssistant
    
    @State private var isPresented = false
    
    var body: some View {
        WitlyTokens.Chat.wall
            .ignoresSafeArea()
            .task { isPresented = true }
            .witlyChoosesChat(isPresented: $isPresented, assistant: assistant) { _ in }
    }
}

private struct WitlyMadeUpPopularView: View {
    let screen: WitlyMadeUpPopularScreen
    let assistant: WitlyAssistant
    
    @State private var isPresented = false
    
    var body: some View {
        WitlyTokens.Chat.wall
            .ignoresSafeArea()
            .task {
                await assistant.refresh()
                isPresented = true
            }
            .sheet(isPresented: $isPresented) {
                WitlyPopularSheet(assistant: assistant, roomID: screen.roomID,
                                  search: .init(popular: assistant.popular, kind: screen.kind, words: screen.words))
                    // Its end, for a picture of large text and of the row at the end.
                    .defaultScrollAnchor(WitlyRedesign.isOn("WITLY_END") ? .bottom : nil)
            }
    }
}
#endif
