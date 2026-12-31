//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The tab Ask Witly, where the connection is gone for 15 seconds after each question.
final class WitlyMadeUpAskLostScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askLost"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let path = "GET /ai/stream/made-up"
        var answers = super.answers
        for _ in 0..<4 {
            var lost = WitlyMadeUpAnswer("")
            lost.isOffline = true
            lost.changes[path] = answers[path]
            answers[path] = lost
        }
        return answers
    }
}

/// The tab Ask Witly, which keeps what is typed when the app is closed. With `WITLY_FRESH=1` it starts with nothing.
final class WitlyMadeUpAskDraftTabScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askDraft"
    }
    
    override var askDrafts: WitlyAskDrafts {
        let directory = URL.cachesDirectory.appending(component: "WitlyMadeUpAskDrafts", directoryHint: .isDirectory)
        if ProcessInfo.witlySetting("WITLY_FRESH") == "1" {
            WitlyAskDrafts.remove(userID: WitlyMadeUp.me.id, from: directory)
        }
        return .init(userID: WitlyMadeUp.me.id, directory: directory)
    }
}

/// As after the app was closed right after asking and opened again half a minute later. The connection is still bad, so the answer
/// takes 15 seconds from when the past question is opened.
class WitlyMadeUpAskClosedScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askClosed"
    }
    
    fileprivate static let question = "Who tells Jonah?"
    
    var secondsAgo: TimeInterval {
        30
    }
    
    override var keptQuestions: [WitlyKeptQuestion] {
        [.init(request: .init(streamKey: "made-up", askedAt: .now.addingTimeInterval(-secondsAgo)), question: Self.question,
               conversationID: "ask-closed", roomID: nil)]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let stream = "GET /ai/stream/made-up"
        let conversation = "GET /ask/conversations/ask-closed"
        let entry = #"{"type": "question", "text": "\#(Self.question)"}"#
        var answers = super.answers
        answers["GET /ask/conversations"] = .init(WitlyMadeUp.json(["conversations": [
            ["id": "ask-closed", "title": Self.question, "updated_at": Date.now.addingTimeInterval(-secondsAgo).formatted(.iso8601)]
        ]]))
        var opened = WitlyMadeUpAnswer(#"{"entries": [\#(entry)]}"#)
        // The answer is saved without a page as well.
        var save = WitlyMadeUpAnswer(#"{"cut_after": null}"#)
        save.changes[conversation] = .init("""
        {"entries": [\(entry), {"type": "answer", "text": "Karaoke is on Friday. Nobody has told Jonah yet, and Priya wants to know who will.", "found": true, "sources": []}]}
        """)
        answers["PUT /ask/conversations/ask-closed"] = save
        // Not before that, or nobody could see that the page waits.
        var next = answers[stream]
        for _ in 0..<4 {
            var lost = WitlyMadeUpAnswer("")
            lost.isOffline = true
            lost.changes[stream] = next
            next = lost
        }
        opened.changes[stream] = next
        answers[conversation] = opened
        var gone = WitlyMadeUpAnswer("")
        gone.isOffline = true
        answers[stream] = gone
        return answers
    }
}

/// The app was closed before the server said that it took the question, ten minutes ago. So it can only ask what became of it. The
/// connection is bad again, and the answer is found 15 seconds after the past question is opened.
final class WitlyMadeUpAskNoKeyScreen: WitlyMadeUpAskClosedScreen {
    override class var name: String {
        "askNoKey"
    }
    
    override var secondsAgo: TimeInterval {
        10 * 60
    }
    
    override var keptQuestions: [WitlyKeptQuestion] {
        [.init(question: Self.question, conversationID: "ask-closed", roomID: nil, questionID: "made-up", sentAt: .now.addingTimeInterval(-secondsAgo))]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let status = "GET /ask/questions/made-up"
        let conversation = "GET /ask/conversations/ask-closed"
        var answers = super.answers
        var next = WitlyMadeUpAnswer(#"{"stream_key": "made-up", "request_id": "made-up", "status": "answered", "error": null}"#)
        next.changes[conversation] = answers["PUT /ask/conversations/ask-closed"]?.changes[conversation]
        for _ in 0..<4 {
            var lost = WitlyMadeUpAnswer("")
            lost.isOffline = true
            lost.changes[status] = next
            next = lost
        }
        answers[conversation]?.changes = [status: next]
        var gone = WitlyMadeUpAnswer("")
        gone.isOffline = true
        answers[status] = gone
        return answers
    }
}

/// The tab Ask Witly, where the answer never comes. After the first question Witly is off in a chat, as if it was switched off on another
/// device. The app hears of it when it comes to the front again.
final class WitlyMadeUpAskOffElsewhereScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askOffElsewhere"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        answers["POST /ask"]?.changes["GET /context/off"] = .init(#"{"chats": [{"room_id": "!mum:example.com"}]}"#)
        answers["GET /ai/stream/made-up"]?.isMissing = true
        return answers
    }
}

/// The same after six minutes: the server has no answer any more.
final class WitlyMadeUpAskTooLateScreen: WitlyMadeUpAskClosedScreen {
    override class var name: String {
        "askTooLate"
    }
    
    override var secondsAgo: TimeInterval {
        6 * 60
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        var silence = WitlyMadeUpAnswer("")
        silence.isSilent = true
        answers["GET /ask/conversations/ask-closed"]?.changes = [:]
        answers["GET /ai/stream/made-up"] = silence
        return answers
    }
}

/// A past question that Witly was switched off for, in a chat that it used. A new conversation goes on as always.
final class WitlyMadeUpAskEndedTabScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askEnded"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging([
            "GET /ask/conversations": .init(WitlyMadeUp.json(["conversations": [
                ["id": "ask-ended", "title": "Who tells Jonah?", "updated_at": Date.now.formatted(.iso8601)]
            ]])),
            "GET /ask/conversations/ask-ended": """
            {"cut_after": 2, "entries": [{"type": "question", "text": "Who tells Jonah?"},
             {"type": "answer", "text": "Nobody has told Jonah yet.", "found": true, "sources": []}]}
            """
        ]) { $1 }
    }
}
#endif
